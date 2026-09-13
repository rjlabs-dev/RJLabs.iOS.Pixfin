import AppDependencies
import CreatureSimulation
import GlanceShowcase
import Models
import SharedUI
import SwiftUI
import WidgetKit
import Widgets

// MARK: - What each pitch page draws

/// The picture above a pitch page's headline.
///
/// **A picture, because the pitch pages are glanced at rather than read.** Across the
/// first real installs the median person spent about a second on each of the three,
/// and three in four were through all of them within six seconds of opening the app -
/// far less time than the copy under them takes to read. So for most people the
/// picture is the one part of a page that registers, and the glyphs it replaced (a
/// water drop, a phone outline, a bookshelf) meant nobody saw a creature before the
/// paywall.
///
/// **The creatures are alive.** They float on the tank's own swim and answer a tap and
/// a double tap with the tank's own reactions, through `CreatureShowcaseView`, which
/// shares that code with the tank rather than imitating it. There is no frame behind
/// them: they swim in the page's water, the way they swim in the tank's.
///
/// **One idea per page, whatever the creature count.** The growth page draws two
/// creatures and the roster page four, but each says a single thing: a creature
/// grows, and there are real species worth raising.
///
/// The two permission pages keep their glyphs: their button is the whole job.
enum OnboardingPitchArt: Hashable, Sendable {
    /// Page one: one creature at its first growth stage and at its last.
    case growth
    /// Page two: the real home-screen widget, and a watch under the copy.
    case widget
    /// Page three: a lineup of paywalled creatures.
    case roster
}

extension OnboardingPitchArt {

    /// The geometry the pitch pictures share, named once so the view and its tests
    /// read the same numbers.
    enum Metrics {

        /// A medium widget's canvas on a large phone. The widget page draws the real
        /// medium family, so it takes these proportions exactly, and the growth page
        /// shares them.
        static let widgetCanvas = CGSize(width: 364, height: 170)

        /// The roster page's canvas: the same width, and taller, because four creatures
        /// in a medium widget's height would each be too small to read as an animal.
        ///
        /// **Taller again for the eel under the other three.** Its spark field reaches
        /// past its body on every side, and the copy starts `pageSpacing` below the
        /// canvas, so the canvas holds the part of the field under the eel rather than
        /// letting it crackle over the headline. It was 226 pt tall while the eel swam
        /// along the top, where its field spent the empty water above the picture.
        static let rosterCanvas = CGSize(width: 364, height: 284)

        /// The space a pitch page leaves between the parts of its stack. The gap a
        /// picture has to respect is the one under it: whatever its scene draws past the
        /// bottom of its canvas runs through this before it reaches the headline.
        static let pageSpacing: CGFloat = 24

        /// Clearance from the screen edges: the forward button's own margin, so the
        /// picture and the button line up.
        static let horizontalMargin: CGFloat = 24

        /// Roughly a home-screen widget's radius.
        static let widgetCornerRadius: CGFloat = 24

        /// Room around the creatures' canvas that their scene draws into but the page
        /// does not lay out. A dart travels 80 pt, a plume rises well above its
        /// creature, and the roster page's eel sheds sparks well past its body, and a
        /// `SpriteView` clips to its own bounds, so the scene is this much bigger than
        /// the space it takes. The top is the tallest because bubbles rise, into the
        /// empty water above the picture, which the page's spacer holds anyway. The
        /// bottom is short because the copy sits right under the picture: it holds a
        /// creature's idle swim and the few points of the eel's sparks that run past the
        /// roster canvas, which that canvas keeps within `pageSpacing`.
        static let motionRoom = EdgeInsets(top: 150, leading: 96, bottom: 44, trailing: 96)

        /// The smallest the watch's glance is drawn, as a share of the size it was
        /// authored at. At a third the creature, its name and both rings are still
        /// distinct, even at 2x on an SE-sized phone. Below it the caption blurs first
        /// and the rings follow, so the page leaves the watch out.
        ///
        /// **It was half**, which kept the watch off pages with a plainly empty band
        /// where it belonged: the Settings replay on a 5.4-inch phone, and an SE's
        /// first launch.
        static let watchMinimumGlanceScale: CGFloat = 1.0 / 3.0

        /// The shortest the watch is drawn, strap included: about 121 pt.
        @MainActor
        static var watchMinimumHeight: CGFloat {
            WatchGlanceMockup.unmagnifiedHeight * watchMinimumGlanceScale
        }

        /// The tallest: the height at which its glance is drawn at exactly the size it
        /// was authored at, about 362 pt. Any taller and the glance is resampled up
        /// and arrives soft. The App Store frame accepts that, because a watch filling
        /// the screen is its whole subject; under a page's copy, even on an iPad with
        /// water to spare, a bigger watch would only be a softer one.
        @MainActor
        static var watchMaximumHeight: CGFloat {
            WatchGlanceMockup.unmagnifiedHeight
        }
    }

    /// Whether the page puts a watch under its copy as well as a picture above it.
    ///
    /// Only the widget page does. The watch shows the widget's tank, as the App Store
    /// frame's does, so the page shows the same creature on the home screen and the
    /// wrist. It goes under the copy because the empty water there is the only room
    /// the page has, and a page that cannot spare enough of it leaves the watch out.
    var showsWatch: Bool {
        self == .widget
    }

    /// The canvas this picture lays out at on a page `available` points wide: its
    /// nominal size, narrowed on a smaller phone so the margins survive, always at its
    /// proportions.
    ///
    /// An unspecified or unbounded width is SwiftUI asking for an ideal size, and gets
    /// the nominal canvas. A width too narrow for the margins collapses to nothing
    /// rather than going negative.
    func canvasSize(forAvailableWidth available: CGFloat?) -> CGSize {
        let nominal = self == .roster ? Metrics.rosterCanvas : Metrics.widgetCanvas
        let width: CGFloat
        if let available, available.isFinite {
            width = min(nominal.width, max(0, available - 2 * Metrics.horizontalMargin))
        } else {
            width = nominal.width
        }
        return CGSize(width: width, height: width * nominal.height / nominal.width)
    }

    /// The coordinate space a pitch page lays itself out in. Its origin is the top of
    /// the page, under the status bar, which is what a creature picture centres its
    /// creatures against.
    static let pageCoordinateSpace = "OnboardingPitchPage"

    /// How far a creature picture is drawn from where the page lays it out, so its
    /// creatures sit centred in the water between the top of the page and the top of
    /// the copy under them. Negative is up.
    ///
    /// **Only the drawing moves.** The canvas keeps its place in the page's stack, so
    /// the copy stays exactly where the stack puts it, and the picture floats up into
    /// the water the stack's top spacer holds.
    ///
    /// **Centred on the creatures, not on the canvas.** A canvas is rarely filled
    /// evenly: the roster page's holds the eel's room for its sparks under the animals,
    /// so a centred canvas would leave its creatures visibly high.
    ///
    /// **Never down.** The page lays the picture out directly on the copy, so a picture
    /// drawn lower would reach into it, and on the roster page the eel's sparks would.
    /// A page with too little water to centre in, on a small phone or under copy that
    /// runs long, keeps its picture where it is laid out.
    ///
    /// - Parameters:
    ///   - canvasFrame: The picture's laid-out frame, in `pageCoordinateSpace`.
    ///   - creatureBounds: Where its creatures rest, in the canvas's own coordinates.
    static func creatureLift(canvasFrame: CGRect, creatureBounds: CGRect) -> CGFloat {
        guard !creatureBounds.isNull, creatureBounds.height > 0 else { return 0 }
        let copyTop = canvasFrame.maxY + Metrics.pageSpacing
        let centredTop = (copyTop - creatureBounds.height) / 2
        return min(0, centredTop - (canvasFrame.minY + creatureBounds.minY))
    }
}

// MARK: - Which creatures

/// The creatures the pitch pages draw, where each one floats, and the tank on the
/// widget page's tile.
///
/// Frames are unit rects of each picture's canvas, origin top-left.
enum OnboardingShowcase {

    private static let catalog = BundledSpeciesRepository()

    // MARK: Growth page

    /// The growth page's creature. The betta, because a see-through larva still on its
    /// yolk sac becoming a blue and red adult is the change that reads fastest, and
    /// because it is the creature real users pick most often.
    static let growthSpeciesID = "betta"

    /// Where the two stages float. **The same width**, which is the tank's own rule:
    /// every growth stage draws at one longest edge and the creature changes form,
    /// never size. Both sprites are wider than they are tall, so equal widths are what
    /// aspect-fit gives them, and the arrow between them sits in the gap.
    static let hatchlingFrame = CGRect(x: 0.00, y: 0.20, width: 0.42, height: 0.60)
    static let adultFrame = CGRect(x: 0.58, y: 0.00, width: 0.42, height: 1.00)

    static var growthSpecies: Species? { catalog.species(id: growthSpeciesID) }

    @MainActor
    static let growthCreatures: [CreatureShowcaseView.Creature] = {
        guard
            let species = catalog.species(id: growthSpeciesID),
            let first = species.growthStages.first,
            let last = species.growthStages.last
        else { return [] }
        return [
            CreatureShowcaseView.Creature(species: species, stage: first, frame: hatchlingFrame),
            CreatureShowcaseView.Creature(species: species, stage: last, frame: adultFrame),
        ]
    }()

    // MARK: Widget page

    /// The widget page's creature: a paywalled one, and the most recognisable fish the
    /// catalog has, which is what a widget glanced at on a home screen needs to be.
    static let widgetSpeciesID = "clownfish"

    static var widgetSpecies: Species? { catalog.species(id: widgetSpeciesID) }

    /// The tank on the widget page, which its tile and its watch both show: four days
    /// in, at the pace the budgets are tuned for.
    enum WidgetTank {
        /// The budgets of a first tank.
        static let tankOrdinal = 1
        /// Three days ago, so the tile reads Day 4.
        static let startedDaysAgo = 3
        /// Twelve of a first tank's fifteen logs, three a day: far enough along that a
        /// five-stage creature is a sub-adult rather than a larva, and short of full so
        /// the tile shows a creature that is still growing.
        static let waterLogCount = 12
        /// 28,000 of a first tank's 40,000 steps, 7,000 a day.
        static let lifetimeSteps = 28_000
        static let todayWaterCount = 3
        static let daysActive = 4
    }

    /// The widget page's snapshot, drawn by the tile and by the watch under the copy,
    /// so the home screen and the wrist show one creature.
    ///
    /// **Left unnamed.** An unnamed creature's tile and glance both draw its species'
    /// localized name, which follows the page's language, where any name written here
    /// would be the same English word in all nine.
    static func widgetSnapshot(now: Date) -> WatchTankSnapshot {
        guard let species = widgetSpecies else { return .empty }
        let journey = BundledJourneyRepository().defaultJourney(for: species.theme)
        let startedAt = Calendar.current
            .date(byAdding: .day, value: -WidgetTank.startedDaysAgo, to: now) ?? now
        let tank = Tank(
            startedAt: startedAt,
            tankStartStepsSnapshot: 0,
            tankOrdinal: WidgetTank.tankOrdinal,
            companionSpecies: species,
            journeyID: journey.id,
            waterSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar
        )
        return .make(
            tank: tank,
            currentLifetimeSteps: WidgetTank.lifetimeSteps,
            tankWaterLogCount: WidgetTank.waterLogCount,
            todayWaterCount: WidgetTank.todayWaterCount,
            creaturesRaised: 0,
            daysActive: WidgetTank.daysActive,
            now: now
        )
    }

    // MARK: Roster page

    /// The roster page's lineup: paywalled creatures, each an adult - three along the
    /// top, and an electric eel crackling beneath them.
    ///
    /// **Picked to be as different from each other as the catalog allows.** Four body
    /// plans - a cephalopod, an upright fish, a cnidarian and a long knifefish - from
    /// three themes, and four of the tank's motion archetypes, so the page shows the swim
    /// at its most varied: the octopus undulates, the seahorse hovers, the jellyfish
    /// bell-pulses and the eel swims like a fish. The octopus was also among the
    /// creatures real users reached for most on the gallery's locked biomes.
    ///
    /// **The eel takes the bottom row on its own, for its sparks.** It carries the tank's
    /// electric crackle, a field reaching four tenths of its length past it on every
    /// side, so beside the others that field would land on them. Its row sits low
    /// enough for the field to clear the three above, and high enough for it to end
    /// before the copy under the picture, idle bob and drifting sparks included, which
    /// is what `Metrics.rosterCanvas` is sized for. It is also the one creature thin
    /// enough to need the width: its sprite is nearly seven times as long as it is tall.
    ///
    /// The seahorse, the narrowest of the three above, stands between the two widest.
    static let lineup: [(speciesID: String, frame: CGRect)] = [
        ("octopus", CGRect(x: 0.00, y: 0.00, width: 0.38, height: 0.39)),
        ("seahorse", CGRect(x: 0.42, y: 0.00, width: 0.16, height: 0.39)),
        ("jellyfish", CGRect(x: 0.62, y: 0.00, width: 0.38, height: 0.39)),
        ("electric-eel", CGRect(x: 0.24, y: 0.65, width: 0.52, height: 0.15)),
    ]

    @MainActor
    static let lineupCreatures: [CreatureShowcaseView.Creature] = lineup.compactMap { entry in
        guard
            let species = catalog.species(id: entry.speciesID),
            let adult = species.growthStages.last
        else { return nil }
        return CreatureShowcaseView.Creature(species: species, stage: adult, frame: entry.frame)
    }
}

// MARK: - Views

/// A pitch page's picture: floating creatures on the growth and roster pages, the
/// widget tile on the widget page.
///
/// **Dropped at accessibility text sizes.** The page does not scroll, and at those
/// sizes the headline and subhead need every point the picture would take.
///
/// **Decorative to VoiceOver.** The creatures react to touch as a delight, not as a
/// way to learn anything, and the headline under them says what they show.
struct OnboardingPitchArtView: View {

    let art: OnboardingPitchArt
    /// Reduce Motion, passed down from the pager. It calms the roster page's electric
    /// eel to the tank's quiet crackle: fewer, slower sparks that fade rather than flash.
    let reduceMotion: Bool
    let onCreatureGesture: @MainActor (CreatureShowcaseView.Creature, CreatureShowcaseView.Gesture) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Spelled out because the private environment property above would otherwise make
    /// the memberwise initializer private, out of reach of the pitch screen.
    init(
        art: OnboardingPitchArt,
        reduceMotion: Bool,
        onCreatureGesture: @escaping @MainActor (CreatureShowcaseView.Creature, CreatureShowcaseView.Gesture) -> Void
    ) {
        self.art = art
        self.reduceMotion = reduceMotion
        self.onCreatureGesture = onCreatureGesture
    }

    var body: some View {
        if !dynamicTypeSize.isAccessibilitySize {
            OnboardingArtCanvasLayout(art: art) {
                picture
            }
            // Held to the default type size, so the widget tile's text cannot
            // overflow its fixed canvas and the growth arrow stays a glyph.
            .dynamicTypeSize(...DynamicTypeSize.large)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var picture: some View {
        switch art {
        case .growth:
            liftedToCentre(OnboardingShowcase.growthCreatures) {
                creatures(OnboardingShowcase.growthCreatures)
                    // Behind the scene, so a creature swimming across it passes in front.
                    .background {
                        Image(systemName: "arrow.forward")
                            .font(.title2.weight(.semibold))
                            .sceneOverlayForegroundStyle(secondary: true)
                    }
            }
        case .widget:
            OnboardingWidgetTile()
                .clipShape(RoundedRectangle(cornerRadius: OnboardingPitchArt.Metrics.widgetCornerRadius, style: .continuous))
                .shadow(color: .black.opacity(0.22), radius: 14, y: 6)
                // A widget is a dark-chrome surface: its text is white over the theme's
                // pinned dark stops.
                .environment(\.colorScheme, .dark)
        case .roster:
            liftedToCentre(OnboardingShowcase.lineupCreatures) {
                creatures(OnboardingShowcase.lineupCreatures)
            }
        }
    }

    /// Draws a creature picture lifted to centre its creatures in the water above the
    /// copy, by `OnboardingPitchArt.creatureLift`. The widget page is not lifted: its
    /// tile is one object with the copy under it, not animals floating in the water.
    ///
    /// The geometry is read in the same pass it is drawn in, so the picture never shows
    /// a frame at its laid-out height first, and read in the page's own coordinate space,
    /// so it stays still while the pager slides the page sideways.
    private func liftedToCentre<Picture: View>(
        _ creatures: [CreatureShowcaseView.Creature],
        @ViewBuilder picture: () -> Picture
    ) -> some View {
        let picture = picture()
        return GeometryReader { proxy in
            picture.offset(y: OnboardingPitchArt.creatureLift(
                canvasFrame: proxy.frame(in: .named(OnboardingPitchArt.pageCoordinateSpace)),
                creatureBounds: CreatureShowcaseView.restingBounds(of: creatures, in: proxy.size)
            ))
        }
    }

    /// The canvas stays the laid-out footprint; the scene spills past it by
    /// `motionRoom`, and lays the creatures out inside the footprint again, so they
    /// rest where the page reserved space for them, wherever `liftedToCentre` then
    /// draws that space.
    private func creatures(_ creatures: [CreatureShowcaseView.Creature]) -> some View {
        let room = OnboardingPitchArt.Metrics.motionRoom
        return Color.clear
            .overlay {
                CreatureShowcaseView(
                    creatures: creatures,
                    contentInsets: room,
                    reduceMotion: reduceMotion,
                    onGesture: onCreatureGesture
                )
                .padding(EdgeInsets(top: -room.top, leading: -room.leading, bottom: -room.bottom, trailing: -room.trailing))
            }
    }
}

/// Page two's picture: the shipped widget view, not a drawing of one.
///
/// `TankWidgetShowcase` wraps the same `TankWidgetView` the home screen runs, so the
/// tile cannot show a widget the app does not actually render. It stays still, as a
/// widget on a home screen does.
private struct OnboardingWidgetTile: View {

    /// In `@State` so the fixture's `now`, and with it the day counter, is resolved
    /// once rather than on every render.
    @State private var snapshot = OnboardingShowcase.widgetSnapshot(now: Date())

    var body: some View {
        TankWidgetShowcase(
            entry: TankWidgetEntry(date: snapshot.generatedAt, snapshot: snapshot),
            family: .systemMedium
        )
    }
}

/// Page two's second picture: an Apple Watch under the copy, showing the tank on the
/// widget above it.
///
/// It is `WatchGlanceMockup`, the App Store frame's own watch, so the glance on it is
/// the shipped watch page rather than a drawing of one.
///
/// **It fills the room it is given.** The pitch screen hands it the water between the
/// copy and the button, and it draws the watch that tall, between
/// `Metrics.watchMinimumHeight` and `Metrics.watchMaximumHeight`. Whether the page can
/// spare even the minimum is the screen's call; this view only draws.
///
/// **Decorative to VoiceOver**, and held to the default type size so the glance's text
/// cannot outgrow its fixed canvas, for the reasons the picture above it is.
struct OnboardingWatchArtView: View {

    /// In `@State` for the tile's reason: the fixture's day counter is resolved once
    /// rather than on every render.
    @State private var snapshot = OnboardingShowcase.widgetSnapshot(now: Date())

    var body: some View {
        Color.clear
            .frame(
                minHeight: OnboardingPitchArt.Metrics.watchMinimumHeight,
                maxHeight: OnboardingPitchArt.Metrics.watchMaximumHeight
            )
            .overlay {
                GeometryReader { geometry in
                    // The slot is wider than the watch on every phone, but a narrower
                    // one must shrink the watch rather than clip it.
                    let height = min(geometry.size.height, geometry.size.width / WatchGlanceMockup.aspectRatio)
                    WatchGlanceMockup(snapshot: snapshot, width: height * WatchGlanceMockup.aspectRatio)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.large)
            .accessibilityHidden(true)
    }
}

/// Sizes a pitch picture from the width it is offered, and from nothing else.
///
/// The height is derived from that width, so the page's stack cannot trade the
/// picture's height against the length of the copy under it.
private struct OnboardingArtCanvasLayout: Layout {

    let art: OnboardingPitchArt

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Void
    ) -> CGSize {
        art.canvasSize(forAvailableWidth: proposal.width)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Void
    ) {
        for subview in subviews {
            subview.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
        }
    }
}
