import Foundation

/// The colour-morph consumable.
///
/// **Deliberately not a `SubscriptionPlan` case.** `SubscriptionPlan.allCases`
/// is the whole product universe for entitlements - it drives the products
/// fetch, the transaction-to-status mapping and the entitlement derivation, and
/// the `switch` inside that mapping is exhaustive over it. Adding a case would
/// enrol a consumable in entitlement derivation and break that switch in a way
/// that invites the wrong repair. A morph is a cosmetic commission, not access.
///
/// One product for every morph rather than one per variant: which morph was
/// bought is app-side state, so the App Store carries a single "one morph"
/// token localized into nine languages instead of a row per creature.
public enum MorphProduct {
    public static let id = "pixfin.morph"
}

/// The display metadata the morph offer needs, sourced from StoreKit at
/// runtime. Transient like `SubscriptionProductInfo` - fetched fresh, never
/// persisted - so intentionally not `Codable`.
///
/// A separate type rather than a reuse of `SubscriptionProductInfo`, which is
/// identified by its `SubscriptionPlan` and so cannot carry a non-plan product.
public struct MorphProductInfo: Hashable, Sendable {

    /// StoreKit's localized, currency-formatted price - `"$0.99"`, `"0,99 €"`.
    /// Straight from `Product.displayPrice`, never composed by hand.
    public let displayPrice: String

    /// The same price as a number, for analytics. Formatted prices can be
    /// rendered but not summed, and parsing one back would mean undoing a
    /// locale-aware format - the way a decimal comma gets silently mis-read.
    public let price: Decimal

    /// ISO 4217 code for `price`. Revenue without a currency is uncomparable
    /// across storefronts, so the two always travel together.
    public let currencyCode: String

    public init(displayPrice: String, price: Decimal, currencyCode: String) {
        self.displayPrice = displayPrice
        self.price = price
        self.currencyCode = currencyCode
    }
}

/// A paid-for morph that has not yet been spent on a tank.
///
/// The credit exists because payment and tank creation are separate steps: the
/// user buys at the naming screen and the tank is not written until they
/// confirm. It is persisted rather than held in memory so that force-quitting
/// in between cannot cost someone the thing they just paid for.
///
/// **`variantID` is a hint, not a binding.** A credit means "one unspent
/// morph", and the naming step's rule is simply that a credit makes the current
/// species' morph free. That is what makes it behave correctly when the user
/// backs up and picks a different species, and it is what lets a transaction
/// replayed with no local record - a reinstall, an Ask-to-Buy approval that
/// lands days later - still be honoured with `nil` here.
public struct PendingMorph: Hashable, Codable, Sendable {

    public let variantID: String?

    /// The StoreKit transaction that paid for it, left deliberately unfinished
    /// until the tank that spends it exists. Carried so the transaction can be
    /// found and finished at that point, and so a replay can be matched against
    /// the artifact it already produced.
    public let transactionID: UInt64

    public init(variantID: String?, transactionID: UInt64) {
        self.variantID = variantID
        self.transactionID = transactionID
    }
}
