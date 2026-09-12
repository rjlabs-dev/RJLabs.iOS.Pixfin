import Models
import SharedUI
import SwiftUI

/// The colour-morph control on the active tank's bottom row, opposite the water
/// FAB and matching it exactly: a 56pt clear-glass circle.
///
/// It is the app's only morph surface a user meets more than once a fortnight.
/// The naming step's row is the other one, and it opens exactly once per tank
/// against a tank that runs about fifteen days - so a mis-tapped Confirm used
/// to cost two weeks with no way back.
///
/// **On the bottom row rather than beside the creature**, which was the first
/// placement drawn: a control floating mid-water has nothing anchoring it and
/// competes with the creature for the same space, where this balances the FAB
/// on a row that already exists. And not a quick-stat pill: that row has since
/// taken a sixth circle for the Premium crown, so "it is full" was never quite
/// the argument - the real one is that a morph has no honest glyph while it does
/// have a picture, and a 28pt pill can carry a glyph and not a picture.
///
/// **It was a labelled capsule first, and the word is gone deliberately.** The
/// argument for keeping it was discoverability: this app has three times found
/// an unlabelled control to be one nobody uses (the creature long-press, the
/// reminders bell, the Encyclopedia's browse row), and this control exists
/// because the naming step was a fourth. The argument that won is that the
/// screen around it is not silent - the creature's name, the day-and-stage line
/// and both bar labels are all within a thumb's reach of it - and that a morph's
/// whole pitch is a picture, which a 28pt sprite beside a word could not carry
/// and a 56pt circle can. If the tank surface's share of `morph_entry_point`
/// comes back at nothing, the label is the first thing to put back.
struct MorphButton: View {

    let species: Species
    /// The morph the creature in the tank is wearing, or `nil` for the species'
    /// own colouring - the tank's `variantID`, passed straight through.
    ///
    /// **The button draws the creature that is actually in the tank.** It used
    /// to draw the *alternative* instead - the worn morph, else the first
    /// variety on offer - on the reasoning that the tank already shows the
    /// creature at full size, so a second picture of it says nothing. What that
    /// cost was a button describing a fish the user was not looking at: a
    /// canonical goldfish sat under a Shubunkin, which reads as the creature
    /// being one. That is the failure the sheet's opening selection was already
    /// fixed for, one layer out.
    let variantID: String?
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            art
                .frame(width: 56, height: 56)
                // The same clear glass the water FAB uses, so the two circles
                // read as one row of controls rather than as a pair of
                // unrelated things that happen to be round.
                .glassSurface(in: Circle(), interactive: true, clear: true)
                // Inside the label, and the placement matters: `.buttonStyle(.plain)`
                // hit-tests the label's drawn content, and a glass fill draws no
                // hit region of its own - so without this only the sprite's own
                // pixels would take a tap.
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        // Deliberately no price. It never changes, so after the first look it
        // carries no information a permanent tag could justify - and a standing
        // charge on a screen opened dozens of times a day reframes the tank as
        // a shop. The sheet is where a price is a decision rather than a demand.
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(AccessibilityID.Tank.morphButton)
    }

    /// The **hero**, not a growth-stage sprite, and the shape is the reason.
    ///
    /// A stage sprite is a fish in profile at roughly 3:1, so fitting one inside
    /// a circle leaves a thin band of colour across the middle and a lot of
    /// empty glass - and colour is the entire thing this control is selling.
    /// A hero is drawn square, simplified and legible small, which is what fills
    /// a 56pt circle. It is also what the picker and the naming preview already
    /// use at this size.
    ///
    /// The hero of the morph the creature is wearing, or the species' own on a
    /// canonical tank. Resolved through the same fallback the tank's sprites use,
    /// so a morph whose hero has not shipped draws the canonical one rather than
    /// a placeholder, and still looks like the animal.
    @ViewBuilder
    private var art: some View {
        Group {
            if let hero = species.image(.hero, variant: variantID) {
                hero.resizable().scaledToFit()
            } else {
                Image(systemName: species.symbolPlaceholder)
                    .font(.title2.weight(.semibold))
                    .symbolRenderingMode(.hierarchical)
                    .sceneOverlayForegroundStyle(secondary: true)
            }
        }
        // Keeps the hero off the rim. The circle is the frame, so this is the
        // only thing standing between the artwork and the glass edge.
        .padding(9)
    }

    /// Spelled out because nothing here is text: the button is one picture, and
    /// a picture reads as nothing at all to VoiceOver.
    ///
    /// This is also the one place the applied morph's name is said, since the
    /// art carries it for everyone else. Named from the id alone, the way every
    /// other screen describing a tank's creature names its morph.
    private var accessibilityLabel: Text {
        if let variantID {
            Text(
                "Tank.Morph.Button.AppliedAccessibility \(CreatureVariant.displayNameText(id: variantID))",
                bundle: .module
            )
        } else {
            Text("Tank.Morph.Button.Accessibility", bundle: .module)
        }
    }
}
