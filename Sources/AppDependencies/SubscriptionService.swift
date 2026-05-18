import Dependencies
import Foundation
import Models

public protocol SubscriptionService: Sendable {
    func currentEntitlement() async -> Entitlement
    func refreshEntitlements() async throws -> Entitlement
    func purchase(plan: SubscriptionPlan) async throws -> Entitlement
    func restorePurchases() async throws -> Entitlement
}

// TODO: Finish implementation
public struct SubscriptionServiceImpl: SubscriptionService {

    public static let shared = SubscriptionServiceImpl()

    public init() {}

    public func currentEntitlement() async -> Entitlement {
        fatalError()
    }

    public func refreshEntitlements() async throws -> Entitlement {
        fatalError()
    }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        fatalError()
    }

    public func restorePurchases() async throws -> Entitlement {
        fatalError()
    }
}

extension DependencyValues {

    public var subscriptionService: any SubscriptionService & Sendable {
        get { self[SubscriptionServiceKey.self] }
        set { self[SubscriptionServiceKey.self] = newValue }
    }

    public enum SubscriptionServiceKey: DependencyKey {
        #if DEBUG
        // Dev: pretend the user already owns the paid tier so premium
        // surfaces are reachable without StoreKit. This MUST NOT ship —
        // in release every user would silently get lifetime premium.
        public static let liveValue: any SubscriptionService & Sendable = MockSubscriptionServicePaidTier.shared
        #else
        // TODO: SubscriptionServiceImpl is still an unimplemented StoreKit
        // stub (every method fatalErrors). It must be finished before a
        // real release — but gating here guarantees the paid-tier mock can
        // never reach production.
        public static let liveValue: any SubscriptionService & Sendable = SubscriptionServiceImpl.shared
        #endif
    }
}

public struct MockSubscriptionServiceFreeTier: SubscriptionService {

    public static let shared = MockSubscriptionServiceFreeTier()

    public init() {}

    public func currentEntitlement() async -> Entitlement { .notSubscribed }

    public func refreshEntitlements() async throws -> Entitlement { .notSubscribed }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try await Task.sleep(for: .seconds(1))
        switch plan {
        case .lifetime:
            return .lifetime
        case .monthly, .yearly:
            let trialEnd = Date().addingTimeInterval(7 * 24 * 60 * 60)
            return Entitlement(status: .trialActive(until: trialEnd))
        }
    }

    public func restorePurchases() async throws -> Entitlement { .notSubscribed }
}

public struct MockSubscriptionServicePaidTier: SubscriptionService {

    public static let shared = MockSubscriptionServicePaidTier()

    public init() {}

    public func currentEntitlement() async -> Entitlement { .lifetime }

    public func refreshEntitlements() async throws -> Entitlement { .lifetime }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        // User is already paid — purchase short-circuits to the existing
        // entitlement after a brief delay so the paywall flow still
        // animates plausibly during dev.
        try await Task.sleep(for: .seconds(1))
        return .lifetime
    }

    public func restorePurchases() async throws -> Entitlement { .lifetime }
}
