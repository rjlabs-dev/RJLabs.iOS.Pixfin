//
//  HealthAuthorizationFailure.swift
//  Pixfin
//

import Foundation

/// Why a HealthKit authorization request failed, as a stable identifier that
/// analytics can group on.
///
/// A throw from `requestAuthorization` is a genuinely different outcome from the
/// user declining: a decline returns normally and is reported as
/// `granted: false`, so everything classified here is an error the app did not
/// expect. Without a code the failure event says only "it broke" - which is all
/// the two App Review sessions on 2026-08-30 and 2026-08-31 recorded, and
/// neither is diagnosable after the fact.
///
/// The code is what analytics carries, never `localizedDescription`: HealthKit
/// localizes its messages, so one failure would arrive under as many different
/// strings as the app has languages and nothing would aggregate. Same reasoning
/// as `SubscriptionError.analyticsCode`.
///
/// ## Why this matches a raw `NSError` instead of importing HealthKit
///
/// `Models` is linked into every product, the watch app included, and App Store
/// validation rejects an upload with ITMS-90683 when a bundle's binary so much
/// as *references* the HealthKit API without carrying the two
/// `NSHealth*UsageDescription` strings. That is exactly why the live service is
/// `#if os(iOS)`-guarded. Importing HealthKit here would put that reference back
/// into the watch binary and break the upload again, so the domain and codes are
/// matched numerically instead.
///
/// The numbers are not left to trust: `HKError.Code` is frozen public API, and
/// `HealthAuthorizationFailureCodePinTests` (in `AppDependenciesTests`, which is
/// iOS-only and may import HealthKit) drives every case below through a real
/// `HKError`, so drift fails the suite rather than silently mislabelling a
/// failure.
public enum HealthAuthorizationFailure: Hashable, Sendable {

    /// The device cannot do HealthKit at all.
    case healthDataUnavailable
    /// Health is restricted by MDM, Screen Time or parental controls. The most
    /// likely cause on a managed device, App Review's included.
    case healthDataRestricted
    case invalidArgument
    case authorizationDenied
    case authorizationNotDetermined
    /// The store could not be read - typically a locked device.
    case databaseInaccessible
    case userCanceled
    /// Authorization the app declares it requires was refused.
    case requiredAuthorizationDenied

    /// A HealthKit-domain error whose code isn't named above.
    ///
    /// Deliberately carries the code rather than collapsing into `unknown`.
    /// The whole point of this type is that the *next* unexplained failure is
    /// identifiable, and a bucket that hides the one code we have never seen
    /// would fail at precisely that job. Cardinality stays bounded because
    /// `HKError.Code` is a closed set; promote a case here once one shows up.
    case otherHealthKit(code: Int)

    /// Not a HealthKit error at all - something else reached the authorization
    /// path.
    ///
    /// Carries the domain and code for the same reason `otherHealthKit` carries
    /// its number, and the bucket this replaces is why: the one production
    /// failure recorded after this type shipped (2.0.1 build 2, 2026-08-31)
    /// landed here, so the code said only "not HealthKit" and the type fell one
    /// layer short of the job it was written for.
    ///
    /// This does not reopen the cardinality the type guards against. That guard
    /// is about the error's *message*, which is localized and unbounded; a
    /// domain is a compile-time constant in whatever framework threw, and a code
    /// is an integer. The pair is as bounded as `HKError.Code` is - and it is
    /// what separates HealthKit's own neighbouring domains from each other,
    /// which is where an authorization throw most plausibly comes from when it
    /// isn't `com.apple.healthkit` itself.
    case unknown(domain: String, code: Int)
}

extension HealthAuthorizationFailure {

    /// Stable, groupable identifier - what analytics records instead of a message.
    public var analyticsCode: String {
        switch self {
        case .healthDataUnavailable:       return "health_data_unavailable"
        case .healthDataRestricted:        return "health_data_restricted"
        case .invalidArgument:             return "invalid_argument"
        case .authorizationDenied:         return "authorization_denied"
        case .authorizationNotDetermined:  return "authorization_not_determined"
        case .databaseInaccessible:        return "database_inaccessible"
        case .userCanceled:                return "user_canceled"
        case .requiredAuthorizationDenied: return "required_authorization_denied"
        case let .otherHealthKit(code):    return "healthkit_\(code)"
        case let .unknown(domain, code):   return "\(Self.domainToken(for: domain))_\(code)"
        }
    }

    /// Classifies any error reaching a HealthKit authorization path. Anything
    /// outside HealthKit's domain keeps its own domain and code as `unknown`,
    /// never its text - the text is what carries the unbounded cardinality this
    /// type exists to prevent, not the identifiers.
    public static func classify(_ error: any Error) -> Self {
        let nsError = error as NSError
        guard nsError.domain == healthKitErrorDomain else {
            return .unknown(domain: nsError.domain, code: nsError.code)
        }

        switch nsError.code {
        case HealthKitCode.healthDataUnavailable:       return .healthDataUnavailable
        case HealthKitCode.healthDataRestricted:        return .healthDataRestricted
        case HealthKitCode.invalidArgument:             return .invalidArgument
        case HealthKitCode.authorizationDenied:         return .authorizationDenied
        case HealthKitCode.authorizationNotDetermined:  return .authorizationNotDetermined
        case HealthKitCode.databaseInaccessible:        return .databaseInaccessible
        case HealthKitCode.userCanceled:                return .userCanceled
        case HealthKitCode.requiredAuthorizationDenied: return .requiredAuthorizationDenied
        default:                                        return .otherHealthKit(code: nsError.code)
        }
    }

    /// Convenience for the call sites, mirroring `SubscriptionError.analyticsCode(for:)`.
    public static func analyticsCode(for error: any Error) -> String {
        classify(error).analyticsCode
    }

    /// Folds an error domain into the lowercase snake_case shape the named codes
    /// already use, so `NSCocoaErrorDomain` groups as `nscocoaerrordomain`
    /// rather than arriving with capitals and dots that read as a different
    /// vocabulary in the same property.
    ///
    /// Runs of anything that isn't an ASCII letter or digit collapse to a single
    /// `_`, and the result never leads or trails with one. Restricting to ASCII
    /// is deliberate: a Swift error that isn't a `CustomNSError` bridges to a
    /// domain derived from its type name, so the input isn't guaranteed to be a
    /// tidy reverse-DNS string.
    static func domainToken(for domain: String) -> String {
        var token = ""
        var pendingSeparator = false
        for character in domain.lowercased() {
            guard character.isASCII, character.isLetter || character.isNumber else {
                pendingSeparator = true
                continue
            }
            if pendingSeparator, !token.isEmpty { token.append("_") }
            pendingSeparator = false
            token.append(character)
        }
        // An `NSError` always has a domain, but `classify` takes `any Error` and
        // the bridge is the caller's, not ours - so an empty one degrades to the
        // old bucket name rather than to a leading underscore.
        return token.isEmpty ? "unknown" : token
    }

    /// `HKError.errorDomain`.
    static let healthKitErrorDomain = "com.apple.healthkit"

    /// `HKError.Code` raw values. Restated rather than imported for the
    /// ITMS-90683 reason in the type's documentation, and pinned to the real
    /// enum by the code-pin test named there.
    enum HealthKitCode {
        static let healthDataUnavailable       = 1
        static let healthDataRestricted        = 2
        static let invalidArgument             = 3
        static let authorizationDenied         = 4
        static let authorizationNotDetermined  = 5
        static let databaseInaccessible        = 6
        static let userCanceled                = 7
        static let requiredAuthorizationDenied = 10
    }
}
