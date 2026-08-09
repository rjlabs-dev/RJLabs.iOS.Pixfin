import Foundation
import Testing

@testable import SharedUI

/// `LegalDocumentView` embeds a `WebView` loading a hosted page, which isn't
/// deterministically snapshot-testable (async, network-dependent). This locks the
/// URL contract instead: the screen must point at the unlisted Pixfin legal pages
/// on the studio site. The push/binding behavior is covered by the Settings and
/// Paywall reducer tests.
///
/// The exact-match assertions below are deliberately brittle. This URL is the one
/// piece of the app whose meaning is decided by a file on a web server, so a
/// change here silently changes what shipped builds render — these tests are what
/// force that to be a conscious edit rather than a one-character slip.
@Suite
struct LegalDocumentTests {

    @Test("privacy + terms resolve to the hosted rjlabs.app/pixfin pages")
    func documentURLs() {
        #expect(LegalDocument.privacy.url.absoluteString == "https://rjlabs.app/pixfin/v1/privacy.html")
        #expect(LegalDocument.terms.url.absoluteString == "https://rjlabs.app/pixfin/v1/terms.html")
    }

    @Test("every document loads from a version-pinned path")
    func everyDocumentIsVersionPinned() {
        for document in LegalDocument.allCases {
            #expect(
                document.url.path().hasPrefix("/pixfin/v1/"),
                """
                \(document.rawValue) must load from a version-pinned path. A build \
                hardcodes this URL for its whole lifetime, so serving it from the \
                unversioned /pixfin/ path pushes every later page change onto \
                builds already on the App Store — which is what broke the shipped \
                build when the localized pages replaced the English-only ones \
                there. That path is now frozen in English for those builds. A page \
                change that alters shape gets a new segment and a bump here.
                """
            )
        }
    }

    @Test("allCases is exactly privacy then terms")
    func allCasesOrder() {
        #expect(LegalDocument.allCases == [.privacy, .terms])
    }
}
