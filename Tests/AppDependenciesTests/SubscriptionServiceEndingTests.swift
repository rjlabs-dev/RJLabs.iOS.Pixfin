import Foundation
import Models
import StoreKit
import Testing

@testable import AppDependencies

/// How `SubscriptionServiceImpl` reads StoreKit's status records for a subscription that is
/// still running and will not renew - the one thing the tank's resubscribe banner is drawn on.
/// `Product.SubscriptionInfo.Status` has no public initializer, so these drive the field-level
/// rule the live service delegates to.
struct SubscriptionServiceEndingTests {

    private static let now = Date(timeIntervalSince1970: 1_800_000_000)
    private static let periodEnd = now.addingTimeInterval(2 * 86_400)

    private typealias Record = SubscriptionServiceImpl.TrialRenewalRecord

    private static func record(
        state: Product.SubscriptionInfo.RenewalState = .subscribed,
        plan: SubscriptionPlan = .yearly,
        paymentMode: Transaction.Offer.PaymentMode? = .freeTrial,
        isRevoked: Bool = false,
        expirationDate: Date? = periodEnd,
        willAutoRenew: Bool? = false
    ) -> Record {
        Record(
            state: state,
            transaction: .init(
                offerPaymentMode: paymentMode,
                isRevoked: isRevoked,
                productID: plan.productID,
                expirationDate: expirationDate
            ),
            willAutoRenew: willAutoRenew
        )
    }

    @Test("a cancelled free trial is ending, at the end of the trial")
    func cancelledTrialIsEnding() {
        let answer = SubscriptionServiceImpl.subscriptionEnding(of: [Self.record()], now: Self.now)
        #expect(answer == .ending(SubscriptionEnding(endsAt: Self.periodEnd, isFreeTrial: true, plan: .yearly)))
    }

    @Test(
        "a cancelled paid period is ending, whichever recurring plan it is",
        arguments: SubscriptionPlan.allCases.filter(\.isRecurring)
    )
    func cancelledPaidPeriodIsEnding(plan: SubscriptionPlan) {
        let answer = SubscriptionServiceImpl.subscriptionEnding(
            of: [Self.record(plan: plan, paymentMode: nil)],
            now: Self.now
        )
        #expect(answer == .ending(SubscriptionEnding(endsAt: Self.periodEnd, isFreeTrial: false, plan: plan)))
    }

    @Test("a subscription that renews is not ending")
    func renewingIsNotEnding() {
        let answer = SubscriptionServiceImpl.subscriptionEnding(
            of: [Self.record(willAutoRenew: true)],
            now: Self.now
        )
        #expect(answer == .notEnding)
    }

    /// A reader who bought another plan in the group after cancelling is staying: asking them to
    /// resubscribe would be asking them to do what they have done.
    @Test("any record that renews means nothing is ending")
    func anyRenewalWins() {
        let answer = SubscriptionServiceImpl.subscriptionEnding(
            of: [
                Self.record(plan: .yearly),
                Self.record(plan: .yearlyDiscount, paymentMode: nil, willAutoRenew: true),
            ],
            now: Self.now
        )
        #expect(answer == .notEnding)
    }

    @Test("expired, refunded and already-ended records are not ending")
    func lapsedRecordsAreNotEnding() {
        let records = [
            Self.record(state: .expired),
            Self.record(state: .revoked),
            Self.record(isRevoked: true),
            Self.record(expirationDate: Self.now.addingTimeInterval(-1)),
            Self.record(expirationDate: nil),
        ]
        let answer = SubscriptionServiceImpl.subscriptionEnding(of: records, now: Self.now)
        #expect(answer == .notEnding)
    }

    @Test("no records at all is nothing ending")
    func noRecordsIsNotEnding() {
        #expect(SubscriptionServiceImpl.subscriptionEnding(of: [], now: Self.now) == .notEnding)
    }

    /// The live service publishes nothing on this answer, so a banner already up stays up rather
    /// than flickering away on a bad read.
    @Test("a running record that does not verify is no answer")
    func unverifiedIsUnknown() {
        let unverifiedTransaction = Record(state: .subscribed, transaction: nil, willAutoRenew: false)
        let unverifiedRenewal = Self.record(willAutoRenew: nil)
        #expect(SubscriptionServiceImpl.subscriptionEnding(of: [unverifiedTransaction], now: Self.now) == .unknown)
        #expect(SubscriptionServiceImpl.subscriptionEnding(of: [unverifiedRenewal], now: Self.now) == .unknown)
        #expect(
            SubscriptionServiceImpl.subscriptionEnding(
                of: [Self.record(), unverifiedTransaction],
                now: Self.now
            ) == .unknown
        )
    }

    @Test("of several ending, the one that lasts longest is the one the reader keeps until")
    func latestEndWins() {
        let later = Self.periodEnd.addingTimeInterval(86_400)
        let answer = SubscriptionServiceImpl.subscriptionEnding(
            of: [
                Self.record(plan: .monthly, paymentMode: nil),
                Self.record(plan: .yearly, expirationDate: later),
            ],
            now: Self.now
        )
        #expect(answer == .ending(SubscriptionEnding(endsAt: later, isFreeTrial: true, plan: .yearly)))
    }

    @Test("a product this build does not know is still ending, with no plan")
    func unknownProductHasNoPlan() {
        let unknown = Record(
            state: .subscribed,
            transaction: .init(
                offerPaymentMode: nil,
                isRevoked: false,
                productID: "pixfin.subscription.weekly",
                expirationDate: Self.periodEnd
            ),
            willAutoRenew: false
        )
        let answer = SubscriptionServiceImpl.subscriptionEnding(of: [unknown], now: Self.now)
        #expect(answer == .ending(SubscriptionEnding(endsAt: Self.periodEnd, isFreeTrial: false, plan: nil)))
    }

    // MARK: - The status fallback

    @Test("a live subscription in the group is active, as a trial or as paid")
    func subscribedRecordIsActive() {
        #expect(
            SubscriptionServiceImpl.activeStatus(of: [Self.record()], now: Self.now)
                == .trialActive(until: Self.periodEnd)
        )
        #expect(
            SubscriptionServiceImpl.activeStatus(of: [Self.record(paymentMode: nil)], now: Self.now)
                == .subscribed(renewsOn: Self.periodEnd)
        )
    }

    @Test("a grace period is active past the transaction's own expiry")
    func gracePeriodIsActive() {
        let past = Self.now.addingTimeInterval(-86_400)
        #expect(
            SubscriptionServiceImpl.activeStatus(
                of: [Self.record(state: .inGracePeriod, paymentMode: nil, expirationDate: past)],
                now: Self.now
            ) == .subscribed(renewsOn: nil)
        )
    }

    @Test(
        "billing retry, a lapse and a revocation grant nothing",
        arguments: [
            Product.SubscriptionInfo.RenewalState.inBillingRetryPeriod, .expired, .revoked,
        ]
    )
    func inactiveStatesGrantNothing(state: Product.SubscriptionInfo.RenewalState) {
        #expect(SubscriptionServiceImpl.activeStatus(of: [Self.record(state: state)], now: Self.now) == nil)
    }

    @Test("a refunded record, a past period, an unverified record or no record grants nothing")
    func unprovenRecordsGrantNothing() {
        let past = Self.now.addingTimeInterval(-1)
        let unverified = Record(state: .subscribed, transaction: nil, willAutoRenew: nil)
        for records in [
            [Self.record(isRevoked: true)],
            [Self.record(expirationDate: past)],
            [unverified],
            [],
        ] {
            #expect(SubscriptionServiceImpl.activeStatus(of: records, now: Self.now) == nil)
        }
    }

    @Test("of several active records, the one that lasts longest wins")
    func longestRecordWins() {
        let later = Self.periodEnd.addingTimeInterval(86_400)
        #expect(
            SubscriptionServiceImpl.activeStatus(
                of: [
                    Self.record(paymentMode: nil),
                    Self.record(paymentMode: nil, expirationDate: later),
                    Self.record(state: .expired, paymentMode: nil),
                ],
                now: Self.now
            ) == .subscribed(renewsOn: later)
        )
    }
}
