import Foundation
import Testing

@testable import AppDependencies

struct WidgetDeepLinkTests {

    @Test("url(family:) round-trips through family(from:)", arguments: WidgetFamilyKind.allCases)
    func roundTrip(_ family: WidgetFamilyKind) {
        let url = WidgetDeepLink.url(family: family)
        #expect(WidgetDeepLink.family(from: url) == family)
    }

    @Test("family(from:) rejects URLs that aren't a widget deep link")
    func rejectsUnrelated() {
        let unrelated = [
            "https://example.com",
            "pixfin://gallery?family=system_small",      // wrong host
            "pixfin://widget",                            // no family
            "pixfin://widget?family=not_a_real_family",  // unknown family
            "pixfin://widget?other=system_small",         // wrong query key
        ]
        for string in unrelated {
            #expect(WidgetDeepLink.family(from: URL(string: string)!) == nil)
        }
    }
}
