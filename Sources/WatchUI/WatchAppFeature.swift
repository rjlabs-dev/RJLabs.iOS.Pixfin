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
/// The watch is a glance surface: it shows the current tank's creature, its
/// steps progress and the day, and buzzes for the milestones. The phone stays
/// the source of truth; gameplay state arrives as a `WatchTankSnapshot` over
/// `WatchSyncService` (WCSession) rather than the App Group, because App Group
/// containers do not cross the watch ⇄ phone device boundary.
@Reducer
public struct WatchAppFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        /// Latest gameplay state synced from the phone.
        var snapshot: WatchTankSnapshot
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

        public init(
            snapshot: WatchTankSnapshot = .empty,
            hasReportedGlance: Bool = false,
            cachedSpriteKey: String? = nil,
            requestedSpriteKey: String? = nil
        ) {
            self.snapshot = snapshot
            self.hasReportedGlance = hasReportedGlance
            self.cachedSpriteKey = cachedSpriteKey
            self.requestedSpriteKey = requestedSpriteKey
        }
    }

    public enum Action: Sendable {
        case onLoad
        case snapshotLoaded(WatchTankSnapshot)
        /// The sprite key found in the App Group cache at launch, read off the
        /// reducer like the snapshot beside it.
        case spriteCacheLoaded(String?)
        case watchEvent(WatchSyncEvent)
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

            case .watchEvent(.spriteRequested):
                // A request the watch *sends* and the phone consumes. It appears
                // here only because one event type serves both devices.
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
                let stageIndex = snapshot.stageIndex
                return [.track(.init(
                    id: .watchTankViewed,
                    properties: [
                        .tankId:             .string(tank.id.uuidString),
                        .speciesId:          .string(tank.companionSpecies.id),
                        .journeyId:          .string(tank.journeyID),
                        .creatureStage:      .string(
                            tank.companionSpecies.growthStage(at: stageIndex).id
                        ),
                        .creatureStageIndex: .int(stageIndex),
                        .dayNumber:          .int(snapshot.dayNumber),
                    ]
                ))]

            default:
                return []
            }
        }
    }
}

extension WatchAppFeature.State {

    /// Adopt a snapshot if it's at least as fresh as the current one.
    @discardableResult
    mutating func adopt(_ snapshot: WatchTankSnapshot) -> Bool {
        guard snapshot.generatedAt >= self.snapshot.generatedAt else { return false }
        self.snapshot = snapshot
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
    ///
    /// The stage comes from `WatchTankSnapshot.stageIndex`, the same rule the
    /// phone draws the creature with - steps walked on the growth segments,
    /// floored by the stage the tank has reached - so the wrist buzzes for
    /// exactly the advances the phone shows.
    func milestone(adopting new: WatchTankSnapshot) -> WatchAppFeature.Milestone? {
        guard
            new.generatedAt >= snapshot.generatedAt,
            let oldTank = snapshot.tank,
            let newTank = new.tank,
            oldTank.id == newTank.id
        else { return nil }
        if !oldTank.isCompleted, newTank.isCompleted { return .tankCompleted }
        if new.stageIndex > snapshot.stageIndex {
            return .stageAdvanced
        }
        return nil
    }
}

// MARK: - View

public struct WatchAppView: View {

    @Bindable var store: StoreOf<WatchAppFeature>

    public init(store: StoreOf<WatchAppFeature>) {
        self.store = store
    }

    public var body: some View {
        // One page, so no pager.
        TankGlancePage(store: store)
            .onLoad { store.send(.onLoad) }
    }
}
