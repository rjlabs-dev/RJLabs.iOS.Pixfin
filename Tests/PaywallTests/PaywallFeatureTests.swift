import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Testing

@testable import Paywall

@MainActor
struct PaywallFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    private static let trialEntitlement = Entitlement(
        status: .trialActive(until: Date(timeIntervalSince1970: 1_800_000_000))
    )

    // MARK: - Plan selection

    @Test("planSelected switches the highlighted plan across recurring + lifetime")
    func planSelectedUpdatesState() async {
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
        }

        await store.send(.planSelected(.monthly))  { $0.selectedPlan = .monthly }
        await store.send(.planSelected(.lifetime)) { $0.selectedPlan = .lifetime }
        await store.send(.planSelected(.yearly))   { $0.selectedPlan = .yearly }
    }

    // MARK: - onLoad → entitlement resolution

    @Test("onLoad resolves the current entitlement and stores it")
    func onLoadResolvesEntitlement() async {
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
        }

        await store.send(.onLoad)
        await store.receive(\.entitlementResolved, .notSubscribed)
    }

    // MARK: - Subscribe flow

    @Test("subscribeTapped → success with premium entitlement: emits delegate(.subscribed)")
    func subscribeSuccessEmitsDelegate() async {
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .success(Self.trialEntitlement)
            )
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, Self.trialEntitlement)
    }

    @Test("subscribeTapped → success with non-premium entitlement: no delegate fires")
    func subscribeSuccessNonPremiumDoesNotFireDelegate() async {
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .success(.notSubscribed)
            )
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
        }
    }

    @Test("subscribeTapped → cancelled: shows cancellation message, no delegate")
    func subscribeCancelledShowsMessage() async {
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .failure(SubscriptionError.cancelled)
            )
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
            $0.errorMessage = PaywallFeature.purchaseCancelledMessage
        }
    }

    @Test("subscribeTapped → generic failure: shows purchase-failed message")
    func subscribeFailureShowsErrorMessage() async {
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .failure(StubError.boom)
            )
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
            $0.errorMessage = PaywallFeature.purchaseFailedMessage
        }
    }

    @Test("subscribeTapped is a no-op while another request is in flight")
    func subscribeIgnoredWhileLoading() async {
        var state = PaywallFeature.State()
        state.isLoading = true
        let store = TestStore(initialState: state) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
        }

        await store.send(.subscribeTapped)
    }

    @Test("subscribeTapped with lifetime selected: purchases lifetime, emits subscribed delegate")
    func subscribeLifetimeSucceeds() async {
        var state = PaywallFeature.State()
        state.selectedPlan = .lifetime
        let store = TestStore(initialState: state) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .success(.lifetime)
            )
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = .lifetime
        }
        await store.receive(\.delegate.subscribed, .lifetime)
    }

    // MARK: - Restore flow

    @Test("restoreTapped → premium entitlement: emits delegate(.subscribed)")
    func restoreWithActiveSubscription() async {
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                restore: .success(Self.trialEntitlement)
            )
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        await store.receive(\.restoreComplete.success) {
            $0.isRestoring = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, Self.trialEntitlement)
    }

    @Test("restoreTapped → non-premium: shows nothing-to-restore message")
    func restoreWithNothingShowsMessage() async {
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                restore: .success(.notSubscribed)
            )
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        await store.receive(\.restoreComplete.success) {
            $0.isRestoring = false
            $0.restoreMessage = PaywallFeature.restoreNothingToRestoreMessage
        }
    }

    @Test("restoreTapped → failure: shows restore-failed message")
    func restoreFailureShowsErrorMessage() async {
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                restore: .failure(StubError.boom)
            )
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        await store.receive(\.restoreComplete.failure) {
            $0.isRestoring = false
            $0.errorMessage = PaywallFeature.restoreFailedMessage
        }
    }

    // MARK: - Close

    @Test("closeTapped emits delegate(.dismissed)")
    func closeTappedEmitsDismissed() async {
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
        }

        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)
    }

    // MARK: - Feedback hygiene — error/restore messages clear on a new attempt

    @Test("subscribeTapped clears prior error and restore messages")
    func subscribeClearsPriorMessages() async {
        var state = PaywallFeature.State()
        state.errorMessage = "old error"
        state.restoreMessage = "old restore"
        let store = TestStore(initialState: state) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .success(Self.trialEntitlement)
            )
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
            $0.errorMessage = nil
            $0.restoreMessage = nil
        }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, Self.trialEntitlement)
    }
}

// MARK: - Stub services

private enum StubError: Error { case boom }

private struct StubSubscriptionService: SubscriptionService {

    var current: Entitlement = .notSubscribed
    var refresh: Result<Entitlement, Error> = .success(.notSubscribed)
    var purchase: Result<Entitlement, Error> = .success(.notSubscribed)
    var restore: Result<Entitlement, Error> = .success(.notSubscribed)

    func currentEntitlement() async -> Entitlement { current }

    func refreshEntitlements() async throws -> Entitlement {
        try refresh.get()
    }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try purchase.get()
    }

    func restorePurchases() async throws -> Entitlement {
        try restore.get()
    }
}

private struct UnimplementedSubscriptionService: SubscriptionService {

    func currentEntitlement() async -> Entitlement {
        Issue.record("SubscriptionService.currentEntitlement should not be called in this test")
        return .notSubscribed
    }

    func refreshEntitlements() async throws -> Entitlement {
        Issue.record("SubscriptionService.refreshEntitlements should not be called in this test")
        return .notSubscribed
    }

    func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        Issue.record("SubscriptionService.purchase should not be called in this test")
        return .notSubscribed
    }

    func restorePurchases() async throws -> Entitlement {
        Issue.record("SubscriptionService.restorePurchases should not be called in this test")
        return .notSubscribed
    }
}
