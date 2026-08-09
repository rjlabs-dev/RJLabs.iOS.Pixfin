import Foundation
import SwiftUI
#if os(iOS)
import WebKit
#endif

/// The two legal documents Pixfin renders in-app. The copy is hosted as
/// unlisted pages on the studio site (`rjlabs.app/pixfin/…`, `noindex`, not
/// linked from any nav) and loaded over HTTPS in a `WebView`, so the text can
/// be revised and republished without an App Store release. Lives in `SharedUI`
/// so every surface that needs it — Settings (About rows) and Paywall (footer) —
/// can present the same screen without depending on each other.
///
/// `Hashable` so it can drive `navigationDestination(item:)`; the system back
/// chevron clears the binding (no close button, no delegate — it's a pushed
/// leaf with no logic of its own). The native inline nav title stays around the
/// web content, so the screen still reads as native chrome.
public enum LegalDocument: String, Hashable, Sendable, Identifiable, CaseIterable {
    case privacy
    case terms

    public var id: String { rawValue }

    var navigationTitleKey: LocalizedStringKey {
        switch self {
        case .privacy: return "Legal.Privacy.Title"
        case .terms:   return "Legal.Terms.Title"
        }
    }

    /// The hosted page this document loads. Unlisted + `noindex` on the site, so
    /// it isn't discoverable by browsing rjlabs.app but is still reachable by the
    /// fixed URL the app holds (and by an App Store reviewer opening it directly).
    var url: URL {
        switch self {
        case .privacy: return Self.baseURL.appending(path: "privacy.html")
        case .terms:   return Self.baseURL.appending(path: "terms.html")
        }
    }

    /// Version-pinned on purpose. A build hardcodes this base for its whole
    /// lifetime, so a page change that suits the build being written can still
    /// break every build already on the App Store — which is what happened when
    /// the localized pages replaced the English-only ones at the unversioned
    /// path. Pinning means a shipped build keeps the segment it was compiled
    /// with, and so keeps rendering the page shape it shipped against: the
    /// unversioned path stays frozen in English for those builds, while this one
    /// serves the localized pages. Copy edits still go out without a release —
    /// that property is unchanged. Add a new segment and bump this only for a
    /// change that would break the builds pointing at the current one.
    private static let baseURL = URL(string: "https://rjlabs.app/pixfin/v1/")!
}

/// A pushed, read-only legal screen. No `NavigationStack` of its own — it's a
/// destination on the presenter's stack (Settings or the Paywall sheet), so the
/// system supplies the back chevron and there is no close button. The body is a
/// `WebView` loading `document.url`; the surrounding nav title is native.
public struct LegalDocumentView: View {

    let document: LegalDocument

    #if os(iOS)
    /// The observable web-content model (iOS 26 WebKit-for-SwiftUI). Driving the
    /// `WebView` with an explicit `WebPage` — rather than `WebView(url:)` — is
    /// what exposes `isLoading` / `estimatedProgress`, the state the top
    /// progress bar reads. Loaded once via `.onLoad` so a re-appearance of the
    /// same pushed screen doesn't reload the page.
    @State private var page = WebPage()
    #endif

    public init(document: LegalDocument) {
        self.document = document
    }

    public var body: some View {
        content
            .navigationTitle(Text(document.navigationTitleKey, bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
    }

    @ViewBuilder
    private var content: some View {
        #if os(iOS)
        WebView(page)
            // Before the HTML paints, the web view's own backing is opaque white
            // — a jarring flash in Dark Mode. Hide that natural background and
            // put a semantic one behind it: `systemBackground` is white in Light
            // / black in Dark, matching the hosted page's own body color in both
            // modes, so the pre-load frame blends into the loaded page.
            .webViewContentBackground(.hidden)
            .background(Color(.systemBackground))
            .accessibilityIdentifier(AccessibilityID.Legal.root)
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
            .onLoad { _ = page.load(URLRequest(url: document.url)) }
        #else
        // `SharedUI` also compiles for watchOS, where WebKit's `WebView` is
        // unavailable. The legal screen is never presented there; this keeps the
        // module building with a minimal link to the same hosted page.
        Link(destination: document.url) {
            Text(document.navigationTitleKey, bundle: .module)
        }
        .accessibilityIdentifier(AccessibilityID.Legal.root)
        #endif
    }
}

#Preview("Privacy") {
    NavigationStack {
        LegalDocumentView(document: .privacy)
    }
}

#Preview("Terms") {
    NavigationStack {
        LegalDocumentView(document: .terms)
    }
}
