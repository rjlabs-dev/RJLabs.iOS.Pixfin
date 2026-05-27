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

    @Test("onLoad in Freshwater for free user loads two journeys; tracks screen + viewed with isPremium=false")
    func onLoadFreshwaterFreeUser() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: JourneyPickerFeature.State(theme: .freshwater)) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = BundledJourneyRepository.shared
            $0.subscriptionService  = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService     = AnalyticsServiceImpl(providers: [recorder])
        }

        let freshwaterJourneys = BundledJourneyRepository.shared.journeys(in: .freshwater)
        #expect(freshwaterJourneys.count == 2)

        await store.send(.onLoad)
        await store.receive(\.dataResolved) {
            $0.availableJourneys = freshwaterJourneys
            $0.entitlement = .notSubscribed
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

    @Test("onLoad in Tropical Reef for premium user loads three journeys; viewed records pre-base isPremium=false")
    func onLoadTropicalReefPremiumUser() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: JourneyPickerFeature.State(theme: .tropicalReef)) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository   = BundledJourneyRepository.shared
            $0.subscriptionService = StubSubscriptionService(current: .lifetime)
            $0.analyticsService    = AnalyticsServiceImpl(providers: [recorder])
        }

        let tropicalReefJourneys = BundledJourneyRepository.shared.journeys(in: .tropicalReef)
        #expect(tropicalReefJourneys.count == 3)
        #expect(tropicalReefJourneys.contains { $0.id == BundledJourneyRepository.JourneyID.moonlitReef })

        await store.send(.onLoad)
        await store.receive(\.dataResolved) {
            $0.availableJourneys = tropicalReefJourneys
            $0.entitlement = .lifetime
        }

        await store.finish()
        // viewed fires from .onLoad reading pre-base state — entitlement is
        // still the initial .notSubscribed at fire time. The premium upgrade
        // arrives via .dataResolved on the next reducer pass.
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.themePickerJourney),
            .track(.init(
                id: .themePickerJourneyViewed,
                properties: [
                    .theme:     .string("tropical_reef"),
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    // MARK: - journeyTapped: free journey always selectable

    @Test("journeyTapped(freshwater_drift) selects regardless of entitlement; tracks selected with isPremium=false")
    func journeyTappedFreshwaterDriftAsFreeUserSelects() async {
        let recorder = RecordingAnalyticsProvider()
        let drift = BundledJourneyRepository.shared.defaultJourney(for: .freshwater)
        let store = TestStore(initialState: JourneyPickerFeature.State(theme: .freshwater)) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.subscriptionService  = UnimplementedSubscriptionService()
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

    @Test("journeyTapped(tropical_reef_swim) when free → no selection, delegate(.subscribePromptTapped); tracks locked")
    func journeyTappedTropicalReefSwimWhenFreeEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let swim = BundledJourneyRepository.shared.defaultJourney(for: .tropicalReef)
        let store = TestStore(initialState: JourneyPickerFeature.State(theme: .tropicalReef)) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.subscriptionService  = UnimplementedSubscriptionService()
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
                    .theme:     .string("tropical_reef"),
                    .journeyId: .string(swim.id),
                ]
            )),
        ])
    }

    // MARK: - journeyTapped: premium journey — unlocked for premium users

    @Test("journeyTapped(deep_sea_descent) when premium selects; tracks selected with isPremium=true")
    func journeyTappedDeepSeaDescentWhenPremiumSelects() async {
        let recorder = RecordingAnalyticsProvider()
        let descent = BundledJourneyRepository.shared.defaultJourney(for: .deepSea)
        let deepSeaJourneys = BundledJourneyRepository.shared.journeys(in: .deepSea)
        #expect(deepSeaJourneys.count == 3)
        #expect(deepSeaJourneys.contains { $0.id == BundledJourneyRepository.JourneyID.marineSnow })
        var initial = JourneyPickerFeature.State(theme: .deepSea)
        initial.entitlement = .lifetime
        let store = TestStore(initialState: initial) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.subscriptionService  = UnimplementedSubscriptionService()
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
                    .theme:     .string("deep_sea"),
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
        let freshwaterJourneys = BundledJourneyRepository.shared.journeys(in: .freshwater)
        #expect(freshwaterJourneys.count >= 2)
        let drift = freshwaterJourneys[0]
        let pond = freshwaterJourneys[1]
        var initial = JourneyPickerFeature.State(theme: .freshwater)
        initial.selectedJourney = drift
        let store = TestStore(initialState: initial) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.subscriptionService  = UnimplementedSubscriptionService()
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
        let drift = BundledJourneyRepository.shared.defaultJourney(for: .freshwater)
        var initial = JourneyPickerFeature.State(theme: .freshwater)
        initial.selectedJourney = drift
        let store = TestStore(initialState: initial) {
            JourneyPickerFeature()
        } withDependencies: {
            $0.journeyRepository    = UnimplementedJourneyRepository()
            $0.subscriptionService  = UnimplementedSubscriptionService()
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
            $0.subscriptionService  = UnimplementedSubscriptionService()
            $0.analyticsService     = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }
}

// MARK: - Stubs

private struct StubSubscriptionService: SubscriptionService {

    var current: Entitlement = .notSubscribed

    func currentEntitlement() async -> Entitlement { current }

    func refreshEntitlements() async throws -> Entitlement { current }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement { current }

    func restorePurchases() async throws -> Entitlement { current }
}
