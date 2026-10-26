import CreatureSimulation
import Models
import SharedUI
import SwiftUI

/// A primary button's centered label, with the selected creature inside its right edge.
/// The creature comes along through onboarding and the paywall without moving the title.
///
/// The words stay the caller's: adding the species name would introduce grammatical variants
/// in every language and make long names wrap. The creature has no disc or separate touch
/// target; it plays the tank's reactions automatically inside the space beside the title.
public struct ChosenCreatureLabel<Title: View>: View {

    let species: Species?
    let title: Title
    let reduceMotion: Bool
    /// The paywall's prices and offer pages grow their buttons with the page on an iPad.
    let scale: CGFloat

    public init(species: Species?, title: Title, reduceMotion: Bool, scale: CGFloat = 1) {
        self.species = species
        self.title = title
        self.reduceMotion = reduceMotion
        self.scale = scale
    }

    public var body: some View {
        title
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            // Equal space on both sides keeps the title centered and leaves a gap before the
            // artwork. Longer localized labels and larger text can wrap without touching it.
            .padding(.horizontal, species == nil ? 0 : 64 * scale)
            .frame(maxWidth: .infinity)
            // Keep the title in front when a bubble drifts out of the creature's area.
            .background {
                GeometryReader { proxy in
                    if let species {
                        // The glass style and the scaled paywall label add their vertical
                        // padding outside this view. Include it to leave a 2 pt vertical inset for
                        // the creature's layout slot inside the capsule. The drawing surface
                        // extends past that slot to leave the reactions room to finish.
                        let buttonHeight = proxy.size.height + 2 * GlassButtonStyle.verticalPadding * scale
                        // Keep the artwork clear of the title when larger text or wrapping makes
                        // the button taller than its usual single-line height.
                        let diameter = min(buttonHeight - 4 * scale, 54 * scale)
                        ChosenCreatureButtonArtwork(
                            species: species,
                            diameter: diameter,
                            reduceMotion: reduceMotion
                        )
                        .id(species.id)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                        // The animation area is taller than the label. Position its
                        // center explicitly so it extends equally into both padding edges.
                        .position(
                            x: proxy.size.width - 6 * scale - diameter / 2,
                            y: proxy.size.height / 2
                        )
                    }
                }
                .allowsHitTesting(false)
            }
            // The decorative layer uses the button's vertical padding without
            // increasing its height when a creature is first selected.
            .animation(
                reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.7),
                value: species?.id
            )
    }
}

/// The selected creature's adult sprite, in its own coloring and original orientation,
/// playing the tank's reaction animations without a background. A faint shadow follows
/// the sprite's shape to separate blue creatures from a blue button.
/// Decorative and never a separate touch target. The commit page also uses it in its hold control.
public struct ChosenCreatureButtonArtwork: View {

    let species: Species
    let diameter: CGFloat
    let reduceMotion: Bool

    public init(species: Species, scale: CGFloat = 1, diameter: CGFloat? = nil, reduceMotion: Bool = false) {
        self.species = species
        self.diameter = diameter ?? 50 * scale
        self.reduceMotion = reduceMotion
    }

    public var body: some View {
        CreatureButtonReactionView(species: species, reduceMotion: reduceMotion)
            .frame(width: diameter, height: diameter)
            .shadow(color: .black.opacity(0.3), radius: diameter / 40, y: diameter / 50)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}
