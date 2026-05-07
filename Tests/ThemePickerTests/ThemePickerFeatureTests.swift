import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import ThemePicker

@MainActor
struct ThemePickerFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - onLoad

    @Test("onLoad → free user resolves to .notSubscribed; tracks screen + viewed with isPremium=false")
    func onLoadFreeUser() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: ThemePickerFeature.State()) {
            ThemePickerFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)
        await store.receive(\.entitlementResolved, .notSubscribed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.themePicker),
            .track(.init(
                id: .themePickerViewed,
                properties: [.isPremium: .bool(false)]
            )),
        ])
    }

    @Test("onLoad → premium user resolves to .lifetime; viewed event still records pre-base isPremium=false")
    func onLoadPremiumUser() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: ThemePickerFeature.State()) {
            ThemePickerFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .lifetime)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)
        await store.receive(\.entitlementResolved, .lifetime) {
            $0.entitlement = .lifetime
        }

        await store.finish()
        let recorded = await recorder.commands
        // viewed fires from .onLoad reading pre-base state — entitlement is still
        // the initial .notSubscribed at fire time. The premium upgrade arrives
        // via .entitlementResolved on the next reducer pass.
        #expect(recorded == [
            .screen(.themePicker),
            .track(.init(
                id: .themePickerViewed,
                properties: [.isPremium: .bool(false)]
            )),
        ])
    }

    // MARK: - themeTapped: free theme always selectable

    @Test("themeTapped(.freshwater) selects regardless of entitlement; tracks selected with isPremium=false")
    func themeTappedFreshwaterAsFreeUserSelects() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: ThemePickerFeature.State()) {
            ThemePickerFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.themeTapped(.freshwater)) {
            $0.selectedTheme = .freshwater
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerSelected,
                properties: [
                    .theme:     .string("freshwater"),
                    .isPremium: .bool(false),
                ]
            )),
        ])
    }

    // MARK: - themeTapped: premium theme — locked path for free users

    @Test("themeTapped(.tropicalReef) when free → no selection, delegate(.subscribePromptTapped); tracks locked")
    func themeTappedTropicalReefWhenFreeEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: ThemePickerFeature.State()) {
            ThemePickerFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.themeTapped(.tropicalReef))
        await store.receive(\.delegate.subscribePromptTapped, .tropicalReef)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerLocked,
                properties: [.theme: .string("tropical_reef")]
            )),
        ])
    }

    @Test("themeTapped(.deepSea) when free → no selection, delegate(.subscribePromptTapped); tracks locked")
    func themeTappedDeepSeaWhenFreeEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: ThemePickerFeature.State()) {
            ThemePickerFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.themeTapped(.deepSea))
        await store.receive(\.delegate.subscribePromptTapped, .deepSea)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerLocked,
                properties: [.theme: .string("deep_sea")]
            )),
        ])
    }

    // MARK: - themeTapped: premium theme — unlocked for premium users

    @Test("themeTapped(.tropicalReef) when premium selects; tracks selected with isPremium=true")
    func themeTappedTropicalReefWhenPremiumSelects() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ThemePickerFeature.State()
        initial.entitlement = .lifetime
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.themeTapped(.tropicalReef)) {
            $0.selectedTheme = .tropicalReef
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerSelected,
                properties: [
                    .theme:     .string("tropical_reef"),
                    .isPremium: .bool(true),
                ]
            )),
        ])
    }

    @Test("themeTapped(.deepSea) when premium selects; tracks selected with isPremium=true")
    func themeTappedDeepSeaWhenPremiumSelects() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ThemePickerFeature.State()
        initial.entitlement = .lifetime
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.themeTapped(.deepSea)) {
            $0.selectedTheme = .deepSea
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerSelected,
                properties: [
                    .theme:     .string("deep_sea"),
                    .isPremium: .bool(true),
                ]
            )),
        ])
    }

    // MARK: - Re-tapping switches selection without delegate

    @Test("re-tapping a different free-eligible theme replaces selection; tracks selected each time")
    func reTappingSwitchesSelection() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ThemePickerFeature.State()
        initial.selectedTheme = .freshwater
        initial.entitlement = .lifetime
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.themeTapped(.deepSea)) {
            $0.selectedTheme = .deepSea
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerSelected,
                properties: [
                    .theme:     .string("deep_sea"),
                    .isPremium: .bool(true),
                ]
            )),
        ])
    }

    // MARK: - continueTapped

    @Test("continueTapped with selection emits delegate(.themeSelected); tracks continued")
    func continueTappedWithSelectionEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ThemePickerFeature.State()
        initial.selectedTheme = .freshwater
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.receive(\.delegate.themeSelected, .freshwater)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .themePickerContinued,
                properties: [.theme: .string("freshwater")]
            )),
        ])
    }

    @Test("continueTapped with no selection is a no-op; does not track")
    func continueTappedWithoutSelectionIsNoop() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: ThemePickerFeature.State()) {
            ThemePickerFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - closeTapped

    @Test("closeTapped emits delegate(.dismissed); tracks dismissed")
    func closeTappedEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: ThemePickerFeature.State()) {
            ThemePickerFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .themePickerDismissed)),
        ])
    }

    // MARK: - Bindings

    @Test("setting selectedTheme binding to nil clears it; does not track")
    func bindingClearsSelection() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = ThemePickerFeature.State()
        initial.selectedTheme = .freshwater
        let store = TestStore(initialState: initial) {
            ThemePickerFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.binding(.set(\.selectedTheme, nil))) {
            $0.selectedTheme = nil
        }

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
