import Foundation
import Testing

@testable import Models

/// `SubscriptionError` conforms to `LocalizedError` so `localizedDescription`
/// is a meaningful string (surfaced in analytics as
/// `*_restore_failed.error_message`) rather than Foundation's default
/// "operation couldn't be completed" boilerplate.
struct SubscriptionErrorTests {

    @Test("every case has a non-empty errorDescription")
    func everyCaseHasDescription() {
        for error: SubscriptionError in [.productNotFound, .cancelled, .pending, .unknown] {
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
}
