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
        public static let liveValue: any SubscriptionService & Sendable = MockSubscriptionServicePaidMonthlyTier.shared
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

public struct MockSubscriptionServicePaidLifetimeTier: SubscriptionService {

    public static let shared = MockSubscriptionServicePaidLifetimeTier()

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

public struct MockSubscriptionServicePaidYearlyTier: SubscriptionService {

    public static let shared = MockSubscriptionServicePaidYearlyTier()

    public init() {}

    public func currentEntitlement() async -> Entitlement {
        Self.yearlyEntitlement()
    }

    public func refreshEntitlements() async throws -> Entitlement {
        Self.yearlyEntitlement()
    }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        // Realistic upgrade/downgrade — purchasing a different tier swaps
        // the entitlement in place after the usual dev-animation delay.
        // (Real StoreKit would also handle proration; mock doesn't need to.)
        try await Task.sleep(for: .seconds(1))
        return Self.entitlement(for: plan)
    }

    public func restorePurchases() async throws -> Entitlement {
        Self.yearlyEntitlement()
    }

    /// Yearly subscription with a renewal date ~365 days out — fresh each
    /// call so the Settings row's "Renews [date]" copy always reads as a
    /// future date during long dev sessions.
    private static func yearlyEntitlement() -> Entitlement {
        let renewsOn = Date().addingTimeInterval(365 * 24 * 60 * 60)
        return Entitlement(status: .subscribed(renewsOn: renewsOn))
    }

    private static func entitlement(for plan: SubscriptionPlan) -> Entitlement {
        switch plan {
        case .lifetime: return .lifetime
        case .yearly:   return yearlyEntitlement()
        case .monthly:
            let renewsOn = Date().addingTimeInterval(30 * 24 * 60 * 60)
            return Entitlement(status: .subscribed(renewsOn: renewsOn))
        }
    }
}

public struct MockSubscriptionServicePaidMonthlyTier: SubscriptionService {

    public static let shared = MockSubscriptionServicePaidMonthlyTier()

    public init() {}

    public func currentEntitlement() async -> Entitlement {
        Self.monthlyEntitlement()
    }

    public func refreshEntitlements() async throws -> Entitlement {
        Self.monthlyEntitlement()
    }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        // Realistic upgrade/downgrade path — monthly → yearly is the most
        // valuable conversion the live paywall would route through here.
        try await Task.sleep(for: .seconds(1))
        return Self.entitlement(for: plan)
    }

    public func restorePurchases() async throws -> Entitlement {
        Self.monthlyEntitlement()
    }

    /// Monthly subscription with a renewal date ~30 days out — fresh each
    /// call so the Settings row's "Renews [date]" copy reads as a future
    /// date during long dev sessions.
    private static func monthlyEntitlement() -> Entitlement {
        let renewsOn = Date().addingTimeInterval(30 * 24 * 60 * 60)
        return Entitlement(status: .subscribed(renewsOn: renewsOn))
    }

    private static func entitlement(for plan: SubscriptionPlan) -> Entitlement {
        switch plan {
        case .lifetime: return .lifetime
        case .monthly:  return monthlyEntitlement()
        case .yearly:
            let renewsOn = Date().addingTimeInterval(365 * 24 * 60 * 60)
            return Entitlement(status: .subscribed(renewsOn: renewsOn))
        }
    }
}
