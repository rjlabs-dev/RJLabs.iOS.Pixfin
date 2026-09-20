import Models
import SharedUI
import SwiftUI

/// Collection-progress header at the top of the Gallery tab.
///
/// Leads with the two numbers that frame the grid as a set worth finishing -
/// species collected and biomes complete - then a divider and a nudge naming
/// the biome closest to done. Beneath that sit the two lifetime numbers that
/// still belong here: creatures raised (which counts duplicates, where the grid
/// counts species) and days active.
///
/// Lifetime steps were dropped from this header in the collection rework. It
/// is an activity total, the Stats screen is the surface that owns activity,
/// and activity pills under a completion frame read as two headers fighting.
/// `GalleryStats` still carries it, so restoring it is a view change and
/// nothing more.
///
/// Numbers always render - even on day 1 with nothing collected the header
/// shows a set to start on rather than PixelPot's harsh "Plants Grown: 0".
struct GalleryHeaderView: View {

    let collection: SpeciesCollection
    let creaturesRaised: Int
    let daysActive: Int
    /// Drops premium biomes from the nudge: pointing a free user at a set they
    /// cannot start is an advert, not a nudge, and the locked cells are already
    /// making that pitch.
    let isPremium: Bool
    /// Non-nil only while the free cap is biting - which, under the hard
    /// paywall, is only the seconds on a fresh install before StoreKit has
    /// answered. It is no longer tappable: the banner used to open the paywall,
    /// and there is no longer a paywall to open from inside the app.
    let capStatus: GalleryCapStatus?

    private var closest: SpeciesCollection.Section? {
        collection.closestSection(unlockedOnly: !isPremium)
    }

    var body: some View {
        VStack(spacing: 12) {
            progressCard

            HStack(spacing: 12) {
                StatPill(
                    value: creaturesRaised,
                    singularKey: "Gallery.Stats.CreaturesRaised.One",
                    pluralKey: "Gallery.Stats.CreaturesRaised.Other"
                )
                StatPill(
                    value: daysActive,
                    singularKey: "Gallery.Stats.DaysActive.One",
                    pluralKey: "Gallery.Stats.DaysActive.Other"
                )
            }

            if let capStatus {
                GalleryCapBanner(status: capStatus)
            }
        }
    }

    private var progressCard: some View {
        // Hoisted so the spoken labels below stay one readable line each.
        let species = (done: collection.speciesCollected, all: collection.speciesTotal)
        let biomes = (done: collection.biomesComplete, all: collection.biomeTotal)

        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                FractionStat(
                    value: species.done,
                    total: species.all,
                    labelKey: "Gallery.Progress.SpeciesCollected",
                    spoken: Text("Gallery.Progress.SpeciesCollectedAccessibility \(species.done) \(species.all)", bundle: .module)
                )
                FractionStat(
                    value: biomes.done,
                    total: biomes.all,
                    labelKey: "Gallery.Progress.BiomesComplete",
                    spoken: Text("Gallery.Progress.BiomesCompleteAccessibility \(biomes.done) \(biomes.all)", bundle: .module)
                )
            }

            if let closest {
                Divider()
                    .overlay(Color.secondary.opacity(0.35))
                    .accessibilityHidden(true)
                nudge(for: closest)
            }
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
        // Translucent clear Liquid Glass over the water - the same `clear: true`
        // treatment as the new-tank flow's cards, so the scene reads through
        // rather than sitting behind a frosted panel (falls back to an opaque
        // panel under Reduce Transparency / in snapshots). Display-only, so no
        // `.contentShape` hit-region is needed.
        .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous), clear: true)
    }

    private func nudge(for section: SpeciesCollection.Section) -> some View {
        HStack(spacing: 8) {
            Text("Gallery.Progress.Closest", bundle: .module)
                .font(.caption)
                .sceneOverlayForegroundStyle(secondary: true)
            // The count is its own key so its plural has a single argument to
            // agree with; this one only joins the two halves.
            Text(
                "Gallery.Progress.Nudge \(section.theme.galleryNameText) \(remainingText(section.remaining))",
                bundle: .module
            )
            .font(.caption.weight(.semibold))
            .sceneOverlayForegroundStyle()
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // One phrase: "Closest, Tropical reef, 2 to go" read as three elements
        // would make the user swipe through a sentence.
        .accessibilityElement(children: .combine)
    }

    private func remainingText(_ remaining: Int) -> Text {
        Text("Gallery.Progress.Remaining \(remaining)", bundle: .module)
    }
}

/// A big "collected / total" pair over a caption. The slash is a symbol rather
/// than copy, so the two halves can carry different weights; the spoken form is
/// a separate localized sentence, because "eleven slash thirty-two" is not one.
///
/// `spoken` arrives as a built `Text` rather than a key, so the numbers can be
/// interpolated into it while the lookup stays deferred to render time. A
/// `String(localized:)` here would resolve against the process language instead
/// of the environment locale.
private struct FractionStat: View {

    let value: Int
    let total: Int
    let labelKey: LocalizedStringKey
    let spoken: Text

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value, format: .number)
                    .font(.title.bold())
                    .monospacedDigit()
                    .sceneOverlayForegroundStyle()
                Text(verbatim: "/")
                    .font(.subheadline)
                    .sceneOverlayForegroundStyle(secondary: true)
                Text(total, format: .number)
                    .font(.subheadline)
                    .monospacedDigit()
                    .sceneOverlayForegroundStyle(secondary: true)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)

            Text(labelKey, bundle: .module)
                .font(.caption)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

/// The two lifetime counts that stay on this header. Unchanged from the
/// pre-collection layout, so the glass treatment still matches the rest of the
/// over-water chrome.
///
/// **The caption agrees with the number above it**, which is why it arrives as two keys
/// rather than one. A fixed caption sits directly under the number and is read *with*
/// it, so a first-ever creature said "1 / Creatures raised".
///
/// Two top-level strings rather than a plural variation, because the caption never
/// prints the count - the number is drawn above, at its own size - and Xcode rejects a
/// plural variation whose value does not reference the number: *"use separate top-level
/// strings for one and greater than one."* That is the opposite arrangement to the Stats
/// screen's days-active header, which puts the count *inside* one legal plural string;
/// the two differ because these pills are half-width and side by side, where a running
/// phrase would wrap, while that card has a full line to itself.
///
/// The cost of choosing in Swift is that the rule below is English-shaped. `value == 1`
/// is CLDR's `one` category for `en`, `de`, `es` and `it`, and the three CJK catalogs do
/// not distinguish at all (both of their forms carry the same word). It diverges in
/// exactly one place: **French and Portuguese put 0 in `one`**, so an empty gallery reads
/// "0 Créatures élevées" where those languages would write the singular. Bounded to a
/// single value in two locales, and the alternative is a locale-aware plural-category
/// lookup Foundation does not expose.
private struct StatPill: View {

    let value: Int
    let singularKey: LocalizedStringKey
    let pluralKey: LocalizedStringKey

    private var labelKey: LocalizedStringKey { value == 1 ? singularKey : pluralKey }

    var body: some View {
        VStack(spacing: 4) {
            Text(value, format: .number)
                .font(.title2.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .sceneOverlayForegroundStyle()
            Text(labelKey, bundle: .module)
                .font(.caption)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .padding(.horizontal, 8)
        .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous), clear: true)
        // Merge the number and its label so VoiceOver reads "14, Creatures raised"
        // as one element - the bare value is meaningless read on its own.
        .accessibilityElement(children: .combine)
    }
}
