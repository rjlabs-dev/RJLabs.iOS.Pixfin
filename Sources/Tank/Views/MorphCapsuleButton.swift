import Models
import SharedUI
import SwiftUI

/// The Colors capsule on the active tank's bottom row, opposite the water FAB.
///
/// It is the app's only morph surface a user meets more than once a fortnight.
/// The naming step's row is the other one, and it opens exactly once per tank
/// against a tank that runs about fifteen days - so a mis-tapped Continue used
/// to cost two weeks with no way back.
///
/// **On the bottom row rather than beside the creature**, which was the first
/// placement drawn: a control floating mid-water has nothing anchoring it and
/// competes with the creature for the same space, where this balances the FAB
/// on a row that already exists. And not a sixth quick-stat pill - that row is
/// full, and a morph has no honest glyph while it does have a picture.
struct MorphCapsuleButton: View {

    let species: Species
    /// The morph the capsule stands for: the one applied, else the first on
    /// offer. Never the creature currently in the tank - it is drawn at full
    /// size a few points above, so a second picture of it says nothing.
    let variant: CreatureVariant
    /// Whether the creature is currently wearing this morph.
    ///
    /// **It does not change the visible label**, which is always "Colors": this
    /// is a control, and a control that renames itself stops being predictable -
    /// "Shubunkin" describes the fish rather than saying what tapping does. It
    /// only reaches VoiceOver, where the thumbnail that carries this for a
    /// sighted user is `accessibilityHidden` and there is nothing else to say
    /// which morph is on.
    let hasAppliedMorph: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                thumbnail
                // Always the same word. A category rather than a pitch, and
                // never the variety's name: that is what the fish IS, not what
                // the button does, and the sheet is where the word gets taught
                // with its origin line and three facts.
                Text("Tank.Morph.Capsule", bundle: .module)
                    .font(.subheadline.weight(.medium))
                    .sceneOverlayForegroundStyle()
                    .lineLimit(1)
            }
            .padding(.leading, 6)
            .padding(.trailing, 14)
            .padding(.vertical, 6)
            // Inside the label, and the placement matters: `.buttonStyle(.plain)`
            // hit-tests the label's drawn content, so a shape applied outside
            // leaves the capsule's padding dead and the row reads as "only the
            // word is the button".
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        // Deliberately no price. It never changes, so after the first look it
        // carries no information a permanent tag could justify - and a standing
        // charge on a screen opened dozens of times a day reframes the tank as
        // a shop. The sheet is where a price is a decision rather than a demand.
        .glassSurface(in: Capsule(), interactive: true, clear: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(AccessibilityID.Tank.morphCapsule)
    }

    /// The sprite is the pitch - seeing the creature before paying for it is
    /// the promise the whole purchase rests on, and a word cannot make it.
    ///
    /// Terminal stage rather than the creature's current one: it is what the
    /// tank ends on, and a morph is near-indistinguishable at hatchling by
    /// design, so an early-stage thumbnail would advertise nothing.
    @ViewBuilder
    private var thumbnail: some View {
        Group {
            if let stage = species.growthStages.last,
               let art = species.image(.stage(stage), variant: variant.id) {
                art.resizable().scaledToFit().padding(2)
            } else {
                Image(systemName: species.symbolPlaceholder)
                    .font(.footnote)
                    .symbolRenderingMode(.hierarchical)
                    .sceneOverlayForegroundStyle(secondary: true)
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }

    /// Spelled out because the capsule's own text is one word over a picture,
    /// and "Colors" alone tells a VoiceOver user nothing about what it opens.
    ///
    /// This is the one place the applied morph's name is worth saying: the
    /// thumbnail conveys it to everyone else and is hidden from VoiceOver.
    private var accessibilityLabel: Text {
        hasAppliedMorph
            ? Text(
                "Tank.Morph.Capsule.AppliedAccessibility \(Text(LocalizedStringKey(variant.displayNameKey), bundle: .sharedUI))",
                bundle: .module
            )
            : Text("Tank.Morph.Capsule.Accessibility", bundle: .module)
    }
}
