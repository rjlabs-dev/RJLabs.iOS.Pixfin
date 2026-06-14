import Dependencies
import Foundation
import Models
import os
import Sharing
import StoreKit

public protocol SubscriptionService: Sendable {
    func currentEntitlement() async -> Entitlement
    func refreshEntitlements() async throws -> Entitlement
    func purchase(plan: SubscriptionPlan) async throws -> Entitlement
    func restorePurchases() async throws -> Entitlement
}

/// Single write-point for the app-wide `@Shared(.iapEntitlements)` slice.
/// Every `SubscriptionService` implementation — live and mock — routes the
/// entitlement it hands back through this, so features gating on the slice
/// always agree with what the service most recently resolved. Features only
/// ever read the slice.
@discardableResult
private func published(_ entitlement: Entitlement) -> Entitlement {
    @Shared(.iapEntitlements) var shared: Entitlement
    $shared.withLock { $0 = entitlement }
    return entitlement
}

public final class SubscriptionServiceImpl: SubscriptionService {

    public static let shared = SubscriptionServiceImpl()

    // Last entitlement proven by a verified transaction handled in this
    // process — a completed purchase, or a renewal/revocation delivered
    // through `Transaction.updates`. `Transaction.currentEntitlements` can
    // return empty well after a successful purchase (chronic in the
    // simulator's local StoreKit test environment), and downgrading a user
    // we just watched pay is the worse failure mode — so reads fall back to
    // this while it's inside its own validity window (`isStillValid`).
    private let lastVerifiedEntitlement: OSAllocatedUnfairLock<Entitlement?>

    // Finishes verified transactions that arrive outside a direct
    // `purchase(plan:)` call — subscription renewals, Ask to Buy approvals,
    // purchases made on another device, and anything a previous launch left
    // unfinished (StoreKit replays unfinished transactions here on every
    // launch until `finish()` is called), so it must run for the app's
    // lifetime.
    private let transactionUpdates: Task<Void, Never>

    public init() {
        // The task captures the lock, not `self` — `self` isn't fully
        // initialized until this assignment completes. Copies of the lock
        // share one underlying allocation, so both see the same state.
        let lastVerified = OSAllocatedUnfairLock<Entitlement?>(initialState: nil)
        lastVerifiedEntitlement = lastVerified
        transactionUpdates = Task {
            for await update in Transaction.updates {
                guard case .verified(let transaction) = update else { continue }
                lastVerified.withLock { cached in
                    if let status = Self.entitlementStatus(for: transaction) {
                        cached = Entitlement(status: status)
                    } else if transaction.revocationDate != nil {
                        // Refund / revocation — stop vouching immediately.
                        cached = nil
                    }
                }
                await transaction.finish()
                // A renewal / revocation changes what the user owns —
                // re-derive and publish so on-screen gating updates live,
                // without any feature having to issue a new read.
                published(await Self.deriveEntitlement(lastVerified: lastVerified))
            }
        }
    }

    deinit {
        transactionUpdates.cancel()
    }

    public func currentEntitlement() async -> Entitlement {
        await publishedEntitlement()
    }

    public func refreshEntitlements() async throws -> Entitlement {
        // Same source as `currentEntitlement()`: StoreKit 2 keeps
        // `Transaction.currentEntitlements` current on its own, so an
        // explicit "refresh" is just a re-read. The throwing surface is kept
        // for callers' semantics (and for test stubs that script failures).
        await publishedEntitlement()
    }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        guard let product = try await Product.products(for: [plan.productID]).first else {
            throw SubscriptionError.productNotFound
        }

        let result: Product.PurchaseResult
        do {
            result = try await product.purchase()
        } catch StoreKitError.userCancelled {
            throw SubscriptionError.cancelled
        }

        switch result {
        case .success(let verification):
            // Failed Apple's on-device cryptographic check — treat as not
            // purchased rather than granting unverifiable premium.
            guard case .verified(let transaction) = verification else {
                throw SubscriptionError.unknown
            }
            await transaction.finish()
            // Derive from the transaction in hand, not a re-read of
            // `currentEntitlements` — that read can lag a just-finished
            // purchase (seen in the local StoreKit test environment), which
            // surfaced as a silent no-op: not-premium entitlement, so the
            // paywall never emitted `subscribed` and never dismissed.
            if let status = Self.entitlementStatus(for: transaction) {
                let entitlement = Entitlement(status: status)
                lastVerifiedEntitlement.withLock { $0 = entitlement }
                return published(entitlement)
            }
            return await publishedEntitlement()

        case .userCancelled:
            throw SubscriptionError.cancelled

        case .pending:
            // Ask to Buy / deferred approval — if it's eventually approved
            // the transaction lands in `Transaction.updates`, and the next
            // entitlement read picks it up.
            throw SubscriptionError.pending

        @unknown default:
            throw SubscriptionError.unknown
        }
    }

    public func restorePurchases() async throws -> Entitlement {
        // Explicit user-initiated re-sync with the App Store (may prompt for
        // sign-in). `currentEntitlements` alone usually suffices, but this is
        // the path behind the "Restore Purchases" button, where the user is
        // telling us our local state is wrong.
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            throw SubscriptionError.cancelled
        }
        return await publishedEntitlement()
    }

    /// Derives the current entitlement and publishes it to the app-wide
    /// `@Shared(.iapEntitlements)` slice that features gate on.
    private func publishedEntitlement() async -> Entitlement {
        published(await Self.deriveEntitlement(lastVerified: lastVerifiedEntitlement))
    }

    /// Derives the app's single `Entitlement` from StoreKit's record of what
    /// the user currently owns. Lifetime (non-consumable) beats any
    /// subscription state. A non-premium store read falls back to the last
    /// in-process verified entitlement while that's still inside its own
    /// period (see `lastVerifiedEntitlement`). Static so the init-time
    /// updates listener can call it without capturing `self`.
    private static func deriveEntitlement(
        lastVerified: OSAllocatedUnfairLock<Entitlement?>
    ) async -> Entitlement {
        var subscriptionStatus: Entitlement.Status?

        for await result in Transaction.currentEntitlements {
            guard
                case .verified(let transaction) = result,
                let status = Self.entitlementStatus(for: transaction)
            else { continue }

            if status == .lifetime { return .lifetime }
            // One subscription entry at most: entitlements are per
            // subscription group, and both plans share the one Pixfin
            // Premium group.
            subscriptionStatus = status
        }

        let storeDerived = Entitlement(status: subscriptionStatus ?? .notSubscribed)
        guard
            !storeDerived.isPremium,
            let vouched = lastVerified.withLock({ $0 }),
            Self.isStillValid(vouched)
        else { return storeDerived }
        return vouched
    }

    /// Whether a cached entitlement can still vouch for premium on its own:
    /// lifetime always; period-based states only until their date passes, so
    /// a lapsed subscription can't hide behind the cache once its period
    /// (real, or compressed by Xcode's renewal-rate acceleration) ends.
    private static func isStillValid(_ entitlement: Entitlement) -> Bool {
        switch entitlement.status {
        case .lifetime:                 return true
        case .trialActive(let until):   return until > Date()
        case .subscribed(let renewsOn): return renewsOn.map { $0 > Date() } ?? true
        case .notSubscribed:            return false
        }
    }

    /// Maps one verified transaction to the entitlement status it proves, or
    /// `nil` for transactions that grant nothing (revoked, or a product this
    /// app version doesn't know). A subscription period bought through a
    /// free intro offer reads as the trial.
    private static func entitlementStatus(for transaction: Transaction) -> Entitlement.Status? {
        guard
            transaction.revocationDate == nil,
            let plan = SubscriptionPlan.allCases.first(where: {
                $0.productID == transaction.productID
            })
        else { return nil }

        switch plan {
        case .lifetime:
            return .lifetime

        case .monthly, .yearly:
            guard let expiry = transaction.expirationDate else {
                return .subscribed(renewsOn: nil)
            }
            return transaction.offer?.paymentMode == .freeTrial
                ? .trialActive(until: expiry)
                : .subscribed(renewsOn: expiry)
        }
    }
}

extension DependencyValues {

    public var subscriptionService: any SubscriptionService & Sendable {
        get { self[SubscriptionServiceKey.self] }
        set { self[SubscriptionServiceKey.self] = newValue }
    }

    public enum SubscriptionServiceKey: DependencyKey {
        // Real StoreKit in every build configuration. Debug/simulator runs
        // resolve products through the scheme's StoreKit Configuration
        // (App/Pixfin.storekit); flip tiers there via purchases and
        // Xcode's Debug > StoreKit > Manage Transactions.
        public static let liveValue: any SubscriptionService & Sendable = SubscriptionServiceImpl.shared

        // SwiftUI previews stay off StoreKit — no .storekit configuration is
        // attached to a preview, so the real impl would just show empty/failed
        // product loads. Free tier is the state the paywall is designed
        // against.
        public static let previewValue: any SubscriptionService & Sendable = MockSubscriptionServiceFreeTier.shared
    }
}

public struct MockSubscriptionServiceFreeTier: SubscriptionService {

    public static let shared = MockSubscriptionServiceFreeTier()

    public init() {}

    public func currentEntitlement() async -> Entitlement { published(.notSubscribed) }

    public func refreshEntitlements() async throws -> Entitlement { published(.notSubscribed) }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try await Task.sleep(for: .seconds(1))
        switch plan {
        case .lifetime:
            return published(.lifetime)
        case .monthly, .yearly:
            let trialEnd = Date().addingTimeInterval(7 * 24 * 60 * 60)
            return published(Entitlement(status: .trialActive(until: trialEnd)))
        }
    }

    public func restorePurchases() async throws -> Entitlement { published(.notSubscribed) }
}

public struct MockSubscriptionServicePaidLifetimeTier: SubscriptionService {

    public static let shared = MockSubscriptionServicePaidLifetimeTier()

    public init() {}

    public func currentEntitlement() async -> Entitlement { published(.lifetime) }

    public func refreshEntitlements() async throws -> Entitlement { published(.lifetime) }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        // User is already paid — purchase short-circuits to the existing
        // entitlement after a brief delay so the paywall flow still
        // animates plausibly during dev.
        try await Task.sleep(for: .seconds(1))
        return published(.lifetime)
    }

    public func restorePurchases() async throws -> Entitlement { published(.lifetime) }
}

public struct MockSubscriptionServicePaidYearlyTier: SubscriptionService {

    public static let shared = MockSubscriptionServicePaidYearlyTier()

    public init() {}

    public func currentEntitlement() async -> Entitlement {
        published(Self.yearlyEntitlement())
    }

    public func refreshEntitlements() async throws -> Entitlement {
        published(Self.yearlyEntitlement())
    }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        // Realistic upgrade/downgrade — purchasing a different tier swaps
        // the entitlement in place after the usual dev-animation delay.
        // (Real StoreKit would also handle proration; mock doesn't need to.)
        try await Task.sleep(for: .seconds(1))
        return published(Self.entitlement(for: plan))
    }

    public func restorePurchases() async throws -> Entitlement {
        published(Self.yearlyEntitlement())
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
        published(Self.monthlyEntitlement())
    }

    public func refreshEntitlements() async throws -> Entitlement {
        published(Self.monthlyEntitlement())
    }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        // Realistic upgrade/downgrade path — monthly → yearly is the most
        // valuable conversion the live paywall would route through here.
        try await Task.sleep(for: .seconds(1))
        return published(Self.entitlement(for: plan))
    }

    public func restorePurchases() async throws -> Entitlement {
        published(Self.monthlyEntitlement())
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

/// Starts free, but "Restore Purchases" recovers a premium (lifetime) entitlement in-process —
/// models a prior purchase made on another device. Drives the paywall restore-success path
/// (a premium restore publishes the entitlement → the paywall dismisses). `currentEntitlement`
/// resolves to free so the run begins un-entitled. XCUITest-only (the `restorePremiumSubscriptionMock`
/// launch flag); `purchase` also grants premium so the mock stays internally consistent.
public struct MockSubscriptionServiceRestoreToPremium: SubscriptionService {

    public static let shared = MockSubscriptionServiceRestoreToPremium()

    public init() {}

    public func currentEntitlement() async -> Entitlement { published(.notSubscribed) }

    public func refreshEntitlements() async throws -> Entitlement { published(.notSubscribed) }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try await Task.sleep(for: .seconds(1))
        switch plan {
        case .lifetime:
            return published(.lifetime)
        case .monthly, .yearly:
            let trialEnd = Date().addingTimeInterval(7 * 24 * 60 * 60)
            return published(Entitlement(status: .trialActive(until: trialEnd)))
        }
    }

    public func restorePurchases() async throws -> Entitlement {
        try await Task.sleep(for: .seconds(1))
        return published(.lifetime)
    }
}

/// `purchase` and `restorePurchases` always throw a generic failure — drives the paywall
/// purchase-failure path (the error message renders and the sheet stays presented). `.unknown`
/// (not `.cancelled` / `.pending`) routes to the generic "purchase failed" copy and does NOT
/// dismiss. XCUITest-only (the `failingPurchaseSubscriptionMock` launch flag).
public struct MockSubscriptionServiceFailingPurchase: SubscriptionService {

    public static let shared = MockSubscriptionServiceFailingPurchase()

    public init() {}

    public func currentEntitlement() async -> Entitlement { published(.notSubscribed) }

    public func refreshEntitlements() async throws -> Entitlement { published(.notSubscribed) }

    public func purchase(plan: SubscriptionPlan) async throws -> Entitlement {
        try await Task.sleep(for: .seconds(1))
        throw SubscriptionError.unknown
    }

    public func restorePurchases() async throws -> Entitlement {
        try await Task.sleep(for: .seconds(1))
        throw SubscriptionError.unknown
    }
}
