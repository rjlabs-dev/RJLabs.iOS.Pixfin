import Testing

@testable import SharedUI

/// The marker the in-app web screen puts in its user agent.
///
/// It is pinned here because the thing that reads it lives in another
/// repository: the landing page hides its own header when it finds this string,
/// so a rename compiles cleanly on this side and silently brings the header
/// back on the other. Nothing else in the app can catch that.
struct HostedWebPageUserAgentTests {

    @Test("the app names itself in the user agent as the landing page expects")
    func userAgentApplicationNameIsTheAgreedMarker() {
        // Matched with `indexOf` on the page, so a suffix would be fine and a
        // different word would not. Change this only alongside that page.
        #expect(HostedWebPageView.userAgentApplicationName == "Pixfin")
    }

    @Test("the marker is a bare token, so it survives being appended to a UA string")
    func markerIsSubstringSafe() {
        let marker = HostedWebPageView.userAgentApplicationName
        // WebKit appends the value to a longer string, and the page looks for it
        // inside one - so whitespace or a separator would either break the match
        // or split the token the page greps for.
        #expect(marker.isEmpty == false)
        #expect(marker.contains(where: \.isWhitespace) == false)
        #expect(marker.allSatisfy { $0.isLetter || $0.isNumber } )
    }
}
