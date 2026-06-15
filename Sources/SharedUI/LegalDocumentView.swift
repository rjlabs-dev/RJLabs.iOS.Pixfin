import SwiftUI

/// The two legal documents Pixfin renders as native, in-app screens (we host
/// no website, so there's no URL to open). Lives in `SharedUI` so every
/// surface that needs it — Settings (About rows) and Paywall (footer) — can
/// present the same screen without depending on each other.
///
/// `Hashable` so it can drive `navigationDestination(item:)`; the system back
/// chevron clears the binding (no close button, no delegate — it's a pushed
/// leaf with no logic of its own).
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

    var updatedKey: LocalizedStringKey {
        switch self {
        case .privacy: return "Legal.Privacy.Updated"
        case .terms:   return "Legal.Terms.Updated"
        }
    }

    var introKey: LocalizedStringKey {
        switch self {
        case .privacy: return "Legal.Privacy.Intro"
        case .terms:   return "Legal.Terms.Intro"
        }
    }

    // Keys are spelled out as literals (not built with `"…S\(i)…"`
    // interpolation): an interpolated `LocalizedStringKey` turns the
    // interpolated segment into a format argument instead of part of the
    // lookup key, which would miss the catalog and render the raw key string.
    var sections: [LegalSection] {
        switch self {
        case .privacy:
            return [
                LegalSection(heading: "Legal.Privacy.S1.Heading", body: "Legal.Privacy.S1.Body"),
                LegalSection(heading: "Legal.Privacy.S2.Heading", body: "Legal.Privacy.S2.Body"),
                LegalSection(heading: "Legal.Privacy.S3.Heading", body: "Legal.Privacy.S3.Body"),
                LegalSection(heading: "Legal.Privacy.S4.Heading", body: "Legal.Privacy.S4.Body"),
                LegalSection(heading: "Legal.Privacy.S5.Heading", body: "Legal.Privacy.S5.Body"),
                LegalSection(heading: "Legal.Privacy.S6.Heading", body: "Legal.Privacy.S6.Body"),
                LegalSection(heading: "Legal.Privacy.S7.Heading", body: "Legal.Privacy.S7.Body"),
                LegalSection(heading: "Legal.Privacy.S8.Heading", body: "Legal.Privacy.S8.Body"),
                LegalSection(heading: "Legal.Privacy.S9.Heading", body: "Legal.Privacy.S9.Body"),
                // "Data controller and your EU/UK rights" — keyed S12 (added after
                // S10/S11 shipped) but displayed here, before Changes and Contact.
                LegalSection(heading: "Legal.Privacy.S12.Heading", body: "Legal.Privacy.S12.Body"),
                LegalSection(heading: "Legal.Privacy.S10.Heading", body: "Legal.Privacy.S10.Body"),
                LegalSection(heading: "Legal.Privacy.S11.Heading", body: "Legal.Privacy.S11.Body"),
            ]
        case .terms:
            return [
                LegalSection(heading: "Legal.Terms.S1.Heading", body: "Legal.Terms.S1.Body"),
                LegalSection(heading: "Legal.Terms.S2.Heading", body: "Legal.Terms.S2.Body"),
                LegalSection(heading: "Legal.Terms.S3.Heading", body: "Legal.Terms.S3.Body"),
                LegalSection(heading: "Legal.Terms.S4.Heading", body: "Legal.Terms.S4.Body"),
                LegalSection(heading: "Legal.Terms.S5.Heading", body: "Legal.Terms.S5.Body"),
                LegalSection(heading: "Legal.Terms.S6.Heading", body: "Legal.Terms.S6.Body"),
                LegalSection(heading: "Legal.Terms.S7.Heading", body: "Legal.Terms.S7.Body"),
                LegalSection(heading: "Legal.Terms.S8.Heading", body: "Legal.Terms.S8.Body"),
                LegalSection(heading: "Legal.Terms.S9.Heading", body: "Legal.Terms.S9.Body"),
                LegalSection(heading: "Legal.Terms.S10.Heading", body: "Legal.Terms.S10.Body"),
                LegalSection(heading: "Legal.Terms.S11.Heading", body: "Legal.Terms.S11.Body"),
                LegalSection(heading: "Legal.Terms.S12.Heading", body: "Legal.Terms.S12.Body"),
                LegalSection(heading: "Legal.Terms.S13.Heading", body: "Legal.Terms.S13.Body"),
            ]
        }
    }
}

/// One heading + body pair in a legal document. Both are localization keys
/// resolved against `SharedUI`'s `Bundle.module` at render time.
struct LegalSection {
    let heading: LocalizedStringKey
    let body: LocalizedStringKey
}

/// A pushed, read-only legal screen. No `NavigationStack` of its own — it's a
/// destination on the presenter's stack (Settings or the Paywall sheet), so the
/// system supplies the back chevron and there is no close button.
public struct LegalDocumentView: View {

    let document: LegalDocument

    public init(document: LegalDocument) {
        self.document = document
    }

    public var body: some View {
        ScrollView {
            LegalDocumentContent(document: document)
        }
        .background(.background)
        .accessibilityIdentifier(AccessibilityID.Legal.root)
        .navigationTitle(Text(document.navigationTitleKey, bundle: .module))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// The document's vertical content, extracted from `LegalDocumentView` so
/// snapshot tests can render it via `.image(layout: .sizeThatFits)` without
/// fighting `ScrollView`'s lack of an intrinsic content height. `internal` so
/// `@testable import SharedUI` reaches it.
struct LegalDocumentContent: View {

    let document: LegalDocument

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text(document.updatedKey, bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text(document.introKey, bundle: .module)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ForEach(Array(document.sections.enumerated()), id: \.offset) { _, section in
                VStack(alignment: .leading, spacing: 6) {
                    Text(section.heading, bundle: .module)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        // Heading trait so VoiceOver users can jump section-to-section via the
                        // rotor — essential in a ~12-section legal document.
                        .accessibilityAddTraits(.isHeader)
                    Text(section.body, bundle: .module)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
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
