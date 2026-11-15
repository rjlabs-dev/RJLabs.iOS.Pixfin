import AppDependencies
import Foundation
import Models
import SharedUI
import SpriteKit
import SwiftUI
import TankBackground

// MARK: - Roster

/// One creature in the carousel of every creature, in the water it swims in.
///
/// Resolved once from the bundled catalogs, so a cell draws from plain values -
/// the palette, the particle field and the colourings the creature cycles through -
/// rather than looking anything up while it scrolls. The creature itself is drawn
/// from its adult-stage sprite, the one the tank shows at the end of a run.
struct CreatureCarouselEntry: Identifiable, Sendable {

    let species: Species
    let journeyID: Journey.ID
    let palette: [Color]
    let hueShiftDegrees: Double
    let particle: ParticleConfig?
    let lightRays: LightRays?

    /// The colourings the creature cycles through: `nil` - its own - first, then
    /// its colour morphs in catalog order. A lone `nil` is a creature that never
    /// changes.
    let morphs: [String?]

    /// How far ahead of the carousel's clock this creature's cycle runs, so the
    /// creatures that change do not all change on the same frame.
    let morphLead: TimeInterval

    var id: Species.ID { species.id }

    /// The colouring worn `elapsed` seconds after the carousel appeared.
    func morph(elapsed: TimeInterval) -> String? {
        morphFrame(elapsed: elapsed).wearing
    }

    /// What the creature draws `elapsed` seconds after the carousel appeared: the
    /// colouring it is wearing and, for `morphFade` seconds after each change, the
    /// one it is leaving.
    ///
    /// Every creature opens in its own colouring, whatever its lead, and with
    /// nothing to fade from, so a fresh carousel always starts on the canonical
    /// art. A time before the carousel appeared reads as that opening rather than
    /// as the end of a lap.
    func morphFrame(elapsed: TimeInterval) -> CreatureCarouselMorphFrame {
        guard morphs.count > 1 else { return CreatureCarouselMorphFrame(wearing: nil, fade: nil) }
        let (step, sinceChange) = CreatureCarouselRoster.cycle(at: max(0, elapsed) + morphLead)
        let wearing = morphs[CreatureCarouselRoster.wrap(step, morphs.count)]
        let fading = step > 0 && sinceChange + CreatureCarouselRoster.morphTolerance < CreatureCarouselRoster.morphFade
        guard fading else { return CreatureCarouselMorphFrame(wearing: wearing, fade: nil) }
        return CreatureCarouselMorphFrame(
            wearing: wearing,
            fade: CreatureCarouselMorphFrame.Fade(
                from: morphs[CreatureCarouselRoster.wrap(step - 1, morphs.count)],
                // The curve SwiftUI's own `.easeInOut` animations run on.
                progress: UnitCurve.easeInOut.value(at: sinceChange / CreatureCarouselRoster.morphFade)
            )
        )
    }
}

/// The carousel of every creature: every creature in the catalog, one row, holding
/// still for four seconds - on the tour's companion page, until a second after its
/// words have typed in - and then drifting left until the reader touches it, then theirs
/// to scroll. It loops.
///
/// **Two pages draw it, and it belongs to neither.** The tour's companion page is where
/// a new reader chooses who they will walk with, and the paywall's new-tank gate asks
/// the same question of a reader who has raised that creature and wants the next one -
/// every other paywall follows the tour's answer. It lived in the paywall while the
/// paywall was the only page with a carousel; its own target is what lets the tour draw
/// it without linking the paywall.
public enum CreatureCarouselRoster {

    public enum Order {
        case standard
        case onboarding

        fileprivate var entryIndices: [Int] {
            switch self {
            case .standard: CreatureCarouselRoster.standardEntryIndices
            case .onboarding: CreatureCarouselRoster.onboardingEntryIndices
            }
        }
    }

    /// The loop, in order, each creature paired with the journey it swims in.
    ///
    /// **The first nineteen are a product call.** The rest interleave the biomes so
    /// no two neighbours share one, keep the long-bodied creatures (the moray, the
    /// arowana, the gulper eel, the arapaima, the viperfish) apart, and end on an
    /// Amazon creature so the seam back to the jellyfish does not join two deep-sea
    /// tanks.
    ///
    /// **Three rules decide the water, and the tests pin all three:**
    /// - A creature swims in a journey of **its own biome**. The picture is a tank
    ///   the reader could actually raise, and a poison frog in deep-sea water is not
    ///   one.
    /// - **All eighteen journeys open to everyone appear**, so the carousel is the
    ///   whole catalog of scenes as well as the whole roster of creatures. River Storm
    ///   does not: choosing a tank here starts that journey, and it can be chosen only
    ///   with weather off, which the new-tank flow's scene step decides.
    /// - **No two neighbours share a journey, across the seam included.** Two runs
    ///   the product order asks for put three reef creatures and three Satoyama
    ///   creatures side by side, and each run takes a different scene per creature.
    ///
    /// Within those, a pairing is picked for contrast (a pale jellyfish on the
    /// darkest water, a black anglerfish on the lightest deep-sea palette) or for a
    /// story the catalog already tells: the sea pig in the marine snow it eats, the
    /// koi at the dragon gate, the firefly at firefly dusk, the electric eel in the
    /// storm.
    static let roster: [(speciesID: Species.ID, journeyID: Journey.ID)] = [
        ("jellyfish",            JourneyID.bioluminescentDrift),
        ("betta",                JourneyID.stillWater),
        ("poison-frog",          JourneyID.floodedForest),
        ("goldfish",             JourneyID.freshwaterDrift),
        ("blacktip-reef-shark",  JourneyID.sunsetReef),
        ("octopus",              JourneyID.moonlitReef),
        ("clownfish",            JourneyID.tropicalReefSwim),
        ("river-dolphin",        JourneyID.nightLilies),
        ("sea-pig",              JourneyID.marineSnow),
        ("seahorse",             JourneyID.tropicalReefSwim),
        ("mantis-shrimp",        JourneyID.moonlitReef),
        ("guppy",                JourneyID.quietPond),
        ("river-stingray",       JourneyID.floodedForest),
        ("freshwater-crab",      JourneyID.snowViewing),
        ("japanese-pond-turtle", JourneyID.petalRaft),
        ("giant-salamander",     JourneyID.mapleFall),
        ("giant-squid",          JourneyID.bioluminescentDrift),
        ("electric-eel",         JourneyID.goldenShallows),
        ("blue-tang",            JourneyID.sunsetReef),
        ("koi",                  JourneyID.dragonGate),
        ("viperfish",            JourneyID.deepSeaDescent),
        ("piranha",              JourneyID.blackwaterNight),
        ("snowflake-moray",      JourneyID.tropicalReefSwim),
        ("genji-firefly",        JourneyID.fireflyDusk),
        ("blobfish",             JourneyID.marineSnow),
        ("silver-arowana",       JourneyID.nightLilies),
        ("rosy-bitterling",      JourneyID.snowViewing),
        ("gulper-eel",           JourneyID.deepSeaDescent),
        ("arapaima",             JourneyID.blackwaterNight),
        ("medaka",               JourneyID.mapleFall),
        ("anglerfish",           JourneyID.deepSeaDescent),
        ("angelfish",            JourneyID.goldenShallows),
    ]

    private typealias JourneyID = BundledJourneyRepository.JourneyID

    /// Where on each journey the cells sit: the keyframe - its hue shift - the
    /// paywall's own backdrop and the new-tank flow's pickers render at. The
    /// particles do not read it; they are the standard at any point of a journey.
    static let progress = 0.6

    /// A trim on the particle standard's pace, which is set for a full-screen
    /// tank. A cell is a third of the screen's height, so a third of the pace
    /// makes it the same tank seen smaller; untrimmed, the water crosses a cell
    /// three times as fast as it crosses the tank. Density is left alone:
    /// coverage is a fraction of the area, so a small tank is as full as a big
    /// one.
    static let particleSpeedTrim = 1.0 / 3.0

    /// How long each colouring of a morphing creature holds.
    static let morphInterval: TimeInterval = 3

    /// The cross-fade between two colourings.
    static let morphFade: TimeInterval = 0.8

    /// A microsecond. A `Date` this far from its reference date only resolves to
    /// about a tenth of one, so a moment the morph schedule works out - a change,
    /// or the end of a fade - can come back a hair early. This reads it as the
    /// moment it is. Without it, a fade's last frame could still count as mid-fade
    /// and keep the colouring being left in the cell, invisible, for the whole hold
    /// after it; and the schedule could land on one date twice and stall.
    static let morphTolerance: TimeInterval = 0.000_001

    /// Where a morphing creature is in its cycle, `time` seconds after the cycle's
    /// step zero: how many times it has changed colouring, and how long it has
    /// worn the colouring it is in.
    static func cycle(at time: TimeInterval) -> (step: Int, sinceChange: TimeInterval) {
        let step = ((time + morphTolerance) / morphInterval).rounded(.down)
        return (Int(step), max(0, time - step * morphInterval))
    }

    static let cornerRadiusFraction: CGFloat = 0.12

    /// The water left around the creature, as a fraction of the cell on each side.
    /// Smaller than a hero card would want, because a stage sprite is cropped to
    /// its creature: all of the breathing room is this.
    ///
    /// Public for a page that puts its own creature in a `CreatureCarouselTank`, so it
    /// can draw that creature at the size the carousel draws its own.
    public static let creatureInsetFraction: CGFloat = 0.12

    /// Where a creature rests in a tank that draws its own, as a unit rect of the tank (origin
    /// top-left): the water the carousel leaves around its own creature, so a first stage is
    /// drawn at the size the carousel draws the grown-up animal - the tank's own rule, that a
    /// creature changes form and never size. The creature's scene fills the whole tank, so a
    /// swim or a dart has the rest to move in.
    public static let creatureFrame = CGRect(
        x: creatureInsetFraction,
        y: creatureInsetFraction,
        width: 1 - 2 * creatureInsetFraction,
        height: 1 - 2 * creatureInsetFraction
    )

    /// The gap between a tank's name plaque and the tank's top and sides, as a
    /// fraction of the cell. Small, so the plaque sits in the water above the
    /// creature - which starts `creatureInsetFraction` down - rather than on it.
    static let plaqueInsetFraction: CGFloat = 0.035

    /// The chosen tank's ring, as a fraction of the cell, and never thinner than
    /// `chosenRingMinimumWidth`. About 4 pt on a phone's tank.
    static let chosenRingFraction: CGFloat = 0.013
    static let chosenRingMinimumWidth: CGFloat = 3

    /// The chosen tank's check, as a fraction of the cell: about 32 pt on a phone.
    static let chosenBadgeFraction: CGFloat = 0.11

    /// How far the check sits in from the tank's bottom and trailing edges, as a
    /// fraction of the cell: far enough to put its centre on the centre of the
    /// corner's curve, so the ring runs round it at the same distance all the way
    /// round the corner - about 19 pt on a phone. It sat at the plaque's inset
    /// first, where the corner curves in close enough that the ring's white line
    /// ran into it.
    static let chosenBadgeInsetFraction: CGFloat = cornerRadiusFraction - chosenBadgeFraction / 2

    /// How much the chosen creature lifts, on a spring, when it is picked. Small:
    /// it is the creature answering the tap, not a size the tank grows to.
    static let chosenLift: CGFloat = 1.06

    /// A creature's place in the loop, 1-based, or `nil` for one it does not carry.
    ///
    /// Reported beside a choice, so which creatures get picked can be read against
    /// how soon each drifts past: the first few are on screen before anyone
    /// touches the row, and a pick there says less than one scrolled to.
    public static func position(of speciesID: Species.ID, order: Order = .standard) -> Int? {
        order.entryIndices.firstIndex { entries[$0].species.id == speciesID }.map { $0 + 1 }
    }

    /// The journey a creature's tank swims in on the loop, or `nil` for one it
    /// does not carry.
    ///
    /// Handed back with a choice, so the tank a purchase starts is the tank the
    /// reader tapped - the creature and its water - rather than the creature
    /// moved into its theme's default scene. Read off the resolved entries, like
    /// `position(of:)`, so it only ever names a journey the catalog has. The tour
    /// stores it with its companion, which is how the rest of the tour swims in
    /// that water.
    public static func journeyID(of speciesID: Species.ID) -> Journey.ID? {
        entries.first { $0.species.id == speciesID }?.journeyID
    }

    /// The creature the loop carries under `id`, or `nil` for one it does not.
    ///
    /// How a choice stored by its id - the tour's companion - is read back: only a
    /// creature the reader could have tapped here comes back, so an id the catalog
    /// has since dropped reads as no choice rather than as a creature nobody saw.
    public static func species(id: Species.ID) -> Species? {
        entries.first { $0.species.id == id }?.species
    }

    /// The width of the invisible content the scroll view scrolls. It starts in
    /// the middle, so a million points each way is a reader's lifetime of flicking:
    /// the loop is endless because a cell's creature is its index modulo the
    /// roster, not because this is.
    static let scrollExtent: CGFloat = 2_000_000

    /// The roster, resolved. A line whose species or journey is missing from the
    /// catalog is dropped rather than drawn wrong - the tests fail on it first.
    static let entries: [CreatureCarouselEntry] = {
        let speciesRepository = BundledSpeciesRepository()
        let journeyRepository = BundledJourneyRepository()
        let variantRepository = BundledVariantRepository()
        // Counts the morphing creatures as they are met, to stagger their cycles
        // by a third of an interval each.
        var morphing = 0
        return roster.compactMap { line -> CreatureCarouselEntry? in
            guard let species = speciesRepository.species(id: line.speciesID),
                  let journey = journeyRepository.journey(id: line.journeyID)
            else { return nil }
            let keyframe = journey.keyframe(atProgress: progress)
            let variantIDs = variantRepository.variants(forSpeciesID: species.id).map(\.id)
            var lead: TimeInterval = 0
            if !variantIDs.isEmpty {
                lead = Double(morphing % 3) * morphInterval / 3
                morphing += 1
            }
            return CreatureCarouselEntry(
                species: species,
                journeyID: journey.id,
                palette: keyframe.gradientColorIDs.map { Color($0, bundle: .sharedUI) },
                hueShiftDegrees: keyframe.hueShiftDegrees,
                particle: keyframe.particleConfig.map {
                    ParticleConfig(
                        kind: $0.kind,
                        speed: $0.speed * particleSpeedTrim,
                        motion: $0.motion
                    )
                },
                lightRays: keyframe.lightRays,
                morphs: [nil] + variantIDs.map { Optional($0) },
                morphLead: lead
            )
        }
    }()

    private static let standardEntryIndices = Array(entries.indices)

    private static let onboardingEntryIndices: [Int] = {
        var indices = standardEntryIndices
        if let jellyfish = entries.firstIndex(where: { $0.species.id == "jellyfish" }),
           let squid = entries.firstIndex(where: { $0.species.id == "giant-squid" }) {
            indices.swapAt(jellyfish, squid)
        }
        return indices
    }()

    /// `value` modulo `count`, always in `0..<count` - `%` keeps the sign of a
    /// negative index, and a reader scrolling right walks the indices below zero.
    static func wrap(_ value: Int, _ count: Int) -> Int {
        guard count > 0 else { return 0 }
        let remainder = value % count
        return remainder < 0 ? remainder + count : remainder
    }

    /// How far the row is drawn from where its page lays it out, so that it sits
    /// centred in the water between the top of the page and the headline under it.
    /// Negative is up.
    ///
    /// For the paywall's carousel page, whose headline is under the row. The tour's
    /// companion page puts its title above the row instead, so it has no copy below
    /// to centre against and lays the row out where its stack puts it.
    ///
    /// Onboarding's first page drew its growing betta by the same rule, before its drawn
    /// iPhone replaced it. Laid out in the stack alone, the
    /// row sat one stack gap above the headline with all the spare water above it.
    ///
    /// **Only the drawing moves.** The row keeps its place in the page's stack, so
    /// the headline stays exactly where the stack puts it, and the row rises into
    /// the water the stack's top spacer holds.
    ///
    /// **Never down.** The stack lays the row out directly on the copy, so a page
    /// with too little water above it - an SE, or copy that runs long - keeps the
    /// row where it is.
    ///
    /// - Parameters:
    ///   - frame: The row's laid-out frame, in the page's own coordinate space,
    ///     whose origin is the top of the page.
    ///   - copySpacing: The gap the page's stack leaves between the row and the copy.
    public static func lift(laidOutAt frame: CGRect, copySpacing: CGFloat) -> CGFloat {
        let copyTop = frame.maxY + copySpacing
        let centredTop = (copyTop - frame.height) / 2
        return min(0, centredTop - frame.minY)
    }
}

// MARK: - Geometry

/// Where the cells go. Positions are measured in **cells** rather than points, so
/// a size change - an iPad rotating - keeps the same creatures on screen and the
/// drift keeps the same pace relative to the cells.
public struct CreatureCarouselGeometry: Equatable, Sendable {

    static let spacing: CGFloat = 8

    /// How far in from the row's leading edge the loop's first tank opens: the gap
    /// between any two tanks, so the row reads as a row from its first frame. It
    /// opened flush against the edge first, the tank pressed against the side of
    /// the screen.
    ///
    /// **No wider than the gap, and that is the loop's doing.** The tank before the
    /// first is the loop's last creature, and at this inset it sits exactly past the
    /// edge. Any wider and a sliver of it would show on the left - a cut-off tank
    /// where the inset is meant to leave water.
    static let leadingInset: CGFloat = spacing

    /// Cells kept past each edge. The strip learns the scroll view's offset from a
    /// geometry callback, so under a fast fling it can draw a frame behind; the
    /// spare cell is what enters in that frame instead of blank water.
    static let buffer = 1

    /// A cell is square, **a third of the height of the screen the carousel's page
    /// fills** - 291 pt on an 874 pt phone, so a cell and a third show across it -
    /// **rounded to a whole number of device pixels.** A page that lays the row out
    /// reads it too, so the slot it leaves is exactly as tall as the row.
    ///
    /// The rounding is a fix, not tidiness. A third of the screen is a whole number
    /// of pixels on every 3x phone, but not at 2x: 458.67 pt on the 13-inch iPad is
    /// 917.33 px. A view that sits between pixels has each of its edges rounded onto
    /// the pixel grid, so as the row drifted every cell's SpriteKit view came out
    /// 917 px wide on one frame and 918 on the next. The particle driver takes a
    /// settled size change for a resize and re-simulates the whole field
    /// (`TankParticleDriver.shouldPreRoll`), and the storm tanks' rain rebuilds the
    /// same way, so on an iPad every tank's water jumped to a fresh arrangement
    /// several times a second. A whole number of pixels rounds to the same width
    /// wherever the row puts it, which is what a 3x phone was getting for free.
    public static func side(forScreenHeight height: CGFloat, displayScale: CGFloat) -> CGFloat {
        let scale = max(1, displayScale)
        return (max(0, height) / 3 * scale).rounded() / scale
    }

    /// The row's width, edge to edge.
    let width: CGFloat
    /// A cell's side - see `side(forScreenHeight:displayScale:)`.
    let side: CGFloat

    var pitch: CGFloat { max(0, side) + Self.spacing }

    /// How many cells exist at once: enough to span the width wherever the row
    /// has stopped, plus the spare past each edge - five on a phone, six on the
    /// wider page an iPad gives it.
    ///
    /// **A fixed pool, not a cell per creature.** Every cell carries a SpriteKit
    /// particle scene, and creating one for each creature that scrolls into view
    /// would allocate a scene every few seconds while drifting and dozens a second
    /// under a hard fling. A slot keeps its view and is handed the next creature
    /// when its own leaves - always out of sight, past an edge.
    var poolSize: Int { Int((max(0, width) / pitch).rounded(.up)) + 1 + 2 * Self.buffer }

    /// The cell a pool slot shows at `position` (in cells). The window is the
    /// `poolSize` cells starting one before the first visible one; a slot owns
    /// every index congruent to it modulo the pool, so moving the window along
    /// reassigns exactly one slot per cell crossed - the one that just left.
    func index(slot: Int, position: Double) -> Int {
        let first = Int(position.rounded(.down)) - Self.buffer
        return first + CreatureCarouselRoster.wrap(slot - first, poolSize)
    }

    /// The leading edge of cell `index` at `position`, in points. Cell zero sits
    /// `leadingInset` in from the row's leading edge at position zero.
    func x(of index: Int, position: Double) -> CGFloat {
        Self.leadingInset + CGFloat(Double(index) - position) * pitch
    }

    /// The cell drawn under the point `x` points from the row's leading edge at
    /// `position`, or `nil` when `x` falls in the gap between two cells.
    ///
    /// The inverse of `x(of:position:)`, and what a tap needs: the scroll view that
    /// takes the touch scrolls nothing visible, so all it can report is where the
    /// finger landed, and this turns that into the tank drawn there. A tap in the
    /// gap chooses nothing rather than guessing a neighbour, and neither does a tap
    /// in the water left of the first tank.
    func index(atX x: CGFloat, position: Double) -> Int? {
        guard side > 0 else { return nil }
        let cells = position + Double((x - Self.leadingInset) / pitch)
        let index = Int(cells.rounded(.down))
        let intoCell = CGFloat(cells - Double(index)) * pitch
        return intoCell <= side ? index : nil
    }
}

// MARK: - Motion

/// Where the row is, as a function of time and the reader's hand.
///
/// Two sources, never both: the drift, a steady leftward walk on a clock, and -
/// once the reader has touched the row - their scrolling, read from the scroll
/// view as a distance from where they took over. Kept apart from the view so the
/// hand-over is testable.
struct CreatureCarouselMotion: Equatable, Sendable {

    /// Cells per second - one creature every ten seconds, about 30 pt/s on a
    /// phone: slow enough to take each one in as it passes, quick enough to read
    /// as moving rather than stuck. In cells rather than points so a bigger
    /// screen's bigger cells move at the same pace relative to themselves.
    static let driftRate = 0.1

    /// How long the row holds still once a drift starts, before it moves: four
    /// seconds, by product call (it was one). It holds on every start, a resume
    /// included, so the row is still whenever its page arrives - on the first open,
    /// back from the plans page, or back from outside the app - and only then moves
    /// off. A start that is its page letting go of it holds for `releaseDelay`
    /// instead, since the page has held it still already (`conditionsChanged`).
    static let startDelay: TimeInterval = 4

    /// How long the row holds still once its page lets go of it, before it moves: a
    /// second, by product call. The page has kept it still for as long as it needed,
    /// so this is only the beat between what the page showed and the row setting off.
    static let releaseDelay: TimeInterval = 1

    /// The position the row rests at while nothing moves it. Advanced whenever a
    /// drift stops, so a pause and a resume continue from where the row was.
    private(set) var resting: Double = 0

    /// When the current drift starts moving the row, while the row is drifting:
    /// `startDelay` after the drift was started. Until then the row rests.
    private(set) var driftStart: Date?

    /// Whether the reader has touched the row. Permanent: the drift never resumes.
    private(set) var isHandedOver = false

    /// The scroll offset the reader's scrolling is measured from.
    private(set) var scrollOrigin: CGFloat?

    /// The latest offset the scroll view reported.
    private(set) var scrollOffset: CGFloat?

    /// Whether a drift is running, its hold included: the timeline that draws the
    /// row runs through the hold, redrawing a row that has not moved, so nothing has
    /// to wake it when the hold ends.
    var isDrifting: Bool { driftStart != nil }

    /// Whether the row should be drifting: its page is the one showing, the app is
    /// in front, Reduce Motion is off, and the reader has not taken it over.
    func shouldDrift(pageShowing: Bool, appActive: Bool, reduceMotion: Bool) -> Bool {
        pageShowing && appActive && !reduceMotion && !isHandedOver
    }

    /// What the drift answers to at one moment: whether the row should be drifting,
    /// and whether its page is holding it still (`CreatureCarouselView.waitsToDrift`).
    /// Handed over in one piece, so a page letting go and the drift starting with it
    /// are read as the one change they are.
    struct Conditions: Equatable, Sendable {
        let drifts: Bool
        let pageHolds: Bool
    }

    /// Starts or stops the drift as its conditions go from `old` to `new`. A drift
    /// starts with its hold, and one that starts because the page let go with the
    /// shorter `releaseDelay`: the row has been still for as long as the page held it
    /// already. A page that lets go while the row cannot move - the app away - has
    /// nothing to start, so the drift that starts when it can is a resume, and holds.
    mutating func conditionsChanged(from old: Conditions, to new: Conditions, at date: Date) {
        guard new.drifts else {
            stopDrifting(at: date)
            return
        }
        let pageLetGo = old.pageHolds && !new.pageHolds
        startDrifting(at: date, holding: pageLetGo ? Self.releaseDelay : Self.startDelay)
    }

    /// The row's position in cells: how far it has moved left since it appeared.
    func position(at date: Date, pitch: CGFloat) -> Double {
        if let driftStart {
            // Before `driftStart` is the hold, where the row rests.
            return resting + Self.driftRate * max(0, date.timeIntervalSince(driftStart))
        }
        if isHandedOver, let scrollOrigin, let scrollOffset, pitch > 0 {
            return resting + Double((scrollOffset - scrollOrigin) / pitch)
        }
        return resting
    }

    /// Starts the drift, which moves the row once `hold` has passed.
    mutating func startDrifting(at date: Date, holding hold: TimeInterval = Self.startDelay) {
        guard !isHandedOver, driftStart == nil else { return }
        driftStart = date.addingTimeInterval(hold)
    }

    /// Stops the row where it is. A stop inside the hold leaves it where it rested,
    /// and the next start holds again.
    mutating func stopDrifting(at date: Date) {
        guard driftStart != nil else { return }
        // The pitch is not consulted while drifting.
        resting = position(at: date, pitch: 0)
        driftStart = nil
    }

    /// The reader touched the row: it stops where it is, and from here on it goes
    /// where they scroll it.
    mutating func handOver(at date: Date) {
        guard !isHandedOver else { return }
        stopDrifting(at: date)
        isHandedOver = true
        // `nil` when the scroll view has not reported an offset yet, which is the
        // usual case - nothing has scrolled it. The first report then carries the
        // offset it moved from, below.
        scrollOrigin = scrollOffset
    }

    /// The scroll view moved. Before the hand-over nothing the scroll view does
    /// moves the row - its initial centring is layout, not the reader.
    mutating func scrolled(from old: CGFloat, to new: CGFloat) {
        if isHandedOver, scrollOrigin == nil {
            scrollOrigin = old
        }
        scrollOffset = new
    }
}

// MARK: - Colour morphs

/// What a morphing creature draws at one moment: the colouring it is wearing and,
/// while a change is fading in, the colouring it is leaving.
///
/// **The fade is drawn as two sprites at these opacities, never as a transition.**
/// A view leaving through a transition keeps the place it had when it began to
/// leave and stops following its cell's offset. On a row that moves under it, the
/// colouring on its way out stood still while the cell slid on, and the two fish
/// drifted apart by as far as the row travelled during the fade. Worked out from
/// the clock instead, both colourings stay in the cell for the whole fade and move
/// with it.
struct CreatureCarouselMorphFrame: Equatable, Sendable {

    /// The colouring being worn - `nil` is the creature's own.
    let wearing: String?

    /// The change still fading in, if one is. `nil` once a fade has finished, and
    /// at the start: a creature opens in its own colouring rather than fading into
    /// it.
    let fade: Fade?

    struct Fade: Equatable, Sendable {

        /// The colouring being left - `nil` is the creature's own.
        let from: String?

        /// How far the fade has got, from 0 to 1, eased in and out. The colouring
        /// being worn is drawn at this opacity and the one being left at the rest,
        /// as the transition this replaced drew them.
        let progress: Double
    }
}

/// When a morphing creature's cell redraws: at each change of colouring, every
/// frame of the fade that follows, landing exactly on its end - and not at all
/// while the creature holds a colouring, which is most of the time.
///
/// It sets how smoothly a fade plays and nothing else. What a redraw shows is
/// `CreatureCarouselEntry.morphFrame`, worked out from the date.
struct CreatureCarouselMorphSchedule: TimelineSchedule, Sendable {

    /// Step zero of the creature's cycle: the carousel's epoch, less the
    /// creature's lead.
    let origin: Date

    /// How often a fade redraws while it plays.
    static let frameInterval: TimeInterval = 1.0 / 60

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries {
        entries(from: startDate, mode: mode, present: .now)
    }

    /// The entries, skipping every redraw that falls before `present` in one step.
    ///
    /// SwiftUI walks a schedule from the date the timeline started up to now, one
    /// entry at a time, and a fade is sixty entries a second. Walked from the start
    /// a carousel left on screen costs more on every update the longer it has been
    /// up, and a slow device left on the page froze for 22 seconds doing nothing
    /// else (Sentry PIXFIN-C, an App Review VM on 3.3.0). Nothing before `present`
    /// is ever drawn, since a redraw shows what the date says rather than what the
    /// redraws before it drew, so the walk goes straight from the first entry to
    /// `present` and steps on from there.
    func entries(from startDate: Date, mode: TimelineScheduleMode, present: Date) -> Entries {
        Entries(schedule: self, mode: mode, upcoming: startDate, present: present)
    }

    /// The redraw after `date`, always strictly later: a repeated date would stall
    /// the timeline on it.
    func redraw(after date: Date, mode: TimelineScheduleMode) -> Date {
        let interval = CreatureCarouselRoster.morphInterval
        let fade = CreatureCarouselRoster.morphFade
        let (step, _) = CreatureCarouselRoster.cycle(at: date.timeIntervalSince(origin))
        let fadeEnd = origin.addingTimeInterval(Double(step) * interval + fade)
        // Holding a colouring - past this step's fade, or in step zero, the
        // creature's opening colouring, which has nothing to fade from - so there
        // is nothing to draw until the next change. A dimmed, always-on screen
        // draws no fade, and waits for that change to settle instead.
        guard step > 0, fadeEnd.timeIntervalSince(date) > CreatureCarouselRoster.morphTolerance else {
            let nextChange = Double(step + 1) * interval
            return origin.addingTimeInterval(mode == .normal ? nextChange : nextChange + fade)
        }
        guard mode == .normal else { return fadeEnd }
        return min(date.addingTimeInterval(Self.frameInterval), fadeEnd)
    }

    struct Entries: Sequence, IteratorProtocol, Sendable {

        let schedule: CreatureCarouselMorphSchedule
        let mode: TimelineScheduleMode
        var upcoming: Date

        /// When the entries were asked for. A redraw that would land before it is
        /// replaced by `present` itself, which is still strictly later than the
        /// entry before it.
        let present: Date

        mutating func next() -> Date? {
            let date = upcoming
            let redraw = schedule.redraw(after: date, mode: mode)
            upcoming = redraw < present ? present : redraw
            return date
        }
    }
}

// MARK: - Carousel

/// The carousel itself: a strip of recycled cells, positioned by
/// `CreatureCarouselMotion`, under an invisible scroll view that is only there to
/// be touched.
///
/// **The scroll view scrolls nothing visible, on purpose.** It is the touch and
/// momentum engine - native tracking, native deceleration, and native arbitration
/// with whatever scrolls around it, so a swipe that starts on the row scrolls the
/// row and one that starts anywhere else goes to the page - the tour page's own
/// scroll view, where it has one - while the row is drawn beside it from the
/// offset it reports. That is what lets the drift and the reader share one row
/// without the drift ever having to move a scroll view programmatically, and what
/// makes the loop endless: the content is empty, and the creature in a cell is its
/// index modulo the roster.
///
/// **It drifts until the reader touches it, and never again after.** A touch is
/// the scroll view starting to track or scroll, or a tap. The drift also pauses -
/// and picks up where it stopped - while the page is not the one showing or the
/// app is not active, so it is never spending frames on a row nobody can see.
/// Every start, a resume included, holds the row still for four seconds before it
/// moves (`CreatureCarouselMotion.startDelay`). A page can hold it still for as long
/// as it needs first (`waitsToDrift`) - the tour's companion page does while its words
/// type in - and the row moves off a second after the page lets go
/// (`CreatureCarouselMotion.releaseDelay`).
///
/// **Reduce Motion stops the drift and keeps everything else.** A row of tanks
/// sliding across the screen is coherent, full-width optical flow, which is what
/// the setting exists to remove; the row still scrolls by hand, the creatures
/// still change colour (a cross-fade, not motion), and each tank's own water goes
/// to its calm Reduce Motion floor. The chosen creature's lift goes with the
/// drift; its ring and check stay.
///
/// **A tap on a tank chooses its creature.** The reader is picking who they will
/// walk with, before they have seen a price, and the purchase carries that pick into
/// the tank it starts. A tap anywhere on the row still stops the drift, as it always
/// did; a tap on a tank also chooses, and a tap in the gap between two tanks only
/// stops it. What a choice means is the page's business: this reports it and draws
/// the ring on whichever creature the page says is chosen.
public struct CreatureCarouselView: View {

    /// The height of the screen the carousel's page fills. A cell is a third of
    /// it, square; the row takes whatever width its page gives it.
    let screenHeight: CGFloat
    let reduceMotion: Bool
    /// Whether the carousel's page is the one showing.
    let isActive: Bool
    /// Whether the page is holding the row still while it shows something first: the
    /// tour's companion page, while its words type in. The row rests while it holds,
    /// and moves off a second after it lets go rather than after its full hold
    /// (`CreatureCarouselMotion.releaseDelay`).
    let waitsToDrift: Bool
    /// The creature the reader has chosen, whose tank wears the ring - `nil`
    /// until they choose one.
    let chosenSpeciesID: Species.ID?
    /// The row's identifier for UI tests, the page's own: each page that draws the
    /// row names it, so the tour's and the paywall's are never one id.
    let accessibilityID: String
    /// A tank was tapped, or activated under VoiceOver, choosing its creature.
    let onChoose: @MainActor (Species) -> Void
    private let entryIndices: [Int]

    @Environment(\.scenePhase) private var scenePhase
    /// What a cell's side is rounded to - see `CreatureCarouselGeometry.side`.
    @Environment(\.displayScale) private var displayScale
    @State private var motion = CreatureCarouselMotion()
    /// The clock the colour morphs run on. Per carousel rather than per process,
    /// so every presentation - and every snapshot - opens on the creatures' own
    /// colourings.
    @State private var morphEpoch = Date.now
    /// The creature VoiceOver is on, as an index into the loop. A sighted reader's
    /// row drifts and scrolls under a finger; VoiceOver walks the loop one
    /// creature at a time instead, so it keeps a place of its own.
    @State private var accessibilityIndex: Int

    /// The space a tap is read in: the row itself, whose leading edge is where
    /// cell positions are measured from.
    private static let coordinateSpace = "CreatureCarouselView"

    /// A row that opens with a creature already chosen - a reader coming back to
    /// the tour's companion page - puts VoiceOver on that creature rather than at
    /// the start of the loop, so the choice is the first thing it reads.
    public init(
        screenHeight: CGFloat,
        reduceMotion: Bool,
        isActive: Bool,
        waitsToDrift: Bool = false,
        chosenSpeciesID: Species.ID? = nil,
        order: CreatureCarouselRoster.Order = .standard,
        accessibilityID: String,
        onChoose: @escaping @MainActor (Species) -> Void = { _ in }
    ) {
        self.screenHeight = screenHeight
        self.reduceMotion = reduceMotion
        self.isActive = isActive
        self.waitsToDrift = waitsToDrift
        self.chosenSpeciesID = chosenSpeciesID
        self.accessibilityID = accessibilityID
        self.onChoose = onChoose
        entryIndices = order.entryIndices
        let chosenPosition = chosenSpeciesID.flatMap { CreatureCarouselRoster.position(of: $0, order: order) }
        _accessibilityIndex = State(initialValue: chosenPosition.map { $0 - 1 } ?? 0)
    }

    /// What the drift answers to: whether the row should be drifting - its page
    /// showing and holding it no longer, the app in front, Reduce Motion off, the
    /// reader not in charge of it - and whether the page is holding it.
    private var driftConditions: CreatureCarouselMotion.Conditions {
        CreatureCarouselMotion.Conditions(
            drifts: !waitsToDrift
                && motion.shouldDrift(pageShowing: isActive, appActive: scenePhase == .active, reduceMotion: reduceMotion),
            pageHolds: waitsToDrift
        )
    }

    /// The creature VoiceOver is on, or `nil` for an empty loop, which the
    /// catalog tests fail on first.
    private var accessibilityEntry: CreatureCarouselEntry? {
        guard !entryIndices.isEmpty else { return nil }
        let position = CreatureCarouselRoster.wrap(accessibilityIndex, entryIndices.count)
        return CreatureCarouselRoster.entries[entryIndices[position]]
    }

    /// Whether the creature VoiceOver is on is the one chosen, so it reads as
    /// selected.
    private var accessibilityEntryIsChosen: Bool {
        guard let entry = accessibilityEntry, let chosenSpeciesID else { return false }
        return entry.species.id == chosenSpeciesID
    }

    public var body: some View {
        let side = CreatureCarouselGeometry.side(forScreenHeight: screenHeight, displayScale: displayScale)
        GeometryReader { proxy in
            let geometry = CreatureCarouselGeometry(width: proxy.size.width, side: side)
            ZStack {
                TimelineView(.animation(paused: !motion.isDrifting)) { context in
                    strip(geometry, position: motion.position(at: context.date, pitch: geometry.pitch))
                }

                scrollEngine(geometry)
            }
            .coordinateSpace(.named(Self.coordinateSpace))
        }
        .frame(height: side)
        // **One adjustable element, now that the tanks are choices.** It was
        // hidden from VoiceOver while it was only a picture, and a control only a
        // sighted reader can use is not one to add. The drifting row is no place
        // for VoiceOver's cursor, so the loop is read out one creature at a time
        // instead: swipe up or down to move through it, double-tap to choose.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("CreatureCarousel.Accessibility.Label", bundle: .module))
        .accessibilityValue(accessibilityEntry?.species.displayNameText ?? Text(verbatim: ""))
        .accessibilityHint(Text("CreatureCarousel.Accessibility.Hint", bundle: .module))
        .accessibilityAddTraits(accessibilityEntryIsChosen ? .isSelected : [])
        .accessibilityAdjustableAction { direction in
            let count = entryIndices.count
            switch direction {
            case .increment: accessibilityIndex = CreatureCarouselRoster.wrap(accessibilityIndex + 1, count)
            case .decrement: accessibilityIndex = CreatureCarouselRoster.wrap(accessibilityIndex - 1, count)
            @unknown default: break
            }
        }
        .accessibilityAction {
            guard let entry = accessibilityEntry else { return }
            onChoose(entry.species)
        }
        .accessibilityIdentifier(accessibilityID)
        .onChange(of: driftConditions, initial: true) { old, new in
            motion.conditionsChanged(from: old, to: new, at: .now)
        }
    }

    private func strip(_ geometry: CreatureCarouselGeometry, position: Double) -> some View {
        ZStack(alignment: .topLeading) {
            if !entryIndices.isEmpty {
                // Identified by slot, not by creature: see `poolSize`. A slot's
                // cell keeps its particle scene and is handed a new creature and
                // new water when its old one leaves the row.
                ForEach(0..<geometry.poolSize, id: \.self) { slot in
                    let index = geometry.index(slot: slot, position: position)
                    let entryIndex = entryIndices[CreatureCarouselRoster.wrap(index, entryIndices.count)]
                    CreatureCarouselCell(
                        entryIndex: entryIndex,
                        side: geometry.side,
                        reduceMotion: reduceMotion,
                        morphEpoch: morphEpoch,
                        isChosen: CreatureCarouselRoster.entries[entryIndex].species.id == chosenSpeciesID
                    )
                    .offset(x: geometry.x(of: index, position: position))
                }
            }
        }
        .frame(width: geometry.width, height: geometry.side, alignment: .topLeading)
        // Load-bearing, not tidiness: the spare cell past the trailing edge sits
        // over whatever is drawn beside the row - while the paywall or the tour
        // moves between pages, the page pushing in beside this one, and nothing
        // clips the pages.
        .clipped()
    }

    /// Chooses the creature whose tank is under `x`, read against where the row is
    /// now. Called after `handOver` has stopped the drift, so the tank chosen is
    /// the one the finger landed on rather than one that drifted there a frame
    /// later. A tap in the gap between two tanks chooses nothing.
    private func chooseTank(atX x: CGFloat, geometry: CreatureCarouselGeometry) {
        guard !entryIndices.isEmpty,
              let index = geometry.index(atX: x, position: motion.position(at: .now, pitch: geometry.pitch))
        else { return }
        let position = CreatureCarouselRoster.wrap(index, entryIndices.count)
        // VoiceOver, if it is turned on later, picks up at the creature last
        // chosen rather than back at the start of the loop.
        accessibilityIndex = position
        onChoose(CreatureCarouselRoster.entries[entryIndices[position]].species)
    }

    private func scrollEngine(_ geometry: CreatureCarouselGeometry) -> some View {
        ScrollView(.horizontal) {
            Color.clear
                .frame(width: CreatureCarouselRoster.scrollExtent, height: geometry.side)
                .contentShape(Rectangle())
                // A tap that never becomes a scroll is still a touch - and on a
                // tank, a choice. Read in the row's own space, since the content
                // this sits on is two million points wide and says nothing about
                // which tank is under the finger.
                .onTapGesture(coordinateSpace: .named(Self.coordinateSpace)) { location in
                    motion.handOver(at: .now)
                    chooseTank(atX: location.x, geometry: geometry)
                }
        }
        .scrollIndicators(.hidden)
        // Room to scroll both ways from the start.
        .defaultScrollAnchor(.center, for: .initialOffset)
        .onScrollPhaseChange { _, phase in
            if phase == .tracking || phase == .interacting {
                motion.handOver(at: .now)
            }
        }
        .onScrollGeometryChange(for: CGFloat.self) { scroll in
            scroll.contentOffset.x
        } action: { old, new in
            motion.scrolled(from: old, to: new)
        }
    }
}

// MARK: - Cell

/// One tank: the creature's journey water with its particles, and the creature
/// at its adult stage.
///
/// Its inputs are plain values - an index into the roster rather than the entry -
/// so a frame of drift that only moves the cell leaves it equal to the last one,
/// and SwiftUI skips its body.
struct CreatureCarouselCell: View {

    let entryIndex: Int
    let side: CGFloat
    let reduceMotion: Bool
    let morphEpoch: Date
    /// The reader chose this creature: the tank wears the accent ring and a check,
    /// and the creature lifts.
    var isChosen: Bool = false

    var body: some View {
        let entry = CreatureCarouselRoster.entries[entryIndex]
        let cornerRadius = side * CreatureCarouselRoster.cornerRadiusFraction
        ZStack {
            TankBackgroundView(
                palette: entry.palette,
                hueShiftDegrees: entry.hueShiftDegrees,
                particle: entry.particle,
                lightRays: entry.lightRays,
                reduceMotion: reduceMotion
            )

            creature(entry)
                .padding(side * CreatureCarouselRoster.creatureInsetFraction)
                // The creature answering the tap: a small lift on a spring, and down
                // again when another is chosen. Scoped to `isChosen`, so the row's
                // own movement is never animated by it. Gone under Reduce Motion,
                // where the ring and the check alone say which one it is.
                .scaleEffect(isChosen && !reduceMotion ? CreatureCarouselRoster.chosenLift : 1)
                .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.5), value: isChosen)
        }
        .frame(width: side, height: side)
        .overlay(alignment: .top) {
            CreatureCarouselNamePlaque(species: entry.species)
                .padding(side * CreatureCarouselRoster.plaqueInsetFraction)
        }
        .overlay(alignment: .bottomTrailing) {
            CreatureCarouselChosenBadge(size: side * CreatureCarouselRoster.chosenBadgeFraction)
                .padding(side * CreatureCarouselRoster.chosenBadgeInsetFraction)
                .scaleEffect(isChosen ? 1 : 0.5)
                .opacity(isChosen ? 1 : 0)
                .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.6), value: isChosen)
        }
        .overlay {
            CreatureCarouselChosenRing(
                cornerRadius: cornerRadius,
                width: max(CreatureCarouselRoster.chosenRingMinimumWidth, side * CreatureCarouselRoster.chosenRingFraction)
            )
            .opacity(isChosen ? 1 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isChosen)
        }
        // The tank's own water decides the plaque's ink, as a tank's water decides
        // the ink of any chrome over it.
        .sceneOverlayBackdrop(journeyID: entry.journeyID)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    @ViewBuilder
    private func creature(_ entry: CreatureCarouselEntry) -> some View {
        if entry.morphs.count > 1 {
            // The goldfish, the betta and the guppy: their colour morphs, one every
            // three seconds, cross-faded. A morph's adult sprite shares the
            // canonical's exact size, so only the colour changes.
            //
            // Two sprites at opacities worked out from the clock rather than a
            // transition, so the colouring on its way out moves with the cell too -
            // see `CreatureCarouselMorphFrame`. The schedule is shifted by the
            // creature's lead so its redraws land on its own changes.
            TimelineView(
                CreatureCarouselMorphSchedule(origin: morphEpoch.addingTimeInterval(-entry.morphLead))
            ) { context in
                let morph = entry.morphFrame(elapsed: context.date.timeIntervalSince(morphEpoch))
                ZStack {
                    if let fade = morph.fade {
                        CreatureCarouselSprite(species: entry.species, variant: fade.from, reduceMotion: reduceMotion)
                            .opacity(1 - fade.progress)
                    }
                    CreatureCarouselSprite(species: entry.species, variant: morph.wearing, reduceMotion: reduceMotion)
                        .opacity(morph.fade?.progress ?? 1)
                }
            }
            // A slot handed a different creature starts that creature's schedule
            // afresh rather than carrying on with the last one's.
            .id(entry.species.id)
        } else {
            CreatureCarouselSprite(species: entry.species, variant: nil, reduceMotion: reduceMotion)
        }
    }
}

/// The chosen tank's ring: an accent stroke at the tank's edge with a thin white
/// line inside it.
///
/// Two strokes because the tanks' water runs from near-white snow to the blue of
/// the reef and the near-black of the deep: the accent alone disappears on the blue
/// tanks and white alone on the pale ones, and together one of them always shows.
/// Drawn inside the tank's rounded clip, so it follows the corners exactly.
private struct CreatureCarouselChosenRing: View {

    let cornerRadius: CGFloat
    let width: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.accentColor, lineWidth: width)
            RoundedRectangle(cornerRadius: max(0, cornerRadius - width), style: .continuous)
                .strokeBorder(Color.white.opacity(0.9), lineWidth: width / 2)
                .padding(width)
        }
        .allowsHitTesting(false)
    }
}

/// The chosen tank's check: a white tick on an accent disc in the tank's corner,
/// the badge iOS itself puts on a picked photo. It carries the choice on its own
/// shape as well as the ring's colour.
private struct CreatureCarouselChosenBadge: View {

    let size: CGFloat

    var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .resizable()
            .scaledToFit()
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, Color.accentColor)
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
            .allowsHitTesting(false)
    }
}

/// The species' common name on a small glass plaque at the top of its tank, like
/// the label on a tank in a public aquarium.
///
/// Half the roster cannot be named from its picture, and for several creatures the
/// name is the draw: the blobfish is drawn as the living animal, not the melted one
/// in the famous photograph, and the sea pig is a pink barrel on legs until it is
/// called a sea pig.
///
/// - **Common name only.** Never the scientific name, which is too much to read in a
///   moving row, and never a colour morph's, which would change every three seconds
///   on the fish that cycle and pull the eye off the headline.
/// - **At the top of the tank, not the foot.** The ink for text over water
///   (`sceneOverlayForegroundStyle`) is decided by how bright the top of each
///   journey's gradient is, which is where this sits - the foot is where the water
///   is darkest. And on the paywall's carousel page the foot is directly over the
///   headline.
/// - **Caption-sized, and held to the default text size,** as onboarding holds its
///   pitch pictures: it is part of the picture, in a tank of fixed size.
private struct CreatureCarouselNamePlaque: View {

    let species: Species

    var body: some View {
        species.displayNameText
            .font(.footnote.weight(.semibold))
            .sceneOverlayForegroundStyle()
            .lineLimit(1)
            // Room for the longest name, German "Pfauen-Fangschreckenkrebs", in an
            // SE's smaller tank: it gives a little rather than truncating.
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .glassSurface(in: Capsule())
            .dynamicTypeSize(...DynamicTypeSize.large)
    }
}

/// The creature's adult-stage sprite - the one the tank draws once a run is
/// complete - in one of its colourings. Falls back to the species' symbol where
/// the art has not shipped, like every other sprite in the app.
///
/// **The electric eel carries its crackle here as it does in the tank.** The same
/// rule decides who gets one (`ElectricAura.emits(species:)`), the same spark
/// (`ParticleEmitterFactory.makeElectricSpark`), and the same field around the
/// sprite as drawn (`ElectricAura.field(around:)`), so it cannot drift from the
/// tank's. The field is wider than the cell - the eel is a long animal, and the
/// reach is a fraction of its length - so the cell's rounded edge cuts it, the way
/// a tank's glass cuts everything else in the water.
///
/// Internal rather than private because the carousel's cells are not its only tanks:
/// `CreatureCarouselTank` draws one creature's alone.
struct CreatureCarouselSprite: View {

    let species: Species
    let variant: String?
    let reduceMotion: Bool

    @Environment(\.displayScale) private var displayScale
    /// The snapshot seam for the Metal particle layers, which the crackle is one of.
    @Environment(\.pixfinTankParticlesEnabled) private var particlesEnabled

    var body: some View {
        if let adult = species.growthStages.last,
           let art = species.uiImage(.stage(adult), variant: variant) {
            Image(uiImage: art)
                .resizable()
                .scaledToFit()
                // On the fitted image and before the cap below, so the field is
                // framed around the pixels on screen rather than the box they sit
                // in. An overlay is not clipped by what it decorates; the cell is.
                .overlay {
                    if particlesEnabled, ElectricAura.emits(species: species) {
                        GeometryReader { proxy in
                            let field = ElectricAura.field(around: proxy.size)
                            CreatureCarouselElectricAura(reduceMotion: reduceMotion)
                                .frame(width: field.dx, height: field.dy)
                                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                        }
                    }
                }
                // Never wider than the sprite has pixels for, the rule every other
                // large sprite in the app keeps (`CreatureHeroArt`). After
                // `scaledToFit` so it narrows the box the fit is made in. No adult
                // sprite reaches it at today's sizes; it is there so a taller
                // screen's bigger cells never stretch one.
                .frame(maxWidth: CreatureArtSizing.naturalWidth(of: art, displayScale: displayScale) ?? .infinity)
        } else {
            Image(systemName: species.symbolPlaceholder)
                .resizable()
                .scaledToFit()
                .foregroundStyle(.white.opacity(0.85))
        }
    }
}

/// The eel's crackle for a carousel cell: sparks across whatever box it is given,
/// which the sprite sizes to its field.
///
/// A scene of its own rather than part of the cell's water, because the crackle
/// belongs to the animal and not to the journey - the tank keeps the two apart for
/// the same reason. Transparent, and drawn over the creature, so a spark crosses the
/// body rather than hiding behind it.
private struct CreatureCarouselElectricAura: View {

    let reduceMotion: Bool

    /// Held across redraws so the SpriteKit world is not rebuilt on every SwiftUI
    /// update, as `TankParticleLayer` holds its scene.
    @State private var scene = CreatureCarouselElectricAuraScene()

    var body: some View {
        SpriteView(
            scene: scene,
            preferredFramesPerSecond: 60,
            // `.allowsTransparency` has to be here at init: set later, the view
            // renders opaque.
            options: [.shouldCullNonVisibleNodes, .allowsTransparency]
        )
        .onAppear { scene.reduceMotion = reduceMotion }
        .onChange(of: reduceMotion) { _, calm in scene.reduceMotion = calm }
        .allowsHitTesting(false)
    }
}

/// A single spark emitter filling the scene. Rebuilt only when Reduce Motion swaps
/// the ordinary crackle for the calm one; re-sized to the view every tick, as the
/// water's particle scene is, because a `SpriteView` does not reliably carry its
/// bounds into the scene.
private final class CreatureCarouselElectricAuraScene: SKScene {

    var reduceMotion = false

    private var spark: SKEmitterNode?
    private var sparkIsCalm: Bool?

    override func didMove(to view: SKView) {
        size = view.bounds.size
        scaleMode = .resizeFill
        // Centred, so a position range equal to the scene's size spawns sparks
        // edge to edge.
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        backgroundColor = .clear
    }

    override func update(_ currentTime: TimeInterval) {
        if let view, size != view.bounds.size {
            size = view.bounds.size
        }
        if spark == nil || sparkIsCalm != reduceMotion {
            spark?.removeFromParent()
            let emitter = ParticleEmitterFactory.makeElectricSpark(reduceMotion: reduceMotion)
            // Scene space, as in the tank: a spark stays where it was shed.
            emitter.targetNode = self
            addChild(emitter)
            spark = emitter
            sparkIsCalm = reduceMotion
        }
        spark?.particlePositionRange = CGVector(dx: size.width, dy: size.height)
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Carousel · drifting") {
    GeometryReader { proxy in
        CreatureCarouselView(
            screenHeight: proxy.size.height,
            reduceMotion: false,
            isActive: true,
            accessibilityID: "creature-carousel.preview"
        )
        .frame(maxHeight: .infinity)
    }
    .ignoresSafeArea()
}

#Preview("Carousel · Reduce Motion") {
    GeometryReader { proxy in
        CreatureCarouselView(
            screenHeight: proxy.size.height,
            reduceMotion: true,
            isActive: true,
            accessibilityID: "creature-carousel.preview"
        )
        .frame(maxHeight: .infinity)
    }
    .ignoresSafeArea()
    .preferredColorScheme(.dark)
}

#Preview("Carousel · a creature chosen") {
    @Previewable @State var chosen: Species.ID? = "jellyfish"
    GeometryReader { proxy in
        CreatureCarouselView(
            screenHeight: proxy.size.height,
            reduceMotion: false,
            isActive: true,
            chosenSpeciesID: chosen,
            accessibilityID: "creature-carousel.preview",
            onChoose: { chosen = $0.id }
        )
        .frame(maxHeight: .infinity)
    }
    .ignoresSafeArea()
}
#endif
