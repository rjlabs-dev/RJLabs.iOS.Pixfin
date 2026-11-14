import Foundation
import Models
import StoreKit
import Testing

@testable import AppDependencies

/// How StoreKit transaction fields distinguish free trials from paid subscription periods.
/// `Transaction` has no public initializer, so these drive the field-level entitlement rule.
struct SubscriptionServiceFreeTrialTests {

    private static let periodEnd = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: - What a purchase proves

    @Test(
        "a subscription bought through its free-trial offer is the trial, until the period ends",
        arguments: SubscriptionPlan.allCases.filter(\.isRecurring)
    )
    func freeTrialOfferIsTheTrial(plan: SubscriptionPlan) {
        let status = SubscriptionServiceImpl.entitlementStatus(
            productID: plan.productID,
            expirationDate: Self.periodEnd,
            offerPaymentMode: .freeTrial,
            isRevoked: false
        )
        #expect(status == Entitlement.Status.trialActive(until: Self.periodEnd))
    }

    /// A free trial already used, or a discounted first period, is charged from the first day,
    /// so the entitlement is a paid subscription.
    @Test("a period paid for, in full or through a paid offer, is a subscription and no trial")
    func paidPeriodIsNoTrial() {
        let paid: [Transaction.Offer.PaymentMode?] = [nil, .payAsYouGo, .payUpFront]
        for paymentMode in paid {
            let status = SubscriptionServiceImpl.entitlementStatus(
                productID: SubscriptionPlan.yearly.productID,
                expirationDate: Self.periodEnd,
                offerPaymentMode: paymentMode,
                isRevoked: false
            )
            #expect(
                status == Entitlement.Status.subscribed(renewsOn: Self.periodEnd),
                "\(String(describing: paymentMode)) is not a free trial"
            )
        }
    }

    /// A trial entitlement requires a known end date.
    @Test("a subscription with no end date is never read as a trial")
    func noEndDateIsNoTrial() {
        let status = SubscriptionServiceImpl.entitlementStatus(
            productID: SubscriptionPlan.yearly.productID,
            expirationDate: nil,
            offerPaymentMode: .freeTrial,
            isRevoked: false
        )
        #expect(status == Entitlement.Status.subscribed(renewsOn: nil))
    }

    @Test("a refunded or revoked purchase grants nothing, its free trial included", arguments: SubscriptionPlan.allCases)
    func revokedGrantsNothing(plan: SubscriptionPlan) {
        let status = SubscriptionServiceImpl.entitlementStatus(
            productID: plan.productID,
            expirationDate: Self.periodEnd,
            offerPaymentMode: .freeTrial,
            isRevoked: true
        )
        #expect(status == nil)
    }

    @Test("a product this version does not know grants nothing, even through a free trial")
    func unknownProductGrantsNothing() {
        let status = SubscriptionServiceImpl.entitlementStatus(
            productID: "pixfin.subscription.weekly",
            expirationDate: Self.periodEnd,
            offerPaymentMode: .freeTrial,
            isRevoked: false
        )
        #expect(status == nil)
    }

    @Test("Lifetime is Lifetime, with no period to end")
    func lifetimeIsLifetime() {
        let status = SubscriptionServiceImpl.entitlementStatus(
            productID: SubscriptionPlan.lifetime.productID,
            expirationDate: nil,
            offerPaymentMode: nil,
            isRevoked: false
        )
        #expect(status == Entitlement.Status.lifetime)
    }

}
