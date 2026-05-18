import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Paywall
import TankCompletion
import Testing

@testable import Tank
@testable import ThemePicker

/// Covers the new-tank navigation wiring only — appending/collapsing path
/// steps and the paywall fan-out. Per the navigation-stack-feature rule, this
/// reducer's sole job is wiring delegate edges, so downstream child-state
/// diffs (TankFeature's `simulation` push, analytics) are intentionally not
/// asserted: exhaustivity is off and those are covered in their own suites.
@MainActor
struct TankNavigationStackFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let freshwaterDrift = BundledJourneyRepository.shared
        .defaultJourney(for: .freshwater)
    private static let tropicalReefSwim = BundledJourneyRepository.shared
        .defaultJourney(for: .tropicalReef)
    private static let goldfish = BundledSpeciesRepository.shared
        .species(in: .freshwater)[0]

    private static let galleryRecord = GalleryRecord(
        id: UUID(uuidString: "EE000000-0000-0000-0000-000000000001")!,
        tankID: UUID(uuidString: "EE000000-0000-0000-0000-000000000002")!,
        tankOrdinal: 1,
        creatureName: "Goldie",
        species: goldfish,
        theme: .freshwater,
        journeyID: "freshwater_drift",
        startedAt: Date(timeIntervalSinceReferenceDate: 0),
        completedAt: Date(timeIntervalSinceReferenceDate: 86_400),
        daysToComplete: 1,
        totalSteps: 50_000,
        totalWaterLogs: 15,
        seed: 1
    )

    private static func makeStore(
        _ initialState: TankNavigationStackFeature.State = .init()
    ) -> TestStoreOf<TankNavigationStackFeature> {
        let store = TestStore(initialState: initialState) {
            TankNavigationStackFeature()
        } withDependencies: {
            $0.date.now = Date(timeIntervalSinceReferenceDate: 0)
            $0.uuid = .incrementing
            $0.subscriptionService  = InertSubscriptionService()
            $0.hydrationRepository  = UnimplementedHydrationRepository()
            $0.notificationsService = InertNotificationsService()
            $0.reviewPromptService  = InertReviewPromptService()
            $0.hapticsService       = InertHapticsService()
            $0.speciesRepository    = UnimplementedSpeciesRepository()
            $0.journeyRepository    = BundledJourneyRepository.shared
            // Empty-provider impl so the composed features' `.analytics`
            // `.run` completes immediately (InertAnalyticsService suspends
            // forever and would leave effects in-flight).
            $0.analyticsService     = AnalyticsServiceImpl(providers: [])
            $0.continuousClock      = ImmediateClock()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)
        return store
    }

    // MARK: - Opening the flow

    @Test("tank .openNewTankFlow → appends theme step preselected to the first non-premium theme")
    func openNewTankFlowAppendsPreselectedThemePicker() async {
        let store = Self.makeStore()

        await store.send(.tank(.delegate(.openNewTankFlow))) {
            $0.path.append(.themePicker(ThemePickerFeature.State(selectedTheme: .freshwater)))
        }

        await store.finish()
    }

    // MARK: - Theme step

    @Test("themePicker .themeSelected → appends journey step seeded with the theme's default journey")
    func themeSelectedAppendsJourneyPickerSeededWithDefault() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.themePicker(ThemePickerFeature.State(selectedTheme: .freshwater)))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .themePicker(.delegate(.themeSelected(.freshwater)))
        ))) {
            $0.path.append(.journeyPicker(JourneyPickerFeature.State(
                theme: .freshwater,
                selectedJourney: Self.freshwaterDrift
            )))
        }

        await store.finish()
    }

    @Test("themePicker .subscribePromptTapped → presents the paywall on Tank, leaves the path intact")
    func themeSubscribePromptPresentsPaywall() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.themePicker(ThemePickerFeature.State(selectedTheme: .freshwater)))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .themePicker(.delegate(.subscribePromptTapped(.tropicalReef)))
        ))) {
            $0.tank.paywall = PaywallFeature.State()
        }
        // Path untouched — the theme picker stays put under the sheet.
        #expect(store.state.path.count == 1)

        await store.finish()
    }

    // MARK: - Journey step

    @Test("journeyPicker .journeySelected → appends species step carrying theme + journey")
    func journeySelectedAppendsSpeciesPicker() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.journeyPicker(JourneyPickerFeature.State(theme: .freshwater)))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .journeyPicker(.delegate(.journeySelected(
                theme: .freshwater,
                journey: Self.freshwaterDrift
            )))
        ))) {
            $0.path.append(.speciesPicker(SpeciesPickerFeature.State(
                theme: .freshwater,
                journey: Self.freshwaterDrift
            )))
        }

        await store.finish()
    }

    @Test("journeyPicker .subscribePromptTapped → presents the paywall on Tank")
    func journeySubscribePromptPresentsPaywall() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.journeyPicker(JourneyPickerFeature.State(theme: .tropicalReef)))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .journeyPicker(.delegate(.subscribePromptTapped(journey: Self.tropicalReefSwim)))
        ))) {
            $0.tank.paywall = PaywallFeature.State()
        }

        await store.finish()
    }

    // MARK: - Species step

    @Test("speciesPicker .speciesSelected → appends naming step carrying theme + journey + species")
    func speciesSelectedAppendsCreatureNaming() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.speciesPicker(SpeciesPickerFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterDrift
        )))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .speciesPicker(.delegate(.speciesSelected(
                theme: .freshwater,
                journey: Self.freshwaterDrift,
                species: Self.goldfish
            )))
        ))) {
            $0.path.append(.creatureNaming(CreatureNamingFeature.State(
                theme: .freshwater,
                journey: Self.freshwaterDrift,
                species: Self.goldfish
            )))
        }

        await store.finish()
    }

    // MARK: - Paywall fan-out

    @Test("tank paywall .subscribed → fans the fresh entitlement into the pushed pickers")
    func paywallSubscribedFansEntitlementIntoPathPickers() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.themePicker(ThemePickerFeature.State(selectedTheme: .freshwater)))
        initial.path.append(.journeyPicker(JourneyPickerFeature.State(theme: .freshwater)))
        initial.tank.paywall = PaywallFeature.State()
        let store = Self.makeStore(initial)
        let themeID = store.state.path.ids[0]
        let journeyID = store.state.path.ids[1]

        await store.send(.tank(.paywall(.presented(.delegate(.subscribed(.lifetime)))))) {
            $0.tank.paywall = nil
            $0.tank.entitlement = .lifetime
        }
        // The nav feature's distinct job: push the new entitlement into every
        // picker still on the stack so previously-locked rows refresh in place.
        #expect(store.state.path[id: themeID, case: \.themePicker]?.entitlement == .lifetime)
        #expect(store.state.path[id: journeyID, case: \.journeyPicker]?.entitlement == .lifetime)

        await store.finish()
    }

    // MARK: - Naming step → collapse + commit

    @Test("creatureNaming .confirmed → collapses the entire flow off the path")
    func creatureNamingConfirmedCollapsesPath() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.creatureNaming(CreatureNamingFeature.State(
            theme: .freshwater,
            journey: Self.freshwaterDrift,
            species: Self.goldfish
        )))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .creatureNaming(.delegate(.confirmed(
                theme: .freshwater,
                journey: Self.freshwaterDrift,
                species: Self.goldfish,
                name: "Goldie"
            )))
        ))) {
            $0.path = StackState()
        }
        // The confirmed flow forwards to Tank (`confirmNewTank` →
        // `.newTankConfirmed`); that commit is exhaustively covered in
        // TankFeatureTests. Here we only lock the path-collapse contract.
        #expect(store.state.path.isEmpty)

        await store.finish()
    }

    // MARK: - Completion celebration

    @Test("tank .openCompletionCelebration → pushes the celebration screen for the archived record")
    func openCompletionCelebrationPushesScreen() async {
        let store = Self.makeStore()

        await store.send(.tank(.delegate(.openCompletionCelebration(Self.galleryRecord)))) {
            $0.path.append(.tankCompletion(
                TankCompletionFeature.State(record: Self.galleryRecord)
            ))
        }

        await store.finish()
    }

    @Test("celebration .startNewTankRequested → collapses the screen and re-enters the new-tank flow at theme")
    func celebrationStartNewCollapsesAndReopensFlow() async {
        var initial = TankNavigationStackFeature.State()
        initial.path.append(.tankCompletion(
            TankCompletionFeature.State(record: Self.galleryRecord)
        ))
        let store = Self.makeStore(initial)
        let id = store.state.path.ids[0]

        await store.send(.path(.element(
            id: id,
            action: .tankCompletion(.delegate(.startNewTankRequested))
        ))) {
            $0.path = StackState()
            $0.path.append(.themePicker(ThemePickerFeature.State(selectedTheme: .freshwater)))
        }
        // Net: the celebration element is gone and the new-tank flow's
        // theme step is the only thing on the path.
        #expect(store.state.path.count == 1)

        await store.finish()
    }
}
