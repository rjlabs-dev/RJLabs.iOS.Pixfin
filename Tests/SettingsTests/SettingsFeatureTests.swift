import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Onboarding
import Paywall
import Sharing
import Testing
import ThemePicker

@testable import Settings

@MainActor
struct SettingsFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - onLoad

    @Test("onLoad → free user, both perms off resolves status; tracks screen + viewed with isPremium=false")
    func onLoadFreeUserNoPerms() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.healthKitService = StubHealthKitService(authorized: false)
            $0.notificationsService = StubNotificationsService(authorized: false)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)
        await store.receive(\.statusResolved)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .screen(.settings),
            .track(.init(
                id: .settingsViewed,
                properties: [.isPremium: .bool(false)]
            )),
        ])
    }

    @Test("onLoad → premium user, both perms on resolves status; viewed records pre-base isPremium=false")
    func onLoadPremiumUserAllPerms() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .lifetime)
            $0.healthKitService = StubHealthKitService(authorized: true)
            $0.notificationsService = StubNotificationsService(authorized: true)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)
        await store.receive(\.statusResolved) {
            $0.entitlement = .lifetime
            $0.healthKitAuthorized = true
            $0.notificationsAuthorized = true
        }

        await store.finish()
        let recorded = await recorder.commands
        // viewed fires from .onLoad reading pre-base state — entitlement is still
        // .notSubscribed at fire time. The premium status arrives via .statusResolved
        // on the next reducer pass.
        #expect(recorded == [
            .screen(.settings),
            .track(.init(
                id: .settingsViewed,
                properties: [.isPremium: .bool(false)]
            )),
        ])
    }

    // MARK: - Subscription row

    @Test("subscriptionRowTapped presents Paywall sheet; tracks tap")
    func subscriptionRowTappedPresentsPaywall() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.subscriptionRowTapped) {
            $0.paywall = PaywallFeature.State()
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsSubscriptionTapped))])
    }

    @Test("paywall delegate(.subscribed) updates entitlement and dismisses sheet")
    func paywallSubscribedUpdatesEntitlement() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State()
        initial.paywall = PaywallFeature.State()
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.paywall(.presented(.delegate(.subscribed(.lifetime))))) {
            $0.entitlement = .lifetime
            $0.paywall = nil
        }

        await store.finish()
    }

    @Test("paywall delegate(.dismissed) clears the sheet")
    func paywallDismissedClearsSheet() async {
        var initial = SettingsFeature.State()
        initial.paywall = PaywallFeature.State()
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.paywall(.presented(.delegate(.dismissed)))) {
            $0.paywall = nil
        }
    }

    // MARK: - Restore Purchases

    @Test("restoreTapped → success premium clears flag, sets entitlement; tracks succeeded")
    func restoreTappedSuccessPremium() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .lifetime)
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        await store.receive(\.restoreComplete) {
            $0.isRestoring = false
            $0.entitlement = .lifetime
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .settingsRestoreTapped)),
            .track(.init(id: .settingsRestoreSucceeded)),
        ])
    }

    @Test("restoreTapped → success free sets restoreMessage; tracks empty")
    func restoreTappedSuccessFree() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        await store.receive(\.restoreComplete) {
            $0.isRestoring = false
            $0.restoreMessage = SettingsFeature.restoreEmptyMessage
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .settingsRestoreTapped)),
            .track(.init(id: .settingsRestoreEmpty)),
        ])
    }

    @Test("restoreTapped → failure sets failure message; tracks failed")
    func restoreTappedFailure() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = ThrowingRestoreSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        await store.receive(\.restoreComplete) {
            $0.isRestoring = false
            $0.restoreMessage = SettingsFeature.restoreFailedMessage
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .settingsRestoreTapped)),
            .track(.init(id: .settingsRestoreFailed)),
        ])
    }

    @Test("restoreTapped while already restoring is a no-op; does not re-track")
    func restoreTappedWhileBusyIsNoop() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = SettingsFeature.State()
        initial.isRestoring = true
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Permission row deep-links

    @Test("healthKitRowTapped opens x-apple-health://; tracks with granted=false")
    func healthKitRowTappedOpensHealthApp() async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.healthKitRowTapped)

        await store.finish()
        #expect(captured.value == [URL(string: "x-apple-health://")!])
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .settingsHealthKitTapped,
                properties: [.granted: .bool(false)]
            )),
        ])
    }

    @Test("notificationsRowTapped opens system Settings URL; tracks with granted state")
    func notificationsRowTappedOpensSystemSettings() async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        var initial = SettingsFeature.State()
        initial.notificationsAuthorized = true
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.notificationsRowTapped)

        await store.finish()
        #expect(captured.value == [URL(string: SettingsFeature.systemSettingsURLString)!])
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .settingsNotificationsTapped,
                properties: [.granted: .bool(true)]
            )),
        ])
    }

    // MARK: - Theme picker row + delegates

    @Test("themePickerRowTapped presents picker with current preferredTheme; tracks tap")
    func themePickerRowTappedPresentsPicker() async {
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
        } operation: {
            let recorder = RecordingAnalyticsProvider()
            let store = TestStore(initialState: SettingsFeature.State()) {
                SettingsFeature()
            } withDependencies: {
                $0.subscriptionService = UnimplementedSubscriptionService()
                $0.healthKitService = UnimplementedHealthKitService()
                $0.notificationsService = UnimplementedNotificationsService()
                $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            }
            store.exhaustivity = .off(showSkippedAssertions: false)

            await store.send(.themePickerRowTapped) {
                $0.themePicker = ThemePickerFeature.State(selectedTheme: nil)
            }

            await store.finish()
            let recorded = await recorder.commands
            #expect(recorded == [.track(.init(id: .settingsThemePickerTapped))])
        }
    }

    @Test("themePicker delegate(.themeSelected) writes preferredTheme and dismisses")
    func themePickerThemeSelectedWritesPreferredTheme() async {
        await withDependencies {
            $0.defaultAppStorage = UserDefaults(suiteName: Self.uniqueSuite())!
        } operation: {
            var initial = SettingsFeature.State()
            initial.themePicker = ThemePickerFeature.State()
            let store = TestStore(initialState: initial) {
                SettingsFeature()
            } withDependencies: {
                $0.subscriptionService = UnimplementedSubscriptionService()
                $0.healthKitService = UnimplementedHealthKitService()
                $0.notificationsService = UnimplementedNotificationsService()
                $0.analyticsService = InertAnalyticsService()
            }
            store.exhaustivity = .off(showSkippedAssertions: false)

            await store.send(.themePicker(.presented(.delegate(.themeSelected(.tropicalReef))))) {
                $0.$preferredTheme.withLock { $0 = .tropicalReef }
                $0.themePicker = nil
            }
        }
    }

    @Test("themePicker delegate(.subscribePromptTapped) dismisses picker AND presents paywall")
    func themePickerSubscribePromptDismissesPickerAndPresentsPaywall() async {
        var initial = SettingsFeature.State()
        initial.themePicker = ThemePickerFeature.State()
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.themePicker(.presented(.delegate(.subscribePromptTapped(.deepSea))))) {
            $0.themePicker = nil
            $0.paywall = PaywallFeature.State()
        }
    }

    @Test("themePicker delegate(.dismissed) dismisses picker only")
    func themePickerDismissedDismissesOnly() async {
        var initial = SettingsFeature.State()
        initial.themePicker = ThemePickerFeature.State()
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.themePicker(.presented(.delegate(.dismissed)))) {
            $0.themePicker = nil
        }
    }

    // MARK: - Widget guide

    @Test("widgetGuideRowTapped flips widgetGuidePresented; tracks tap")
    func widgetGuideRowTappedFlipsBinding() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.widgetGuideRowTapped) {
            $0.widgetGuidePresented = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsWidgetGuideTapped))])
    }

    // MARK: - Replay onboarding

    @Test("replayOnboardingRowTapped presents Onboarding sheet; tracks tap")
    func replayOnboardingRowTappedPresentsOnboarding() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.replayOnboardingRowTapped) {
            $0.onboarding = OnboardingFeature.State()
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsReplayOnboardingTapped))])
    }

    @Test("onboarding delegate(.completed) dismisses the sheet (does not flip hasSeenOnboarding)")
    func onboardingCompletedDismissesSheet() async {
        var initial = SettingsFeature.State()
        initial.onboarding = OnboardingFeature.State()
        let store = TestStore(initialState: initial) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = InertAnalyticsService()
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        let result = OnboardingFeature.OnboardingResult(
            healthKitGranted: true,
            notificationsGranted: false
        )
        await store.send(.onboarding(.presented(.delegate(.completed(result))))) {
            $0.onboarding = nil
        }
    }

    // MARK: - Legal links

    @Test("privacyTapped opens privacy URL; tracks tap")
    func privacyTappedOpensURL() async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.privacyTapped)

        await store.finish()
        #expect(captured.value == [URL(string: "https://example.com/privacy")!])
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsPrivacyTapped))])
    }

    @Test("termsTapped opens terms URL; tracks tap")
    func termsTappedOpensURL() async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        let store = TestStore(initialState: SettingsFeature.State()) {
            SettingsFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
        }

        await store.send(.termsTapped)

        await store.finish()
        #expect(captured.value == [URL(string: "https://example.com/terms")!])
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .settingsTermsTapped))])
    }
}

extension SettingsFeatureTests {

    /// Per-test UserDefaults suite name so persisted `@Shared(.preferredTheme)`
    /// state from one test can't leak into another.
    fileprivate static func uniqueSuite() -> String {
        "SettingsFeatureTests.\(UUID().uuidString)"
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

private struct ThrowingRestoreSubscriptionService: SubscriptionService {

    func currentEntitlement() async -> Entitlement { .notSubscribed }

    func refreshEntitlements() async throws -> Entitlement { .notSubscribed }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement { .notSubscribed }

    func restorePurchases() async throws -> Entitlement {
        throw StubError()
    }
}

private struct StubHealthKitService: HealthKitService {

    var authorized: Bool

    func requestAuthorization() async throws -> Bool { authorized }
    func isAuthorized() async -> Bool { authorized }
    func cumulativeSteps(since startDate: Date) async throws -> Int { 0 }
    func writeWater(amountML: Int, on date: Date) async throws {}
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { _ in } }
}

private struct StubNotificationsService: NotificationsService {

    var authorized: Bool

    func requestAuthorization() async throws -> Bool { authorized }
    func isAuthorized() async -> Bool { authorized }
    func scheduleReminders(_ reminders: [HydrationReminder], title: String, body: String) async throws {}
    func cancelAllReminders() async {}
}

private struct StubError: Error {}
