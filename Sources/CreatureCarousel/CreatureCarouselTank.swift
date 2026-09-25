import Models
import SwiftUI
import TankBackground

/// One creature's tank, as the carousel draws it: its water, and its adult-stage sprite
/// in its own colouring. For a page that shows the creature the reader chose on its own -
/// the tour's naming page draws it above the name field.
///
/// **The carousel's tank, less what belongs to the row.** The same water at the same point
/// in its journey, with the same trimmed particles and light, the same rounded corners and
/// the same sprite, the electric eel's crackle included. What it leaves out is the row's:
/// the name plaque, the ring and the check, which say which tank in a row is which, and
/// the colour-morph cycle, since the tank the reader chose starts in the creature's own
/// colouring whichever morph the carousel's goldfish happened to be wearing - the rule the
/// chosen creature's disc keeps on the buttons (`ChosenCreatureLabel`).
///
/// **It carries the chosen creature's disc's white rim** (`ChosenCreatureDisc`), which the
/// row's tanks do not: they sit over Still Water, and a tank drawn alone usually sits over
/// its own water - the tour's backdrop is the companion's journey from the naming page on -
/// where nothing else would mark where the tank ends.
///
/// **A page can put its own creature in it** (`init(species:reduceMotion:inhabitant:)`): the
/// paywall's trial offer draws the companion at its first stage, swimming, in the tank the
/// reader chose, where the naming page draws the still adult. The water, the corners and the
/// rim stay the tank's, so the two cannot drift apart.
///
/// **Square, and as large as it is offered**: it takes the largest square that fits the
/// space its page gives it and centres itself there. A tank offered no room draws nothing,
/// so a page can hide it by giving it none.
///
/// Decorative to VoiceOver: the page around it names the creature.
public struct CreatureCarouselTank<Inhabitant: View>: View {

    let species: Species
    let reduceMotion: Bool
    /// What swims in the tank in place of the carousel's adult sprite, laid over the water
    /// across the whole tank; `nil` for the carousel's own.
    let inhabitant: Inhabitant?

    /// A tank whose creature the page draws itself. `inhabitant` is laid over the tank's
    /// water, across the whole tank and clipped to its corners, so a creature that moves has
    /// the tank's width to move in; `CreatureCarouselRoster.creatureInsetFraction` is the
    /// water the carousel leaves around its own creature, for a caller that wants its
    /// creature at the carousel's size.
    public init(species: Species, reduceMotion: Bool, @ViewBuilder inhabitant: () -> Inhabitant) {
        self.species = species
        self.reduceMotion = reduceMotion
        self.inhabitant = inhabitant()
    }

    public var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            if side >= 1, let entry = Self.entry(for: species) {
                ZStack {
                    TankBackgroundView(
                        palette: entry.palette,
                        hueShiftDegrees: entry.hueShiftDegrees,
                        particle: entry.particle,
                        lightRays: entry.lightRays,
                        progress: CreatureCarouselRoster.progress,
                        reduceMotion: reduceMotion
                    )

                    if let inhabitant {
                        inhabitant
                    } else {
                        CreatureCarouselSprite(species: entry.species, variant: nil, reduceMotion: reduceMotion)
                            .padding(side * CreatureCarouselRoster.creatureInsetFraction)
                    }
                }
                .frame(width: side, height: side)
                .clipShape(Self.shape(side: side))
                .overlay {
                    Self.shape(side: side)
                        .strokeBorder(Color.white.opacity(0.85), lineWidth: Self.rimWidth)
                }
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
        }
        .accessibilityHidden(true)
    }

    /// The rim's width: a little heavier than the disc's, for a tank many times its size.
    /// Computed rather than stored, since a generic type cannot hold a static stored property.
    static var rimWidth: CGFloat { 2 }

    static func shape(side: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: side * CreatureCarouselRoster.cornerRadiusFraction, style: .continuous)
    }

    /// The creature's line in the loop, or `nil` for one the carousel does not carry -
    /// which draws nothing, since there is no water to draw it in.
    static func entry(for species: Species) -> CreatureCarouselEntry? {
        CreatureCarouselRoster.entries.first { $0.species.id == species.id }
    }
}

extension CreatureCarouselTank where Inhabitant == EmptyView {

    /// The carousel's own tank: the creature's adult sprite, still, in its own colouring.
    public init(species: Species, reduceMotion: Bool) {
        self.species = species
        self.reduceMotion = reduceMotion
        self.inhabitant = nil
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Tank · jellyfish") {
    if let jellyfish = CreatureCarouselRoster.species(id: "jellyfish") {
        CreatureCarouselTank(species: jellyfish, reduceMotion: false)
            .frame(width: 280, height: 280)
    }
}

#Preview("Tank · electric eel, Reduce Motion") {
    if let eel = CreatureCarouselRoster.species(id: "electric-eel") {
        CreatureCarouselTank(species: eel, reduceMotion: true)
            .frame(width: 180, height: 180)
    }
}
#endif
