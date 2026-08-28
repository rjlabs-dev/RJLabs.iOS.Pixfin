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

        public init(
            snapshot: WatchTankSnapshot = .empty,
            pendingLogs: Int = 0,
            lastDelivery: WatchLogDelivery? = nil,
            hasReportedGlance: Bool = false
        ) {
            self.snapshot = snapshot
            self.pendingLogs = pendingLogs
            self.lastDelivery = lastDelivery
            self.hasReportedGlance = hasReportedGlance
        }

        /// Today's water count as shown on the wrist: the phone's authoritative
        /// count plus any optimistic taps awaiting reconciliation.
        var todayWaterCount: Int { snapshot.todayWaterCount + pendingLogs }
    }

    public enum Action: Sendable {
        case onLoad
        case snapshotLoaded(WatchTankSnapshot)
        case watchEvent(WatchSyncEvent)
        case logTapped
        case logDelivered(WatchLogDelivery)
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

    private enum CancelID { case events }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .onLoad:
                return .merge(
                    .run { [watchSyncService] _ in await watchSyncService.activate() },
                    // Seed from the last snapshot the service cached to the App
                    // Group file, so the wrist shows known state immediately.
                    .run { send in
                        await send(.snapshotLoaded(WatchSnapshotStore.load() ?? .empty))
                    },
                    .run { [watchSyncService] send in
                        for await event in watchSyncService.events() {
                            await send(.watchEvent(event))
                        }
                    }
                    .cancellable(id: CancelID.events, cancelInFlight: true)
                )

            case let .snapshotLoaded(snapshot):
                return state.adoptReportingGlance(snapshot)

            case let .watchEvent(.snapshotReceived(snapshot)):
                // Detect a milestone against the current snapshot *before*
                // adopting, then buzz the matching foreground haptic. The
                // background path is the phone's milestone notification, which
                // watchOS forwards to the wrist on its own.
                let milestone = state.milestone(adopting: snapshot)
                let glance = state.adoptReportingGlance(snapshot)
                switch milestone {
                case .tankCompleted:
                    return .merge(glance, .run { [hapticsService] _ in await hapticsService.celebrate() })
                case .stageAdvanced:
                    return .merge(glance, .run { [hapticsService] _ in await hapticsService.stageAdvanced() })
                case nil:
                    return glance
                }

            case .watchEvent(.logWaterRequested), .watchEvent(.reachabilityChanged):
                // The watch sends logs and renders snapshots; it doesn't act on
                // the phone-side request or connectivity events.
                return .none

            case .logTapped:
                // No loggable tank → the phone would drop the request (its
                // quick-add guards on an active, incomplete tank), so don't
                // fire a no-op round trip or bump an optimistic count that
                // could never reconcile.
                guard state.snapshot.canLogWater else { return .none }
                // Optimistic: bump the wrist count now; the phone's reconciling
                // snapshot clears `pendingLogs` once it lands. Every tap fires
                // its own send, so rapid logging isn't blocked.
                state.pendingLogs += 1
                return .run { [watchSyncService] send in
                    await send(.logDelivered(watchSyncService.sendLogWater()))
                }

            case let .logDelivered(delivery):
                state.lastDelivery = delivery
                return .none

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
        return ProgressionBudgets.growthStageIndex(forWaterSegment: waterSegment, species: tank.companionSpecies)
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
