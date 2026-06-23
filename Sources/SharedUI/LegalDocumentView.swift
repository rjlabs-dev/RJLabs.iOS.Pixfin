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

    private static let baseURL = URL(string: "https://rjlabs.app/pixfin/")!
}

/// A pushed, read-only legal screen. No `NavigationStack` of its own — it's a
/// destination on the presenter's stack (Settings or the Paywall sheet), so the
/// system supplies the back chevron and there is no close button. The body is a
/// `WebView` loading `document.url`; the surrounding nav title is native.
public struct LegalDocumentView: View {

    let document: LegalDocument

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
        WebView(url: document.url)
            .accessibilityIdentifier(AccessibilityID.Legal.root)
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
