import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Sharing
import Testing

@testable import ThemePicker

@MainActor
struct JourneyPickerFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - onLoad

    @Test("onLoad in Freshwater loads two journeys synchronously; tracks screen + viewed with isPremium=false")
    func onLoadFreshwaterFreeUser() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: JourneyPickerFeature.State(theme: .freshwater)) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository = BundledJourneyRepository()
            $0.analyticsService  = AnalyticsServiceImpl(providers: [recorder])
        }

        let freshwaterJourneys = BundledJourneyRepository().journeys(in: .freshwater)
        #expect(freshwaterJourneys.count == 3)

        await store.send(.onLoad) {
            $0.availableJourneys = freshwaterJourneys
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.themePickerJourney),
            .track(.init(
                id: .themePickerJourneyViewed,
                properties: [
                    .theme:     .string("freshwater"),
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    @Test("onLoad in Tropical Reef as premium user (seeded shared slice) loads three journeys; viewed records isPremium=true")
    func onLoadTropicalReefPremiumUser() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = JourneyPickerFeature.State(theme: .tropicalReef)
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository = BundledJourneyRepository()
            $0.analyticsService  = AnalyticsServiceImpl(providers: [recorder])
        }

        let tropicalReefJourneys = BundledJourneyRepository().journeys(in: .tropicalReef)
        #expect(tropicalReefJourneys.count == 3)
        #expect(tropicalReefJourneys.contains { $0.id == BundledJourneyRepository.JourneyID.moonlitReef })

        await store.send(.onLoad) {
            $0.availableJourneys = tropicalReefJourneys
        }

        await store.finish()
        // Entitlement gating reads the @Shared slice directly, so the viewed
        // event reflects premium immediately — no resolve round-trip.
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.themePickerJourney),
            .track(.init(
                id: .themePickerJourneyViewed,
                properties: [
                    .theme:     .string("tropical-reef"),
                    .isPremium: .bool(true),
                ]
            )),
        ])
    }

    @Test("onLoad in Satoyama as premium user loads all five journeys; viewed records isPremium=true")
    func onLoadSatoyamaPremiumUser() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = JourneyPickerFeature.State(theme: .satoyama)
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository = BundledJourneyRepository()
            $0.analyticsService  = AnalyticsServiceImpl(providers: [recorder])
        }

        // Five is the longest journey list in the picker, and all five are
        // pickable from day one — there is no staged rollout behind this.
        let satoyamaJourneys = BundledJourneyRepository().journeys(in: .satoyama)
        #expect(satoyamaJourneys.count == 5)
        #expect(satoyamaJourneys.contains { $0.id == BundledJourneyRepository.JourneyID.snowViewing })

        await store.send(.onLoad) {
            $0.availableJourneys = satoyamaJourneys
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.themePickerJourney),
            .track(.init(
                id: .themePickerJourneyViewed,
                properties: [
                    .theme:     .string("satoyama"),
                    .isPremium: .bool(true),
                ]
            )),
        ])
    }

    // MARK: - journeyTapped: free journey always selectable

    @Test("journeyTapped(freshwater-drift) selects regardless of entitlement; tracks selected with isPremium=false")
    func journeyTappedFreshwaterDriftAsFreeUserSelects() async {
        let recorder = RecordingAnalyticsProvider()
        let drift = BundledJourneyRepository().defaultJourney(for: .freshwater)
        let store = TestStore(initialState: JourneyPickerFeature.State(theme: .freshwater)) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.analyticsService     = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.journeyTapped(drift)) {
            $0.selectedJourney = drift
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerJourneySelected,
                properties: [
                    .theme:     .string("freshwater"),
                    .journeyId: .string(drift.id),
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    // MARK: - journeyTapped: every journey selectable

    /// The scene step's locked card went with the theme step's: a journey tap used
    /// to select nothing for a non-subscriber and report
    /// `theme_picker_journey_locked`. Every scene selects now, and `is_premium`
    /// still reports the tier the user has.
    @Test("a non-subscriber selects a Tropical Reef scene; is_premium stays false")
    func journeyTappedSelectsForANonSubscriber() async {
        let recorder = RecordingAnalyticsProvider()
        let swim = BundledJourneyRepository().defaultJourney(for: .tropicalReef)
        let initial = JourneyPickerFeature.State(theme: .tropicalReef)
        initial.$entitlement = Shared<Entitlement>(value: .notSubscribed)
        let store = TestStore(initialState: initial) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.analyticsService     = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.journeyTapped(swim)) {
            $0.selectedJourney = swim
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerJourneySelected,
                properties: [
                    .theme:     .string("tropical-reef"),
                    .journeyId: .string(swim.id),
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    // MARK: - journeyTapped: premium journey — unlocked for premium users

    @Test("journeyTapped(deep-sea-descent) when premium selects; tracks selected with isPremium=true")
    func journeyTappedDeepSeaDescentWhenPremiumSelects() async {
        let recorder = RecordingAnalyticsProvider()
        let descent = BundledJourneyRepository().defaultJourney(for: .deepSea)
        let deepSeaJourneys = BundledJourneyRepository().journeys(in: .deepSea)
        #expect(deepSeaJourneys.count == 3)
        #expect(deepSeaJourneys.contains { $0.id == BundledJourneyRepository.JourneyID.marineSnow })
        let initial = JourneyPickerFeature.State(theme: .deepSea)
        initial.$entitlement.withLock { $0 = .lifetime }
        let store = TestStore(initialState: initial) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.analyticsService     = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.journeyTapped(descent)) {
            $0.selectedJourney = descent
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerJourneySelected,
                properties: [
                    .theme:     .string("deep-sea"),
                    .journeyId: .string(descent.id),
                    .isPremium: .bool(true),
                ]
            )),
        ])
    }

    // MARK: - Re-tapping switches selection without delegate

    @Test("re-tapping a different journey replaces selection; tracks selected each time")
    func reTappingSwitchesSelection() async {
        let recorder = RecordingAnalyticsProvider()
        let freshwaterJourneys = BundledJourneyRepository().journeys(in: .freshwater)
        #expect(freshwaterJourneys.count >= 2)
        let drift = freshwaterJourneys[0]
        let pond = freshwaterJourneys[1]
        var initial = JourneyPickerFeature.State(theme: .freshwater)
        initial.selectedJourney = drift
        let store = TestStore(initialState: initial) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.analyticsService     = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.journeyTapped(pond)) {
            $0.selectedJourney = pond
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerJourneySelected,
                properties: [
                    .theme:     .string("freshwater"),
                    .journeyId: .string(pond.id),
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    // MARK: - continueTapped

    @Test("continueTapped with selection emits delegate(.journeySelected); tracks continued")
    func continueTappedWithSelectionEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let drift = BundledJourneyRepository().defaultJourney(for: .freshwater)
        var initial = JourneyPickerFeature.State(theme: .freshwater)
        initial.selectedJourney = drift
        let store = TestStore(initialState: initial) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.analyticsService     = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.receive(\.delegate.journeySelected)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerJourneyContinued,
                properties: [
                    .theme:     .string("freshwater"),
                    .journeyId: .string(drift.id),
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    /// The step opens on no selection now - it used to be seeded with the
    /// theme's default journey - so this is the state every user starts in. It
    /// raises the validation line instead of advancing, and reports the refusal.
    @Test(
        "continueTapped with no selection raises the validation line and reports the refusal",
        arguments: [false, true]
    )
    func continueTappedWithoutSelectionAsksForOne(isPremium: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let initial = JourneyPickerFeature.State(theme: .freshwater)
        // Value-backed rather than `$entitlement.withLock`, because this test is
        // parameterized: every argument case of one `@Test(arguments:)` shares the
        // Test.ID-scoped dependency cache, so the persisted `.iapEntitlements`
        // slice would be ONE reference across both cases and the first to write it
        // would decide the second.
        initial.$entitlement = Shared(value: isPremium ? .lifetime : .notSubscribed)
        let store = TestStore(initialState: initial) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.analyticsService     = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.selectionMissing = true
        }

        await store.finish()
        let recorded = await recorder.commands
        // `theme` rides along because it is the one thing already decided when this
        // fires, and scene rosters differ in size: three to choose from is a
        // different ask from eight.
        #expect(recorded == [
            .track(.init(
                id: .themePickerJourneyContinueBlocked,
                properties: [
                    .theme:     .string("freshwater"),
                    .isPremium: .bool(isPremium),
                ]
            )),
        ])
    }

    @Test("choosing a scene clears the validation line")
    func choosingASceneClearsTheValidationLine() async {
        let recorder = RecordingAnalyticsProvider()
        let drift = BundledJourneyRepository().defaultJourney(for: .freshwater)
        var initial = JourneyPickerFeature.State(theme: .freshwater)
        initial.selectionMissing = true
        let store = TestStore(initialState: initial) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.analyticsService     = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.journeyTapped(drift)) {
            $0.selectedJourney = drift
            $0.selectionMissing = false
        }

        await store.finish()
    }
}

/// River Storm brings its own weather, so with weather on this step lists it greyed
/// out, and only weather off lets it be chosen.
@MainActor
struct JourneyPickerWeatherTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let amazon = BundledJourneyRepository().journeys(in: .amazon)
    private static let riverStorm = amazon.first { $0.id == "river-storm" }!

    private static func state(weatherEnabled: Bool, selecting journey: Journey? = nil) -> JourneyPickerFeature.State {
        var state = JourneyPickerFeature.State(theme: .amazon, selectedJourney: journey)
        state.availableJourneys = amazon
        state.$weatherEnabled = SharedReader(value: weatherEnabled)
        return state
    }

    @Test("weather on holds back River Storm alone, and weather off holds back nothing")
    func riverStormFollowsTheSwitch() {
        let on = Self.state(weatherEnabled: true)
        #expect(Self.amazon.filter(on.isHeldBack) == [Self.riverStorm])
        #expect(Self.amazon.filter(Self.state(weatherEnabled: false).isHeldBack).isEmpty)
    }

    /// The greyed row is no button in the view, and the reducer refuses too: weather can go on
    /// in the Settings tab between the render and the tap.
    @Test("weather on: a tap on River Storm selects nothing and tracks nothing")
    func tapOnHeldBackRowDoesNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.state(weatherEnabled: true)) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository = UnimplementedJourneyRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await store.send(.journeyTapped(Self.riverStorm))
        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("weather off: a tap on River Storm selects it")
    func tapOnRiverStormSelects() async {
        let store = TestStore(initialState: Self.state(weatherEnabled: false)) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository = UnimplementedJourneyRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [RecordingAnalyticsProvider()])
        }
        await store.send(.journeyTapped(Self.riverStorm)) { $0.selectedJourney = Self.riverStorm }
        await store.finish()
    }

    @Test("weather off: Continue carries River Storm forward")
    func continueWithRiverStorm() async {
        let store = TestStore(initialState: Self.state(weatherEnabled: false, selecting: Self.riverStorm)) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository = UnimplementedJourneyRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [RecordingAnalyticsProvider()])
        }
        await store.send(.continueTapped)
        await store.receive(\.delegate.journeySelected)
        await store.finish()
    }

    /// Weather turned on in the Settings tab with River Storm already chosen here.
    @Test("weather turned on after choosing River Storm: Continue asks for another scene")
    func weatherTurnedOnTakesTheChoiceAway() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.state(weatherEnabled: true, selecting: Self.riverStorm)) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository = UnimplementedJourneyRepository()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await store.send(.continueTapped) { $0.selectionMissing = true }
        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.count == 1)
        #expect(recorded.first.map { command in
            if case let .track(event) = command { return event.id == .themePickerJourneyContinueBlocked }
            return false
        } == true)
    }
}
