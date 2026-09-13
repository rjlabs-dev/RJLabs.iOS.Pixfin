import ComposableArchitecture
import Foundation
import SwiftUI
#if os(iOS)
import WebKit
#endif

/// Which links a `HostedWebPageView` hands to the system instead of loading in
/// place.
///
/// The screen is chrome-less on purpose - a back chevron and nothing else - so
/// it is a good place to read one page and a bad place to browse. Two kinds of
/// link have to leave it, and both are real links on pages the app already
/// shows:
///
/// - **App Store links.** `apps.apple.com` loads perfectly well in a `WebView`,
///   as Apple's *web* preview of the listing - a page whose Get button does
///   nothing useful here. Handing it to the system opens the App Store app
///   instead. The landing page's download button is this case.
/// - **Schemes the web view cannot load at all.** A `mailto:` navigation inside
///   a `WebView` simply fails, silently: the tap looks broken. Both legal pages
///   carry a `mailto:` contact link and the support page carries another, so
///   this is a live dead-end on the screens that shipped before this rule, not
///   a hypothetical one.
///
/// Everything else is allowed through, including schemes the web view uses
/// internally (`about:`, `blob:`, `data:`) - the hand-off list is explicit
/// rather than "anything that isn't http", so nothing internal can be cancelled
/// by accident.
public enum HostedWebPageLinkPolicy {

    /// Schemes that name another app rather than a page. Deliberately a closed
    /// list; add to it only for a scheme iOS actually routes somewhere.
    private static let handOffSchemes: Set<String> = [
        "mailto", "tel", "sms", "facetime", "maps", "itms-apps", "itms-appss",
    ]

    /// Apple's two App Store web hosts. `itunes.apple.com` is the pre-2019
    /// form and still appears in older links.
    private static let appStoreHosts: Set<String> = ["apps.apple.com", "itunes.apple.com"]

    public static func opensExternally(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        if handOffSchemes.contains(scheme) { return true }
        guard scheme == "http" || scheme == "https" else { return false }
        guard let host = url.host()?.lowercased() else { return false }
        return appStoreHosts.contains(host)
    }
}

#if os(iOS)
/// Applies `HostedWebPageLinkPolicy` to every navigation the web view attempts.
///
/// `@Dependency` rather than `@Environment(\.openURL)`: the decider has to be
/// built when the `WebPage` is, which is before the view has an environment to
/// read. It resolves the live opener in the app and the unimplemented one under
/// test, which is what makes an accidental hand-off fail a test rather than
/// silently leave the app.
@MainActor
private struct ExternalLinkDecider: WebPage.NavigationDeciding {

    @Dependency(\.openURL) var openURL

    func decidePolicy(
        for action: WebPage.NavigationAction,
        preferences: inout WebPage.NavigationPreferences
    ) async -> WKNavigationActionPolicy {
        guard
            let url = action.request.url,
            HostedWebPageLinkPolicy.opensExternally(url)
        else { return .allow }

        await openURL(url)
        return .cancel
    }
}
#endif

/// A pushed, read-only in-app web screen: a `WebView` over a page hosted on the
/// studio site, wrapped in native chrome.
///
/// No `NavigationStack` of its own - it's a destination on the presenter's
/// stack, so the system supplies the back chevron and there is no close button.
/// Pages stay *inside* the app; the only things that leave are the links
/// `HostedWebPageLinkPolicy` hands to the app that owns them.
///
/// Lives in `SharedUI` so the surfaces that need it - Settings (the About rows)
/// and Paywall (the footer links) - can present the same screen without
/// depending on each other. [`LegalDocumentView`](LegalDocumentView.swift) is
/// the legal-copy wrapper around it; the Website row uses it directly.
public struct HostedWebPageView: View {

    /// The name WebKit appends to this screen's user-agent string, so a page can
    /// tell it is being read inside Pixfin rather than in a browser.
    ///
    /// **A contract with the `RJLabs.Web.RJLabs` repo, not a local detail.** The
    /// landing page carries a sticky header with the brand, in-page links and a
    /// Download button; all three are wrong here, where the screen already has a
    /// native bar titled Pixfin, the reader plainly has the app, and Download is
    /// an App Store link this screen hands straight to the App Store app. That
    /// page hides its own header when it finds this string. It is matched there
    /// with `indexOf`, so the value may gain a suffix (a version, say) but must
    /// keep this prefix.
    ///
    /// **Failing to match degrades to today's behaviour rather than breaking**:
    /// a page that does not look for it, or does not see it, simply renders as
    /// it does in a browser. The legal pages are that case already - they carry
    /// no header and no script, so this changes nothing for them.
    nonisolated static let userAgentApplicationName = "Pixfin"

    let url: URL
    /// The native inline nav title. Passed as a built `Text` rather than a key,
    /// because callers resolve their own keys against their own `Bundle.module`
    /// - the legal titles live in `SharedUI`'s catalog, the Website title in
    /// `Settings`'.
    let title: Text
    let accessibilityIdentifier: String

    #if os(iOS)
    /// The observable web-content model (iOS 26 WebKit-for-SwiftUI). Driving the
    /// `WebView` with an explicit `WebPage` - rather than `WebView(url:)` - is
    /// what exposes `isLoading` / `estimatedProgress`, the state the top
    /// progress bar reads. Loaded once via `.onLoad` so a re-appearance of the
    /// same pushed screen doesn't reload the page.
    ///
    /// Built with a navigation decider so App Store links and `mailto:` open in
    /// the app that owns them instead of dead-ending in here - see
    /// `HostedWebPageLinkPolicy` - and with a configuration that names the app
    /// in the user agent, per `userAgentApplicationName`.
    @State private var page = WebPage(
        configuration: HostedWebPageView.configuration,
        navigationDecider: ExternalLinkDecider()
    )

    @MainActor
    private static var configuration: WebPage.Configuration {
        var configuration = WebPage.Configuration()
        configuration.applicationNameForUserAgent = userAgentApplicationName
        return configuration
    }
    #endif

    public init(url: URL, title: Text, accessibilityIdentifier: String) {
        self.url = url
        self.title = title
        self.accessibilityIdentifier = accessibilityIdentifier
    }

    public var body: some View {
        content
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
    }

    @ViewBuilder
    private var content: some View {
        #if os(iOS)
        WebView(page)
            // Before the HTML paints, the web view's own backing is opaque white
            // - a jarring flash in Dark Mode. Hide that natural background and
            // put a semantic one behind it: `systemBackground` is white in Light
            // / black in Dark, matching the hosted page's own body color in both
            // modes, so the pre-load frame blends into the loaded page.
            .webViewContentBackground(.hidden)
            .background(Color(.systemBackground))
            .accessibilityIdentifier(accessibilityIdentifier)
            // A Safari-style determinate bar flush under the nav bar: it fills
            // with `estimatedProgress` while the page loads, then fades out when
            // loading completes. Overlaid (not stacked) so the web content never
            // shifts as the bar appears/disappears.
            .overlay(alignment: .top) {
                if page.isLoading {
                    ProgressView(value: page.estimatedProgress)
                        .progressViewStyle(.linear)
                        .animation(.linear(duration: 0.15), value: page.estimatedProgress)
                        .transition(.opacity)
                        .accessibilityLabel(Text("Legal.Loading", bundle: .module))
                }
            }
            .animation(.default, value: page.isLoading)
            .onLoad { _ = page.load(URLRequest(url: url)) }
        #else
        // `SharedUI` also compiles for watchOS, where WebKit's `WebView` is
        // unavailable. No hosted page is ever presented there; this keeps the
        // module building with a minimal link to the same page.
        Link(destination: url) { title }
            .accessibilityIdentifier(accessibilityIdentifier)
        #endif
    }
}
