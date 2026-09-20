import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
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
        #expect(freshwaterJourneys.count == 2)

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
        #expect(satoyamaJourneys.allSatisfy { $0.isPremium })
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

    // MARK: - journeyTapped: premium journey — locked path for free users

    @Test("journeyTapped(tropical-reef-swim) when free → no selection, delegate(.subscribePromptTapped); tracks locked")
    func journeyTappedTropicalReefSwimWhenFreeEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let swim = BundledJourneyRepository().defaultJourney(for: .tropicalReef)
        let store = TestStore(initialState: JourneyPickerFeature.State(theme: .tropicalReef)) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.analyticsService     = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.journeyTapped(swim))
        await store.receive(\.delegate.subscribePromptTapped, swim)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerJourneyLocked,
                properties: [
                    .theme:     .string("tropical-reef"),
                    .journeyId: .string(swim.id),
                ]
            )),
        ])
    }

    /// The theme step's twin - see `ThemePickerFeatureTests`' grace case for why
    /// an unreachable state is worth pinning. It matters more here: this is the
    /// step designed to grow a locked card a free-theme user can meet, so the day
    /// the locked path stops being dead code is the day this distinction starts
    /// deciding what somebody sees.
    @Test("a grace session picks a premium journey, and still reports the tier it actually has")
    func journeyTappedUnderGraceSelects() async {
        let recorder = RecordingAnalyticsProvider()
        let swim = BundledJourneyRepository().defaultJourney(for: .tropicalReef)
        let initial = JourneyPickerFeature.State(theme: .tropicalReef)
        initial.$entitlement = Shared<Entitlement>(value: .notSubscribed)
        initial.$premiumGrace = Shared(value: true)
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

    @Test("continueTapped with no selection is a no-op; does not track")
    func continueTappedWithoutSelectionIsNoop() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: JourneyPickerFeature.State(theme: .freshwater)) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.analyticsService     = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }
}
