import Models
import SharedUI
import SwiftUI
import TankBackground

/// One creature's tank, as the carousel draws it: its water, and its adult-stage sprite
/// in its own colouring. For a page that shows the creature the reader chose on its own -
/// the tour's plan page draws it beside the days walking grows it up in. The tour's naming
/// page drew it too, until its creature came out of the tank to swim in the page's water, and
/// so did the paywall's prices page, until a wall of every creature took the tank's place.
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
/// its own water - the tour's backdrop is the companion's journey from the companion page's
/// Continue on - where nothing else would mark where the tank ends.
///
/// **A page can put its own creature in it** (`init(species:reduceMotion:fill:inhabitant:)`):
/// the tour's commit page draws the companion at its first stage, swimming, in the tank the
/// reader chose, where the carousel draws the still adult, and the paywall's walk page draws the
/// adult itself floating. The water, the corners and the rim stay the tank's, so the pages cannot
/// drift apart.
///
/// **And a page can draw it part-full** (`CreatureCarouselTankFill`): the tour's commit page,
/// whose reader holds a button to fill it just before the paywall. Below full, its water is cut
/// off at the fill's level under a surface that waves, and the rest of the tank is clear glass
/// over whatever is behind it, inside the same rim. Full, it is the tank every other page draws.
///
/// **And a page can draw it smaller than the tank it pictures** (`waterSide`): the paywall's
/// walk page carries the commit page's tank on its card, well under half the size the commit
/// page draws it a moment before. The water is then that tank's, seen smaller: its particles
/// shrink and slow with the tank (`TankBackgroundView`'s `particleScale`). At their own size the
/// standard prices a tank that small at less than one particle, since the density is a share of
/// the area and the particles keep their size, so its water stood empty. And a few are always
/// lit (`smallTankMarks`), the floor the home-screen widget keeps for the same reason.
///
/// **The water's clip is handed in, not put round it** (`CreatureCarouselTankFill.clip`), because
/// the water's particles and a creature in it are SpriteKit, and SwiftUI does not clip a
/// `SpriteView` by a path that moves every frame: the commit page's companion kept a cut of its
/// own at a line that never moved, and showed above the surface. So the tank hands the clip to
/// its water, and a page that puts a creature in a part-full tank hands it to the creature.
///
/// **Square, and as large as it is offered**: it takes the largest square that fits the
/// space its page gives it and centres itself there. A tank offered no room draws nothing,
/// so a page can hide it by giving it none.
///
/// Decorative to VoiceOver: the page around it names the creature.
public struct CreatureCarouselTank<Inhabitant: View>: View {

    let species: Species
    let reduceMotion: Bool
    /// How full the tank is drawn: full, as every page but the commit page draws it.
    let fill: CreatureCarouselTankFill
    /// What swims in the tank in place of the carousel's adult sprite, laid over the water
    /// across the whole tank; `nil` for the carousel's own.
    let inhabitant: Inhabitant?
    /// The side of the tank whose water this one draws, seen at this one's size, or `nil` for
    /// the tank's own side, as every page but the walk page draws it.
    let waterSide: CGFloat?

    /// A tank whose creature the page draws itself. `inhabitant` is laid over the tank's
    /// water, across the whole tank and clipped to its corners, so a creature that moves has
    /// the tank's width to move in; `CreatureCarouselRoster.creatureFrame` is where the
    /// carousel rests its own creature, for a caller that wants its creature at the carousel's
    /// size. Below a full `fill` the tank does not cut the inhabitant off at the water: hand it
    /// `fill.clip`, as the commit page hands its creature's scene.
    ///
    /// `waterSide` draws the water of a tank that size seen at this one's, for a tank drawn
    /// smaller than the one it pictures; the inhabitant is the page's and keeps its own size.
    public init(
        species: Species,
        reduceMotion: Bool,
        fill: CreatureCarouselTankFill = .full,
        waterSide: CGFloat? = nil,
        @ViewBuilder inhabitant: () -> Inhabitant
    ) {
        self.species = species
        self.reduceMotion = reduceMotion
        self.fill = fill
        self.waterSide = waterSide
        self.inhabitant = inhabitant()
    }

    public var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            if side >= 1, let entry = Self.entry(for: species) {
                ZStack {
                    // The glass the water fills: the tank's shape over whatever is behind it,
                    // where the water has not reached. A full tank covers it, so it is not
                    // drawn there at all.
                    if fill.level < 1 {
                        Color.clear
                            .glassSurface(in: Self.shape(side: side), clear: true)
                    }

                    // The water of the tank this one pictures, seen at this one's size, and
                    // then with a few particles always lit; 1 for the tank's own water.
                    let particleScale = Self.particleScale(side: side, waterSide: waterSide)

                    // Cut off at the fill's level by the clip it is handed, never by a
                    // `clipShape` round it: its particles are SpriteKit, which SwiftUI does not
                    // clip by a path that moves every frame (`SceneClip`). Neither the water nor
                    // the creature changes place as the tank fills and the glass goes, so
                    // filling restarts neither scene.
                    TankBackgroundView(
                        palette: entry.palette,
                        hueShiftDegrees: entry.hueShiftDegrees,
                        particle: entry.particle,
                        lightRays: entry.lightRays,
                        reduceMotion: reduceMotion,
                        clip: fill.clip,
                        particleScale: particleScale,
                        minimumMarks: particleScale < 1 ? Self.smallTankMarks : 0
                    )

                    // Not cut off by the water here, for the same reason: a page drawing a
                    // part-full tank hands its creature the fill's `clip` itself.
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

    /// The fewest particles a tank drawn smaller than the one it pictures shows lit, however
    /// few the standard prices: a handful, so its water reads as water rather than as a speck,
    /// and few enough to leave the creature the middle of a tank that small. The widget keeps
    /// four for a tile half again as wide (`GlanceWaterBackdrop.defaultMinimumMarks`).
    static var smallTankMarks: Int { 3 }

    /// How large the particles are drawn in a tank `side` across that pictures one `waterSide`
    /// across: that tank's water seen at this one's size, or 1 - its own water - where there is
    /// no larger tank to picture.
    static func particleScale(side: CGFloat, waterSide: CGFloat?) -> CGFloat {
        guard let waterSide, side > 0, waterSide > side else { return 1 }
        return side / waterSide
    }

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
    /// `waterSide` as in the page's own creature's initializer.
    public init(species: Species, reduceMotion: Bool, waterSide: CGFloat? = nil) {
        self.species = species
        self.reduceMotion = reduceMotion
        self.fill = .full
        self.waterSide = waterSide
        self.inhabitant = nil
    }
}

// MARK: - Part-full

/// How full a tank is drawn (`CreatureCarouselTank`), for a page that fills it: the tour's
/// commit page, whose reader holds a button to fill it just before the paywall. Every other page
/// draws its tank `full`.
///
/// **A value the page works out on every frame**, the level and the wave's place in its travel
/// both, rather than an animation the tank runs: the page's water rises while a finger is down
/// and drains when it lifts, from wherever it got to, and only the page knows where that is.
public struct CreatureCarouselTankFill: Equatable, Sendable {

    /// How full the tank is, from 0, an empty tank, to 1, a full one.
    public var level: Double
    /// How tall the surface's wave stands at its crest, as a share of the tank's side: 0 for a
    /// flat surface, as Reduce Motion draws it.
    public var waveHeight: Double
    /// Where the wave is in its travel across the surface, in radians. Moved on every frame,
    /// it runs across the tank.
    public var wavePhase: Double

    public init(level: Double, waveHeight: Double = 0, wavePhase: Double = 0) {
        self.level = level
        self.waveHeight = waveHeight
        self.wavePhase = wavePhase
    }

    /// A full tank, as every page but the commit page draws it.
    public static let full = CreatureCarouselTankFill(level: 1)

    /// How far from the floor and the brim the wave dies down, as a share of the tank's side.
    static let waveTaper = 0.08

    /// How tall the wave stands at this level, as a share of the tank's side: `waveHeight`
    /// through the middle of the tank, falling to nothing at the floor and at the brim. An
    /// empty tank has no water lapping at its floor, and a full one no gap opening under its
    /// top, so the full tank is exactly the one the other pages draw.
    public var waveAmplitude: Double {
        let level = min(1, max(0, level))
        let fromAnEnd = min(level, 1 - level)
        return max(0, waveHeight) * min(1, fromAnEnd / Self.waveTaper)
    }

    /// The water as a clip for what is drawn in the tank (`SceneClip`): `nil` for a full tank,
    /// which cuts nothing off, and a region with nothing in it for an empty one.
    ///
    /// **Handed to the views in the tank, never put round them.** The water's particles and a
    /// creature swimming in it are SpriteKit, which SwiftUI does not clip by a path that moves
    /// every frame. The tank hands it to its water, and the commit page to its creature.
    public var clip: SceneClip? {
        guard level < 1 else { return nil }
        return SceneClip(unitPath: CreatureCarouselWaterShape(fill: self).path(in: SceneClip.unitSquare))
    }
}

/// The water in a tank drawn part-full, in the tank's own square: from the floor up to the
/// fill's level, under a surface that waves. A whole square when full and nothing when empty.
struct CreatureCarouselWaterShape: Shape {

    var fill: CreatureCarouselTankFill

    /// How many whole waves span the surface: a little more than one, so the surface never
    /// reads as one tilted line.
    static let wavesAcross = 1.25
    /// How many points along the surface are joined up to draw it: enough that the wave is a
    /// curve at the largest tank.
    static let surfaceSamples = 32

    func path(in rect: CGRect) -> Path {
        let level = min(1, max(0, fill.level))
        guard level > 0 else { return Path() }
        guard level < 1 else { return Path(rect) }
        let surface = rect.maxY - level * rect.height
        let amplitude = fill.waveAmplitude * rect.height
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for index in 0...Self.surfaceSamples {
            let across = Double(index) / Double(Self.surfaceSamples)
            let crest = sin(2 * .pi * Self.wavesAcross * across + fill.wavePhase)
            path.addLine(to: CGPoint(x: rect.minX + across * rect.width, y: surface + amplitude * crest))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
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

#Preview("Tank · jellyfish, part-full") {
    if let jellyfish = CreatureCarouselRoster.species(id: "jellyfish") {
        CreatureCarouselTank(
            species: jellyfish,
            reduceMotion: false,
            fill: CreatureCarouselTankFill(level: 0.45, waveHeight: 0.03)
        ) {
            Color.clear
        }
        .frame(width: 280, height: 280)
    }
}
#endif
