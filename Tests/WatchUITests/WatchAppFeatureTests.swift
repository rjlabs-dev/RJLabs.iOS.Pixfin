import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import WatchUI

@MainActor
struct WatchAppFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    @Test("logTapped: bumps today count optimistically, sends one log, tracks delivery")
    func logTappedBumpsAndSends() async {
        let sync = RecordingWatchSyncService()
        let recorder = RecordingAnalyticsProvider()
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 2, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = haptics
            $0.date.now = Self.now
            // Immediate, so the cooldown window opens and closes inside this
            // test rather than leaving a ten-second effect in flight.
            $0.continuousClock = ImmediateClock()
        }

        await store.send(.logTapped) {
            $0.lastLogSentAt = Self.now
            $0.cooldownEndsAt = Self.now.addingTimeInterval(WaterLogCooldown.interval)
            $0.pendingLogs = 1
        }
        await store.receive(\.logDelivered, .delivered) {
            $0.lastDelivery = .delivered
        }
        // Cleared by a reducer effect, never by the view's animation clock -
        // that distinction is the whole fix for a button that stayed inert.
        await store.receive(\.cooldownFinished) {
            $0.cooldownEndsAt = nil
        }

        await store.finish()
        #expect(sync.calls == [.sendLogWater])
        // Optimistic display: the phone's count (2) plus the un-reconciled tap.
        #expect(store.state.todayWaterCount == 3)
        // The watch-side delivery is tracked with its transport outcome.
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .watchLogDelivered, properties: [.outcome: .string("delivered")]))
        ])
        // The tap's own confirmation buzz, then the window closing behind it -
        // not a milestone one. The snapshot that would raise those comes back
        // from the phone, and none arrived.
        //
        // Counted rather than order-asserted: the haptic and the cooldown timer
        // are siblings in one `.merge`, so their interleaving is an artifact of
        // the scheduler rather than a contract. `cooldownBuzzesWhenTheWindowCloses`
        // pins the ordering that does matter, on a clock this test doesn't use.
        let calls = await haptics.calls
        #expect(calls.filter { $0 == .waterLogged }.count == 1)
        #expect(calls.filter { $0 == .cooldownFinished }.count == 1)
        #expect(calls.contains(.celebrate) == false)
        #expect(calls.contains(.stageAdvanced) == false)
    }

    @Test("logDelivered queued: tracks the queued transport outcome")
    func queuedDeliveryTracksQueued() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 0, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = QueuingWatchSyncService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = RecordingHapticsService()
            $0.date.now = Self.now
            // Immediate, so the cooldown window opens and closes inside this
            // test rather than leaving a ten-second effect in flight.
            $0.continuousClock = ImmediateClock()
        }

        await store.send(.logTapped) {
            $0.lastLogSentAt = Self.now
            $0.cooldownEndsAt = Self.now.addingTimeInterval(WaterLogCooldown.interval)
            $0.pendingLogs = 1
        }
        await store.receive(\.logDelivered, .queued) {
            $0.lastDelivery = .queued
        }
        // Cleared by a reducer effect, never by the view's animation clock -
        // that distinction is the whole fix for a button that stayed inert.
        await store.receive(\.cooldownFinished) {
            $0.cooldownEndsAt = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .watchLogDelivered, properties: [.outcome: .string("queued")]))
        ])
    }

    /// The wrist used to let every tap through and stack the optimistic count,
    /// which is what the cooldown removes. It matters most here: the watch's
    /// bump is its payout, and a refused tap that still moved it would leave a
    /// phantom nothing could correct - the phone declines the log, so no
    /// snapshot is pushed and no reconciliation ever arrives. It also spared the
    /// transport, since every tap fires its own `sendLogWater` and a wrist out
    /// of range queues each one.
    @Test("a second tap inside the cooldown sends nothing and does not bump the wrist count")
    func rapidSecondTapIsRefused() async {
        let sync = RecordingWatchSyncService()
        let recorder = RecordingAnalyticsProvider()
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 0, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = haptics
            $0.date.now = Self.now
            $0.continuousClock = ImmediateClock()
        }
        store.exhaustivity = .off

        await store.send(.logTapped)
        await store.send(.logTapped)
        await store.finish()

        #expect(sync.calls == [.sendLogWater])
        #expect(store.state.todayWaterCount == 1)
        #expect(await recorder.commands == [
            .track(.init(id: .watchLogDelivered, properties: [.outcome: .string("delivered")])),
        ])
        // One buzz for two taps. A haptic is a payout like the optimistic bump
        // beside it, and the refused tap must pay out in neither - on the wrist
        // that is the whole point, since a buzz there answers a log the phone
        // never received and no snapshot will ever come back to correct.
        //
        // One window closes too, not two: the refused tap opened none.
        let calls = await haptics.calls
        #expect(calls.filter { $0 == .waterLogged }.count == 1)
        #expect(calls.filter { $0 == .cooldownFinished }.count == 1)
    }

    /// The one cue on the wrist that reports something the user did not just
    /// do. On a `TestClock` the ordering is unambiguous - nothing can buzz for
    /// a window that has not been advanced through.
    @Test("the closing of the cooldown window buzzes, and only once it has closed")
    func cooldownBuzzesWhenTheWindowCloses() async {
        let haptics = RecordingHapticsService()
        let clock = TestClock()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 0, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = RecordingWatchSyncService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.hapticsService = haptics
            $0.date.now = Self.now
            $0.continuousClock = clock
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.logTapped)
        // Nine seconds in the button is still inert, so nothing is owed yet.
        await clock.advance(by: .seconds(9))
        #expect(await haptics.calls == [.waterLogged])

        await clock.advance(by: .seconds(1))
        // Received rather than read off `store.state`: a non-exhaustive store leaves an
        // action its effects delivered out of `state` until it is received or skipped,
        // so the read would still see the open window.
        await store.receive(\.cooldownFinished) { $0.cooldownEndsAt = nil }
        #expect(await haptics.calls == [.waterLogged, .cooldownFinished])
    }

    /// `cancelInFlight` on the window's timer. The guard reads the wall clock and
    /// the timer runs on the monotonic one, so a tap can only land inside a
    /// running window when the wall clock jumps ahead - a time sync, or the user
    /// setting the clock. When it does, the new window has to run its full ten
    /// seconds: without `cancelInFlight` the first tap's timer closes it early,
    /// so the ring clears while the reducer's guard is still refusing.
    ///
    /// Two taps seven seconds apart on both clocks, which is what this used to
    /// send, never reach the timer: the guard refuses the second.
    @Test("a second log restarts the window rather than inheriting the first one's timer")
    func secondLogRestartsTheWindow() async {
        let clock = TestClock()
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 0, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = RecordingWatchSyncService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.hapticsService = haptics
            $0.date.now = Self.now
            $0.continuousClock = clock
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.logTapped)
        #expect(store.state.cooldownEndsAt == Self.now.addingTimeInterval(10))

        // Seven seconds on the timer's clock, ten on the wall clock: the guard
        // allows the second tap while the first window's timer is still running.
        await clock.advance(by: .seconds(7))
        store.dependencies.date.now = Self.now.addingTimeInterval(10)
        await store.send(.logTapped)
        #expect(store.state.cooldownEndsAt == Self.now.addingTimeInterval(20))

        // The first tap's timer would have fired here. It was cancelled, so the
        // window is still open. Skipped first, so a `cooldownFinished` that did
        // arrive would show in `store.state` instead of hiding behind the last
        // action the store seated.
        await clock.advance(by: .seconds(3))
        await store.skipReceivedActions(strict: false)
        #expect(store.state.cooldownEndsAt == Self.now.addingTimeInterval(20))

        await clock.advance(by: .seconds(7))
        await store.receive(\.cooldownFinished) { $0.cooldownEndsAt = nil }
        await store.finish()

        // The cancelled first timer must not buzz either - two windows opened,
        // and one closed. Without `cancelInFlight` there would be a stray buzz
        // three seconds into the new window, announcing a button that the
        // reducer's own guard was still refusing.
        let calls = await haptics.calls
        #expect(calls.filter { $0 == .cooldownFinished }.count == 1)
    }

    @Test("a tap once the cooldown has elapsed sends again")
    func tapAfterCooldownSends() async {
        let sync = RecordingWatchSyncService()
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 0, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.hapticsService = haptics
            $0.date.now = Self.now
            $0.continuousClock = ImmediateClock()
        }
        store.exhaustivity = .off

        await store.send(.logTapped)
        // The first window closes before the second tap, as it would have ten
        // seconds later on a real wrist. Without waiting for it, the second tap's
        // `cancelInFlight` can cancel an immediate timer that has not run yet, and
        // one window reads as closing instead of two.
        await store.receive(\.cooldownFinished)
        // The wrist's clock is a dependency, so a later tap is a later `now`
        // rather than a wait.
        store.dependencies.date.now = Self.now.addingTimeInterval(WaterLogCooldown.interval)
        await store.send(.logTapped)
        await store.finish()

        #expect(sync.calls == [.sendLogWater, .sendLogWater])
        #expect(store.state.todayWaterCount == 2)
        // Both taps landed, so both are acknowledged - the window closing is
        // what restores the payout, not a one-per-session allowance. Two
        // windows opened, so two closed.
        let calls = await haptics.calls
        #expect(calls.filter { $0 == .waterLogged }.count == 2)
        #expect(calls.filter { $0 == .cooldownFinished }.count == 2)
    }

    @Test("logTapped with no tank: no-op — nothing sent, no optimistic bump")
    func logTappedWithoutTankIsNoOp() async {
        let sync = RecordingWatchSyncService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.snapshot(today: 0, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.hapticsService = UnimplementedHapticsService()
        }

        // The phone drops a tankless log, so the wrist must neither send nor
        // optimistically count it: no state change, no call. `Unimplemented`
        // rather than a recorder for the haptics, because the assertion is that
        // the buzz is never reached at all - it fails the test on contact.
        await store.send(.logTapped)
        await store.finish()

        #expect(sync.calls.isEmpty)
        #expect(store.state.todayWaterCount == 0)
    }

    @Test("logTapped with a completed tank: no-op — the phone would drop it")
    func logTappedWithCompletedTankIsNoOp() async {
        let sync = RecordingWatchSyncService()
        let store = TestStore(
            initialState: WatchAppFeature.State(
                snapshot: Self.tankSnapshot(logs: 4, completed: true, at: 100)
            )
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            // Fails the test on contact: a completed tank takes no log, so it
            // owes no acknowledgement either.
            $0.hapticsService = UnimplementedHapticsService()
        }

        // hasActiveTank is true here, but canLogWater is false — a completed
        // tank can't take a log, matching the phone's quick-add guard.
        await store.send(.logTapped)
        await store.finish()

        #expect(sync.calls.isEmpty)
    }

    @Test("snapshotReceived (newer): adopts it and clears the optimistic delta")
    func newerSnapshotAdopted() async {
        let store = TestStore(
            initialState: WatchAppFeature.State(
                snapshot: Self.snapshot(today: 2, at: 100),
                pendingLogs: 1
            )
        ) {
            WatchAppFeature()
        } withDependencies: {
            // Adopting reports the glance, and that effect resolves the
            // analytics dependency; an empty-provider service satisfies it
            // without asserting on what it emitted (covered below).
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        let fresher = Self.snapshot(today: 3, at: 200)
        await store.send(.watchEvent(.snapshotReceived(fresher))) {
            $0.snapshot = fresher
            $0.pendingLogs = 0
            $0.hasReportedGlance = true
        }
        // The first adopted snapshot is what the wrist actually draws, so it is
        // also where the glance gets reported.
        await store.receive(\.glanceRendered)
        // 3 from the phone, optimistic delta cleared.
        #expect(store.state.todayWaterCount == 3)
    }

    @Test("snapshotReceived (stale): ignored, no state change")
    func staleSnapshotIgnored() async {
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.snapshot(today: 5, at: 200))
        ) {
            WatchAppFeature()
        }

        // Older `generatedAt` than the current snapshot → guarded out, no change.
        await store.send(.watchEvent(.snapshotReceived(Self.snapshot(today: 1, at: 100))))
    }

    // MARK: - Milestone haptics

    @Test("snapshotReceived: a growth-stage advance buzzes the stage haptic")
    func stageAdvanceBuzzesStageHaptic() async {
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 0, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
            // Adopting also reports the glance; see `newerSnapshotAdopted`.
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        let advanced = Self.tankSnapshot(logs: 4, at: 200)   // stage 0 → 1
        await store.send(.watchEvent(.snapshotReceived(advanced))) {
            $0.snapshot = advanced
            $0.hasReportedGlance = true
            // The watch bundles no art, so the new stage's sprite has to be
            // asked for; the key is recorded so it is asked for once.
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()
        #expect(await haptics.calls == [.stageAdvanced])
    }

    @Test("snapshotReceived: tank completion buzzes the celebrate haptic")
    func completionBuzzesCelebrate() async {
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 4, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
            // Adopting also reports the glance; see `newerSnapshotAdopted`.
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        let completed = Self.tankSnapshot(logs: 4, completed: true, at: 200)
        await store.send(.watchEvent(.snapshotReceived(completed))) {
            $0.snapshot = completed
            $0.hasReportedGlance = true
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()
        #expect(await haptics.calls == [.celebrate])
    }

    @Test("snapshotReceived: same stage, not completed → no haptic")
    func noStageChangeNoHaptic() async {
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 4, at: 100))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
            // Adopting also reports the glance; see `newerSnapshotAdopted`.
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        let same = Self.tankSnapshot(logs: 4, at: 200)
        await store.send(.watchEvent(.snapshotReceived(same))) {
            $0.snapshot = same
            $0.hasReportedGlance = true
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()
        #expect(await haptics.calls == [])
    }

    @Test("snapshotReceived: first snapshot (no prior tank) never buzzes")
    func firstTankSnapshotNoHaptic() async {
        let haptics = RecordingHapticsService()
        let store = TestStore(
            initialState: WatchAppFeature.State()   // .empty — prior tank is nil
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.hapticsService = haptics
            // Adopting also reports the glance; see `newerSnapshotAdopted`.
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        let first = Self.tankSnapshot(logs: 4, at: 200)
        await store.send(.watchEvent(.snapshotReceived(first))) {
            $0.snapshot = first
            $0.hasReportedGlance = true
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()
        #expect(await haptics.calls == [])
    }

    // MARK: - Creature sprite

    /// Regression guard for the launch path, not for a feature.
    ///
    /// Both App Group reads must happen inside an effect. `AppGroup.containerURL`
    /// is a *computed* property, so every access runs a fresh
    /// `FileManager.containerURL(forSecurityApplicationGroupIdentifier:)`
    /// syscall - and the reducer runs on the main actor during launch. Doing
    /// this inline is the same class of mistake as activating the `WCSession`
    /// in the launch window, which froze the tank on device (see
    /// `WatchSyncFeatureTests.startDefersActivation` for the phone-side half).
    /// A `send` with no mutation closure is the assertion: move either read
    /// back into the reducer and `.onLoad` starts mutating state, failing here.
    @Test("onLoad reads the App Group in an effect, sprite key before snapshot")
    func onLoadReadsAppGroupOffTheReducer() async {
        // Seed both slices so the reads are deterministic rather than picking up
        // whatever a previous run left in the container. The sprite key is one
        // no fixture uses, so a file left behind can never satisfy another
        // test's lookup, and the bytes are deliberately not a real PNG - only
        // the key is under test here, and an undecodable sprite makes
        // `image(for:)` fall through to the placeholder as it should.
        WatchSnapshotStore.save(.empty)
        CreatureSpriteCache.save(pngData: Data([0x00]), key: Self.seededSpriteKey)

        let store = TestStore(initialState: WatchAppFeature.State()) {
            WatchAppFeature()
        } withDependencies: {
            // `events()` finishes immediately, so the launch subscription does
            // not outlive the test.
            $0.watchSyncService = QueuingWatchSyncService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.onLoad)

        // Sprite key first, and the order is load-bearing: `snapshotLoaded` asks
        // the phone for any sprite the cache is missing, so arriving second is
        // what lets it see one an earlier session already received and skip a
        // redundant request.
        await store.receive(\.spriteCacheLoaded) {
            $0.cachedSpriteKey = Self.seededSpriteKey
        }
        await store.receive(\.snapshotLoaded) {
            $0.hasReportedGlance = true
        }
        await store.receive(\.glanceRendered)
        await store.finish()
    }

    @Test("adopting a tank snapshot asks the phone for the creature sprite the watch can't bundle")
    func missingSpriteIsRequested() async {
        let sync = RecordingWatchSyncService()
        let store = TestStore(initialState: WatchAppFeature.State()) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        let snapshot = Self.tankSnapshot(logs: 4, at: 200)
        await store.send(.watchEvent(.snapshotReceived(snapshot))) {
            $0.snapshot = snapshot
            $0.hasReportedGlance = true
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()

        // Without this the wrist has no remedy for a missing sprite: it links no
        // art catalog, and the phone's outbox records what it *sent*, so after a
        // watch reinstall it would believe the art is already there.
        #expect(sync.calls.contains(.requestSprite(key: "goldfish-fry")))
    }

    @Test("a sprite is asked for once, not once per snapshot the phone pushes")
    func spriteRequestedOncePerKey() async {
        let sync = RecordingWatchSyncService()
        let store = TestStore(initialState: WatchAppFeature.State()) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Snapshots land on every water log and step delivery; re-asking on each
        // would pile up queued transfers for a sprite already in flight.
        for seconds in [200.0, 300.0, 400.0] {
            await store.send(.watchEvent(.snapshotReceived(Self.tankSnapshot(logs: 4, at: seconds))))
        }
        await store.finish()

        let requests = sync.calls.filter { $0 == .requestSprite(key: "goldfish-fry") }
        #expect(requests.count == 1)
    }

    @Test("a received sprite is adopted, and its arrival is what re-renders the glance")
    func receivedSpriteUpdatesState() async {
        let store = TestStore(initialState: WatchAppFeature.State()) {
            WatchAppFeature()
        }

        // The cache is a file on disk, invisible to SwiftUI, so the key landing
        // in state is what makes the wrist redraw rather than sit on the
        // placeholder until some later snapshot changes something else.
        await store.send(.watchEvent(.spriteReceived(key: "goldfish-fry"))) {
            $0.cachedSpriteKey = "goldfish-fry"
        }
    }

    @Test("reachability returning allows one more request for a sprite still missing")
    func reachabilityRetriesSpriteRequest() async {
        let sync = RecordingWatchSyncService()
        let store = TestStore(
            initialState: WatchAppFeature.State(
                snapshot: Self.tankSnapshot(logs: 4, at: 200),
                requestedSpriteKey: "goldfish-fry"
            )
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.watchSyncService = sync
        }

        // A request sent while the phone was unreachable may never have been
        // answered; without this retry the wrist stays on the placeholder until
        // the next stage advance, days away on a steady-state tank.
        //
        // No state assertion: the marker is cleared and then immediately re-set
        // by the fresh request, in the same reducer run, so the net value is
        // unchanged. What the retry produces is the *call* below.
        await store.send(.watchEvent(.reachabilityChanged(isReachable: true)))
        await store.finish()

        #expect(sync.calls.contains(.requestSprite(key: "goldfish-fry")))
    }

    // MARK: - Glance report

    @Test("the first adopted snapshot reports the wrist glance, with the creature it drew")
    func firstAdoptedSnapshotReportsGlance() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: WatchAppFeature.State()) {
            WatchAppFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // 4 logs against tank #1's 15-log budget over this fixture's 4-segment
        // bar is segment 1 - mid-ladder, so a payload reporting a constant stage
        // rather than the snapshot's own fails here.
        let snapshot = Self.tankSnapshot(logs: 4, at: 200)
        await store.send(.watchEvent(.snapshotReceived(snapshot))) {
            $0.snapshot = snapshot
            $0.hasReportedGlance = true
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.receive(\.glanceRendered)
        await store.finish()

        // Same shape the phone's `tank_viewed` reports, so the two devices'
        // glances are comparable - plus the day number, which the wrist is
        // handed precomputed and the phone derives.
        #expect(await recorder.commands == [
            .track(.init(
                id: .watchTankViewed,
                properties: [
                    .tankId:             .string(snapshot.tank!.id.uuidString),
                    .speciesId:          .string("goldfish"),
                    .journeyId:          .string("freshwater-drift"),
                    .creatureStage:      .string("fry"),
                    .creatureStageIndex: .int(1),
                    .dayNumber:          .int(1),
                ]
            )),
        ])
    }

    @Test("the glance is reported once per launch, not on every snapshot the phone pushes")
    func glanceReportedOncePerLaunch() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: WatchAppFeature.State()) {
            WatchAppFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        // The phone fans a snapshot on every shared-state change, so a wrist
        // worn through a day of walking adopts dozens - one glance each would
        // make the event a step-delivery counter rather than a view count.
        for seconds in [200.0, 300.0, 400.0] {
            await store.send(.watchEvent(.snapshotReceived(Self.tankSnapshot(logs: 4, at: seconds))))
        }
        await store.finish()

        let recorded = await recorder.commands
        let glances = recorded.filter { command in
            if case let .track(event) = command { return event.id == .watchTankViewed }
            return false
        }
        #expect(glances.count == 1)
    }

    @Test("a stale snapshot reports no glance - the wrist never drew it")
    func staleSnapshotReportsNoGlance() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: WatchAppFeature.State(snapshot: Self.tankSnapshot(logs: 4, at: 200))
        ) {
            WatchAppFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.watchEvent(.snapshotReceived(Self.tankSnapshot(logs: 0, at: 100)))) {
            // The stale snapshot is rejected, so the wrist still shows the
            // logs-4 creature - and it is that one whose sprite gets asked for,
            // not the stale one's.
            $0.requestedSpriteKey = "goldfish-fry"
        }
        await store.finish()

        #expect(await recorder.commands == [])
    }

    @Test("a wrist with no tank still reports a glance, with no creature to name")
    func tanklessGlanceReportsBareEvent() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: WatchAppFeature.State()) {
            WatchAppFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let tankless = Self.snapshot(today: 0, at: 200)
        await store.send(.snapshotLoaded(tankless)) {
            $0.snapshot = tankless
            $0.hasReportedGlance = true
        }
        await store.receive(\.glanceRendered)
        await store.finish()

        // The "start a tank on your iPhone" empty state is still a glance, but
        // blank ids would show up as their own species in a breakdown.
        #expect(await recorder.commands == [.track(.init(id: .watchTankViewed))])
    }
}

// MARK: - Fixtures

extension WatchAppFeatureTests {

    fileprivate static func snapshot(today: Int, at seconds: TimeInterval) -> WatchTankSnapshot {
        WatchTankSnapshot(
            tank: nil,
            currentLifetimeSteps: 0,
            tankWaterLogCount: 0,
            todayWaterCount: today,
            dayNumber: 0,
            creaturesRaised: 0,
            daysActive: 0,
            generatedAt: Date(timeIntervalSince1970: seconds)
        )
    }

    fileprivate static let goldfish = BundledSpeciesRepository().species(id: "goldfish")!

    /// A sprite key no other fixture produces, so seeding it into the shared
    /// App Group container cannot satisfy another test's cache lookup.
    fileprivate static let seededSpriteKey = "watch-app-feature-tests-seeded-key"

    /// A goldfish tank at a stage controlled by `logs` — the water bar IS the
    /// growth bar, and at tank-ordinal 1 the budget is 15 logs over 4 segments,
    /// so 0 logs → stage 0 and 4 logs → stage 1. `completed` sets `completedAt`.
    /// The `id` is constant across calls so the milestone check sees one
    /// continuous tank rather than a switch.
    /// Fixed wrist clock for the ten-second `WaterLogCooldown`. Unrelated to
    /// the `at:` seconds a snapshot is stamped with — that is the phone's
    /// `generatedAt`, used for snapshot freshness, not for logging.
    fileprivate static let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    fileprivate static func tankSnapshot(
        logs: Int,
        completed: Bool = false,
        at seconds: TimeInterval
    ) -> WatchTankSnapshot {
        let tank = Tank(
            id: UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!,
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            journeyID: "freshwater-drift",
            waterSegmentsPerBar: 4,
            stepsSegmentsPerBar: 5,
            companionName: "Goldie",
            completedAt: completed ? Date(timeIntervalSince1970: 500) : nil
        )
        return WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: 0,
            tankWaterLogCount: logs,
            todayWaterCount: logs,
            dayNumber: 1,
            creaturesRaised: 0,
            daysActive: 1,
            generatedAt: Date(timeIntervalSince1970: seconds)
        )
    }
}

// A watch sync stub whose send always queues, to exercise the queued analytics
// outcome. `.logTapped` only invokes `sendLogWater()`; the rest are inert.
private struct QueuingWatchSyncService: WatchSyncService {
    func activate() async {}
    func pushSnapshot(_ snapshot: WatchTankSnapshot) async {}
    func pushSprite(_ pngData: Data, key: String) async -> Bool { false }
    func requestSprite(key: String) async {}
    func sendLogWater() async -> WatchLogDelivery { .queued }
    func events() -> AsyncStream<WatchSyncEvent> { AsyncStream { $0.finish() } }
}
