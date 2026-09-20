//
//  SubscriptionError.swift
//  Pixfin
//
//  Created by Rokas on 28/04/2026.
//

import Foundation

public enum SubscriptionError: Error, Hashable, Sendable {
    case productNotFound

    /// The buyer tapped Cancel on a payment sheet they actually saw -
    /// `Product.PurchaseResult.userCancelled`, and for a restore the dismissal of
    /// the App Store sign-in sheet.
    case cancelled

    /// StoreKit refused the purchase request and reported it as a cancellation -
    /// a *thrown* `StoreKitError.userCancelled` rather than a result.
    ///
    /// Split out from `cancelled` because collapsing the two hid a live defect for
    /// three weeks: every purchase attempt on an App Store build came back
    /// "cancelled" between 51 and 685 ms after the tap, which is less time than
    /// Apple's sheet takes to animate in, while the identical code against sandbox
    /// took 3 to 14 s and completed. A funnel that cannot tell "the buyer said no"
    /// from "the sheet never opened" reads the second as the first and reports
    /// healthy user behaviour over a bug.
    ///
    /// It is deliberately *not* treated as a cancellation downstream: it earns the
    /// generic failure message rather than "Purchase canceled" (which would be a
    /// lie - nothing was cancelled), carries an `error_code` into analytics, and
    /// never earns the transaction-abandonment offer, since offering a cheaper
    /// plan to someone who was never shown a price is meaningless.
    case storeKitCancelled

    case pending
    case unknown
}

extension SubscriptionError: LocalizedError {

    /// A readable description so `error.localizedDescription` is meaningful in
    /// logs — instead of Foundation's default "operation couldn't be completed"
    /// boilerplate. Deliberately hardcoded English, not catalog-localized: these
    /// strings are never shown to the user (the paywall / Settings map to their
    /// own localized copy). **Not for analytics** — see `analyticsCode`.
    public var errorDescription: String? {
        switch self {
        case .productNotFound: return "This subscription isn't available right now."
        case .cancelled:       return "The purchase was cancelled."
        case .storeKitCancelled:
            return "The App Store couldn't open the purchase sheet."
        case .pending:         return "Your purchase is awaiting approval."
        case .unknown:         return "Something went wrong. Please try again."
        }
    }
}

extension SubscriptionError {

    /// Stable, groupable identifier for a failure — what analytics records
    /// instead of a message.
    ///
    /// A `localizedDescription` cannot do this job. StoreKit and Foundation
    /// errors localize theirs, so one failure arrives under as many different
    /// strings as the app has languages and nothing aggregates; the set is also
    /// unbounded, since any error at all can reach these paths. A closed enum of
    /// codes groups, and `unknown` keeps the cardinality finite no matter what
    /// turns up.
    public var analyticsCode: String {
        switch self {
        case .productNotFound: return "product_not_found"
        case .cancelled:       return "cancelled"
        case .storeKitCancelled: return "storekit_cancelled"
        case .pending:         return "pending"
        case .unknown:         return "unknown"
        }
    }

    /// Classifies any error reaching a purchase / restore path. Anything that
    /// isn't one of ours is `unknown` — deliberately one bucket rather than the
    /// error's own text, because the alternative is exactly the unbounded
    /// cardinality this exists to prevent.
    public static func analyticsCode(for error: any Error) -> String {
        (error as? SubscriptionError)?.analyticsCode ?? SubscriptionError.unknown.analyticsCode
    }
}
