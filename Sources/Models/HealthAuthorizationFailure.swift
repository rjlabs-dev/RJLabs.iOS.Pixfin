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

    /// Not a HealthKit error at all.
    case unknown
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
        case .unknown:                     return "unknown"
        }
    }

    /// Classifies any error reaching a HealthKit authorization path. Anything
    /// outside HealthKit's domain is `unknown` - deliberately one bucket rather
    /// than the error's own text, which is the unbounded cardinality this type
    /// exists to prevent.
    public static func classify(_ error: any Error) -> Self {
        let nsError = error as NSError
        guard nsError.domain == healthKitErrorDomain else { return .unknown }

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
