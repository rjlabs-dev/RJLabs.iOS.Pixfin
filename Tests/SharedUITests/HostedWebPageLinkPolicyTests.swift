import Foundation
import Testing

@testable import SharedUI

/// Which links the in-app web screen hands to the system instead of loading.
///
/// The rule is only exercisable at runtime by tapping a link inside a live
/// `WebView`, which no test harness drives - so the policy is a pure function
/// and this suite is where it is actually pinned.
struct HostedWebPageLinkPolicyTests {

    @Test(
        "App Store links are handed to the system",
        arguments: [
            // The landing page's own download button.
            "https://apps.apple.com/us/app/pixfin-fish-tank-pet-tracker/id6778206531",
            // No storefront segment, and the write-review query the Settings row uses.
            "https://apps.apple.com/app/id6778206531?action=write-review",
            // Pre-2019 host, still present in older links.
            "https://itunes.apple.com/us/app/id6778206531",
            // Host casing is not something a link author guarantees.
            "https://APPS.APPLE.COM/us/app/id6778206531",
        ]
    )
    func appStoreLinksOpenExternally(link: String) {
        // These load fine in a WebView - as Apple's *web* preview, whose Get
        // button does nothing useful on a chrome-less screen. That is why the
        // rule is about the host rather than about whether the load succeeds.
        #expect(HostedWebPageLinkPolicy.opensExternally(URL(string: link)!))
    }

    @Test(
        "schemes that name another app are handed to the system",
        arguments: [
            // Live links today: both legal pages and the support page carry one.
            "mailto:hello@rjlabs.app",
            "mailto:support@rjlabs.app?subject=Pixfin%20Support",
            "tel:+37063027805",
            "itms-apps://apps.apple.com/app/id6778206531",
        ]
    )
    func appSchemesOpenExternally(link: String) {
        #expect(HostedWebPageLinkPolicy.opensExternally(URL(string: link)!))
    }

    @Test(
        "ordinary pages load in place",
        arguments: [
            // Every page the app actually shows.
            "https://rjlabs.app/apps/pixfin/",
            "https://rjlabs.app/apps/pixfin/de/",
            "https://rjlabs.app/pixfin/v1/privacy.html",
            "https://rjlabs.app/pixfin/support.html",
            // Off-site, but a page: the policy is not "anything that leaves the
            // studio site", because a chrome-less screen with a back chevron can
            // still show one.
            "https://www.apple.com/legal/",
            // A host that merely *contains* an App Store host is not one.
            "https://apps.apple.com.example.com/phish",
        ]
    )
    func ordinaryPagesLoadInPlace(link: String) {
        #expect(HostedWebPageLinkPolicy.opensExternally(URL(string: link)!) == false)
    }

    @Test(
        "schemes the web view uses internally are never cancelled",
        arguments: ["about:blank", "data:text/plain,hello", "blob:https://rjlabs.app/abc"]
    )
    func internalSchemesLoadInPlace(link: String) {
        // The hand-off list is explicit rather than "anything that isn't http"
        // precisely so these keep working. Cancelling `about:blank` would break
        // the web view's own frame setup.
        #expect(HostedWebPageLinkPolicy.opensExternally(URL(string: link)!) == false)
    }

    @Test("a URL with no scheme loads in place")
    func schemelessLoadsInPlace() {
        #expect(HostedWebPageLinkPolicy.opensExternally(URL(string: "/apps/pixfin/de/")!) == false)
    }
}
