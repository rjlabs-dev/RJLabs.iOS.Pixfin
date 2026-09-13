import Analytics
import AppDependencies
import ComposableArchitecture
import Models
import Progression
import SharedUI
import SwiftUI

/// Root reducer for the watchOS app.
///
/// Mounted by `Watch/PixfinWatchApp.swift` — the thin `@main` boundary —
/// exactly the way the iOS app mounts `RootFeature` from the `Root` package.
/// The watch is a remote control + glance surface: it logs water from the
/// wrist and shows the current tank's creature + progress. The phone stays the
/// source of truth; gameplay state arrives as a `WatchTankSnapshot` over
/// `WatchSyncService` (WCSession) rather than the App Group, because App Group
/// containers do not cross the watch ⇄ phone device boundary.
@Reducer
public struct WatchAppFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        /// Latest gameplay state synced from the phone.
        var snapshot: WatchTankSnapshot
        /// Optimistic today-log delta not yet reflected in `snapshot` — lets a
        /// wrist tap bump the count instantly, before the phone's reconciling
        /// snapshot lands. Cleared when a newer snapshot arrives.
        var pendingLogs: Int
        /// Outcome of the most recent send, for a transient "queued" hint when
        /// the phone was unreachable.
        var lastDelivery: WatchLogDelivery?
        /// Whether this session has already reported its glance. One report per
        /// launch, on the first snapshot adopted - see `glanceRendered`.
        var hasReportedGlance: Bool
        /// Key of the growth-stage sprite currently sitting in
        /// `CreatureSpriteCache`, or `nil` when nothing has been received.
        ///
        /// The watch does not carry the art catalog, so the creature arrives as
        /// a file transfer from the phone. The cache is read by the view but
        /// lives on disk, which SwiftUI cannot observe - holding the key in
        /// state is what re-renders the glance at the moment a sprite lands,
        /// rather than leaving the placeholder up until some later snapshot
        /// happens to change something else.
        var cachedSpriteKey: String?
        /// Key of the sprite already asked for, so a missing creature produces
        /// one request rather than one per snapshot. Cleared when the link
        /// comes back, which is the natural retry point for a request that went
        /// out while the phone was unreachable.
        var requestedSpriteKey: String?
        /// When the wrist last sent a log, for the ten-second
        /// `WaterLogCooldown`.
        ///
        /// The watch holds no hydration log - the phone owns it - so the guard
        /// is kept here against the wrist's own taps rather than derived. That
        /// is enough, because the two surfaces cannot be mashed at once, and the
        /// phone applies its own guard to whatever does arrive.
        var lastLogSentAt: Date?

        public init(
            snapshot: WatchTankSnapshot = .empty,
            pendingLogs: Int = 0,
            lastDelivery: WatchLogDelivery? = nil,
            hasReportedGlance: Bool = false,
            cachedSpriteKey: String? = nil,
            requestedSpriteKey: String? = nil
        ) {
            self.snapshot = snapshot
            self.pendingLogs = pendingLogs
            self.lastDelivery = lastDelivery
            self.hasReportedGlance = hasReportedGlance
            self.cachedSpriteKey = cachedSpriteKey
            self.requestedSpriteKey = requestedSpriteKey
            self.lastLogSentAt = nil
            self.cooldownEndsAt = nil
        }

        /// Today's water count as shown on the wrist: the phone's authoritative
        /// count plus any optimistic taps awaiting reconciliation.
        var todayWaterCount: Int { snapshot.todayWaterCount + pendingLogs }

        /// When the ten-second `WaterLogCooldown` runs out, or `nil` when the
        /// button is ready. Drives the countdown ring and the waiting fill.
        ///
        /// **Stored and cleared by the reducer, deliberately not derived from
        /// `lastLogSentAt`.** The first cut let the ring's terminating
        /// `CooldownSchedule` run the value to zero and stop; on device it
        /// stopped a frame short, froze a hair above zero, and left the button
        /// grey and inert indefinitely. Anything a control's *state* depends on
        /// has to be cleared by something that definitely runs.
        var cooldownEndsAt: Date?
    }

    public enum Action: Sendable {
        case onLoad
        case snapshotLoaded(WatchTankSnapshot)
        /// The sprite key found in the App Group cache at launch, read off the
        /// reducer like the snapshot beside it.
        case spriteCacheLoaded(String?)
        case watchEvent(WatchSyncEvent)
        case logTapped
        case logDelivered(WatchLogDelivery)
        /// The ten-second window a log opened has closed: the button is live
        /// again and the congratulation is owed no longer.
        case cooldownFinished
        /// The wrist has state to draw. Dispatched once per launch, by whichever
        /// snapshot the wrist adopts first, and observed only by analytics.
        ///
        /// The report can't ride `.onLoad` the way every other screen's view
        /// event does: at load the snapshot is still `.empty`, so a payload
        /// built there would say "no tank" for every user on every launch. And
        /// it can't be derived in the analytics closure either - that runs ahead
        /// of the reducer, so it would report the snapshot being replaced rather
        /// than the one about to be shown, and it would have to restate the
        /// staleness rule `adopt` already owns. Letting the reducer decide and
        /// announce keeps one copy of that rule.
        case glanceRendered(WatchTankSnapshot)
    }

    /// A celebratory transition the wrist should buzz for.
    enum Milestone: Equatable, Sendable {
        case stageAdvanced
        case tankCompleted
    }

    @Dependency(\.watchSyncService) var watchSyncService
    @Dependency(\.hapticsService) var hapticsService
    @Dependency(\.date.now) var now
    @Dependency(\.continuousClock) var clock

    private enum CancelID { case events, cooldown }

    /// Ask the phone for the sprite the current snapshot calls for, when the
    /// cache doesn't hold it and it hasn't already been asked for.
    ///
    /// The watch does not link `CreatureArt`, so a missing sprite has no local
    /// remedy - and the phone cannot detect the gap on its own, because
    /// `CreatureSpriteOutbox` records what it *sent*, not what arrived. After a
    /// watch reinstall or a lost transfer the phone would therefore believe the
    /// art is already on the wrist and skip re-sending, leaving the placeholder
    /// up until the next stage advance, which on a steady-state tank is days
    /// away. This is the only thing that closes that hole.
    private func requestSpriteIfMissing(_ state: inout State) -> Effect<Action> {
        guard let creature = state.snapshot.creature else { return .none }
        let key = CreatureSpriteKey.make(
            species: creature.species,
            stage: creature.stage,
            variantID: creature.variantID
        )
        guard state.cachedSpriteKey != key, state.requestedSpriteKey != key else { return .none }
        state.requestedSpriteKey = key
        return .run { [watchSyncService] _ in await watchSyncService.requestSprite(key: key) }
    }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .onLoad:
                return .merge(
                    .run { [watchSyncService] _ in await watchSyncService.activate() },
                    // Seed from the last snapshot the service cached to the App
                    // Group file, so the wrist shows known state immediately.
                    //
                    // Both App Group reads happen here rather than inline in the
                    // reducer, and that is deliberate: `AppGroup.containerURL`
                    // is computed, so each access is a fresh
                    // `FileManager.containerURL` syscall, and the reducer runs
                    // on the main actor during launch. Keeping synchronous I/O
                    // out of the launch window is the same discipline that
                    // `WatchSyncFeature.start` follows on the phone after a
                    // WCSession handshake there froze the tank.
                    //
                    // The sprite key is sent *first* on purpose: `snapshotLoaded`
                    // asks the phone for any sprite the cache is missing, so
                    // arriving second means it can see a sprite an earlier
                    // session already received and not re-request it.
                    .run { send in
                        await send(.spriteCacheLoaded(CreatureSpriteCache.cachedKey()))
                        await send(.snapshotLoaded(WatchSnapshotStore.load() ?? .empty))
                    },
                    .run { [watchSyncService] send in
                        for await event in watchSyncService.events() {
                            await send(.watchEvent(event))
                        }
                    }
                    .cancellable(id: CancelID.events, cancelInFlight: true)
                )

            case let .spriteCacheLoaded(key):
                state.cachedSpriteKey = key
                return .none

            case let .snapshotLoaded(snapshot):
                let glance = state.adoptReportingGlance(snapshot)
                return .merge(glance, requestSpriteIfMissing(&state))

            case let .watchEvent(.snapshotReceived(snapshot)):
                // Detect a milestone against the current snapshot *before*
                // adopting, then buzz the matching foreground haptic. The
                // background path is the phone's milestone notification, which
                // watchOS forwards to the wrist on its own.
                let milestone = state.milestone(adopting: snapshot)
                let glance = state.adoptReportingGlance(snapshot)
                // Must follow the adopt: a stage advance changes which sprite
                // the glance needs, and the watch has no catalog to fall back
                // on, so this is where the new one gets asked for.
                let sprite = requestSpriteIfMissing(&state)
                switch milestone {
                case .tankCompleted:
                    return .merge(glance, sprite, .run { [hapticsService] _ in await hapticsService.celebrate() })
                case .stageAdvanced:
                    return .merge(glance, sprite, .run { [hapticsService] _ in await hapticsService.stageAdvanced() })
                case nil:
                    return .merge(glance, sprite)
                }

            case let .watchEvent(.spriteReceived(key)):
                state.cachedSpriteKey = key
                return .none

            case .watchEvent(.reachabilityChanged):
                // The link just came back. A sprite request made while the
                // phone was unreachable may never have been answered, so drop
                // the "already asked" marker and allow exactly one more.
                state.requestedSpriteKey = nil
                return requestSpriteIfMissing(&state)

            case .watchEvent(.logWaterRequested), .watchEvent(.spriteRequested):
                // Both are requests the watch *sends* and the phone consumes -
                // a water log, and a sprite the wrist is missing. They appear
                // here only because one event type serves both devices.
                return .none

            case .logTapped:
                // No loggable tank → the phone would drop the request (its
                // quick-add guards on an active, incomplete tank), so don't
                // fire a no-op round trip or bump an optimistic count that
                // could never reconcile.
                guard state.snapshot.canLogWater else { return .none }
                // Two drinks cannot be ten seconds apart, so this tap sends
                // nothing - and, critically, bumps nothing. The optimistic count
                // below is the wrist's payout, and a refused tap that still
                // moved it would be the very reinforcement the cooldown exists
                // to remove: the phone would decline the log while the watch
                // showed it landing, and no snapshot would ever arrive to
                // correct the phantom, because nothing on the phone changed.
                //
                // It also spares the transport. Every tap here fires its own
                // `sendLogWater`, and a wrist out of range queues each one: one
                // device sent 655 queued transfers across eleven minutes of
                // mashing, of which seven ever reached the phone.
                guard WaterLogCooldown.remaining(after: state.lastLogSentAt, now: now) == nil else {
                    return .none
                }
                state.lastLogSentAt = now
                state.cooldownEndsAt = now.addingTimeInterval(WaterLogCooldown.interval)
                // Optimistic: bump the wrist count now; the phone's reconciling
                // snapshot clears `pendingLogs` once it lands. Every tap fires
                // its own send, so rapid logging isn't blocked.
                state.pendingLogs += 1
                return .merge(
                    .run { [watchSyncService] send in
                        await send(.logDelivered(watchSyncService.sendLogWater()))
                    },
                    // The tap's confirmation buzz, fired here rather than on
                    // `logDelivered` - deliberately optimistic, exactly like the
                    // `pendingLogs` bump it sits beside. A wrist out of range
                    // *queues* the transfer, so waiting for the transport would
                    // put the acknowledgement minutes behind the thumb or drop
                    // it entirely, which is worse than not buzzing at all. What
                    // this confirms is that the wrist accepted the tap, which is
                    // the same thing the optimistic count says.
                    //
                    // Both guards above return before this, so the no-payout
                    // rule holds by construction: a tap with no loggable tank,
                    // or one inside the ten-second window, buzzes nothing. That
                    // matters more here than on the phone - the wrist's payout
                    // is optimistic, so a buzz on a refused tap is a payout with
                    // nothing behind it at all.
                    .run { [hapticsService] _ in await hapticsService.waterLogged() },
                    // `cancelInFlight` so a tap that lands inside a running
                    // window restarts it rather than letting the first tap's
                    // timer cut the new one short. The guard above reads the
                    // wall clock and this timer the monotonic one, so that only
                    // happens when the wall clock jumps ahead.
                    .run { [clock] send in
                        try await clock.sleep(for: .seconds(WaterLogCooldown.interval))
                        await send(.cooldownFinished)
                    }
                    .cancellable(id: CancelID.cooldown, cancelInFlight: true)
                )

            case let .logDelivered(delivery):
                state.lastDelivery = delivery
                return .none

            case .cooldownFinished:
                state.cooldownEndsAt = nil
                // The wrist's counterpart to the phone's, and deliberately
                // ungated where that one checks the scene is on screen. There
                // is no equivalent to check: watchOS suspends the app when the
                // wrist drops, so a running reducer already implies a raised
                // wrist, and the watch app has no tab to be away on.
                return .run { [hapticsService] _ in await hapticsService.cooldownFinished() }

            case .glanceRendered:
                // Analytics-only; the state it reports was already adopted.
                return .none
            }
        }
        .analytics { _, action in
            switch action {
            case .onLoad:
                return [.screen(.watch)]

            // The wrist's counterpart to `tank_viewed`, and reported in the
            // same shape so the two devices' glances are comparable: which
            // creature, how grown, in which scene. Read off the action's own
            // snapshot rather than off state, because this closure runs ahead
            // of the reducer.
            case let .glanceRendered(snapshot):
                guard let tank = snapshot.tank else {
                    // A wrist showing its "start a tank on your iPhone" empty
                    // state is still a glance, but it has no creature to name -
                    // and blank ids would show up as their own species in a
                    // breakdown.
                    return [.track(.init(id: .watchTankViewed))]
                }
                let stageIndex = State.stageIndex(
                    of: tank,
                    waterLogCount: snapshot.tankWaterLogCount
                )
                return [.track(.init(
                    id: .watchTankViewed,
                    properties: [
                        .tankId:             .string(tank.id.uuidString),
                        .speciesId:          .string(tank.companionSpecies.id),
                        .journeyId:          .string(tank.journeyID),
                        .creatureStage:      .string(
                            tank.companionSpecies.growthStage(forWaterSegment: stageIndex).id
                        ),
                        .creatureStageIndex: .int(stageIndex),
                        .dayNumber:          .int(snapshot.dayNumber),
                    ]
                ))]

            case let .logDelivered(delivery):
                return [.track(.init(
                    id: .watchLogDelivered,
                    properties: [.outcome: .string(delivery == .delivered ? "delivered" : "queued")]
                ))]

            default:
                return []
            }
        }
    }
}

extension WatchAppFeature.State {

    /// Adopt a snapshot if it's at least as fresh as the current one, clearing
    /// the optimistic delta (the phone's count now supersedes it).
    ///
    /// A non-log snapshot (e.g. a steps update) landing between a tap and the
    /// log's own snapshot can briefly clear an optimistic bump early; the
    /// log's snapshot restores it a beat later. That window is small enough to
    /// accept rather than track per-log acknowledgements.
    @discardableResult
    mutating func adopt(_ snapshot: WatchTankSnapshot) -> Bool {
        guard snapshot.generatedAt >= self.snapshot.generatedAt else { return false }
        self.snapshot = snapshot
        self.pendingLogs = 0
        return true
    }

    /// Adopts `snapshot` and, the first time this session adopts anything,
    /// announces the glance for analytics.
    ///
    /// Gated on `adopt` actually taking the snapshot so a stale delivery can't
    /// report a glance the wrist never drew - which is also why the staleness
    /// rule stays in `adopt` alone rather than being restated here.
    mutating func adoptReportingGlance(
        _ snapshot: WatchTankSnapshot
    ) -> Effect<WatchAppFeature.Action> {
        guard adopt(snapshot), !hasReportedGlance else { return .none }
        hasReportedGlance = true
        return .send(.glanceRendered(snapshot))
    }

    /// The celebratory milestone crossed by adopting `new` (vs the current
    /// snapshot), or `nil` when `new` is stale, there's no prior/active tank,
    /// it's a different tank, or nothing advanced. Computed *before* `adopt`,
    /// so the first real snapshot (prior tank `nil`) never buzzes.
    func milestone(adopting new: WatchTankSnapshot) -> WatchAppFeature.Milestone? {
        guard
            new.generatedAt >= snapshot.generatedAt,
            let oldTank = snapshot.tank,
            let newTank = new.tank,
            oldTank.id == newTank.id
        else { return nil }
        if !oldTank.isCompleted, newTank.isCompleted { return .tankCompleted }
        if Self.stageIndex(of: newTank, waterLogCount: new.tankWaterLogCount)
            > Self.stageIndex(of: oldTank, waterLogCount: snapshot.tankWaterLogCount) {
            return .stageAdvanced
        }
        return nil
    }

    /// Growth-stage index from the tank's water bar — the water bar IS the
    /// growth bar, so this reuses the same `ProgressionBudgets` rule the phone
    /// and the glance use. The per-tank water count rides on the snapshot
    /// (`tankWaterLogCount`) since the watch can't read the lifetime log.
    static func stageIndex(of tank: Tank, waterLogCount: Int) -> Int {
        let waterSegment = ProgressionBudgets.waterSegment(
            logCount: waterLogCount,
            tankOrdinal: tank.tankOrdinal,
            segmentsPerBar: tank.waterSegmentsPerBar
        )
        return tank.displayedStageIndex(forWaterSegment: waterSegment)
    }
}

// MARK: - View

public struct WatchAppView: View {

    @Bindable var store: StoreOf<WatchAppFeature>

    public init(store: StoreOf<WatchAppFeature>) {
        self.store = store
    }

    public var body: some View {
        // A bare `TabView` paginates vertically on watchOS (Digital Crown
        // scrolls between pages) — log on top, the glance below.
        TabView {
            WaterLogPage(store: store)
            TankGlancePage(store: store)
        }
        .onLoad { store.send(.onLoad) }
    }
}
