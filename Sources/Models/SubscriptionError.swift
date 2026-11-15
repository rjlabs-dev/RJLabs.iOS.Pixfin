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

    /// StoreKit threw something other than `userCancelled`, or handed back a
    /// transaction that failed verification. Which one is carried, so analytics
    /// can tell them apart.
    ///
    /// These used to all land in `unknown`. Two production purchase attempts,
    /// both Japanese buyers on the yearly plan (2026-11-05 and 2026-11-15), failed
    /// in the same second as the tap with `error_code: unknown`, so the code said
    /// only that StoreKit refused before any sheet appeared, and not whether it
    /// was a Screen Time restriction, a product missing from that storefront, or
    /// the network.
    case storeKitFailed(StoreKitFailure)

    case unknown
}

/// Why StoreKit refused a purchase, as a closed set analytics can group on.
///
/// One case per `StoreKitError` and `Product.PurchaseError` case, plus a
/// transaction that failed verification. `Models` never imports StoreKit, so the
/// mapping from the real errors lives beside the purchase call in
/// `AppDependencies`, where a test drives every case through it.
///
/// The raw values ship into event payloads: never rename one, since that splits
/// a metric's history in two.
public enum StoreKitFailure: String, Hashable, Sendable, CaseIterable {
    // `StoreKitError`
    case networkError             = "storekit_network_error"
    case systemError              = "storekit_system_error"
    case notAvailableInStorefront = "storekit_not_available_in_storefront"
    case notEntitled              = "storekit_not_entitled"
    case unsupported              = "storekit_unsupported"
    /// StoreKit had no usable scene to present the payment sheet in (iOS 27+).
    case invalidPresentationContext = "storekit_invalid_presentation_context"
    /// StoreKit's own `StoreKitError.unknown`, or a `StoreKitError` case newer
    /// than this enum. Distinct from `SubscriptionError.unknown`, which is an
    /// error that is not StoreKit's at all.
    case storeKitUnknown          = "storekit_unknown"

    // `Product.PurchaseError`
    case invalidQuantity          = "purchase_invalid_quantity"
    case productUnavailable       = "purchase_product_unavailable"
    /// The account may not make purchases - Screen Time's In-App Purchases set to
    /// Don't Allow, or a managed device.
    case purchaseNotAllowed       = "purchase_not_allowed"
    case ineligibleForOffer       = "purchase_ineligible_for_offer"
    case invalidOfferIdentifier   = "purchase_invalid_offer_identifier"
    case invalidOfferPrice        = "purchase_invalid_offer_price"
    case invalidOfferSignature    = "purchase_invalid_offer_signature"
    case missingOfferParameters   = "purchase_missing_offer_parameters"
    /// The payment method needs setting up before it can pay for this (iOS 26.5+).
    case paymentMethodBindingConfigurationRequired = "purchase_payment_method_binding_configuration_required"
    /// A `Product.PurchaseError` case newer than this enum.
    case purchaseUnknown          = "purchase_unknown"

    /// The purchase succeeded but its transaction failed Apple's on-device
    /// verification, so it is treated as not purchased.
    case unverifiedTransaction    = "unverified_transaction"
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
        case let .storeKitFailed(failure):
            return "The App Store refused the purchase (\(failure.rawValue))."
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
        case let .storeKitFailed(failure): return failure.rawValue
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
