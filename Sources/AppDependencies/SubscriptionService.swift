import Dependencies
import Foundation
import Models

public protocol SubscriptionService: Sendable {
    func currentEntitlement() async -> Entitlement
    func refreshEntitlements() async throws -> Entitlement
    func purchase(plan: SubscriptionPlan) async throws -> Entitlement
    func restorePurchases() async throws -> Entitlement
}

public struct MockSubscriptionService: SubscriptionService {

    public static let shared = MockSubscriptionService()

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

extension DependencyValues {

    public var subscriptionService: any SubscriptionService & Sendable {
        get { self[SubscriptionServiceKey.self] }
        set { self[SubscriptionServiceKey.self] = newValue }
    }

    public enum SubscriptionServiceKey: DependencyKey {
        public static let liveValue: any SubscriptionService & Sendable = MockSubscriptionService.shared
    }
}
