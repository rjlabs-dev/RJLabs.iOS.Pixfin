import Models
import SharedUI
import SwiftUI

/// A primary button's label, led by the creature the reader chose on the carousel
/// once there is one. Three buttons draw it: the tour's Continue under its companion
/// page, the new-tank gate's Continue under the paywall's carousel, and the purchase
/// button the paywall ends on. The same disc on each, so the creature visibly comes along
/// from the choice to the price.
///
/// **The words never change, on any of them.** "Continue with the jellyfish" was the
/// obvious label and costs three things. A species name is a common noun, so it needs
/// an article - gendered in German, French, Spanish, Italian and Portuguese, and in
/// the dative in German - which is a new string per species per language. The long
/// names do not fit: measured at the label's size, "Weiter mit dem
/// Pfauen-Fangschreckenkrebs" is 354pt and the Portuguese and Spanish ones 349pt and
/// 337pt, against 327pt of button on a 375pt phone, so the button would wrap, grow,
/// and push the carousel above it up the page just after the tap. And the name is
/// already on screen, on the plaque of the tank that was tapped. The purchase button
/// keeps its plain label unchanged for the same reason.
///
/// **One stack in both states**, the disc an optional first child, so the title
/// keeps its identity when the disc arrives: it slides aside while the disc springs
/// in, rather than one "Continue" fading out while another fades in beside it.
public struct ChosenCreatureLabel: View {

    let species: Species?
    /// The button's own words, from the caller's catalog.
    let title: Text
    let reduceMotion: Bool

    public init(species: Species?, title: Text, reduceMotion: Bool) {
        self.species = species
        self.title = title
        self.reduceMotion = reduceMotion
    }

    public var body: some View {
        HStack(spacing: 10) {
            if let species {
                ChosenCreatureDisc(species: species)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            }
            // Bare Text beside it - the style owns the font / width / padding /
            // label colour.
            title
        }
        .animation(
            reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.7),
            value: species?.id
        )
    }
}

/// The chosen creature, small, inside a primary button: its tank's water in a disc,
/// with the creature on it.
///
/// **Inside the button rather than beside or above it.** Beside the purchase button,
/// its attention pulse would bloom over the disc; above it, the pinned bar would grow
/// and the scroll view over the prices would shrink with it. In the label it costs
/// neither, and the button is the one thing on the page everybody looks at before
/// they tap.
///
/// **It keeps the button's height.** The disc is taller than a line of the label's
/// headline text, so it draws into the button's vertical padding rather than making
/// the capsule taller: each button is the same size whether or not anyone chose, and
/// the disc still sits well inside the capsule. On the paywall's carousel page that is
/// load-bearing rather than tidy - the page centres its content between two spacers,
/// so a Continue button that grew on the tap would move the row the reader just
/// tapped.
///
/// The creature is its adult-stage sprite, the art its tank on the carousel draws,
/// and the water is the journey it swims in there, so the disc is the tank the reader
/// tapped, in small. **It took the hero art first**, the simplified card the app's
/// other small circles use because a fish in profile reads as a thin band in a
/// circle; it is the sprite by product call, so the creature on the button is the
/// one the reader tapped rather than a second drawing of it. Always the creature's
/// own colouring: the choice is a species, whichever colour morph the carousel's
/// goldfish, betta or guppy happened to be wearing when it was tapped.
struct ChosenCreatureDisc: View {

    let species: Species

    static let diameter: CGFloat = 34

    /// The line height of the button's headline label, which the disc's layout
    /// height is trimmed to - see the type's doc.
    @ScaledMetric(relativeTo: .headline) private var lineHeight: CGFloat = 22

    /// Spelled out because the private metric above would otherwise make the
    /// memberwise initializer private, out of reach of the label that draws it.
    init(species: Species) {
        self.species = species
    }

    var body: some View {
        let entry = CreatureCarouselRoster.entries.first { $0.species.id == species.id }
        ZStack {
            if let entry {
                TankWaterGradient(palette: entry.palette, hueShiftDegrees: entry.hueShiftDegrees)
            } else {
                Color.accentColor.opacity(0.35)
            }
            creature
                .padding(Self.diameter * 0.14)
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .clipShape(Circle())
        .overlay { Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5) }
        .padding(.vertical, min(0, (lineHeight - Self.diameter) / 2))
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var creature: some View {
        if let adult = species.growthStages.last,
           let sprite = species.image(.stage(adult)) {
            sprite
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: species.symbolPlaceholder)
                .resizable()
                .scaledToFit()
                .foregroundStyle(.white)
        }
    }
}
