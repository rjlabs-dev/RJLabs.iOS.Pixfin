import Foundation
import Models
import Testing

/// The invariant the `SubscriptionService` ownership guard rests on.
///
/// That guard is one line in the `Transaction.updates` loop -
/// `guard SubscriptionPlan.allCases.contains { $0.productID == transaction.productID }` -
/// and it is what stops a morph consumable being finished with nothing granted.
/// It only works while the morph really is outside that set, so the fact is
/// asserted here rather than left implicit in a StoreKit loop no unit test can
/// reach.
struct MorphProductTests {

    @Test("the morph is not a subscription plan")
    func morphIsNotASubscriptionPlan() {
        let planIDs = SubscriptionPlan.allCases.map(\.productID)
        #expect(!planIDs.contains(MorphProduct.id))
    }

    /// `SubscriptionPlan.allCases` is the whole product universe for
    /// entitlements: it drives the products fetch, the transaction-to-status
    /// mapping and the entitlement derivation. Adding a consumable to it would
    /// enrol a cosmetic in entitlement derivation, which is why the morph has
    /// its own product constant instead.
    @Test("the subscription plans are exactly the three entitlement products")
    func subscriptionPlansAreEntitlementsOnly() {
        #expect(Set(SubscriptionPlan.allCases.map(\.productID)) == [
            "pixfin.subscription.monthly",
            "pixfin.subscription.yearly",
            "pixfin.lifetime",
        ])
    }

    @Test("a credit records the transaction that paid for it")
    func pendingMorphRoundTrips() throws {
        let credit = PendingMorph(variantID: "shubunkin", transactionID: 42)
        let decoded = try JSONDecoder().decode(
            PendingMorph.self,
            from: JSONEncoder().encode(credit)
        )
        #expect(decoded == credit)
    }

    /// A credit replayed from StoreKit after a reinstall knows its transaction
    /// but not which morph was chosen, and must still be honourable - the
    /// naming step reads a credit as "one unspent morph" and offers the current
    /// species' one free.
    @Test("a credit with no variant still round-trips")
    func pendingMorphWithoutVariantRoundTrips() throws {
        let credit = PendingMorph(variantID: nil, transactionID: 7)
        let decoded = try JSONDecoder().decode(
            PendingMorph.self,
            from: JSONEncoder().encode(credit)
        )
        #expect(decoded.variantID == nil)
        #expect(decoded.transactionID == 7)
    }
}
