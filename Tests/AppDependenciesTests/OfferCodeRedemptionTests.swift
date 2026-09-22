import Models
import StoreKit
import Testing

@testable import AppDependencies

/// Which transactions `SubscriptionServiceImpl`'s listener reports as an offer-code
/// redemption. The listener hands over a `Transaction`, which has no public initializer,
/// so these drive the field-level rule it delegates to.
struct OfferCodeRedemptionTests {

    @Test(
        "a code offer bought as a purchase is a redemption of the plan its product belongs to",
        arguments: SubscriptionPlan.allCases
    )
    func codePurchaseIsARedemption(_ plan: SubscriptionPlan) {
        let redemption = OfferCodeRedemption(
            productID: plan.productID,
            offerType: .code,
            offerID: "creator_maya",
            reason: .purchase,
            isRevoked: false
        )
        #expect(redemption == OfferCodeRedemption(plan: plan, offerID: "creator_maya"))
    }

    /// Every renewal inside a pay-as-you-go code carries the same code offer, so a code
    /// discounting three months would otherwise report three redemptions.
    @Test("a renewal inside a code offer is not another redemption")
    func renewalIsNotARedemption() {
        let redemption = OfferCodeRedemption(
            productID: SubscriptionPlan.monthly.productID,
            offerType: .code,
            offerID: "spring",
            reason: .renewal,
            isRevoked: false
        )
        #expect(redemption == nil)
    }

    @Test("anything but a code offer is not a redemption")
    func otherOffersAreNotRedemptions() {
        // Not arguments: `Transaction.OfferType` is not `Sendable`.
        let others: [Transaction.OfferType?] = [nil, .introductory, .promotional, .winBack]
        for offerType in others {
            let redemption = OfferCodeRedemption(
                productID: SubscriptionPlan.yearly.productID,
                offerType: offerType,
                offerID: nil,
                reason: .purchase,
                isRevoked: false
            )
            #expect(redemption == nil, "\(String(describing: offerType)) is not a code offer")
        }
    }

    @Test("a refunded or revoked code is not reported a second time")
    func revokedIsNotARedemption() {
        let redemption = OfferCodeRedemption(
            productID: SubscriptionPlan.lifetime.productID,
            offerType: .code,
            offerID: "creator_maya",
            reason: .purchase,
            isRevoked: true
        )
        #expect(redemption == nil)
    }

    /// Only the three entitlement products are reported. `plan` is a required
    /// property on the event, so a product outside `SubscriptionPlan` has
    /// nothing to put there - and a redemption is counted to answer which plan
    /// a creator's code sold.
    ///
    /// The concrete case this used to name was the $0.99 colour morph, whose
    /// transaction stayed unfinished until a tank spent it and so replayed on
    /// every launch. That product is gone; the filter it exercised is not.
    @Test("a code for a product outside the plan set is not reported")
    func nonPlanCodeIsNotReported() {
        let redemption = OfferCodeRedemption(
            productID: "pixfin.something.else",
            offerType: .code,
            offerID: "creator_maya",
            reason: .purchase,
            isRevoked: false
        )
        #expect(redemption == nil)
    }
}
