import Foundation
import Testing

@testable import SharedUI

/// `LegalDocumentView` embeds a `WebView` loading a hosted page, which isn't
/// deterministically snapshot-testable (async, network-dependent). This locks the
/// URL contract instead: the screen must point at the unlisted Pixfin legal pages
/// on the studio site. The push/binding behavior is covered by the Settings and
/// Paywall reducer tests.
@Suite
struct LegalDocumentTests {

    @Test("privacy + terms resolve to the hosted rjlabs.app/pixfin pages")
    func documentURLs() {
        #expect(LegalDocument.privacy.url.absoluteString == "https://rjlabs.app/pixfin/privacy.html")
        #expect(LegalDocument.terms.url.absoluteString == "https://rjlabs.app/pixfin/terms.html")
    }

    @Test("allCases is exactly privacy then terms")
    func allCasesOrder() {
        #expect(LegalDocument.allCases == [.privacy, .terms])
    }
}
