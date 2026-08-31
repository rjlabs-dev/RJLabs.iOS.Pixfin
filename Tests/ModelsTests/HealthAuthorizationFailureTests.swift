import Foundation
import Testing

@testable import Models

/// `HealthAuthorizationFailure` turns whatever `requestAuthorization` threw into
/// a stable, groupable code. The behaviour that matters: a HealthKit error is
/// named, an unrecognised HealthKit code is still identifiable, and anything
/// else collapses to one bucket rather than leaking a localized message.
struct HealthAuthorizationFailureTests {

    private static let domain = "com.apple.healthkit"

    private func healthKitError(_ code: Int) -> NSError {
        NSError(domain: Self.domain, code: code)
    }

    @Test("each named HealthKit code maps to its own stable snake_case identifier")
    func namedCodesAreDistinctAndStable() {
        // Pinned literally rather than derived from the case names: these ship
        // into event payloads, so a rename would silently split a metric's
        // history in two and a computed test would happily follow it.
        let expected: [Int: String] = [
            1: "health_data_unavailable",
            2: "health_data_restricted",
            3: "invalid_argument",
            4: "authorization_denied",
            5: "authorization_not_determined",
            6: "database_inaccessible",
            7: "user_canceled",
            10: "required_authorization_denied",
        ]

        for (code, identifier) in expected {
            #expect(HealthAuthorizationFailure.analyticsCode(for: healthKitError(code)) == identifier)
        }

        #expect(Set(expected.values).count == expected.count)
        #expect(!expected.values.contains("unknown"))
    }

    @Test("an unnamed HealthKit code keeps its number instead of collapsing to `unknown`")
    func unnamedHealthKitCodesStayIdentifiable() {
        // The reason this type exists is that a failure nobody has seen before
        // should still be diagnosable. Folding an unrecognised HealthKit code
        // into `unknown` would fail at exactly that job, and cardinality stays
        // bounded because `HKError.Code` is a closed set.
        #expect(HealthAuthorizationFailure.classify(healthKitError(11)) == .otherHealthKit(code: 11))
        #expect(HealthAuthorizationFailure.analyticsCode(for: healthKitError(11)) == "healthkit_11")
    }

    @Test("an error from outside HealthKit collapses to `unknown`, never to its own text")
    func foreignErrorsCollapseToUnknown() {
        struct Foreign: Error, LocalizedError {
            var errorDescription: String? { "Der Vorgang konnte nicht abgeschlossen werden." }
        }

        // HealthKit and Foundation localize their descriptions, so passing text
        // through would produce one string per shipped language for a single
        // failure - the unbounded cardinality the code exists to prevent.
        #expect(HealthAuthorizationFailure.analyticsCode(for: Foreign()) == "unknown")
        #expect(HealthAuthorizationFailure.classify(Foreign()) == .unknown)

        // A same-numbered code in a different domain must not be mistaken for
        // HealthKit's: the domain is half the match.
        let impostor = NSError(domain: "com.apple.healthkit.other", code: 2)
        #expect(HealthAuthorizationFailure.analyticsCode(for: impostor) == "unknown")
    }

    @Test("classification survives the Swift-to-NSError bridge for a CustomNSError")
    func customNSErrorBridgesItsDomainAndCode() {
        // This is the shape a real HKError takes when it reaches the call site,
        // and the shape the Onboarding test uses to stand in for one.
        struct Bridged: Error, CustomNSError {
            static var errorDomain: String { "com.apple.healthkit" }
            let errorCode: Int
        }

        #expect(HealthAuthorizationFailure.analyticsCode(for: Bridged(errorCode: 2)) == "health_data_restricted")
    }
}
