import Foundation
import SwiftUI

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
    /// reach every build already on the App Store - which is what happened when
    /// the localized pages replaced the English-only ones at the unversioned
    /// path. Pinning means a shipped build keeps the segment it was compiled
    /// with, and so keeps reading the pages written for it.
    ///
    /// A new segment is for a change the builds on the current one must not
    /// see. v1 was a change of shape: the localized pages, which broke the
    /// English-only build. v2 is a change of content: 3.0.0 removed water
    /// logging, so it reads steps from Apple Health and writes nothing there,
    /// while every build up to 2.3.0 still writes water to Health and needs the
    /// v1 policy that says so. Copy edits that are true of every build still go
    /// out without a release, into every segment.
    private static let baseURL = URL(string: "https://rjlabs.app/pixfin/v2/")!
}

/// A pushed, read-only legal screen: `HostedWebPageView` over `document.url`,
/// with the document's own native title. The shared view owns the WebView, the
/// progress bar and the pre-load background; this wrapper exists so the two
/// legal rows can be pushed by naming a document rather than a URL.
public struct LegalDocumentView: View {

    let document: LegalDocument

    public init(document: LegalDocument) {
        self.document = document
    }

    public var body: some View {
        HostedWebPageView(
            url: document.url,
            title: Text(document.navigationTitleKey, bundle: .module),
            accessibilityIdentifier: AccessibilityID.Legal.root
        )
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
