#if canImport(Testing)
import AppDependencies
import ComposableArchitecture
import Dependencies
import Foundation
import Models
import Testing

@testable import Onboarding

@MainActor
@Suite("OnboardingFeature")
struct OnboardingFeatureTests {

    // MARK: - Linear advancement (screens 1-4)

    @Test("nextTapped advances concept → surface → depth → healthKit, then stops if invoked further on healthKit")
    func nextTappedAdvancesPitchScreens() async {
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        }
        store.exhaustivity = .off

        #expect(store.state.currentStep == .concept)

        await store.send(.nextTapped)
        #expect(store.state.currentStep == .surface)

        await store.send(.nextTapped)
        #expect(store.state.currentStep == .depth)

        await store.send(.nextTapped)
        #expect(store.state.currentStep == .healthKit)

        // nextTapped on healthKit is a no-op — that screen uses Connect/Skip, not Next.
        await store.send(.nextTapped)
        #expect(store.state.currentStep == .healthKit)
    }

    // MARK: - HealthKit screen

    @Test("connectHealthTapped → granted: marks connected, advances to notifications")
    func connectHealthGrantedAdvances() async {
        let store = TestStore(initialState: stateOn(.healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(true))
        }
        store.exhaustivity = .off

        await store.send(.connectHealthTapped)
        #expect(store.state.isPermissionRequestInFlight == true)

        await store.receive(\.healthAuthResponse.success)
        #expect(store.state.isPermissionRequestInFlight == false)
        #expect(store.state.isHealthKitConnected == true)
        #expect(store.state.currentStep == .notifications)
    }

    @Test("connectHealthTapped → declined (granted=false): still advances, connected stays false")
    func connectHealthDeclinedStillAdvances() async {
        let store = TestStore(initialState: stateOn(.healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(false))
        }
        store.exhaustivity = .off

        await store.send(.connectHealthTapped)
        await store.receive(\.healthAuthResponse.success)

        #expect(store.state.isHealthKitConnected == false)
        #expect(store.state.currentStep == .notifications)
    }

    @Test("connectHealthTapped → failure: surfaces error, does NOT advance")
    func connectHealthFailureSurfacesError() async {
        let store = TestStore(initialState: stateOn(.healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .failure(StubError.boom))
        }
        store.exhaustivity = .off

        await store.send(.connectHealthTapped)
        await store.receive(\.healthAuthResponse.failure)

        #expect(store.state.isPermissionRequestInFlight == false)
        #expect(store.state.presentedErrorMessage != nil)
        #expect(store.state.currentStep == .healthKit)
    }

    @Test("skipTapped on healthKit: advances without calling the service")
    func skipFromHealthKitDoesNotCallService() async {
        let store = TestStore(initialState: stateOn(.healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
        }
        store.exhaustivity = .off

        await store.send(.skipTapped)
        #expect(store.state.currentStep == .notifications)
        #expect(store.state.isHealthKitConnected == false)
    }

    @Test("errorDismissed clears the error message")
    func errorDismissedClearsMessage() async {
        var initial = stateOn(.healthKit)
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .failure(StubError.boom))
        }
        store.exhaustivity = .off

        await store.send(.connectHealthTapped)
        await store.receive(\.healthAuthResponse.failure)
        #expect(store.state.presentedErrorMessage != nil)

        await store.send(.errorDismissed)
        #expect(store.state.presentedErrorMessage == nil)
        _ = initial
    }

    // MARK: - Notifications screen → completion delegate

    @Test("allowNotificationsTapped → granted: emits delegate(.completed) carrying quiet hours")
    func allowNotificationsGrantedCompletesWithQuietHours() async {
        let initial = stateOn(.notifications)
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(result: .success(true))
        }
        store.exhaustivity = .off

        let expectedWindow = QuietHoursWindow(
            start: initial.quietHoursStartDate,
            end: initial.quietHoursEndDate
        )

        await store.send(.allowNotificationsTapped)
        await store.receive(\.notificationsAuthResponse.success)
        await store.receive(\.delegate.completed) { result in
            #expect(result.healthKitGranted == false)
            #expect(result.notificationsGranted == true)
            #expect(result.quietHours == expectedWindow)
        }

        #expect(store.state.areNotificationsAllowed == true)
    }

    @Test("skipTapped on notifications: emits delegate(.completed) with both grants false")
    func skipFromNotificationsCompletesWithoutPermissions() async {
        let initial = stateOn(.notifications)
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
        }
        store.exhaustivity = .off

        await store.send(.skipTapped)
        await store.receive(\.delegate.completed) { result in
            #expect(result.healthKitGranted == false)
            #expect(result.notificationsGranted == false)
        }
    }

    @Test("allowNotificationsTapped → failure: surfaces error, no completion fires")
    func allowNotificationsFailureSurfacesError() async {
        let store = TestStore(initialState: stateOn(.notifications)) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = StubNotificationsService(result: .failure(StubError.boom))
        }
        store.exhaustivity = .off

        await store.send(.allowNotificationsTapped)
        await store.receive(\.notificationsAuthResponse.failure)

        #expect(store.state.presentedErrorMessage != nil)
        #expect(store.state.currentStep == .notifications)
    }

    // MARK: - End-to-end happy path

    @Test("full happy-path: 5 screens with permissions granted ends in delegate(.completed) with both flags true")
    func fullHappyPathCompletes() async {
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(true))
            $0.notificationsService = StubNotificationsService(result: .success(true))
        }
        store.exhaustivity = .off

        await store.send(.nextTapped)            // concept → surface
        await store.send(.nextTapped)            // surface → depth
        await store.send(.nextTapped)            // depth → healthKit
        await store.send(.connectHealthTapped)
        await store.receive(\.healthAuthResponse.success)
        await store.send(.allowNotificationsTapped)
        await store.receive(\.notificationsAuthResponse.success)
        await store.receive(\.delegate.completed) { result in
            #expect(result.healthKitGranted == true)
            #expect(result.notificationsGranted == true)
        }
    }

    // MARK: - Helpers

    private func stateOn(_ step: OnboardingFeature.Step) -> OnboardingFeature.State {
        OnboardingFeature.State(startingOn: step)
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
#endif
