import Foundation
import Testing

@testable import Models

/// `HealthAuthorizationFailure` turns whatever `requestAuthorization` threw into
/// a stable, groupable code. The behaviour that matters: a HealthKit error is
/// named, an unrecognised HealthKit code is still identifiable, an error from
/// outside HealthKit keeps its own domain and code, and none of them ever leak a
/// localized message.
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
        // No named code may render as the empty-domain fallback, or a named
        // failure and an unidentifiable one would share a row in analytics.
        #expect(!expected.values.contains(where: { $0.hasPrefix("unknown") }))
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

    @Test("an error from outside HealthKit keeps its own domain and code")
    func foreignErrorsStayIdentifiable() {
        // The case this exists for. The only production failure recorded after
        // the type shipped was a non-HealthKit error, and the bucket that used
        // to swallow it said nothing beyond "not HealthKit" - the same failure
        // `otherHealthKit` was written to avoid, one layer further in.
        let cocoa = NSError(domain: "NSCocoaErrorDomain", code: 4097)
        #expect(HealthAuthorizationFailure.classify(cocoa) == .unknown(domain: "NSCocoaErrorDomain", code: 4097))
        #expect(HealthAuthorizationFailure.analyticsCode(for: cocoa) == "nscocoaerrordomain_4097")

        // A same-numbered code in a neighbouring domain must not be mistaken for
        // HealthKit's - the domain is half the match - and must stay
        // distinguishable from every other stranger rather than joining one
        // anonymous bucket with them. HealthKit's own daemon errors surface
        // under adjacent domains, so this is the realistic shape, not a contrivance.
        let neighbour = NSError(domain: "com.apple.healthkit.other", code: 2)
        #expect(HealthAuthorizationFailure.classify(neighbour) == .unknown(domain: "com.apple.healthkit.other", code: 2))
        #expect(HealthAuthorizationFailure.analyticsCode(for: neighbour) == "com_apple_healthkit_other_2")

        // Negative codes are the norm outside HealthKit (URLError, POSIX), so
        // the number is rendered as-is rather than being made ASCII-tidy.
        let url = NSError(domain: "NSURLErrorDomain", code: -1009)
        #expect(HealthAuthorizationFailure.analyticsCode(for: url) == "nsurlerrordomain_-1009")
    }

    @Test("a foreign error's localized message never reaches the code")
    func foreignErrorsNeverLeakTheirText() {
        struct Foreign: Error, LocalizedError {
            var errorDescription: String? { "Der Vorgang konnte nicht abgeschlossen werden." }
        }

        // HealthKit and Foundation localize their descriptions, so passing text
        // through would produce one string per shipped language for a single
        // failure - the unbounded cardinality the code exists to prevent. A
        // domain and a code are not text, which is why carrying those is not a
        // reversal of that rule.
        //
        // Asserted as an invariant rather than a literal: a Swift error that
        // isn't a `CustomNSError` bridges to a domain derived from its type
        // name, and for a function-local type like this one that name is not a
        // stable string to pin.
        let code = HealthAuthorizationFailure.analyticsCode(for: Foreign())
        #expect(!code.lowercased().contains("vorgang"))
        #expect(code.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") })
        #expect(!code.hasPrefix("_") && !code.hasSuffix("_"))
    }

    @Test("the domain token folds punctuation and case without leading or trailing separators")
    func domainTokensAreTidy() {
        // The domain is whatever threw, not necessarily a tidy reverse-DNS
        // string, and it lands in an analytics property that has to group.
        #expect(HealthAuthorizationFailure.domainToken(for: "NSCocoaErrorDomain") == "nscocoaerrordomain")
        #expect(HealthAuthorizationFailure.domainToken(for: "com.apple.healthkit.other") == "com_apple_healthkit_other")
        #expect(HealthAuthorizationFailure.domainToken(for: "  ..Weird--Domain..  ") == "weird_domain")

        // An `NSError` always carries a domain, but `classify` accepts any
        // `Error` and the bridge is the caller's, so the empty case degrades to
        // the old bucket name rather than to a bare leading underscore.
        #expect(HealthAuthorizationFailure.domainToken(for: "") == "unknown")
        #expect(HealthAuthorizationFailure.analyticsCode(for: NSError(domain: "", code: 3)) == "unknown_3")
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
