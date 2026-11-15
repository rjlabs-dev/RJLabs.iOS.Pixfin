import Foundation
import Models
import StoreKit
import Testing

@testable import AppDependencies

/// Drives real StoreKit errors through the purchase path's classifier.
///
/// `Models` can't import StoreKit, so the mapping lives in `AppDependencies` and
/// is checked here against the genuine error values. Before it existed every
/// one of these reported `error_code: unknown`, which is all two instant
/// purchase failures in production could say.
struct StoreKitFailureClassificationTests {

    private static let storeKitErrors: [(StoreKitError, StoreKitFailure)] = [
        (.networkError(URLError(.notConnectedToInternet)), .networkError),
        (.systemError(NSError(domain: "test", code: 1)),   .systemError),
        (.notAvailableInStorefront,                        .notAvailableInStorefront),
        (.notEntitled,                                     .notEntitled),
        (.unsupported,                                     .unsupported),
        (.unknown,                                         .storeKitUnknown),
    ]

    private static let purchaseErrors: [(Product.PurchaseError, StoreKitFailure)] = [
        (.invalidQuantity,        .invalidQuantity),
        (.productUnavailable,     .productUnavailable),
        (.purchaseNotAllowed,     .purchaseNotAllowed),
        (.ineligibleForOffer,     .ineligibleForOffer),
        (.invalidOfferIdentifier, .invalidOfferIdentifier),
        (.invalidOfferPrice,      .invalidOfferPrice),
        (.invalidOfferSignature,  .invalidOfferSignature),
        (.missingOfferParameters, .missingOfferParameters),
    ]

    @Test("every StoreKitError classifies to the failure named for it")
    func storeKitErrorsClassify() {
        var cases = Self.storeKitErrors
        // Newer than the deployment target, so it can only be built where it exists.
        if #available(iOS 27.0, watchOS 27.0, *) {
            cases.append((.invalidPresentationContext, .invalidPresentationContext))
        }
        for (error, expected) in cases {
            #expect(StoreKitFailure(error) == expected)
            #expect(SubscriptionError.analyticsCode(for: SubscriptionServiceImpl.classified(error)) == expected.rawValue)
        }
    }

    @Test("every Product.PurchaseError classifies to the failure named for it")
    func purchaseErrorsClassify() {
        var cases = Self.purchaseErrors
        if #available(iOS 26.5, watchOS 26.5, *) {
            cases.append((.paymentMethodBindingConfigurationRequired, .paymentMethodBindingConfigurationRequired))
        }
        for (error, expected) in cases {
            #expect(StoreKitFailure(error) == expected)
            #expect(SubscriptionError.analyticsCode(for: SubscriptionServiceImpl.classified(error)) == expected.rawValue)
        }
    }

    @Test("an error that isn't StoreKit's passes through and still reports `unknown`")
    func foreignErrorsPassThrough() {
        let foreign = NSError(domain: NSURLErrorDomain, code: -1009)
        #expect(StoreKitFailure(foreign) == nil)
        let passed = SubscriptionServiceImpl.classified(foreign) as NSError
        #expect(passed.domain == NSURLErrorDomain)
        #expect(passed.code == -1009)
        #expect(SubscriptionError.analyticsCode(for: passed) == "unknown")
    }

    @Test("a thrown userCancelled is StoreKit refusing the request, never `storekit_unknown`")
    func thrownUserCancelledIsStoreKitCancelled() {
        #expect(StoreKitFailure(StoreKitError.userCancelled) == nil)
        let classified = SubscriptionServiceImpl.classified(StoreKitError.userCancelled)
        #expect((classified as? SubscriptionError) == .storeKitCancelled)
        #expect(SubscriptionError.analyticsCode(for: classified) == "storekit_cancelled")
    }

    @Test("our own errors are left as they are")
    func subscriptionErrorsAreUntouched() {
        let classified = SubscriptionServiceImpl.classified(SubscriptionError.pending)
        #expect((classified as? SubscriptionError) == .pending)
    }
}
