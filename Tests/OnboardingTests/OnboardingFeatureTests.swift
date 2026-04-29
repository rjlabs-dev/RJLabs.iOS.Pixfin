import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import SharedUI
import Testing

@testable import Onboarding

@MainActor
struct OnboardingFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - Linear advancement (screens 1-4)

    @Test("nextTapped advances concept → surface → depth → healthKit, then stops if invoked further on healthKit")
    func nextTappedAdvancesPitchScreens() async {
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        }

        await store.send(.nextTapped) { $0.step = .surface }
        await store.send(.nextTapped) { $0.step = .depth }
        await store.send(.nextTapped) { $0.step = .healthKit }

        // nextTapped on healthKit is a no-op — that screen uses Connect/Skip, not Next.
        await store.send(.nextTapped)
    }

    // MARK: - HealthKit screen

    @Test("connectHealthTapped → granted: marks connected, advances to notifications")
    func connectHealthGrantedAdvances() async {
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(true))
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.healthKitConnected = true
            $0.step = .notifications
        }
    }

    @Test("connectHealthTapped → declined (granted=false): still advances, connected stays false")
    func connectHealthDeclinedStillAdvances() async {
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(false))
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.step = .notifications
        }
    }

    @Test("connectHealthTapped → failure: surfaces error alert, does NOT advance")
    func connectHealthFailureSurfacesError() async {
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .failure(StubError.boom))
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.failure) {
            $0.isRequestingPermission = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedAlert(message: OnboardingFeature.healthKitErrorMessage)
        }
    }

    @Test("skipTapped on healthKit: advances without calling the service")
    func skipFromHealthKitDoesNotCallService() async {
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
        }

        await store.send(.skipTapped) {
            $0.step = .notifications
        }
    }

    @Test("OK on the error alert dismisses it")
    func errorAlertOKDismisses() async {
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .failure(StubError.boom))
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.failure) {
            $0.isRequestingPermission = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedAlert(message: OnboardingFeature.healthKitErrorMessage)
        }
        await store.send(.errorAlert(.alert(.presented(.ok)))) {
            $0.errorAlert.alert = nil
        }
    }

    // MARK: - Notifications screen → completion delegate

    @Test("allowNotificationsTapped → granted: emits delegate(.completed) carrying quiet hours")
    func allowNotificationsGrantedCompletesWithQuietHours() async {
        let initial = OnboardingFeature.State(startingOn: .notifications)
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(result: .success(true))
        }

        let expectedResult = OnboardingFeature.OnboardingResult(
            healthKitGranted: false,
            notificationsGranted: true,
            quietHours: QuietHoursWindow(
                start: initial.quietHoursStart,
                end: initial.quietHoursEnd
            )
        )

        await store.send(.allowNotificationsTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.notificationsAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.notificationsAllowed = true
        }
        await store.receive(\.delegate.completed, expectedResult)
    }

    @Test("skipTapped on notifications: emits delegate(.completed) with both grants false")
    func skipFromNotificationsCompletesWithoutPermissions() async {
        let initial = OnboardingFeature.State(startingOn: .notifications)
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
        }

        let expectedResult = OnboardingFeature.OnboardingResult(
            healthKitGranted: false,
            notificationsGranted: false,
            quietHours: QuietHoursWindow(
                start: initial.quietHoursStart,
                end: initial.quietHoursEnd
            )
        )

        await store.send(.skipTapped)
        await store.receive(\.delegate.completed, expectedResult)
    }

    @Test("allowNotificationsTapped → failure: surfaces error alert, no completion fires")
    func allowNotificationsFailureSurfacesError() async {
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .notifications)) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(result: .failure(StubError.boom))
        }

        await store.send(.allowNotificationsTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.notificationsAuthResponse.failure) {
            $0.isRequestingPermission = false
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedAlert(message: OnboardingFeature.notificationsErrorMessage)
        }
    }

    // MARK: - End-to-end happy path

    @Test("full happy-path: 5 screens with permissions granted ends in delegate(.completed) with both flags true")
    func fullHappyPathCompletes() async {
        let initial = OnboardingFeature.State()
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(true))
            $0.notificationsService = StubNotificationsService(result: .success(true))
        }

        let expectedResult = OnboardingFeature.OnboardingResult(
            healthKitGranted: true,
            notificationsGranted: true,
            quietHours: QuietHoursWindow(
                start: initial.quietHoursStart,
                end: initial.quietHoursEnd
            )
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
    }
}

// MARK: - Helpers

@MainActor
private func expectedAlert(message: String) -> AlertState<ErrorAlert.Action.Alert> {
    AlertState {
        TextState(OnboardingFeature.errorTitle)
    } actions: {
        ButtonState(role: .cancel, action: .ok) {
            TextState(ErrorAlert.okTitle)
        }
    } message: {
        TextState(message)
    }
}

// MARK: - Stub services

private enum StubError: Error { case boom }

private struct StubHealthKitService: HealthKitService {
    let result: Result<Bool, StubError>
    func requestAuthorization() async throws -> Bool {
        switch result {
        case .success(let granted): return granted
        case .failure(let error):   throw error
        }
    }
    func isAuthorized() async -> Bool { false }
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
}

private struct UnimplementedHealthKitService: HealthKitService {
    func requestAuthorization() async throws -> Bool {
        Issue.record("HealthKitService.requestAuthorization should not be called in this test")
        return false
    }
    func isAuthorized() async -> Bool { false }
}

private struct UnimplementedNotificationsService: NotificationsService {
    func requestAuthorization() async throws -> Bool {
        Issue.record("NotificationsService.requestAuthorization should not be called in this test")
        return false
    }
    func isAuthorized() async -> Bool { false }
}
