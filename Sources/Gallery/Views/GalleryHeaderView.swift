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
/// Lifetime steps and water logs were dropped from this header in the
/// collection rework. They are activity totals, the Stats screen is the surface
/// that owns activity, and four activity pills under a completion frame read as
/// two headers fighting. `GalleryStats` still carries them, so restoring one is
/// a view change and nothing more.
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
    /// Non-nil only while the free cap is biting.
    let capStatus: GalleryCapStatus?
    let onCapBannerTap: () -> Void

    private var closest: SpeciesCollection.Section? {
        collection.closestSection(unlockedOnly: !isPremium)
    }

    var body: some View {
        VStack(spacing: 12) {
            progressCard

            HStack(spacing: 12) {
                StatPill(value: creaturesRaised, labelKey: "Gallery.Stats.CreaturesRaised")
                StatPill(value: daysActive, labelKey: "Gallery.Stats.DaysActive")
            }

            if let capStatus {
                GalleryCapBanner(status: capStatus, onTap: onCapBannerTap)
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
private struct StatPill: View {

    let value: Int
    let labelKey: LocalizedStringKey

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
