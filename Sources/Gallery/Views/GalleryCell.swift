import Models
import SharedUI
import SwiftUI

/// One slot in the Gallery's species grid.
///
/// The cell is a **species**, not a creature: it exists from the first launch
/// whether or not the user has raised that species, because a slot you can see
/// but have not filled is the thing that makes a collection a collection. Three
/// states, all drawn on the same theme-tinted tile so the grid reads as one
/// set rather than as two lists stacked:
///
/// - `collected` - the matured sprite at full strength, plus a count badge once
///   the species has been raised more than once.
/// - `undiscovered` - the same sprite dimmed. Deliberately *not* a blanked-out
///   "???" tile: Pixfin lets the user pick their species outright, so nothing
///   here is a secret, and you cannot want a creature you have never seen.
/// - `locked` - a premium biome on the free tier. Dimmed further and badged,
///   and its tap opens the paywall rather than a species screen. The names and
///   silhouettes stay visible on purpose - the paid roster *is* the pitch.
struct GalleryCell: View {

    enum Presentation: Equatable {
        /// `variantID` is the morph of the most recent raising, `nil` where it
        /// was canonical. Only this case carries one: an unraised species has
        /// no creature to have worn a colour.
        case collected(raisedCount: Int, variantID: String?)
        case undiscovered
        case locked
    }

    let species: Species
    let presentation: Presentation
    let onTap: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            tile
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            species.displayNameText
                .font(.caption.weight(isCollected ? .semibold : .regular))
                .sceneOverlayForegroundStyle(secondary: !isCollected)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(species.displayNameText)
        .accessibilityValue(stateDescription)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onTap() }
        .accessibilityIdentifier(
            presentation == .locked
                ? AccessibilityID.Gallery.lockedCell(species.id)
                : AccessibilityID.Gallery.cell(species.id)
        )
    }

    private var isCollected: Bool {
        if case .collected = presentation { return true }
        return false
    }

    private var collectedVariantID: String? {
        if case let .collected(_, variantID) = presentation { return variantID }
        return nil
    }

    private var tile: some View {
        ZStack {
            LinearGradient(
                colors: species.theme.galleryGradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .opacity(isCollected ? 0.5 : 0.28)

            creatureSprite
                .opacity(spriteOpacity)
                .accessibilityHidden(true)

            if case .locked = presentation {
                Image(systemName: "lock.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(6)
                    .background(.black.opacity(0.35), in: Circle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(6)
                    .accessibilityHidden(true)
            }

            if case let .collected(count, _) = presentation, count > 1 {
                countBadge(count)
            }
        }
        // Clear Liquid Glass over the water scene, matching the header pills and
        // the new-tank flow's cards. Purely a fill - the tap region is the whole
        // cell's `.contentShape(Rectangle())` above, since a glass fill never
        // hit-tests on its own.
        .glassSurface(in: RoundedRectangle(cornerRadius: 14, style: .continuous), clear: true)
    }

    /// Dimmed rather than hidden for the two un-raised states. The old
    /// creature grid hid the sprite entirely behind its cap veil, but there the
    /// veil carried its own copy; here the silhouette *is* the content, and a
    /// blank tile would tell the user nothing about what they are missing.
    private var spriteOpacity: Double {
        switch presentation {
        case .collected:   return 1
        case .undiscovered: return 0.3
        case .locked:      return 0.22
        }
    }

    /// The matured sprite - the form the user is collecting toward. Falls back
    /// to the species' SF Symbol when the imageset has not shipped.
    @ViewBuilder
    private var creatureSprite: some View {
        // A collected cell draws the morph of the LATEST raising; an
        // undiscovered or locked one has no creature, so it draws the canonical
        // sprite by construction.
        //
        // This reverses an earlier decision that kept the cell canonical
        // always, on the grounds that the grid is keyed by species and a bought
        // cosmetic must not become set completion. That still holds for what
        // the cell *counts* - a morph adds no cell, fills no extra slot, and
        // moves no number in the "11 / 32 species collected" header. What it
        // does not survive is what the cell *shows*: a user whose only goldfish
        // was a Shubunkin was being shown an orange fish they never raised.
        //
        // The consequence to know about is that collecting a species can now
        // change the sprite as well as un-dim it, where the grammar used to be
        // one silhouette at two opacities.
        if let mature = species.growthStages.last,
           let art = species.image(.stage(mature), variant: collectedVariantID) {
            art
                .resizable()
                .scaledToFit()
                .padding(14)
        } else {
            Image(systemName: species.symbolPlaceholder)
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.white)
                .symbolRenderingMode(.hierarchical)
        }
    }

    private func countBadge(_ count: Int) -> some View {
        Text(verbatim: "×\(count)")
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.black.opacity(0.35), in: Capsule())
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .padding(6)
            // The count is spoken by the cell's combined label, so the badge
            // itself would otherwise be read twice.
            .accessibilityHidden(true)
    }

    /// The cell's state, spoken as its accessibility *value* so the species
    /// name can stay the label - VoiceOver then reads "Goldfish, raised 3 times,
    /// button" without a composite key whose plural would have two arguments to
    /// agree with.
    /// It deliberately does **not** name the morph the sprite is now drawn in.
    /// This cell is a species in a set, and how many times you have raised it is
    /// the whole of what the set knows; which colour the most recent one wore is
    /// a fact about a creature, and lives one tap in on the roster, where every
    /// row states its own. Reading it here would describe the picture rather
    /// than the slot.
    private var stateDescription: Text {
        switch presentation {
        case let .collected(count, _):
            return Text("Gallery.Roster.RaisedCount \(count)", bundle: .module)
        case .undiscovered:
            return Text("Gallery.Cell.NotRaised", bundle: .module)
        case .locked:
            return Text("Gallery.Cell.Locked", bundle: .module)
        }
    }
}
