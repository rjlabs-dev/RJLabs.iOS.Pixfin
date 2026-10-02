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

    /// v2, not v1: the v1 pages say Pixfin logs water and writes it to Apple
    /// Health, which stays true for the builds up to 2.3.0 that read them and
    /// stopped being true when 3.0.0 removed water logging.
    @Test("privacy + terms resolve to the hosted rjlabs.app/pixfin pages")
    func documentURLs() {
        #expect(LegalDocument.privacy.url.absoluteString == "https://rjlabs.app/pixfin/v2/privacy.html")
        #expect(LegalDocument.terms.url.absoluteString == "https://rjlabs.app/pixfin/v2/terms.html")
    }

    @Test("every document loads from a version-pinned path")
    func everyDocumentIsVersionPinned() {
        for document in LegalDocument.allCases {
            // ["/", "pixfin", "v2", "privacy.html"]
            let components = document.url.pathComponents
            let segment = components.count == 4 ? components[2] : ""
            #expect(
                components.count == 4 && components[1] == "pixfin"
                    && segment.hasPrefix("v") && Int(segment.dropFirst()) != nil,
                """
                \(document.rawValue) must load from a version-pinned path \
                (/pixfin/vN/). A build hardcodes this URL for its whole lifetime, \
                so serving it from the unversioned /pixfin/ path pushes every \
                later page change onto builds already on the App Store - which is \
                what broke the shipped build when the localized pages replaced the \
                English-only ones there. That path is now frozen in English for \
                those builds. A change the builds on the current segment must not \
                see gets a new segment and a bump here.
                """
            )
        }
    }

    @Test("allCases is exactly privacy then terms")
    func allCasesOrder() {
        #expect(LegalDocument.allCases == [.privacy, .terms])
    }
}
