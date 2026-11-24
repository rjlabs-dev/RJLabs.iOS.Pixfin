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
/// The watch is a glance surface: it shows the current tank's creature, today's
/// walk as a ring and the tank's steps as a bar, and the day, and it buzzes for the
/// milestones and for today's goal met. The phone stays the source of truth;
/// gameplay state arrives as a `WatchTankSnapshot` over `WatchSyncService`
/// (WCSession) rather than the App Group, because App Group containers do not
/// cross the watch ⇄ phone device boundary.
@Reducer
public struct WatchAppFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        /// Latest gameplay state synced from the phone, as the phone sent it.
        ///
        /// Kept as it came rather than rewritten onto the wrist's clock, for two
        /// reasons. `adopt` keeps the newer of two deliveries by the phone's own
        /// `generatedAt`, which a snapshot stamped on the wrist would no longer
        /// carry. And carrying a walk onto a day drops it when that day is earlier
        /// than the walk's (`DailyWalk.carried(to:)`), so a snapshot rewritten a
        /// moment before the wrist's midnight would lose a walk the phone read a
        /// moment after its own, and keep it lost overnight. What the glance draws
        /// is `glance`: this, carried onto `glanceNow`.
        var snapshot: WatchTankSnapshot
        /// The wrist's own clock, as the glance last read it: when the app became
        /// active, and at each local midnight while it stays open. `nil` before the
        /// first, where the glance draws the phone's snapshot as it came.
        ///
        /// The phone builds a snapshot for the moment it pushes it, and it pushes on
        /// a change, never at midnight, so drawn as it came the glance would show
        /// yesterday's day number and yesterday's walk until the next step delivery,
        /// which overnight is the morning. The complication's timeline carries its
        /// snapshot onto each entry's date for the same reason.
        ///
        /// **Day resolution only**, like the tank's `chromeNow` on the phone: read
        /// when the day may have moved, never as the time. Nothing sub-day may read it.
        var glanceNow: Date?
        /// Whether the watch app is the one the watch is showing: active, or inactive
        /// with the wrist lowered and the display still showing it, dimmed, as opposed
        /// to in the background. What keeps the midnight tick to an app that is open.
        var isFrontmost: Bool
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
            glanceNow: Date? = nil,
            isFrontmost: Bool = false,
            hasReportedGlance: Bool = false,
            cachedSpriteKey: String? = nil,
            requestedSpriteKey: String? = nil
        ) {
            self.snapshot = snapshot
            self.glanceNow = glanceNow
            self.isFrontmost = isFrontmost
            self.hasReportedGlance = hasReportedGlance
            self.cachedSpriteKey = cachedSpriteKey
            self.requestedSpriteKey = requestedSpriteKey
        }
    }

    /// The scene's phase, as `WatchAppView` observes it. A local mirror of SwiftUI's
    /// rather than that type itself, so the action stays `Sendable` and a test can
    /// say `.background` without a scene - the phone's `AppFeature.ScenePhase` is
    /// the same shape for the same reason.
    public enum ScenePhase: Equatable, Sendable {
        /// In front, and in use.
        case active
        /// In front but not in use: the wrist lowered, with the display still
        /// showing the app, dimmed.
        case inactive
        /// Not in front: the watch face, or another app, is.
        case background

        init(_ phase: SwiftUI.ScenePhase) {
            switch phase {
            case .active:     self = .active
            case .background: self = .background
            // `.inactive`, and any phase a later SDK adds: neither in use nor known
            // to be away, which is the reading that changes least.
            default:          self = .inactive
            }
        }
    }

    public enum Action: Sendable {
        case onLoad
        /// The scene's phase, from the phase the view appears in and every change
        /// after it. Becoming active is when the glance reads the wrist's clock and
        /// arms the midnight tick; going to the background stops the tick.
        case scenePhaseChanged(ScenePhase)
        /// The local calendar day rolled over while the app was open.
        ///
        /// Sent by the midnight tick, and the only thing that can tell the glance
        /// the day moved: nothing arrives from the phone at midnight, which pushes
        /// on a change. Reads the clock again and re-arms for the following day.
        case dayChanged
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

    /// A transition the wrist should buzz for, one per delivery. Listed heaviest
    /// first, which is the order they outrank one another in: a delivery that
    /// completes the tank also crosses its last stage line and may close today's
    /// ring, and buzzes once, as the completion.
    enum Milestone: Equatable, Sendable {
        case tankCompleted
        case stageAdvanced
        /// Today's ring closed: the same tank's walk, on the same day, went from
        /// short of its goal to met. `HapticsService.dailyWalkMet()`, the payoff
        /// without the milestone, since nothing grew because of it.
        case dailyWalkMet
    }

    @Dependency(\.watchSyncService) var watchSyncService
    @Dependency(\.hapticsService) var hapticsService
    @Dependency(\.date) var date
    @Dependency(\.continuousClock) var clock

    private enum CancelID {
        case events
        /// The midnight tick. Replaced by each one armed after it, and cancelled
        /// when the app goes to the background, so no sleeping tick outlives the
        /// glance it was keeping.
        case dayTick
    }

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

    /// Sleeps to the next local midnight and reports it.
    ///
    /// **It re-reads the clock on the far side of the sleep instead of trusting the
    /// duration it slept.** A suspended app, a clock set by hand and a time zone
    /// change all land here, and the only question that matters is whether the day
    /// is still the one this was armed on, so that, rather than time elapsed, is
    /// what decides whether anything is reported. The phone's tank keeps its day
    /// counter the same way.
    ///
    /// Under a clock that does not move, which is how a test runs unless it says
    /// otherwise, the sleep returns, the day is unchanged, and it reports nothing.
    private func dayTick() -> Effect<Action> {
        .run { [clock, date] send in
            let armed = DayKey(date.now)
            guard let boundary = Self.nextDayBoundary(after: date.now) else { return }
            let wait = boundary.timeIntervalSince(date.now)
            guard wait > 0 else { return }
            try await clock.sleep(for: .seconds(wait))
            guard DayKey(date.now) != armed else { return }
            await send(.dayChanged)
        }
        // `cancelInFlight`, because two of these would each report the same
        // midnight and each re-arm, doubling on every day the app stays open.
        .cancellable(id: CancelID.dayTick, cancelInFlight: true)
    }

    /// The first instant of the next local day, plus a second.
    ///
    /// The second is what stops the tick dying silently: woken *at* the boundary,
    /// the clock can read a hair short of it, the day has not changed, and the tick
    /// would report nothing and re-arm nothing. Built from the calendar's own day
    /// boundary rather than by adding 86,400 seconds, so a day a clock change
    /// shortens or lengthens is as long as its zone says, and a zone whose clocks
    /// skip midnight still lands on a real instant.
    private static func nextDayBoundary(after date: Date, calendar: Calendar = .current) -> Date? {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: date) else { return nil }
        return calendar.startOfDay(for: tomorrow).addingTimeInterval(1)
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

            case let .scenePhaseChanged(phase):
                state.isFrontmost = phase != .background
                switch phase {
                case .active:
                    // Read the clock on the way in, whatever woke the app: a day
                    // may have turned while it was away, and the tick below does
                    // not run in the background.
                    state.glanceNow = date.now
                    return dayTick()
                case .inactive:
                    // The wrist lowered, with the glance still on the display. The
                    // tick armed on becoming active keeps running, so a dimmed
                    // glance still turns over at midnight.
                    return .none
                case .background:
                    return .cancel(id: CancelID.dayTick)
                }

            case .dayChanged:
                // A tick that fired as the app left can land after the cancel;
                // there is no glance left in front of anyone to turn over.
                guard state.isFrontmost else { return .none }
                state.glanceNow = date.now
                return dayTick()

            case let .snapshotLoaded(snapshot):
                let glance = state.adoptReportingGlance(snapshot)
                return .merge(glance, requestSpriteIfMissing(&state))

            case let .watchEvent(.snapshotReceived(snapshot)):
                // Detect a milestone against the current snapshot *before*
                // adopting, then buzz for it. Only an open app buzzes: watchOS
                // plays nothing for one in the background, and no push stands in
                // for it (the phone's completion notification was removed), so a
                // milestone reached with the app closed is seen, not felt, when
                // the app next opens.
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
                case .dailyWalkMet:
                    return .merge(glance, sprite, .run { [hapticsService] _ in await hapticsService.dailyWalkMet() })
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
            // of the reducer. It is the glance as drawn, carried onto the
            // wrist's clock, so the day number is the one on the screen.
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
        return .send(.glanceRendered(glance))
    }

    /// What the glance draws: the phone's snapshot carried onto the wrist's own
    /// clock (`glanceNow`), or as it came before the glance has read one.
    var glance: WatchTankSnapshot { projected(snapshot) }

    /// `snapshot` as the glance would draw it now: re-projected onto `glanceNow`
    /// through `WatchTankSnapshot.make`, which is what the complication's timeline
    /// and the home-screen widget's do for each of their entries, so the three
    /// agree about the day. The day counter is worked out for that day, and today's
    /// walk is carried onto it: itself on its own day, no steps yet against the
    /// same goal on a later one.
    ///
    /// The phone's `generatedAt` is kept, which `make` would have stamped with the
    /// wrist's clock: nothing on the glance reads it, and a projection that kept it
    /// cannot be mistaken for a newer delivery.
    func projected(_ snapshot: WatchTankSnapshot) -> WatchTankSnapshot {
        guard let glanceNow else { return snapshot }
        var projected = WatchTankSnapshot.make(
            tank: snapshot.tank,
            currentLifetimeSteps: snapshot.currentLifetimeSteps,
            dailyWalk: snapshot.dailyWalk,
            completedTankSteps: snapshot.completedTankSteps,
            creaturesRaised: snapshot.creaturesRaised,
            daysActive: snapshot.daysActive,
            now: glanceNow
        )
        projected.generatedAt = snapshot.generatedAt
        return projected
    }

    /// The milestone crossed by adopting `new` (vs the current snapshot), or `nil`
    /// when `new` is stale, there's no prior/active tank, it's a different tank, or
    /// nothing moved. Computed *before* `adopt`, so the first real snapshot (prior
    /// tank `nil`) never buzzes. One per delivery, the heaviest: completion, then a
    /// stage, then today's ring.
    ///
    /// The stage comes from `WatchTankSnapshot.stageIndex`, the same rule the
    /// phone draws the creature with - the growth segment the tank's steps have
    /// reached - so the wrist buzzes for exactly the advances the phone shows.
    ///
    /// Today's ring is compared as the glance draws it, both walks carried onto the
    /// glance's clock: the ring the wrist was showing against the ring the delivery
    /// is about to show. So a ring the glance carried onto today at midnight, or on
    /// opening, starts empty, and the delivery that first shows it met buzzes, as
    /// the phone cheers a walk met while the app was away on the first look that
    /// day. A glance still on yesterday's clock, because the delivery landed before
    /// the app read the clock again, has no today to draw the new walk on, and
    /// buzzes for nothing.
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
        if let walk = projected(new).dailyWalk, walk.closesRing(openIn: glance.dailyWalk) {
            return .dailyWalkMet
        }
        return nil
    }
}

extension DailyWalk {

    /// Whether this walk closes the ring `earlier` left open: the same day, short of
    /// its goal then and met now. Not a walk already met, which closed nothing; not
    /// yesterday's ring against today's, which are two rings; and not a walk with
    /// nothing before it, where no ring was open to close.
    func closesRing(openIn earlier: DailyWalk?) -> Bool {
        guard let earlier, earlier.day == day else { return false }
        return !earlier.isMet && isMet
    }
}

// MARK: - View

public struct WatchAppView: View {

    @Bindable var store: StoreOf<WatchAppFeature>

    /// Forwarded as `.scenePhaseChanged`, the phase the view appears in included,
    /// so the glance reads the wrist's clock every time the app comes back in front.
    @Environment(\.scenePhase) private var scenePhase

    public init(store: StoreOf<WatchAppFeature>) {
        self.store = store
    }

    public var body: some View {
        // One page, so no pager.
        TankGlancePage(store: store)
            .onLoad { store.send(.onLoad) }
            .onChange(of: scenePhase, initial: true) { _, phase in
                store.send(.scenePhaseChanged(WatchAppFeature.ScenePhase(phase)))
            }
    }
}
