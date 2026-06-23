import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import Testing

@testable import Onboarding

// Each test wires a `RecordingAnalyticsProvider` into a real
// `AnalyticsServiceImpl` so the `.analytics { ... }` modifier on
// `OnboardingFeature` actually drives the recorder. `await store.finish()`
// before reading `recorder.commands` ensures the modifier's fire-and-forget
// `.run { await analyticsService.send(...) }` effect has completed.
//
// Asserting analytics inline with state means a feature change that drops or
// renames a tracking event surfaces in the test that exercises the action,
// not in a separate analytics-only suite.

@MainActor
struct OnboardingFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - Linear advancement (screens 1-4)

    @Test("nextTapped advances concept → surface → depth → healthKit, then stops if invoked further on healthKit; tracks one event per tap with the originating step")
    func nextTappedAdvancesPitchScreens() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped) { $0.step = .surface }
        await store.send(.nextTapped) { $0.step = .depth }
        await store.send(.nextTapped) { $0.step = .healthKit }

        // nextTapped on healthKit is a no-op — that screen uses Connect/Skip, not Next.
        // The analytics event still fires (mapping is unconditional on .nextTapped).
        await store.send(.nextTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("concept")])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("surface")])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("depth")])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("health_kit")])),
        ])
    }

    // MARK: - HealthKit screen

    @Test("connectHealthTapped → steps readable: marks connected, advances to notifications; tracks prompted then resolved(true)")
    func connectHealthGrantedAdvances() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            // Sheet completes (result) AND steps are readable (cumulativeSteps>0)
            // → healthKitConnected = true. Water-write stays false in the stub,
            // proving it's no longer the connection signal.
            $0.healthKitService = StubHealthKitService(result: .success(true), cumulativeStepsValue: 5_000)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.healthKitConnected = true
            $0.step = .notifications
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitPrompted)),
            .track(.init(id: .onboardingHealthKitResolved, properties: [.granted: .bool(true)])),
        ])
    }

    @Test("connectHealthTapped → declined (granted=false): still advances, connected stays false; tracks prompted then resolved(false)")
    func connectHealthDeclinedStillAdvances() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(false))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.step = .notifications
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitPrompted)),
            .track(.init(id: .onboardingHealthKitResolved, properties: [.granted: .bool(false)])),
        ])
    }

    @Test("connectHealthTapped → failure: surfaces error alert, does NOT advance; tracks prompted then failed (no resolved)")
    func connectHealthFailureSurfacesError() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .failure(StubError.boom))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.failure) {
            $0.isRequestingPermission = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(title: OnboardingFeature.errorTitle, message: OnboardingFeature.healthKitErrorMessage)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitPrompted)),
            .track(.init(id: .onboardingHealthKitFailed)),
        ])
    }

    @Test("skipTapped on healthKit: advances without calling the service; tracks onboarding_health_kit_skipped")
    func skipFromHealthKitDoesNotCallService() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.skipTapped) {
            $0.step = .notifications
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .onboardingHealthKitSkipped))])
    }

    @Test("OK on the error alert dismisses it; alert dismissal itself emits no extra analytics")
    func errorAlertOKDismisses() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .failure(StubError.boom))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.failure) {
            $0.isRequestingPermission = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(title: OnboardingFeature.errorTitle, message: OnboardingFeature.healthKitErrorMessage)
        }
        await store.send(.errorAlert(.alert(.presented(.ok)))) {
            $0.errorAlert.alert = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitPrompted)),
            .track(.init(id: .onboardingHealthKitFailed)),
        ])
    }

    // MARK: - Notifications screen → completion delegate

    @Test("allowNotificationsTapped → granted: emits delegate(.completed) with notificationsGranted true; tracks prompted, resolved(true), completed")
    func allowNotificationsGrantedCompletes() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .notifications)) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(result: .success(true))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let expectedResult = OnboardingFeature.OnboardingResult(
            healthKitGranted: false,
            notificationsGranted: true
        )

        await store.send(.allowNotificationsTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.notificationsAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.notificationsAllowed = true
        }
        await store.receive(\.delegate.completed, expectedResult)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingNotificationsPrompted)),
            .track(.init(id: .onboardingNotificationsResolved, properties: [.granted: .bool(true)])),
            .track(.init(
                id: .onboardingCompleted,
                properties: [
                    .healthKitGranted:     .bool(false),
                    .notificationsGranted: .bool(true),
                ]
            )),
        ])
    }

    @Test("skipTapped on notifications: emits delegate(.completed) with both grants false; tracks notifications_skipped then completed")
    func skipFromNotificationsCompletesWithoutPermissions() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .notifications)) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let expectedResult = OnboardingFeature.OnboardingResult(
            healthKitGranted: false,
            notificationsGranted: false
        )

        await store.send(.skipTapped)
        await store.receive(\.delegate.completed, expectedResult)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingNotificationsSkipped)),
            .track(.init(
                id: .onboardingCompleted,
                properties: [
                    .healthKitGranted:     .bool(false),
                    .notificationsGranted: .bool(false),
                ]
            )),
        ])
    }

    @Test("allowNotificationsTapped → failure: surfaces error alert, no completion fires; tracks prompted then failed")
    func allowNotificationsFailureSurfacesError() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .notifications)) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(result: .failure(StubError.boom))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.allowNotificationsTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.notificationsAuthResponse.failure) {
            $0.isRequestingPermission = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(title: OnboardingFeature.errorTitle, message: OnboardingFeature.notificationsErrorMessage)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingNotificationsPrompted)),
            .track(.init(id: .onboardingNotificationsFailed)),
        ])
    }

    // MARK: - View lifecycle

    @Test("onLoad emits screen(.onboarding) and nothing else")
    func onLoadTracksScreen() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.screen(.onboarding)])
    }

    // MARK: - End-to-end happy path

    @Test("full happy-path: 5 screens with permissions granted ends in delegate(.completed) with both flags true; tracks the full event sequence")
    func fullHappyPathCompletes() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(true), cumulativeStepsValue: 5_000)
            $0.notificationsService = StubNotificationsService(result: .success(true))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let expectedResult = OnboardingFeature.OnboardingResult(
            healthKitGranted: true,
            notificationsGranted: true
        )

        await store.send(.nextTapped) { $0.step = .surface }
        await store.send(.nextTapped) { $0.step = .depth }
        await store.send(.nextTapped) { $0.step = .healthKit }
        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.healthKitConnected = true
            $0.step = .notifications
        }
        await store.send(.allowNotificationsTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.notificationsAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.notificationsAllowed = true
        }
        await store.receive(\.delegate.completed, expectedResult)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("concept")])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("surface")])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("depth")])),
            .track(.init(id: .onboardingHealthKitPrompted)),
            .track(.init(id: .onboardingHealthKitResolved, properties: [.granted: .bool(true)])),
            .track(.init(id: .onboardingNotificationsPrompted)),
            .track(.init(id: .onboardingNotificationsResolved, properties: [.granted: .bool(true)])),
            .track(.init(
                id: .onboardingCompleted,
                properties: [
                    .healthKitGranted:     .bool(true),
                    .notificationsGranted: .bool(true),
                ]
            )),
        ])
    }

    // MARK: - Close (replay-only)

    @Test("showsCloseButton defaults to false (first-launch gate); opt-in for the Settings replay")
    func showsCloseButtonDefaultsOff() {
        #expect(OnboardingFeature.State().showsCloseButton == false)
        #expect(OnboardingFeature.State(showsCloseButton: true).showsCloseButton == true)
    }

    @Test("closeTapped → delegate(.dismissed); not tracked")
    func closeTappedEmitsDismissed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(showsCloseButton: true)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }
}

// MARK: - Stub services

private struct StubHealthKitService: HealthKitService {
    let result: Result<Bool, StubError>
    /// Drives `hasReadableSteps()` — the onboarding "connected" signal post-fix.
    /// `requestAuthorization()`'s return is no longer the connection signal (it
    /// only presents the sheet / may throw), so a positive value here is what
    /// makes `healthKitConnected` true.
    var cumulativeStepsValue: Int = 0
    func requestAuthorization() async throws -> Bool {
        switch result {
        case .success(let granted): return granted
        case .failure(let error):   throw error
        }
    }
    func isWaterWriteAuthorized() async -> Bool { false }
    func cumulativeSteps(since startDate: Date) async throws -> Int { cumulativeStepsValue }
    func writeWater(on date: Date) async throws {}
    func dailySteps(from: Date, to: Date) async throws -> [DayCount] { [] }
    func monthlyAverageSteps(from: Date, to: Date) async throws -> [MonthAverage] { [] }
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { _ in } }
}

private struct StubNotificationsService: NotificationsService {
    let result: Result<Bool, StubError>
    func requestAuthorization() async throws -> Bool {
        switch result {
        case .success(let granted): return granted
        case .failure(let error):   throw error
        }
    }
    func isAuthorized() async -> Bool { false }
    func scheduleReminders(
        _ reminders: [HydrationReminder],
        title: String,
        body: String
    ) async throws {}
    func cancelAllReminders() async {}
    func scheduleMilestone(title: String, body: String, after delay: TimeInterval) async throws {}
}

