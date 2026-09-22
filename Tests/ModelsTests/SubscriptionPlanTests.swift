import Foundation
import Models
import Testing

/// The invariant the `SubscriptionService` ownership guard rests on.
///
/// That guard is one line in the `Transaction.updates` loop -
/// `guard SubscriptionPlan.allCases.contains { $0.productID == transaction.productID }` -
/// and it is what stops a product this service does not own being finished with
/// nothing granted. It only means anything while the set really is the
/// entitlement products and nothing else, so the fact is asserted here rather
/// than left implicit in a StoreKit loop no unit test can reach.
///
/// It had a second test beside it pinning the `$0.99` colour morph *outside*
/// this set. The morph is free to anyone who can open the app, so there is no
/// morph product any more and nothing to keep out.
struct SubscriptionPlanTests {

    /// `SubscriptionPlan.allCases` is the whole product universe for
    /// entitlements: it drives the products fetch, the transaction-to-status
    /// mapping and the entitlement derivation. Anything added to it is enrolled
    /// in all three, which is why a non-entitlement product would need a
    /// constant of its own rather than a case here.
    @Test("the subscription plans are exactly the three entitlement products")
    func subscriptionPlansAreEntitlementsOnly() {
        #expect(Set(SubscriptionPlan.allCases.map(\.productID)) == [
            "pixfin.subscription.monthly",
            "pixfin.subscription.yearly",
            "pixfin.lifetime",
        ])
    }
}
