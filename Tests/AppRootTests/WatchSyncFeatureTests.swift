import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Sharing
import Testing

@testable import AppRoot

/// `.serialized` because these cases read and write `CreatureSpriteOutbox`, a
/// single file in the shared App Group container that decides whether a sprite
/// is transferred at all. Each case sets it explicitly before asserting; running
/// them concurrently would let one case's marker decide another's outcome.
@MainActor
@Suite(.serialized)
struct WatchSyncFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    /// A store whose shared gameplay slices are seeded **explicitly**, including
    /// to `nil`.
    ///
    /// `WatchSyncFeature.State` binds `currentTank` from a file-backed `@Shared`
    /// key, which lives in one container for the whole test bundle.
    /// Constructing the state without setting it makes a case depend on whatever
    /// a previous test - or a previous run - happened to leave there, and here
    /// that is not academic: whether a tank exists decides whether `distribute`
    /// transfers a creature sprite at all.
    private static func makeStore(
        currentTank: Tank? = nil,
        steps: Int = 0,
        // Value-backed, like the step count, so no case reads a walk another left behind.
        dailyWalk: Shared<DailyWalk?> = Shared(value: nil),
        now: Date = Date(timeIntervalSince1970: 1000),
        sync: RecordingWatchSyncService
    ) -> TestStoreOf<WatchSyncFeature> {
        TestStore(initialState: makeState(currentTank: currentTank, steps: steps, dailyWalk: dailyWalk)) {
            WatchSyncFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.applicationStateService = FixedApplicationStateService(background: true)
            $0.date.now = now
        }
    }

    /// The state `makeStore` starts from, every slice value-backed.
    private static func makeState(
        currentTank: Tank?,
        steps: Int = 0,
        dailyWalk: Shared<DailyWalk?> = Shared(value: nil)
    ) -> WatchSyncFeature.State {
        let state = WatchSyncFeature.State(
            currentLifetimeSteps: Shared(value: steps),
            dailyWalk: dailyWalk
        )
        // Value-backed too, rather than written into the persisted files: suites in other
        // targets' tests run beside this one and write the same files, and a tank one of them
        // clears or completes mid-case is a snapshot that rightly draws no walk.
        state.$currentTank = Shared(value: currentTank)
        state.$galleryRecords = Shared(value: [])
        state.$daysActive = Shared(value: [])
        return state
    }

    private static let goldfish = BundledSpeciesRepository().species(id: "goldfish")!

    /// A goldfish tank with no steps walked into it, so the creature sits at
    /// stage 0 and the sprite the watch needs is `goldfish-hatchling`. Goldfish
    /// is one of the species whose art has shipped, which matters:
    /// `pushSpriteIfChanged` resolves the asset before transferring, so a
    /// species with no sprite would silently send nothing.
    private static let activeTank = Tank(
        id: UUID(uuidString: "DDDD0000-0000-0000-0000-000000000001")!,
        startedAt: Date(timeIntervalSince1970: 0),
        tankStartStepsSnapshot: 0,
        tankOrdinal: 1,
        companionSpecies: goldfish,
        journeyID: "freshwater-drift",
        growthSegmentsPerBar: 4,
        stepsSegmentsPerBar: 5,
        companionName: "Goldie",
        completedAt: nil
    )

    private static let hatchlingKey = "goldfish-hatchling"

    /// Every snapshot push the service received, in order.
    private static func snapshotPushes(_ sync: RecordingWatchSyncService) -> [WatchTankSnapshot] {
        sync.calls.compactMap { call in
            guard case let .pushSnapshot(snapshot) = call else { return nil }
            return snapshot
        }
    }

    /// Whether a push matching `isMatch` lands within a few seconds. For the cases that run
    /// the observation, which never completes, so the distribution it starts cannot be waited
    /// for with `finish()`.
    ///
    /// **Bounded by time, not by a count of yields.** Every distribution writes the widget's
    /// file and re-encodes the creature's sprite before it pushes, and the ones the observation
    /// starts with queue ahead of the one under test, so how many yields that takes depends on
    /// the machine. Fifty were not always enough.
    private static func awaitPush(
        _ sync: RecordingWatchSyncService,
        where isMatch: (WatchTankSnapshot) -> Bool
    ) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while clock.now < deadline {
            if snapshotPushes(sync).contains(where: isMatch) { return true }
            try? await clock.sleep(for: .milliseconds(10))
        }
        return snapshotPushes(sync).contains(where: isMatch)
    }

    /// Regression: a freshly launched (or reconnected) `WCSession` must re-push
    /// current state. The publisher's launch push on `.start` can fire before
    /// the session finishes activating and get dropped by the activation guard,
    /// which used to strand the watch on a stale tank until the next progress
    /// event. Activation completion surfaces as `reachabilityChanged`, so that
    /// event must produce a push. (Before the fix this count was 0.)
    @Test("reachabilityChanged re-pushes current state built from now")
    func reachabilityChangedRepushesCurrentState() async {
        let now = Date(timeIntervalSince1970: 1000)
        let sync = RecordingWatchSyncService()
        let store = Self.makeStore(currentTank: nil, now: now, sync: sync)

        await store.send(.watchEvent(.reachabilityChanged(isReachable: true)))
        await store.finish()

        // Exactly one call, and it is the snapshot push carrying a projection
        // freshly built from `now` rather than a cached one. The tank is seeded
        // nil, so this is also the assertion that no creature sprite is
        // transferred when there is no creature.
        #expect(sync.calls.count == 1)
        #expect(Self.snapshotPushes(sync).first?.generatedAt == now)
    }

    /// The wrist's ring, the widget's bar and both surfaces' growth stage all
    /// resolve from the tank's step delta, so the pushed snapshot has to carry
    /// the same lifetime count the phone's own bar renders from. Pushing a stale
    /// one would leave the three surfaces disagreeing about how grown the
    /// creature is.
    @Test("the pushed snapshot carries the lifetime step count the bar renders from")
    func snapshotCarriesLifetimeSteps() async {
        let now = Date(timeIntervalSince1970: 1000)
        let sync = RecordingWatchSyncService()
        let store = Self.makeStore(
            currentTank: Self.activeTank,
            steps: 12_000,
            now: now,
            sync: sync
        )

        await store.send(.watchEvent(.reachabilityChanged(isReachable: true)))
        await store.finish()

        let pushed = Self.snapshotPushes(sync).first
        #expect(pushed?.currentLifetimeSteps == 12_000)
        // The tank's own start snapshot is 0, so the delta the glance draws is
        // the whole count - and that delta is what resolves the growth stage.
        #expect(pushed?.tankStepDelta == 12_000)
    }

    /// Today's walk reaches the widget and the watch only in the snapshot: neither can read
    /// Health. So the pushed snapshot carries the walk the tank last read, projected onto the
    /// day it is built for.
    @Test("the pushed snapshot carries today's walk")
    func snapshotCarriesTodaysWalk() async {
        let now = Date(timeIntervalSince1970: 1000)
        let walk = DailyWalk(day: DayKey(now), steps: 2_900, goal: 4_800)
        let sync = RecordingWatchSyncService()
        let store = Self.makeStore(
            currentTank: Self.activeTank,
            dailyWalk: Shared(value: walk),
            now: now,
            sync: sync
        )

        await store.send(.watchEvent(.reachabilityChanged(isReachable: true)))
        await store.finish()

        #expect(Self.snapshotPushes(sync).first?.dailyWalk == walk)
    }

    /// A change to today's walk is observed, and the snapshot it distributes carries the walk.
    ///
    /// **The walk is written from a reducer, as the tank writes it**, and that is load-bearing
    /// rather than ceremony. A `Shared` publishes from the stored value's `willSet`, so an
    /// observer reduced *inside* the write reads the value being replaced. Written from the test
    /// body the store is idle, reduces the observation's action at once, still inside the write,
    /// and pushes a snapshot with no walk on it - an order the app never runs in. Written from a
    /// reducer the store is mid-send, holds the observation's action until that reduce returns,
    /// and reads the walk once it is stored.
    ///
    /// Through `beginSync`, whose observation never completes, so the case is non-exhaustive
    /// and cannot `finish()`; it waits for the push instead.
    @Test("a change to today's walk distributes a snapshot carrying it")
    func walkChangeDistributes() async {
        let now = Date(timeIntervalSince1970: 1000)
        let sync = RecordingWatchSyncService()
        let store = TestStore(
            initialState: WalkWriter.State(sync: Self.makeState(currentTank: Self.activeTank))
        ) {
            WalkWriter()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.applicationStateService = FixedApplicationStateService(background: true)
            $0.date.now = now
        }
        store.exhaustivity = .off

        await store.send(.sync(.beginSync))
        // Every observed slice announces itself once as the observation starts; none of those
        // carries a walk, since the slice holds none yet.
        await store.skipReceivedActions(strict: false)
        #expect(Self.snapshotPushes(sync).allSatisfy { $0.dailyWalk == nil })

        let walk = DailyWalk(day: DayKey(now), steps: 2_900, goal: 4_800)
        await store.send(.walkRead(walk))
        await store.receive(\.sync.sharedStateChanged)

        let pushedTheWalk = await Self.awaitPush(sync) { $0.dailyWalk == walk }
        #expect(pushedTheWalk)
    }

    /// The phone sends snapshots but never consumes them, so an inbound snapshot
    /// echo must not trigger a push back (which would loop).
    @Test("snapshotReceived does not push anything back")
    func snapshotReceivedIsInert() async {
        let sync = RecordingWatchSyncService()
        let store = Self.makeStore(currentTank: Self.activeTank, sync: sync)

        await store.send(.watchEvent(.snapshotReceived(.empty)))
        await store.finish()

        // Seeded *with* a tank on purpose: an echo must produce neither a
        // snapshot push nor a sprite transfer.
        #expect(sync.calls.isEmpty)
    }

    /// The wrist carries no art catalog, so a sprite it is missing has no local
    /// remedy — and the phone cannot detect the gap on its own, because
    /// `CreatureSpriteOutbox` records what it *sent*, not what arrived. After a
    /// watch reinstall the phone would otherwise skip re-sending and leave the
    /// placeholder up until the next stage advance, days away on a steady-state
    /// tank. A request must therefore produce a fresh distribution.
    @Test("spriteRequested re-distributes so the missing sprite is sent again")
    func spriteRequestedRedistributes() async {
        let now = Date(timeIntervalSince1970: 2000)
        let sync = RecordingWatchSyncService()
        // The outbox believes the sprite is already on the wrist - exactly the
        // state a watch reinstall leaves behind, and the reason the request
        // exists at all.
        CreatureSpriteOutbox.markSent(key: Self.hatchlingKey)
        let store = Self.makeStore(currentTank: Self.activeTank, now: now, sync: sync)

        await store.send(.watchEvent(.spriteRequested(key: Self.hatchlingKey)))
        await store.finish()

        #expect(Self.snapshotPushes(sync).first?.generatedAt == now)
        // The marker is cleared before re-distributing, so the sprite the phone
        // had written off as delivered is sent again.
        #expect(sync.calls.contains(.pushSprite(key: Self.hatchlingKey)))
    }

    /// The wrist does not link the art catalog - one compiled copy is 93MB
    /// against a 75MB ceiling for a watchOS variant - so this transfer is the
    /// only route by which the real creature ever reaches it. Without it the
    /// glance renders an SF Symbol forever.
    ///
    /// This case also guards the linkage indirectly: `pushSpriteIfChanged`
    /// resolves the asset before transferring, so if `AppRootTests` ever stopped
    /// shipping `CreatureArt` there would be no sprite to send and this fails.
    @Test("distribute transfers the creature sprite the watch cannot bundle")
    func distributeTransfersSprite() async {
        let sync = RecordingWatchSyncService()
        // Start from "nothing delivered" - the state a fresh pairing is in.
        CreatureSpriteOutbox.clear()
        let store = Self.makeStore(currentTank: Self.activeTank, sync: sync)

        await store.send(.watchEvent(.reachabilityChanged(isReachable: true)))
        await store.finish()

        #expect(sync.calls.contains(.pushSprite(key: Self.hatchlingKey)))
    }

    /// `distribute` runs on every gameplay change - every step delivery -
    /// while the creature's appearance changes only on a stage
    /// advance. Re-sending a 0.3-2MB file each time would be an absurd amount of
    /// radio for a picture that did not change, which is what the outbox marker
    /// exists to prevent.
    @Test("the same sprite is transferred once, not on every distribution")
    func spriteTransferredOncePerKey() async {
        let sync = RecordingWatchSyncService()
        CreatureSpriteOutbox.clear()
        let store = Self.makeStore(currentTank: Self.activeTank, sync: sync)

        await store.send(.watchEvent(.reachabilityChanged(isReachable: true)))
        await store.finish()
        await store.send(.watchEvent(.reachabilityChanged(isReachable: true)))
        await store.finish()

        // Both distributions push the snapshot; only the first pushes the sprite.
        #expect(Self.snapshotPushes(sync).count == 2)
        #expect(sync.calls.filter { $0 == .pushSprite(key: Self.hatchlingKey) }.count == 1)
    }

    /// Launch-freeze fix: `.start` must NOT touch the `WCSession` synchronously.
    /// Activating it during the launch-critical window ran a main-thread
    /// WatchConnectivity XPC handshake that stalled the run loop and stranded the
    /// main-actor cooperative executor's suspended continuations — the tank froze
    /// and audio went silent on device. `.start` now only schedules `.beginSync`
    /// a beat later, and the activation happens there, once the launch window has
    /// settled. The stall itself is a device-only run-loop-timing effect that
    /// `TestStore` can't reproduce (no real run loop here, and the simulator
    /// no-ops `WCSession`); this test locks the *contract* that activation is
    /// deferred, not synchronous.
    @Test(".start defers WCSession activation to beginSync, past the launch window")
    func startDefersActivation() async {
        let clock = TestClock()
        let sync = RecordingWatchSyncService()
        let store = TestStore(initialState: WatchSyncFeature.State(currentLifetimeSteps: Shared(value: 0))) {
            WatchSyncFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.applicationStateService = FixedApplicationStateService(background: true)
            $0.date.now = Date(timeIntervalSince1970: 1000)
            $0.continuousClock = clock
        }
        // beginSync arms long-living observation (events stream + @Shared
        // publisher) that never completes, so assert non-exhaustively and skip
        // `store.finish()`.
        store.exhaustivity = .off

        // The whole fix: `.start` does not activate the session synchronously.
        await store.send(.start)
        #expect(sync.calls.isEmpty)

        // Once the (simulated) launch window elapses, beginSync fires.
        await clock.advance(by: .seconds(2))
        await store.receive(\.beginSync)
    }
}

/// The tank's half of the walk, for `walkChangeDistributes`: a reducer that writes today's walk
/// into the slice `WatchSyncFeature` observes, as `TankFeature` does when a read moves it.
@Reducer
private struct WalkWriter {
    @ObservableState
    struct State: Equatable {
        var sync: WatchSyncFeature.State
    }

    enum Action {
        case sync(WatchSyncFeature.Action)
        case walkRead(DailyWalk)
    }

    var body: some ReducerOf<Self> {
        Scope(state: \.sync, action: \.sync) { WatchSyncFeature() }
        Reduce { state, action in
            guard case let .walkRead(walk) = action else { return .none }
            state.sync.$dailyWalk.withLock { $0 = walk }
            return .none
        }
    }
}
