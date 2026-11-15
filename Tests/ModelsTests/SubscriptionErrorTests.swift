import Foundation
import Testing

@testable import Models

/// `SubscriptionError` carries two separate strings for two separate audiences:
/// `errorDescription` for logs (readable prose, beating Foundation's "operation
/// couldn't be completed" boilerplate) and `analyticsCode` for analytics (a
/// stable, closed set that actually groups).
struct SubscriptionErrorTests {

    private static let allCases: [SubscriptionError] =
        [.productNotFound, .cancelled, .storeKitCancelled, .pending, .unknown]
            + StoreKitFailure.allCases.map { .storeKitFailed($0) }

    @Test("every case has a non-empty errorDescription")
    func everyCaseHasDescription() {
        for error in Self.allCases {
            #expect(error.errorDescription?.isEmpty == false)
        }
    }

    @Test("localizedDescription routes through errorDescription")
    func localizedDescriptionUsesErrorDescription() {
        #expect(
            SubscriptionError.cancelled.localizedDescription
                == SubscriptionError.cancelled.errorDescription
        )
    }

    @Test("analytics codes are distinct, stable snake_case identifiers")
    func analyticsCodesAreDistinctAndStable() {
        // Pinned literally rather than derived: these ship into event payloads,
        // so renaming one silently splits a metric's history in two. A test that
        // computed them from the case names would happily follow such a rename.
        #expect(SubscriptionError.productNotFound.analyticsCode == "product_not_found")
        #expect(SubscriptionError.cancelled.analyticsCode == "cancelled")
        #expect(SubscriptionError.storeKitCancelled.analyticsCode == "storekit_cancelled")
        #expect(SubscriptionError.pending.analyticsCode == "pending")
        #expect(SubscriptionError.unknown.analyticsCode == "unknown")

        let codes = Set(Self.allCases.map(\.analyticsCode))
        #expect(codes.count == Self.allCases.count)
    }

    @Test("a StoreKit refusal reports its own code, pinned literally")
    func storeKitFailureCodesAreStable() {
        let expected: [StoreKitFailure: String] = [
            .networkError:             "storekit_network_error",
            .systemError:              "storekit_system_error",
            .notAvailableInStorefront: "storekit_not_available_in_storefront",
            .notEntitled:              "storekit_not_entitled",
            .unsupported:              "storekit_unsupported",
            .invalidPresentationContext: "storekit_invalid_presentation_context",
            .storeKitUnknown:          "storekit_unknown",
            .invalidQuantity:          "purchase_invalid_quantity",
            .productUnavailable:       "purchase_product_unavailable",
            .purchaseNotAllowed:       "purchase_not_allowed",
            .ineligibleForOffer:       "purchase_ineligible_for_offer",
            .invalidOfferIdentifier:   "purchase_invalid_offer_identifier",
            .invalidOfferPrice:        "purchase_invalid_offer_price",
            .invalidOfferSignature:    "purchase_invalid_offer_signature",
            .missingOfferParameters:   "purchase_missing_offer_parameters",
            .paymentMethodBindingConfigurationRequired:
                "purchase_payment_method_binding_configuration_required",
            .purchaseUnknown:          "purchase_unknown",
            .unverifiedTransaction:    "unverified_transaction",
        ]
        #expect(Set(expected.keys) == Set(StoreKitFailure.allCases))
        for (failure, code) in expected {
            #expect(SubscriptionError.storeKitFailed(failure).analyticsCode == code)
            #expect(SubscriptionError.analyticsCode(for: SubscriptionError.storeKitFailed(failure)) == code)
        }
    }

    @Test("an error from outside our domain collapses to `unknown`, never to its own text")
    func foreignErrorsCollapseToUnknown() {
        struct Foreign: Error, LocalizedError {
            var errorDescription: String? { "Der Vorgang konnte nicht abgeschlossen werden." }
        }

        // The whole point of the code: any error at all can reach a purchase or
        // restore path, and StoreKit/Foundation localize their descriptions — so
        // passing the text through would produce one string per shipped language
        // for a single failure, and an unbounded set overall.
        #expect(SubscriptionError.analyticsCode(for: Foreign()) == "unknown")
        #expect(SubscriptionError.analyticsCode(for: SubscriptionError.pending) == "pending")
    }
}
