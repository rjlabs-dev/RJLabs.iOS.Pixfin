import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import SharedUI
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
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.planSelected(.monthly))  { $0.selectedPlan = .monthly }
        await store.send(.planSelected(.lifetime)) { $0.selectedPlan = .lifetime }
        await store.send(.planSelected(.yearly))   { $0.selectedPlan = .yearly }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallPlanSelected, properties: [.plan: .string("monthly")])),
            .track(.init(id: .paywallPlanSelected, properties: [.plan: .string("lifetime")])),
            .track(.init(id: .paywallPlanSelected, properties: [.plan: .string("yearly")])),
        ])
    }

    // MARK: - onLoad → entitlement resolution

    @Test("onLoad resolves the current entitlement and stores it")
    func onLoadResolvesEntitlement() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(current: .notSubscribed)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad)
        await store.receive(\.entitlementResolved, .notSubscribed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.screen(.paywall)])
    }

    // MARK: - Subscribe flow

    @Test("subscribeTapped → success with premium entitlement: emits delegate(.subscribed)")
    func subscribeSuccessEmitsDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, Self.trialEntitlement)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSubscribeTapped, properties: [.plan: .string("yearly")])),
            .track(.init(
                id: .paywallPurchaseSucceeded,
                properties: [.plan: .string("yearly"), .isPremium: .bool(true)]
            )),
        ])
    }

    @Test("subscribeTapped → success with non-premium entitlement: no delegate fires")
    func subscribeSuccessNonPremiumDoesNotFireDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .success(.notSubscribed)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSubscribeTapped, properties: [.plan: .string("yearly")])),
            .track(.init(
                id: .paywallPurchaseSucceeded,
                properties: [.plan: .string("yearly"), .isPremium: .bool(false)]
            )),
        ])
    }

    @Test("subscribeTapped → cancelled: shows cancellation message, no delegate")
    func subscribeCancelledShowsMessage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .failure(SubscriptionError.cancelled)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
            $0.errorMessage = PaywallFeature.purchaseCancelledMessage
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSubscribeTapped, properties: [.plan: .string("yearly")])),
            .track(.init(id: .paywallPurchaseCancelled, properties: [.plan: .string("yearly")])),
        ])
    }

    @Test("subscribeTapped → generic failure: shows purchase-failed message")
    func subscribeFailureShowsErrorMessage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .failure(StubError.boom)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
            $0.errorMessage = PaywallFeature.purchaseFailedMessage
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSubscribeTapped, properties: [.plan: .string("yearly")])),
            .track(.init(id: .paywallPurchaseFailed, properties: [.plan: .string("yearly")])),
        ])
    }

    @Test("subscribeTapped → pending (Ask to Buy / deferred): shows the pending message, NOT an error; tracks pending, NOT failed, no delegate")
    func subscribePendingShowsPendingMessage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .failure(SubscriptionError.pending)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        // Deferred ≠ failed: the informational `pendingMessage` is set and
        // `errorMessage` stays nil, so the view shows the calm secondary copy
        // rather than the red error treatment. No `.subscribed` delegate —
        // the approval lands later through the service's updates listener.
        await store.receive(\.purchaseComplete.failure) {
            $0.isLoading = false
            $0.pendingMessage = PaywallFeature.purchasePendingMessage
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSubscribeTapped, properties: [.plan: .string("yearly")])),
            .track(.init(id: .paywallPurchasePending, properties: [.plan: .string("yearly")])),
        ])
    }

    @Test("subscribeTapped is a no-op while another request is in flight")
    func subscribeIgnoredWhileLoading() async {
        let recorder = RecordingAnalyticsProvider()
        var state = PaywallFeature.State()
        state.isLoading = true
        let store = TestStore(initialState: state) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped)

        await store.finish()
        let recorded = await recorder.commands
        // No-op'd taps are not tracked — guarded on pre-base isLoading/isRestoring.
        #expect(recorded == [])
    }

    @Test("subscribeTapped with lifetime selected: purchases lifetime, emits subscribed delegate")
    func subscribeLifetimeSucceeds() async {
        let recorder = RecordingAnalyticsProvider()
        var state = PaywallFeature.State()
        state.selectedPlan = .lifetime
        let store = TestStore(initialState: state) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .success(.lifetime)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
        }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = .lifetime
        }
        await store.receive(\.delegate.subscribed, .lifetime)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSubscribeTapped, properties: [.plan: .string("lifetime")])),
            .track(.init(
                id: .paywallPurchaseSucceeded,
                properties: [.plan: .string("lifetime"), .isPremium: .bool(true)]
            )),
        ])
    }

    // MARK: - Restore flow

    @Test("restoreTapped → premium entitlement: emits delegate(.subscribed)")
    func restoreWithActiveSubscription() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                restore: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        await store.receive(\.restoreComplete.success) {
            $0.isRestoring = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, Self.trialEntitlement)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRestoreTapped)),
            .track(.init(id: .paywallRestoreSucceeded)),
        ])
    }

    @Test("restoreTapped → non-premium: shows nothing-to-restore message")
    func restoreWithNothingShowsMessage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                restore: .success(.notSubscribed)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        await store.receive(\.restoreComplete.success) {
            $0.isRestoring = false
            $0.restoreMessage = PaywallFeature.restoreNothingToRestoreMessage
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRestoreTapped)),
            .track(.init(id: .paywallRestoreEmpty)),
        ])
    }

    @Test("restoreTapped → failure: shows restore-failed message")
    func restoreFailureShowsErrorMessage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                restore: .failure(StubError.boom)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoreTapped) {
            $0.isRestoring = true
        }
        await store.receive(\.restoreComplete.failure) {
            $0.isRestoring = false
            $0.errorMessage = PaywallFeature.restoreFailedMessage
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallRestoreTapped)),
            .track(.init(id: .paywallRestoreFailed)),
        ])
    }

    // MARK: - Close

    @Test("closeTapped emits delegate(.dismissed)")
    func closeTappedEmitsDismissed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .paywallDismissed))])
    }

    // MARK: - Legal screens

    @Test("termsTapped pushes the native Terms screen; tracks tap")
    func termsTappedPushesTermsDocument() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.termsTapped) {
            $0.legalDocument = .terms
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .paywallTermsTapped))])
    }

    @Test("privacyTapped pushes the native Privacy screen; tracks tap")
    func privacyTappedPushesPrivacyDocument() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: PaywallFeature.State()) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.privacyTapped) {
            $0.legalDocument = .privacy
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .paywallPrivacyTapped))])
    }

    @Test("system back from a legal screen clears legalDocument via binding; does not track")
    func legalDocumentBindingClears() async {
        let recorder = RecordingAnalyticsProvider()
        var state = PaywallFeature.State()
        state.legalDocument = .terms
        let store = TestStore(initialState: state) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = UnimplementedSubscriptionService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.binding(.set(\.legalDocument, nil))) {
            $0.legalDocument = nil
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Feedback hygiene — error/restore messages clear on a new attempt

    @Test("subscribeTapped clears prior error, restore, and pending messages")
    func subscribeClearsPriorMessages() async {
        let recorder = RecordingAnalyticsProvider()
        var state = PaywallFeature.State()
        state.errorMessage = "old error"
        state.restoreMessage = "old restore"
        state.pendingMessage = "old pending"
        let store = TestStore(initialState: state) {
            PaywallFeature()
        } withDependencies: {
            $0.subscriptionService = StubSubscriptionService(
                purchase: .success(Self.trialEntitlement)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.subscribeTapped) {
            $0.isLoading = true
            $0.errorMessage = nil
            $0.restoreMessage = nil
            $0.pendingMessage = nil
        }
        await store.receive(\.purchaseComplete.success) {
            $0.isLoading = false
            $0.entitlement = Self.trialEntitlement
        }
        await store.receive(\.delegate.subscribed, Self.trialEntitlement)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .paywallSubscribeTapped, properties: [.plan: .string("yearly")])),
            .track(.init(
                id: .paywallPurchaseSucceeded,
                properties: [.plan: .string("yearly"), .isPremium: .bool(true)]
            )),
        ])
    }
}

// MARK: - Stub services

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

