import Foundation
import Models
import StoreKit

/// An offer code someone redeemed for one of Pixfin's plans, as the StoreKit
/// transaction listener saw it.
///
/// Wherever the code was entered - Apple's sheet inside the app, "Redeem Gift Card
/// or Code" in the App Store, or a redemption link opened before the app was even
/// installed - its transaction arrives in one place: `SubscriptionServiceImpl`'s
/// `Transaction.updates` loop. So that is where a redemption is recognised, and
/// nowhere else is. A tap on an in-app redeem button only says someone opened the
/// sheet; this says a code actually worked.
public struct OfferCodeRedemption: Equatable, Sendable {

    /// The plan the code unlocked.
    public let plan: SubscriptionPlan

    /// The redeemed offer's reference name in App Store Connect, which StoreKit
    /// carries as `Transaction.Offer.id` for a code offer.
    ///
    /// It names the *offer*, not the code that was typed: every code created under
    /// one offer reports the same name. A campaign that wants numbers per creator
    /// therefore gives each creator an offer of their own.
    public let offerID: String?

    public init(plan: SubscriptionPlan, offerID: String?) {
        self.plan = plan
        self.offerID = offerID
    }
}

extension OfferCodeRedemption {

    /// A redemption, or `nil` for a transaction that is not one.
    ///
    /// Four things rule a transaction out:
    /// - It did not come through a code offer: an ordinary purchase, the yearly
    ///   plan's introductory trial, a promotional offer.
    /// - It is a renewal. A pay-as-you-go code discounts several billing periods,
    ///   and every renewal inside the offer carries the same code offer, so without
    ///   this a code discounting three months would report three redemptions.
    /// - It has been refunded or revoked. StoreKit delivers the same transaction
    ///   again with a revocation date, and that is not a second redemption.
    /// - It is not for a plan. The colour morph can take a code too, but its
    ///   transaction is left unfinished until a tank spends it, and StoreKit replays
    ///   unfinished transactions on every launch, so reporting it here would count
    ///   one redemption once per launch. A plan's transaction is finished the moment
    ///   the listener handles it, and is delivered exactly once.
    ///
    /// Takes the fields rather than the `Transaction`, which has no public
    /// initializer, so the rule can be tested without StoreKit.
    init?(
        productID: String,
        offerType: Transaction.OfferType?,
        offerID: String?,
        reason: Transaction.Reason,
        isRevoked: Bool
    ) {
        guard
            offerType == .code,
            reason == .purchase,
            !isRevoked,
            let plan = SubscriptionPlan.allCases.first(where: { $0.productID == productID })
        else { return nil }
        self.init(plan: plan, offerID: offerID)
    }

    init?(transaction: Transaction) {
        self.init(
            productID: transaction.productID,
            offerType: transaction.offer?.type,
            offerID: transaction.offer?.id,
            reason: transaction.reason,
            isRevoked: transaction.revocationDate != nil
        )
    }
}

extension OfferCodeRedemption {

    /// Redemptions in the order the listener handled them.
    ///
    /// Created at first use and buffered, rather than when a consumer attaches, for
    /// the reason `NotificationPresenter` buffers its taps: the ordering is against
    /// us. A code redeemed outside the app is handed to the listener as soon as the
    /// app launches, and on a fresh install that is during onboarding, before
    /// `AppFeature` exists to subscribe.
    private static let feed = AsyncStream<OfferCodeRedemption>.makeStream(
        bufferingPolicy: .bufferingNewest(8)
    )

    /// Single-consumer (`AppFeature`, once per process at launch).
    public static var redemptions: AsyncStream<OfferCodeRedemption> { feed.stream }

    /// Called by the transaction listener, and by nothing else.
    static func report(_ redemption: OfferCodeRedemption) {
        feed.continuation.yield(redemption)
    }
}
