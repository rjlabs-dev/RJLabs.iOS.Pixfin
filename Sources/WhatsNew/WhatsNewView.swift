import SharedUI
import SwiftUI

/// The pushed "What's New" screen: every release worth reading about, newest
/// first, read-only.
///
/// Store-less on the `LegalDocumentView` precedent - it is a pushed leaf with
/// no interaction beyond scrolling, so it needs no reducer, and the tap that
/// opens it is already recorded by Settings as `settings_whats_new_tapped`.
/// It lives in its own target rather than inside `Settings` because its
/// content grows by a handful of strings every release and would otherwise
/// swamp that feature's chrome catalog - and because a future auto-present on
/// first launch after an update wants to reach the catalog without going
/// through Settings.
public struct WhatsNewView: View {

    /// The version the reader had already been shown when this screen was
    /// opened. Releases above it are marked.
    ///
    /// Passed in rather than read here, and *snapshotted by the caller at the
    /// moment of the tap*: the shared value is written to the newest version in
    /// the same breath, so a screen reading it live would clear its own markers
    /// before the reader had seen them.
    let seenUpTo: String

    public init(seenUpTo: String) {
        self.seenUpTo = seenUpTo
    }

    public var body: some View {
        ScrollView {
            WhatsNewScreenContent(seenUpTo: seenUpTo)
        }
        .background(.background)
        .accessibilityIdentifier(AccessibilityID.WhatsNew.root)
        .navigationTitle(Text("WhatsNew.Title", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The scrolling content on its own, so snapshot tests can render the whole
/// screen through `.image(layout: .sizeThatFits)` - a `ScrollView` declines to
/// declare an intrinsic height, so snapshotting the outer view would either
/// clip to a viewport or fail outright.
struct WhatsNewScreenContent: View {

    let releases: [ChangelogRelease]
    let seenUpTo: String

    init(releases: [ChangelogRelease] = Changelog.releases, seenUpTo: String) {
        self.releases = releases
        self.seenUpTo = seenUpTo
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("WhatsNew.Intro", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)

            ForEach(releases) { release in
                ReleaseSection(release: release, isUnseen: release.isUnseen(since: seenUpTo))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
    }
}

// MARK: - Release section

/// One version: the version number over a card of that version's lines.
///
/// The card is `SettingsSection`'s (rounded material, same radius), since this
/// screen is reached from Settings and should read as part of it. The *header*
/// deliberately is not: a settings header is a small uppercase category label
/// sitting above rows that carry the meaning, whereas here the version is the
/// only thing separating one release from the next and has to out-weigh the
/// entry titles inside the card. So it is `.title3` against their `.body`,
/// which is the hierarchy the reference designs use too.
private struct ReleaseSection: View {

    let release: ChangelogRelease
    /// Whether this release arrived after the reader last opened the screen.
    let isUnseen: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                // `verbatim` because a version is a number, not copy: nothing
                // to translate, and it must match Settings' Version row
                // character for character or it stops locating the reader.
                Text(verbatim: release.version)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                if isUnseen {
                    NewBadge()
                }
            }
            .padding(.horizontal, 16)
            // "2.3.0, New" is one fact, so it is one VoiceOver stop - and a
            // heading, so the rotor jumps between releases rather than making a
            // listener walk every entry.
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                ForEach(release.entries) { entry in
                    EntryRow(entry: entry)
                }
            }
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.regularMaterial)
            }
        }
    }
}

// MARK: - Entry row

private struct EntryRow: View {

    let entry: ChangelogEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                Image(systemName: entry.kind.symbolName)
                    .font(.title3)
                    .foregroundStyle(entry.kind.iconStyle)
                    .frame(width: 28)
                    // The glyph is the only thing separating a new feature from
                    // a bug fix, so the meaning it carries is restated on the
                    // row's accessibility label below rather than read out as a
                    // shape.
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(LocalizedStringKey(entry.titleKey), bundle: .module)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(LocalizedStringKey(entry.descriptionKey), bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            // Title and description are one sentence's worth of meaning, so
            // they are one stop rather than two. Scoped to the text block
            // rather than to the whole row, because combining an illustrated
            // row would pull the picture into the same element.
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilityLabel)

            if let icon = entry.settingsSwitchIcon {
                SettingsSwitchPicture(icon: icon, titleKey: entry.settingsSwitchTitleKey)
            }

            if entry.isIllustrated {
                Illustration(assetName: entry.illustrationAssetName)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    /// "New. <title>. <description>." - the kind first, because it is what a
    /// listener scanning the screen is deciding on, and because the icon that
    /// carries it visually is hidden.
    ///
    /// The three parts are interpolated rather than added: `Text + Text` is
    /// deprecated from iOS 26, and interpolating keeps each part's *deferred*
    /// lookup, so the label still follows the environment locale where a
    /// `String(localized:)` one would freeze in the process language.
    ///
    /// The surrounding format is a real catalog key rather than an ad-hoc
    /// literal, which matters twice. Xcode extracts any interpolated `Text`
    /// literal into the catalog, so an ad-hoc one lands there as a stray
    /// untranslated "%@. %@. %@" on every build. And the separator itself
    /// wants translating: VoiceOver pauses on punctuation, so the CJK
    /// catalogs carry the full-width stop instead of an ASCII period.
    private var accessibilityLabel: Text {
        let kind = Text(LocalizedStringKey(entry.kind.accessibilityPrefixKey), bundle: .module)
        let title = Text(LocalizedStringKey(entry.titleKey), bundle: .module)
        let description = Text(LocalizedStringKey(entry.descriptionKey), bundle: .module)
        return Text("WhatsNew.Entry.Accessibility \(kind) \(title) \(description)", bundle: .module)
    }
}

// MARK: - Settings switch

/// A picture of the Settings switch an entry asks the reader to turn on, placed
/// straight under the sentence that names it.
///
/// It shows the switch on, as Settings draws it, and does nothing when tapped:
/// this screen holds no state, and the switch's alert and location check belong
/// to Settings. Hidden from VoiceOver, since a switch that cannot be flipped
/// would be announced as one, and the row's description already names it.
private struct SettingsSwitchPicture: View {

    let icon: String
    let titleKey: String

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
            Text(LocalizedStringKey(titleKey), bundle: .module)
                .font(.body)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Toggle("", isOn: .constant(true))
                .labelsHidden()
                .allowsHitTesting(false)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .frame(maxWidth: Illustration.maxWidth)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

// MARK: - Illustration

/// A picture of the change, drawn under the row it belongs to.
///
/// It spans the card's inner width rather than hanging off the 44pt text
/// column: the entry that earns an illustration is the release's headline, and
/// indenting it to the text would waste the width and read as an accident.
///
/// **The tile is a fixed light surface in both appearances, and that is
/// deliberate rather than an oversight of the no-hardcoded-colour rule.** The
/// artwork is a light-appearance capture whose own ground is white to its
/// edges, so an adaptive tile would put a dark seam in the rounded corners in
/// Dark mode and leave the picture floating in it. Pinning the ground to the
/// artwork's own white is what makes the corners disappear, and the hairline
/// is pinned to match - a `.separator` hairline would be light-on-light in
/// Dark mode, i.e. an edge that vanishes exactly where the tile most needs
/// one. Same class of decision as `ThemeBackdrop` pinning its dark stops: the
/// surface is not adapting, so nothing drawn on it may.
private struct Illustration: View {

    let assetName: String

    /// Roughly the widest phone, and a cap rather than a width: on a phone the
    /// card is narrower than this and the figure simply fills it, while on an
    /// iPad the card runs past 900pt and an uncapped figure would be a poster
    /// rather than an illustration.
    ///
    /// Centred in the card once the cap binds. It was leading first, on the
    /// argument that everything else in the card is leading-aligned, but on an
    /// iPad that put the figure against the card's edge with more than half the
    /// card empty beside it, which reads as a layout that failed to stretch
    /// rather than a picture placed on purpose. On a phone the two are the same,
    /// since the figure fills the card either way.
    static let maxWidth: CGFloat = 420

    var body: some View {
        Image(assetName, bundle: .module)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: Self.maxWidth)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.08))
            }
            .frame(maxWidth: .infinity)
            // Decorative: the row's own title and description say what the
            // change is, in every language, which a screenshot cannot.
            .accessibilityHidden(true)
    }
}

// MARK: - New badge

/// The "New" marker, on a release the reader has not been shown and on the
/// Settings row that leads to it.
///
/// Public because those are two different targets drawing the same marker: a
/// badge that meant one thing in Settings and looked like another on the screen
/// it opens would read as two unrelated things rather than as a promise and its
/// payoff. Owned here because this is where the rule that produces it lives.
public struct NewBadge: View {

    public init() {}

    public var body: some View {
        Text("WhatsNew.Badge.New", bundle: .module)
            .font(.caption2.weight(.bold))
            // Tint on a wash of itself, rather than white on a solid fill:
            // white on an accent is only legible if the accent is dark enough,
            // which is not a property a marker should depend on. `accentColor`
            // is the same value `.tint` resolves to here - the app applies no
            // custom `.tint()` anywhere - and `Color`'s opacity is unambiguous.
            .foregroundStyle(.tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.accentColor.opacity(0.15)))
            .accessibilityIdentifier(AccessibilityID.WhatsNew.newBadge)
    }
}

// MARK: - Kind presentation

extension ChangelogEntryKind {

    /// Chosen to be legible as a silhouette at 28pt: a sparkle for something
    /// new, an upward arrow for something improved, tools for something
    /// repaired.
    var symbolName: String {
        switch self {
        case .feature:     return "sparkles"
        case .improvement: return "arrow.up.circle.fill"
        case .fix:         return "wrench.and.screwdriver.fill"
        }
    }

    /// New things take the accent; the rest stay secondary. The screen exists
    /// to answer "what can I do now", so the features are what the eye should
    /// find first when scrolling past a long release.
    var iconStyle: AnyShapeStyle {
        switch self {
        case .feature:
            return AnyShapeStyle(TintShapeStyle())
        case .improvement, .fix:
            return AnyShapeStyle(HierarchicalShapeStyle.secondary)
        }
    }

    var accessibilityPrefixKey: String {
        switch self {
        case .feature:     return "WhatsNew.Kind.Feature"
        case .improvement: return "WhatsNew.Kind.Improvement"
        case .fix:         return "WhatsNew.Kind.Fix"
        }
    }
}

#Preview("Two releases unseen") {
    NavigationStack {
        WhatsNewView(seenUpTo: Changelog.releases.dropFirst(2).first?.version ?? "")
    }
}

#Preview("All seen") {
    NavigationStack {
        WhatsNewView(seenUpTo: Changelog.latestVersion)
    }
}
