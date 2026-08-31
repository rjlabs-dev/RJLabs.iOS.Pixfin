#if os(iOS)
import Foundation
import HealthKit
import Models
import Testing

/// Pins `HealthAuthorizationFailure` to the real `HKError`.
///
/// `Models` restates HealthKit's domain and codes numerically rather than
/// importing the framework, because `Models` is linked into the watch binary and
/// a HealthKit reference there fails App Store validation with ITMS-90683. That
/// leaves the numbers unverified at their definition site, so they are verified
/// here instead: this target is iOS-only and already links HealthKit, so it can
/// build genuine `HKError` values and drive them through the classifier.
///
/// A mismatch means every affected failure is silently mislabelled in analytics
/// while still looking like a valid code, which is the one failure mode a bare
/// constant can't announce.
struct HealthAuthorizationFailureCodePinTests {

    /// Every code the classifier names, paired with the `HKError` case it claims
    /// to be. Deliberately written as real enum cases, not raw numbers - the
    /// numbers are what's under test.
    private static let named: [(HKError.Code, HealthAuthorizationFailure, String)] = [
        (.errorHealthDataUnavailable,       .healthDataUnavailable,       "health_data_unavailable"),
        (.errorHealthDataRestricted,        .healthDataRestricted,        "health_data_restricted"),
        (.errorInvalidArgument,             .invalidArgument,             "invalid_argument"),
        (.errorAuthorizationDenied,         .authorizationDenied,         "authorization_denied"),
        (.errorAuthorizationNotDetermined,  .authorizationNotDetermined,  "authorization_not_determined"),
        (.errorDatabaseInaccessible,        .databaseInaccessible,        "database_inaccessible"),
        (.errorUserCanceled,                .userCanceled,                "user_canceled"),
        (.errorRequiredAuthorizationDenied, .requiredAuthorizationDenied, "required_authorization_denied"),
    ]

    @Test("a real HKError classifies to the case it is named for")
    func realHealthKitErrorsClassifyCorrectly() {
        for (code, expected, identifier) in Self.named {
            // The genuine article, bridged exactly as a throw from
            // `requestAuthorization` would reach the call site.
            let error = HKError(code)
            #expect(HealthAuthorizationFailure.classify(error) == expected)
            #expect(HealthAuthorizationFailure.analyticsCode(for: error) == identifier)
        }
    }

    @Test("the domain restated in Models is HealthKit's own")
    func domainMatches() {
        // Half the match is the domain: if Models drifted from HKError.errorDomain
        // every HealthKit failure would fall through to `unknown` and the codes
        // above would never be reached. `classify` returning a named case for an
        // error built on HealthKit's own domain constant is that assertion.
        let error = NSError(domain: HKError.errorDomain, code: HKError.Code.errorHealthDataRestricted.rawValue)
        #expect(HealthAuthorizationFailure.classify(error) == .healthDataRestricted)
    }

    @Test("a HealthKit code Models does not name still reports its number")
    func unnamedCodesFallThroughWithTheirNumber() {
        // `errorNoData` is deliberately unnamed - it can't come from an
        // authorization request. It must still arrive identifiable rather than
        // as `unknown`, so the next unexplained failure is diagnosable.
        let code = HKError.Code.errorNoData.rawValue
        #expect(HealthAuthorizationFailure.classify(HKError(.errorNoData)) == .otherHealthKit(code: code))
        #expect(HealthAuthorizationFailure.analyticsCode(for: HKError(.errorNoData)) == "healthkit_\(code)")
    }
}
#endif
