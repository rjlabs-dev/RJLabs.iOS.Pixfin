import Foundation
import Models
import StoreKit
import Testing

@testable import AppDependencies

/// How `SubscriptionServiceImpl` reads StoreKit's records for a free trial: whether a purchase
/// started one, which is all the trial reminder is queued on, and whether a running one will
/// still be charged, which is all that takes the reminder down. The paywall's tests hand the
/// reducer a free trial ready-made, so if either reading broke they would all still pass.
/// `Transaction` and `Product.SubscriptionInfo.Status` have no public initializers, so these
/// drive the field-level rules the live service delegates to.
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

    /// A free week already used, or a discounted first period, is charged from the first day,
    /// so there is no free trial for a reminder to warn about.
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

    /// StoreKit gives every subscription period an end. One without could not be warned about,
    /// since the reminder is worked out from when the trial ends, so it never reads as one.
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

    // MARK: - Whether a running free trial will be charged

    /// One record of the group's status. By default a free trial, still subscribed, set to
    /// renew, with both halves verified.
    private static func record(
        _ state: Product.SubscriptionInfo.RenewalState = .subscribed,
        paidWith paymentMode: Transaction.Offer.PaymentMode? = .freeTrial,
        revoked: Bool = false,
        renews: Bool? = true
    ) -> SubscriptionServiceImpl.TrialRenewalRecord {
        SubscriptionServiceImpl.TrialRenewalRecord(
            state: state,
            transaction: SubscriptionServiceImpl.TrialRenewalRecord.LatestTransaction(
                offerPaymentMode: paymentMode,
                isRevoked: revoked
            ),
            willAutoRenew: renews
        )
    }

    /// A record still subscribed whose transaction did not verify: it could be the free trial,
    /// or not.
    private static let unverified = SubscriptionServiceImpl.TrialRenewalRecord(
        state: .subscribed,
        transaction: nil,
        willAutoRenew: nil
    )

    @Test("a free trial set to renew will be charged, so its reminder stays")
    func renewingTrialKeepsItsReminder() {
        #expect(SubscriptionServiceImpl.freeTrialRenewal(of: [Self.record()]) == .willRenew)
    }

    @Test("a free trial cancelled in Settings will not be charged, so its reminder comes down")
    func cancelledTrialTakesItsReminderDown() {
        #expect(SubscriptionServiceImpl.freeTrialRenewal(of: [Self.record(renews: false)]) == .wontRenew)
    }

    /// The reminder warns about the charge a free trial turns into, so with no free trial
    /// running there is nothing left for it to warn about.
    @Test("no free trial running is a no: none on record, a paid period, or a refunded trial")
    func noTrialRunning() {
        #expect(SubscriptionServiceImpl.freeTrialRenewal(of: []) == .wontRenew)
        #expect(SubscriptionServiceImpl.freeTrialRenewal(of: [Self.record(paidWith: nil)]) == .wontRenew)
        #expect(SubscriptionServiceImpl.freeTrialRenewal(of: [Self.record(revoked: true)]) == .wontRenew)
        // A paid period's renewal info is never read, so its not verifying changes nothing.
        #expect(SubscriptionServiceImpl.freeTrialRenewal(of: [Self.record(paidWith: nil, renews: nil)]) == .wontRenew)
    }

    @Test("only a record still subscribed counts, verified or not")
    func onlySubscribedRecordsCount() {
        let notSubscribed: [Product.SubscriptionInfo.RenewalState] = [
            .expired, .revoked, .inGracePeriod, .inBillingRetryPeriod,
        ]
        for state in notSubscribed {
            let couldNotVerify = SubscriptionServiceImpl.TrialRenewalRecord(
                state: state,
                transaction: nil,
                willAutoRenew: nil
            )
            #expect(
                SubscriptionServiceImpl.freeTrialRenewal(of: [Self.record(state), couldNotVerify]) == .wontRenew,
                "state \(state.rawValue)"
            )
        }
    }

    /// A "no" takes the reminder down for good, so it has to be one every record agrees with.
    /// A record StoreKit could not verify might be the free trial, and is no answer.
    @Test("a record StoreKit could not verify is no answer, unless another says the trial renews")
    func unverifiedIsNoAnswer() {
        #expect(SubscriptionServiceImpl.freeTrialRenewal(of: [Self.unverified]) == .unknown)
        // A free trial whose renewal info did not verify could still be renewing.
        #expect(SubscriptionServiceImpl.freeTrialRenewal(of: [Self.record(renews: nil)]) == .unknown)
        // One record's "no" does not outweigh another that could not say.
        #expect(
            SubscriptionServiceImpl.freeTrialRenewal(of: [Self.record(renews: false), Self.unverified])
                == .unknown
        )
        // One record's "yes" is a yes, whatever else is on record.
        #expect(SubscriptionServiceImpl.freeTrialRenewal(of: [Self.unverified, Self.record()]) == .willRenew)
    }
}
