import Analytics
import AppDependencies
import ComposableArchitecture
import CreatureDetail
import DecorStore
import Foundation
import Models
import Paywall
import Progression
import SharedUI
import Sharing
import SwiftUI
import WaterLog

/// The Home tab's root feature — the thick aggregator that owns every
/// home-tab presentation surface and composes the progression math reducer.
///
/// Owns the @Shared persistence slices that drive the home tab and composes
/// `ProgressionFeature` for the metric → segment math. The new-tank flow
/// (`ThemePickerFeature` → `SpeciesPickerFeature` → `CreatureNamingFeature`)
/// is pushed onto the parent `TankNavigationStackFeature`'s path as three
/// separate destinations; this feature emits `.delegate(.openNewTankFlow)`
/// to request the first push and exposes `confirmNewTank(theme:species:name:)`
/// so the parent can commit the result of the final step. `WaterLogFeature`,
/// `PaywallFeature`, `CreatureDetailFeature`, and `DecorStoreFeature` are
/// presented as sheets on this feature directly (the latter two are stubs
/// in v1).
///
/// View phases are derived from `currentTank`:
///  - `nil` → empty state, primary CTA opens the new-tank flow
///  - non-nil and `completedAt == nil` → active tank, scene + bars + actions
///  - non-nil and `completedAt != nil` → completion celebration, "start new"
@Reducer
public struct TankFeature {

    public init() {}

    // MARK: State

    @ObservableState
    public struct State: Equatable {

        @Shared public var currentTank: Tank?
        @Shared public var lifetimeSteps: Int
        @Shared public var lifetimeTanksStarted: Int
        @Shared public var galleryRecords: [GalleryRecord]
        @Shared public var daysActive: Set<DayKey>

        public var progression: ProgressionFeature.State
        public var entitlement: Entitlement
        public var errorAlert: ErrorAlert.State

        @Presents public var waterLog: WaterLogFeature.State?
        @Presents public var paywall: PaywallFeature.State?
        @Presents public var creatureDetail: CreatureDetailFeature.State?
        @Presents public var decorStore: DecorStoreFeature.State?

        public init(
            currentTank: Shared<Tank?> = Shared(wrappedValue: nil, .currentTank),
            lifetimeSteps: Shared<Int> = Shared(wrappedValue: 0, .currentLifetimeSteps),
            lifetimeTanksStarted: Shared<Int> = Shared(wrappedValue: 0, .lifetimeTanksStarted),
            galleryRecords: Shared<[GalleryRecord]> = Shared(wrappedValue: [], .galleryRecords),
            daysActive: Shared<Set<DayKey>> = Shared(wrappedValue: [], .daysActive),
            entitlement: Entitlement = .notSubscribed
        ) {
            self._currentTank = currentTank
            self._lifetimeSteps = lifetimeSteps
            self._lifetimeTanksStarted = lifetimeTanksStarted
            self._galleryRecords = galleryRecords
            self._daysActive = daysActive
            self.progression = ProgressionFeature.State(
                tank: currentTank,
                lifetimeSteps: lifetimeSteps
            )
            self.entitlement = entitlement
            self.errorAlert = ErrorAlert.State()
        }

        // Computed view-phase. View switches on this; reducer never reads it.
        public var phase: Phase {
            guard let tank = currentTank else { return .empty }
            return tank.isCompleted ? .completed : .active
        }
    }

    @CasePathable
    public enum Phase: Hashable, Sendable {
        case empty
        case active
        case completed
    }

    // MARK: Action

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)

        // Lifecycle
        case onLoad
        case entitlementResolved(Entitlement)

        // User-initiated
        case createFirstTankTapped
        case startNewTankTapped
        case quickAddWaterTapped
        case viewWaterLogsTapped
        case decorTapped
        case creatureLongPressed
        case galleryPillTapped
        case decorPillTapped
        case daysPillTapped
        case shareCompletionTapped

        // Effect results
        case waterLogResult(Result<HydrationEntry, Error>)
        case milestoneScheduleResult(Result<Void, Error>)

        // Parent-driven new-tank commit (dispatched from TankNavigationStack
        // when the pushed ThemePicker emits `.delegate(.confirmed(...))`).
        case newTankConfirmed(theme: SpeciesTheme, species: Species, name: String)

        // Child reducers / presentations
        case progression(ProgressionFeature.Action)
        case waterLog(PresentationAction<WaterLogFeature.Action>)
        case paywall(PresentationAction<PaywallFeature.Action>)
        case creatureDetail(PresentationAction<CreatureDetailFeature.Action>)
        case decorStore(PresentationAction<DecorStoreFeature.Action>)
        case errorAlert(ErrorAlert.Action)

        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// Forwarded by AppRoot to HealthSync's `.waterLogged(entry)` action so
        /// the entry mirrors to Apple Health (count-based — the HealthKit
        /// boundary writes a hidden canonical sample volume).
        case waterLogged(HydrationEntry)
        /// Tank-completion broadcast. AppRoot may invalidate other tabs (e.g.
        /// the gallery already auto-mirrors via @Shared but its on-screen
        /// list might want a refresh).
        case tankCompleted(Tank)
        /// Pill tap — switch the tab view to Gallery.
        case openGallery
        /// Parent (TankNavigationStack) should push the new-tank flow
        /// (`ThemePickerFeature` → `SpeciesPickerFeature` → `CreatureNamingFeature`)
        /// onto its path, starting with the theme step.
        case openNewTankFlow
    }

    // MARK: Localized constants (exposed for tests per the bundle-resolution rule)

    public static let completionPushTitle = String(
        localized: "Tank.Completion.Push.Title",
        bundle: .module
    )
    public static let completionPushBody = String(
        localized: "Tank.Completion.Push.Body",
        bundle: .module
    )
    public static let saveErrorTitle = String(
        localized: "Tank.Error.SaveFailed.Title",
        bundle: .module
    )
    public static let saveErrorBody = String(
        localized: "Tank.Error.SaveFailed.Body",
        bundle: .module
    )

    // MARK: Dependencies

    @Dependency(\.subscriptionService)   var subscriptionService
    @Dependency(\.hydrationRepository)   var hydrationRepository
    @Dependency(\.notificationsService)  var notificationsService
    @Dependency(\.reviewPromptService)   var reviewPromptService
    @Dependency(\.journeyRepository)     var journeyRepository
    @Dependency(\.date.now)              var now
    @Dependency(\.uuid)                  var uuid

    // MARK: Body

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(state: \.progression, action: \.progression) { ProgressionFeature() }
        Scope(state: \.errorAlert, action: \.errorAlert) { ErrorAlert() }
        
        Reduce(self.core)
            .ifLet(\.$waterLog, action: \.waterLog)           { WaterLogFeature() }
            .ifLet(\.$paywall, action: \.paywall)             { PaywallFeature() }
            .ifLet(\.$creatureDetail, action: \.creatureDetail) { CreatureDetailFeature() }
            .ifLet(\.$decorStore, action: \.decorStore)       { DecorStoreFeature() }
            .analytics(Self.mapAnalytics)
    }
}

// MARK: - Core reduce

extension TankFeature {

    private func core(state: inout State, action: Action) -> Effect<Action> {
        switch action {

        case .binding:
            return .none

        case .onLoad:
            let warmup: Effect<Action> = .run { [subscriptionService] send in
                let entitlement = await subscriptionService.currentEntitlement()
                await send(.entitlementResolved(entitlement))
            }
            if state.currentTank != nil {
                return .merge(warmup, .send(.progression(.start)))
            }
            return warmup

        case let .entitlementResolved(entitlement):
            state.entitlement = entitlement
            return .none

        // MARK: New-tank flow entry points

        case .createFirstTankTapped, .startNewTankTapped:
            // Parent (TankNavigationStack) intercepts this delegate and
            // pushes the ThemePicker (newTank mode) onto its stack path.
            return .send(.delegate(.openNewTankFlow))

        case let .newTankConfirmed(theme, species, name):
            // v1: journey is auto-defaulted from the theme. A future "Pick a
            // scene" step lands as a third pushed feature in the new-tank
            // navigation stack and would pass an explicit journey id through
            // `.newTankConfirmed`. Schema is already ready for that — the
            // tank stores `journeyID` as a string and renderers tolerate
            // unknown ids by falling back to the default.
            let journey = journeyRepository.defaultJourney(for: theme)
            state.beginNewTank(
                theme: theme,
                species: species,
                name: name,
                journeyID: journey.id,
                waterSegmentsPerBar: species.stageCount,
                stepsSegmentsPerBar: journey.segmentsPerBar,
                now: now,
                tankID: uuid()
            )
            if let newTank = state.currentTank {
                return .send(.progression(.tankStarted(newTank)))
            }
            return .none

        // MARK: Quick-add water

        case .quickAddWaterTapped:
            guard
                let tank = state.currentTank,
                !tank.isCompleted
            else { return .none }
            return .run { [hydrationRepository, now] send in
                await send(.waterLogResult(
                    Result { try await hydrationRepository.add(on: now) }
                ))
            }

        case let .waterLogResult(.success(entry)):
            state.recordActivityToday(now: now)
            return .merge(
                .send(.progression(.waterLogged(entry))),
                .send(.delegate(.waterLogged(entry)))
            )

        case .waterLogResult(.failure):
            return .send(.errorAlert(.show(
                title: TankFeature.saveErrorTitle,
                message: TankFeature.saveErrorBody
            )))

        // MARK: WaterLog sheet

        case .viewWaterLogsTapped:
            // Pass the dependency-controlled `now` rather than letting
            // `WaterLogFeature.State.init`'s default `Date()` fire — the
            // default reads the real wall clock, which makes test diffs
            // flake by milliseconds (the test's expected closure and the
            // reducer call `Date()` at slightly different moments).
            state.waterLog = WaterLogFeature.State(entryDate: now)
            return .none

        case let .waterLog(.presented(.delegate(.logged(entry)))):
            state.recordActivityToday(now: now)
            return .merge(
                .send(.progression(.waterLogged(entry))),
                .send(.delegate(.waterLogged(entry)))
            )

        case .waterLog(.presented(.delegate(.dismissed))):
            state.waterLog = nil
            return .none

        case .waterLog(.presented(.delegate(.deletedEntry))):
            return .none

        case .waterLog:
            return .none

        // MARK: Decor

        case .decorTapped:
            guard let tank = state.currentTank else { return .none }
            state.decorStore = DecorStoreFeature.State(theme: tank.companionSpecies.theme)
            return .none

        case .decorStore(.presented(.delegate(.dismissed))):
            state.decorStore = nil
            return .none

        case .decorStore:
            return .none

        // MARK: Creature detail

        case .creatureLongPressed:
            guard let tank = state.currentTank else { return .none }
            state.creatureDetail = CreatureDetailFeature.State(tank: tank)
            return .none

        case .creatureDetail(.presented(.delegate(.dismissed))):
            state.creatureDetail = nil
            return .none

        case .creatureDetail:
            return .none

        // MARK: Pill taps

        case .galleryPillTapped:
            return .send(.delegate(.openGallery))

        case .decorPillTapped:
            guard let tank = state.currentTank else { return .none }
            state.decorStore = DecorStoreFeature.State(theme: tank.companionSpecies.theme)
            return .none

        case .daysPillTapped:
            // TODO: push `StatsFeature` onto the navigation stack once it
            // ships. v1 cut: rolling-7-day steps bar chart (PixelPot-style
            // weekly view). Lives in `Sources/Stats/` as a new SPM target.
            // Days pill is the entry point. Build then add a Path case
            // `case stats(StatsFeature)` to TankNavigationStackFeature and
            // route this action to append it.
            return .none

        // MARK: Completion celebration

        case .shareCompletionTapped:
            return .none

        // MARK: Paywall

        case let .paywall(.presented(.delegate(.subscribed(entitlement)))):
            state.entitlement = entitlement
            state.paywall = nil
            return .none

        case .paywall(.presented(.delegate(.dismissed))):
            state.paywall = nil
            return .none

        case .paywall:
            return .none

        // MARK: Progression delegates

        case .progression(.delegate(.tankCompleted)):
            guard let tank = state.currentTank else { return .none }
            let completionDate = now
            let daysToComplete = TankDayCounter.dayNumber(
                startedAt: tank.startedAt,
                now: completionDate
            )

            state.$currentTank.withLock { $0?.completedAt = completionDate }

            let archived = state.currentTank ?? tank

            let record = GalleryRecord(
                id: uuid(),
                tankID: archived.id,
                tankOrdinal: archived.tankOrdinal,
                creatureName: archived.companionName,
                species: archived.companionSpecies,
                theme: archived.companionSpecies.theme,
                journeyID: archived.journeyID,
                waterSegmentsPerBar: archived.waterSegmentsPerBar,
                stepsSegmentsPerBar: archived.stepsSegmentsPerBar,
                startedAt: archived.startedAt,
                completedAt: completionDate,
                daysToComplete: daysToComplete,
                totalSteps: max(0, state.lifetimeSteps - archived.tankStartStepsSnapshot),
                totalWaterLogs: archived.waterLogs.count,
                decorPlacements: archived.decorPlacements,
                seed: UInt64(truncatingIfNeeded: archived.id.uuidString.hashValue)
            )
            state.$galleryRecords.withLock { $0.insert(record, at: 0) }

            let isFirstTank = state.lifetimeTanksStarted == 1
            let hasEnoughActiveDays = state.daysActive.count >= 3

            let pushEffect: Effect<Action> = .run { [notificationsService] send in
                await send(.milestoneScheduleResult(
                    Result {
                        try await notificationsService.scheduleMilestone(
                            title: TankFeature.completionPushTitle,
                            body: TankFeature.completionPushBody,
                            after: 1
                        )
                    }
                ))
            }

            let reviewEffect: Effect<Action> = (isFirstTank && hasEnoughActiveDays)
                ? .run { [reviewPromptService] _ in
                    await reviewPromptService.requestReview()
                }
                : .none

            let completedTank = state.currentTank ?? archived
            return .merge(
                pushEffect,
                reviewEffect,
                .send(.delegate(.tankCompleted(completedTank)))
            )

        case .progression(.delegate(.creatureAdvanced)):
            return .none

        case .progression(.delegate(.stepsBarFilled)):
            return .none

        case .progression:
            return .none

        // MARK: Effect results

        case .milestoneScheduleResult(.success):
            return .none

        case .milestoneScheduleResult(.failure):
            return .none

        // MARK: Error alert

        case .errorAlert:
            return .none

        // MARK: Delegate (no internal handling)

        case .delegate:
            return .none
        }
    }
}

// MARK: - Analytics mapping

extension TankFeature {

    static func mapAnalytics(state: State, action: Action) -> [AnalyticsCommand] {
        switch action {

        case .onLoad:
            return [
                .screen(.tank),
                .track(.init(id: .tankViewed)),
            ]

        case .createFirstTankTapped:
            return [.track(.init(id: .tankCreateFirstTapped))]

        case .startNewTankTapped:
            return [.track(.init(id: .tankStartNewTapped))]

        case .quickAddWaterTapped:
            return [.track(.init(id: .tankQuickAddWaterTapped))]

        case .viewWaterLogsTapped:
            return [.track(.init(id: .tankViewLogsTapped))]

        case .decorTapped:
            return [.track(.init(id: .tankDecorTapped))]

        case .creatureLongPressed:
            return [.track(.init(id: .tankCreatureLongPressed))]

        case .galleryPillTapped:
            return [.track(.init(id: .tankPillCreaturesTapped))]

        case .decorPillTapped:
            return [.track(.init(id: .tankPillDecorTapped))]

        case .daysPillTapped:
            return [.track(.init(id: .tankPillDaysTapped))]

        case let .newTankConfirmed(theme, species, _):
            // The journey id picked at creation is part of the funnel — even
            // in v1 where it's auto-defaulted, tracking it lets us see how
            // future "Pick a scene" drop-off changes the distribution. When
            // the picker step ships, the same property will carry whichever
            // journey the user explicitly chose.
            return [.track(.init(
                id: .tankCreated,
                properties: [
                    .theme:       .string(theme.analyticsName),
                    .speciesId:   .string(species.id),
                    .journeyId:   .string(state.currentTank?.journeyID ?? ""),
                    .tankOrdinal: .int(state.lifetimeTanksStarted + 1),
                ]
            ))]

        case .progression(.delegate(.tankCompleted)):
            guard let tank = state.currentTank else { return [] }
            return [.track(.init(
                id: .tankArchivedToGallery,
                properties: [
                    .tankOrdinal:    .int(tank.tankOrdinal),
                    .journeyId:      .string(tank.journeyID),
                    .waterLogCount:  .int(tank.waterLogs.count),
                ]
            ))]

        case .milestoneScheduleResult(.success):
            return [.track(.init(id: .tankCompletionPushScheduled))]

        case .milestoneScheduleResult(.failure):
            return [.track(.init(id: .tankCompletionPushFailed))]

        default:
            return []
        }
    }
}

// MARK: - State helpers

extension TankFeature.State {

    /// Inserts today's `DayKey` into `@Shared(.daysActive)` if not already
    /// present. Called on every water log so the days-active counter
    /// reflects user activity.
    mutating func recordActivityToday(now: Date, calendar: Calendar = .current) {
        let key = DayKey(now, calendar: calendar)
        $daysActive.withLock { _ = $0.insert(key) }
    }

    /// Public entry point for the parent (TankNavigationStack) to commit a
    /// confirmed new-tank flow. Returns an effect that re-enters this feature
    /// via `.newTankConfirmed`, where the actual mutation runs with access
    /// to `@Dependency(\.date.now)` and `@Dependency(\.uuid)`.
    public func confirmNewTank(
        theme: SpeciesTheme,
        species: Species,
        name: String
    ) -> Effect<TankFeature.Action> {
        .send(.newTankConfirmed(theme: theme, species: species, name: name))
    }

    /// Public entry point for the parent to open the paywall on this feature
    /// (e.g. when the pushed ThemePicker hits a locked theme). The paywall
    /// stays a sheet `@Presents`-style on this feature.
    public mutating func presentPaywall() {
        self.paywall = PaywallFeature.State()
    }

    /// Builds and seats a fresh `Tank` into `@Shared(.currentTank)`.
    /// Increments `lifetimeTanksStarted` so the next tank's ordinal is
    /// correct, then snapshots the current lifetime steps so the per-tank
    /// steps bar reads 0 on day 1. Records today's DayKey so a tank-creation
    /// counts as an active day even if the user doesn't log water on it.
    /// `journeyID`, `waterSegmentsPerBar` (= species's stage count), and
    /// `stepsSegmentsPerBar` (= journey's segment count) are captured
    /// immutably for the tank's life — see `Tank` field doc for the
    /// rationale on each.
    mutating func beginNewTank(
        theme: SpeciesTheme,
        species: Species,
        name: String,
        journeyID: String,
        waterSegmentsPerBar: Int,
        stepsSegmentsPerBar: Int,
        now: Date,
        tankID: UUID,
        calendar: Calendar = .current
    ) {
        let nextOrdinal = lifetimeTanksStarted + 1
        let tank = Tank(
            id: tankID,
            startedAt: now,
            tankStartStepsSnapshot: lifetimeSteps,
            tankOrdinal: nextOrdinal,
            companionSpecies: species,
            journeyID: journeyID,
            waterSegmentsPerBar: waterSegmentsPerBar,
            stepsSegmentsPerBar: stepsSegmentsPerBar,
            companionName: name,
            waterLogs: [],
            decorPlacements: DecorDefaults.starterPlacements(for: theme),
            completedAt: nil
        )
        $lifetimeTanksStarted.withLock { $0 = nextOrdinal }
        $currentTank.withLock { $0 = tank }
        recordActivityToday(now: now, calendar: calendar)
    }
}

// MARK: - View

public struct TankView: View {

    @Bindable var store: StoreOf<TankFeature>

    public init(store: StoreOf<TankFeature>) {
        self.store = store
    }

    public var body: some View {
        Group {
            switch store.phase {
            case .empty:
                EmptyStateView(
                    onCreateTapped: { store.send(.createFirstTankTapped) }
                )
            case .active:
                if let tank = store.currentTank {
                    ActiveTankContent(store: store, tank: tank)
                }
            case .completed:
                if let tank = store.currentTank {
                    CompletedTankContent(store: store, tank: tank)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
        .navigationBarTitleDisplayMode(.inline)
        .alert($store.scope(state: \.errorAlert.alert, action: \.errorAlert.alert))
        .sheet(item: $store.scope(state: \.waterLog, action: \.waterLog)) { childStore in
            WaterLogView(store: childStore)
        }
        .sheet(item: $store.scope(state: \.paywall, action: \.paywall)) { childStore in
            PaywallView(store: childStore)
        }
        .sheet(item: $store.scope(state: \.creatureDetail, action: \.creatureDetail)) { childStore in
            CreatureDetailView(store: childStore)
        }
        .sheet(item: $store.scope(state: \.decorStore, action: \.decorStore)) { childStore in
            DecorStoreView(store: childStore)
        }
        .onLoad { store.send(.onLoad) }
    }
}

// MARK: - Active tank content

struct ActiveTankContent: View {

    @Bindable var store: StoreOf<TankFeature>
    let tank: Tank

    @Dependency(\.date.now) private var now
    @Dependency(\.journeyRepository) private var journeyRepository

    /// Resolves the tank's journey from the bundled catalog. Falls back to
    /// the theme's default journey if the id is unknown — this is the
    /// safety net for tanks persisted under an older bundle version
    /// (`Tank.journeyID` may decode to `""` for those) and for any future
    /// rollback situation where a referenced journey was removed.
    private var journey: Journey {
        journeyRepository.journey(id: tank.journeyID)
            ?? journeyRepository.defaultJourney(for: tank.companionSpecies.theme)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                topRow
                TankSceneView(
                    tank: tank,
                    journey: journey,
                    waterSegment: store.progression.computedWaterSegment,
                    stepsSegment: store.progression.computedStepsSegment
                )
                .onLongPressGesture {
                    store.send(.creatureLongPressed)
                }
                bars
                actions
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
    }

    // Pills sit on their own row right-aligned above the mood label so the
    // mood string and pills never compete for horizontal space. Putting them
    // on the same row used to compress pills below their natural width on
    // narrower iPhones, which collapsed the count text into a vertical strip.
    private var topRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Spacer()
                QuickStatPillsView(
                    creaturesRaised: store.galleryRecords.count,
                    decorUnlocked: -1,                       // Catalog not built yet — render "—".
                    daysActive: store.daysActive.count,
                    onCreaturesTap: { store.send(.galleryPillTapped) },
                    onDecorTap:    { store.send(.decorPillTapped) },
                    onDaysTap:     { store.send(.daysPillTapped) }
                )
            }
            MoodLabelView(
                dayNumber: TankDayCounter.dayNumber(startedAt: tank.startedAt, now: now),
                waterSegment: store.progression.computedWaterSegment,
                waterSegmentsPerBar: tank.waterSegmentsPerBar
            )
        }
    }

    private var bars: some View {
        VStack(spacing: 14) {
            WaterBarView(
                segment: store.progression.computedWaterSegment,
                logCount: tank.waterLogs.count,
                logBudget: ProgressionBudgets.waterLogsBudget(forTankOrdinal: tank.tankOrdinal),
                segmentsPerBar: tank.waterSegmentsPerBar
            )
            StepsBarView(
                segment: store.progression.computedStepsSegment,
                stepDelta: store.progression.stepDelta,
                stepBudget: ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal),
                segmentsPerBar: tank.stepsSegmentsPerBar
            )
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.regularMaterial)
        }
    }

    private var actions: some View {
        VStack(spacing: 12) {
            QuickAddWaterButton {
                store.send(.quickAddWaterTapped)
            }
            HStack(spacing: 12) {
                ViewLogsButton {
                    store.send(.viewWaterLogsTapped)
                }
                DecorButton {
                    store.send(.decorTapped)
                }
            }
        }
    }
}

// MARK: - Completed tank content

struct CompletedTankContent: View {

    @Bindable var store: StoreOf<TankFeature>
    let tank: Tank

    @Dependency(\.date.now) private var now

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                topRow
                CompletionCelebrationView(
                    tank: tank,
                    daysToComplete: TankDayCounter.dayNumber(
                        startedAt: tank.startedAt,
                        now: tank.completedAt ?? now
                    ),
                    onStartNewTapped: { store.send(.startNewTankTapped) },
                    onShareTapped:    { store.send(.shareCompletionTapped) }
                )
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
    }

    private var topRow: some View {
        HStack {
            Spacer()
            QuickStatPillsView(
                creaturesRaised: store.galleryRecords.count,
                decorUnlocked: -1,
                daysActive: store.daysActive.count,
                onCreaturesTap: { store.send(.galleryPillTapped) },
                onDecorTap:    { store.send(.decorPillTapped) },
                onDaysTap:     { store.send(.daysPillTapped) }
            )
        }
    }
}
