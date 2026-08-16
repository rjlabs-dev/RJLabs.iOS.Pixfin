import Models
import SharedUI
import SwiftUI

/// One archived-creature cell in the gallery grid.
///
/// Renders the species sprite (~80pt) over a theme-tinted gradient backdrop,
/// with a name + species/days caption underneath. When `isLocked` is true
/// (free user, position past the 3-creature cap), a translucent
/// `GalleryFreeCapOverlay` covers the whole cell and routes any tap to
/// `onCapOverlayTap` — the underlying tap gesture is preempted.
///
/// The long-press context menu Share button calls `onShare`, which the
/// feature routes through `SharingService` to render the creature portrait
/// card and present the system share sheet.
struct GalleryCell: View {

    let record: GalleryRecord
    let isLocked: Bool
    let onTap: () -> Void
    let onCapOverlayTap: () -> Void
    let onShare: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            cellArtwork
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .center) {
                    if isLocked {
                        GalleryFreeCapOverlay()
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .onTapGesture { onCapOverlayTap() }
                    }
                }

            VStack(alignment: .leading, spacing: 2) {
                // The creature's name is unbounded user input, so one line and
                // an ellipsis is the only honest handling: there is no width at
                // which an arbitrary typed string is guaranteed to fit.
                Text(verbatim: record.creatureName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                // The species caption is the opposite case, and must never
                // clip. It is a bounded, app-authored string, and the species
                // is what the cell is *for* — a roster that renders "Murena
                // fiocco di neve · 14 giorni" as "Murena fiocco di neve · 14…"
                // has dropped the collectible's identity to save one line. So
                // no line limit at all rather than a raised one: two lines
                // clears the current worst case (33 characters, Italian and
                // French, against roughly 27 per line in a ~165pt cell), but a
                // cap would only sit there waiting for a longer species or a
                // larger Dynamic Type size. `fixedSize` is what makes the wrap
                // actually happen — the cell is measured with an ambiguous
                // height, which collapses an unpinned `Text` back to one line
                // and tail-truncates it.
                speciesAndDaysCaption
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            // The locked-cell tap is consumed by the overlay before reaching
            // here; this branch only fires for unlocked cells.
            if !isLocked {
                onTap()
            }
        }
        .contextMenu {
            Button {
                onShare()
            } label: {
                Label {
                    Text("Gallery.Cell.ContextMenu.Share", bundle: .module)
                } icon: {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabelText)
        // The cell activates via `.onTapGesture` (the locked overlay intercepts), which carries
        // no button semantics — announce it as a button and route VoiceOver activation to the
        // same handler the gesture uses, so the roster is operable without a tap landing on it.
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            if isLocked { onCapOverlayTap() } else { onTap() }
        }
        // Distinct ids by lock state so the e2e suite can target each path: an unlocked cell
        // opens the detail, a locked one routes to the paywall.
        .accessibilityIdentifier(isLocked ? AccessibilityID.Gallery.lockedCell : AccessibilityID.Gallery.cell)
    }

    private var cellArtwork: some View {
        ZStack {
            // Soft biome tint so the cell still reads as its theme (Freshwater
            // green / Reef turquoise / Deep-Sea indigo), but translucent so the
            // clear glass beneath — and the Gallery water scene through it —
            // read through the tile rather than an opaque gradient.
            LinearGradient(
                colors: record.theme.galleryGradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .opacity(0.5)

            if !isLocked {
                // Hide the creature sprite when the locked overlay is on top
                // — the lock + "Subscribe to keep" CTA reads cleanly against
                // the tinted glass alone, without the fish silhouette poking
                // through the translucent material.
                creatureSprite
            }
        }
        // Translucent clear Liquid Glass base (matches the stats pills + theme
        // cards) so the Gallery water scene reads through the tinted tile. The
        // whole cell's tap region comes from the outer `.contentShape(Rectangle())`
        // in `body`, so this non-hit-testable glass fill needs no contentShape.
        .glassSurface(in: RoundedRectangle(cornerRadius: 14, style: .continuous), clear: true)
    }

    /// The matured-stage sprite over the gradient. Falls back to the
    /// species' SF Symbol when that stage's imageset hasn't shipped.
    @ViewBuilder
    private var creatureSprite: some View {
        if let mature = record.species.growthStages.last,
           let art = record.species.image(.stage(mature)) {
            art
                .resizable()
                .scaledToFit()
                .padding(24)
        } else {
            Image(systemName: record.species.symbolPlaceholder)
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(.white)
                .symbolRenderingMode(.hierarchical)
        }
    }

    private var speciesAndDaysCaption: Text {
        // SwiftUI extracts the format key as `"Gallery.Cell.SpeciesAndDays
        // %@ %lld"`; the catalog supplies the localized layout (e.g. "%1$@
        // · %2$lld days" with String Catalog plural variations). The species
        // name is interpolated as a `Text`, not a `String`, so it resolves
        // against the same environment locale as the layout around it — the
        // resolved-`String` form rendered "Moon Jellyfish · 14日".
        Text(
            "Gallery.Cell.SpeciesAndDays \(record.species.displayNameText) \(record.daysToComplete)",
            bundle: .module
        )
    }

    private var accessibilityLabelText: Text {
        if isLocked {
            return Text("Gallery.FreeCap.Subscribe.Title", bundle: .module)
        }
        return Text(verbatim: "\(record.creatureName), \(record.species.scientificName), \(record.daysToComplete) days")
    }
}
