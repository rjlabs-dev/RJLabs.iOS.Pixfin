import AppDependencies
import CreatureSimulation
import GlanceShowcase
import Models
import Progression
import SharedUI
import SwiftUI
import WidgetKit
import Widgets

// MARK: - What each pitch page draws

/// The picture on the placement page: the reader's companion on the real home-screen widget, with
/// a watch under it where the page has room.
///
/// **A picture, because the tour's early pages are glanced at rather than read.** Across the
/// first real installs the median person spent about a second on each of them, and three in
/// four were through all of them within six seconds of opening the app - far less time than the
/// copy under them takes to read. So for most people the picture is the one part of a page that
/// registers.
///
/// **There were three pitch pages, and then one.** The third drew four paywalled creatures under
/// "Who will you raise first?", and went because the paywall's first page asks that over every
/// creature in the app while nobody lingered on it. The second was the widget page, whose
/// picture the placement page now draws above its rows, with the reader's own companion in it.
/// Page one drew the first, a betta growing up on the tank's steps bar, until the drawn iPhone
/// turning through Pixfin's screens replaced it (`OnboardingConceptScreen`).
///
/// The Health page keeps its glyph: its button is the whole job.
enum OnboardingPitchArt: Hashable, Sendable {
    /// The placement page: the reader's companion on the real home-screen widget, with a
    /// watch under it where the page has room (`OnboardingPlacementScreen`).
    case widget
}

extension OnboardingPitchArt {

    /// The geometry the pitch pictures share, named once so the view and its tests
    /// read the same numbers.
    enum Metrics {

        /// A medium widget's canvas on a large phone. The placement page draws the real
        /// medium family, so it takes these proportions exactly.
        static let widgetCanvas = CGSize(width: 364, height: 170)

        /// The placement page's tile on an iPad-sized page: the extra-large family, at the
        /// canvas that family has on a 13-inch iPad, which is the tile the App Store
        /// frame draws too.
        static let extraLargeWidgetCanvas = TankWidgetShowcase.extraLargeCanvas

        /// The tallest screen the tour gets on a phone: the 6.9-inch iPhone's 956 pt
        /// screen, less its 62 pt status bar and 34 pt home indicator. The canvases above
        /// were drawn for it, and a creature picture grows past them only on a screen
        /// taller than this, so no phone's pictures change size. It is the screen's height
        /// rather than the page's that is compared, which the pages are handed: the scale
        /// was tuned when the page filled the screen, before the shell's top band and
        /// pinned bar took their share of it.
        static let largestPhonePageHeight: CGFloat = 860

        /// The most a creature picture grows past its nominal canvas. A 13-inch iPad's
        /// page asks for about 2.1, so this binds only on a window taller than any
        /// iPad's, such as a Mac's.
        static let maximumPictureScale: CGFloat = 2.5

        /// How much bigger than its nominal canvas a creature picture is drawn on a page
        /// `height` points tall, past the tallest phone's: enough that the water around
        /// the page's content keeps the share of the page it has on that phone.
        ///
        /// **Twice as fast as the page, because the copy and the button do not grow.** It
        /// was worked out on a creature picture about as tall as the rest of its page's
        /// content - the copy, the button and the gaps between them - at 284 and 300 pt.
        /// For the water to keep its share of a page some fraction taller, the content
        /// has to grow by that fraction, and with half of it fixed the picture has to grow
        /// by twice it. Grown only in step with the page, which is where this began, the
        /// picture kept its own share and every point the copy and the button did not
        /// take went to the water: a 13-inch iPad drew it at 1.55× in a page that still
        /// read as mostly empty. This draws it at about 2.1×.
        ///
        /// **By the height, not the width.** An iPad's page is more than twice as wide
        /// as a phone's but only about half again as tall, and the height is what the
        /// picture shares with the copy and the button. By the width a 13-inch iPad's
        /// picture would fill more than half its page's height. The width still
        /// bounds a picture, through `canvasSize`'s margins, which is what keeps a tall,
        /// narrow Split View column at a phone's size.
        ///
        /// **Never below 1.** A page no taller than the tallest phone's keeps the canvas
        /// it always had, narrowed only by its width.
        static func pictureScale(forPageHeight height: CGFloat) -> CGFloat {
            guard height.isFinite, height > 0 else { return 1 }
            let grown = 1 + 2 * (height / largestPhonePageHeight - 1)
            return min(maximumPictureScale, max(1, grown))
        }

        /// The space a page leaves between the parts of its stack. The gap a picture has
        /// to respect is the one under it: whatever its scene draws past the bottom of its
        /// canvas runs through this before it reaches the words.
        static let pageSpacing: CGFloat = 24

        /// Clearance from the screen edges: the forward button's own margin, so the
        /// picture and the button line up.
        static let horizontalMargin: CGFloat = 24

        /// Roughly a home-screen widget's radius.
        static let widgetCornerRadius: CGFloat = 24

        /// Room around the creatures' canvas that their scene draws into but the page
        /// does not lay out. A dart travels 80 pt and a plume rises well above its
        /// creature, and a `SpriteView` clips to its own bounds, so the scene is this
        /// much bigger than the space it takes. The top is the tallest because bubbles
        /// rise, into the empty water above the picture, which the page's spacer holds
        /// anyway. The bottom is short because the copy sits right under the picture:
        /// it holds a creature's idle swim.
        ///
        /// **It does not grow with the picture.** A dart, a plume and an idle bob are
        /// all measured in points, so a bigger creature needs no more room for them. The
        /// naming, meet and rating pages size their own from the creature
        /// (`OnboardingMeetLayout.motionRoom`).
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

    /// The canvas this picture was drawn for, on the tallest phone.
    private var nominalCanvas: CGSize {
        switch self {
        case .widget: Metrics.widgetCanvas
        }
    }

    /// The canvas this picture lays out at on a page `available` points wide, whose
    /// height asks for `pictureScale` (`Metrics.pictureScale`).
    ///
    /// **The widget tile is never grown.** A widget's canvas is a real size, and its
    /// text would not grow with it, so a bigger medium tile would be a widget the app
    /// never renders. A page taller than any phone's and wide enough to hold it gets
    /// the extra-large family instead, at that family's own canvas: the tile an iPad's
    /// home screen shows, and the one the App Store frame draws. Anywhere else it is
    /// the medium tile.
    ///
    /// An unspecified or unbounded width is SwiftUI asking for an ideal size, and gets
    /// the canvas unnarrowed. A width too narrow for the margins collapses to nothing
    /// rather than going negative.
    func canvasSize(forAvailableWidth available: CGFloat?, pictureScale: CGFloat = 1) -> CGSize {
        let room: CGFloat? = available.flatMap { width in
            width.isFinite ? max(0, width - 2 * Metrics.horizontalMargin) : nil
        }
        let canvas: CGSize
        switch self {
        case .widget:
            let extraLarge = Metrics.extraLargeWidgetCanvas
            if pictureScale > 1, room.map({ $0 >= extraLarge.width }) ?? true {
                return extraLarge
            }
            canvas = nominalCanvas
        }
        guard let room, room < canvas.width else { return canvas }
        return CGSize(width: room, height: room * canvas.height / canvas.width)
    }

    /// The family the placement page's tile draws on a canvas `width` points wide.
    ///
    /// `canvasSize` only hands the tile a canvas wider than the phone's medium one when
    /// that canvas is the extra-large family's, so the width alone says which it is.
    static func widgetFamily(forCanvasWidth width: CGFloat) -> WidgetFamily {
        width > Metrics.widgetCanvas.width ? .systemExtraLarge : .systemMedium
    }
}

// MARK: - Which creatures

/// The creatures the naming, meet and rating pages draw, where each one floats, page one's betta,
/// and the tank on the placement page's tile and watch.
///
/// Frames are unit rects of each picture's canvas, origin top-left.
enum OnboardingShowcase {

    private static let catalog = BundledSpeciesRepository()

    // MARK: Page one

    /// Page one's creature: the betta, in the tank its phone shows first (`OnboardingConceptSample`),
    /// because its last stages change the most at a glance - a pale, barred juvenile colours up
    /// blue and red, then grows the long fins it is known for - and because it is the creature
    /// real users pick most often. It is the tour's own creature, so it stands in for a companion
    /// nobody has chosen: on the placement page, and on the paywall's pages.
    static let pageOneSpeciesID = "betta"

    static var pageOneSpecies: Species? { catalog.species(id: pageOneSpeciesID) }

    // MARK: Naming page

    /// The naming page's creature: the companion the reader has just chosen, grown up - its last
    /// growth stage, the one the carousel drew it at, so the creature they tapped is the one they
    /// name. The meet page after it shows the same companion on its first day.
    /// `nil` for a species with no stages, which the catalog does not have.
    ///
    /// **It fills its canvas**, which the page sizes to the creature (`OnboardingNamingLayout`),
    /// so its frame is the whole of it.
    @MainActor
    static func namingCreature(for species: Species) -> CreatureShowcaseView.Creature? {
        guard let stage = species.growthStages.last else { return nil }
        return CreatureShowcaseView.Creature(species: species, stage: stage, frame: CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    // MARK: Meet page

    /// The meet page's creature: the companion the reader chose and named, at the stage the
    /// bar under it has grown it to - its first until the reader drags, which is what its tank
    /// shows on day one. `nil` for a species with no stages, which the catalog does not have.
    ///
    /// **It fills its canvas**, which the page sizes to the creature (`OnboardingMeetLayout`),
    /// so its frame is the whole of it. With the bar under it the canvas holds every stage of
    /// its ladder (`OnboardingMeetLayout.creatureSize(forSprites:)`), and each stage fits into
    /// it at its own size, so the creature changes form and never size as it grows.
    @MainActor
    static func meetCreature(for species: Species, atStage index: Int = 0) -> CreatureShowcaseView.Creature? {
        guard !species.growthStages.isEmpty else { return nil }
        return CreatureShowcaseView.Creature(
            species: species,
            stage: species.growthStage(at: index),
            frame: CGRect(x: 0, y: 0, width: 1, height: 1)
        )
    }

    // MARK: Rating page

    /// The rating page's creature: the companion the reader chose and named, grown up - its
    /// last growth stage, since the plan page before it has just said how soon walking gets it
    /// there. The commit page after it, and the paywall's free week after that, show the same
    /// companion on its first day.
    /// `nil` for a species with no stages, which the catalog does not have.
    ///
    /// **It fills its canvas**, which the page sizes to the creature as the meet page does
    /// (`OnboardingMeetLayout`), so its frame is the whole of it.
    @MainActor
    static func ratingCreature(for species: Species) -> CreatureShowcaseView.Creature? {
        guard let stage = species.growthStages.last else { return nil }
        return CreatureShowcaseView.Creature(species: species, stage: stage, frame: CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    // MARK: Placement page

    /// The tank on the placement page, which its tile and its watch both show: the reader's
    /// own companion, four days into a first tank, a stage short of grown.
    ///
    /// **The widget page drew page one's betta here**, unnamed, because it came before the
    /// reader had a creature of their own. The placement page comes after they chose one and
    /// named it, so the home screen and the wrist it pictures are theirs: "Where should Pip
    /// live?" over Pip.
    enum PlacementTank {
        /// The budgets of a first tank.
        static let tankOrdinal = 1
        /// Three days ago, so the tile reads Day 4.
        static let startedDaysAgo = 3
        static let daysActive = 4

        /// The steps that put `species` at its second-to-last growth stage: past the last
        /// line but one on a first tank's bar, a fifth of the way on towards a full bar. For
        /// the betta, with four growth lines, that is 32,000 of 40,000 - the sub-adult the
        /// widget page drew.
        ///
        /// **Short of grown, on purpose, whatever the species.** Grown is a full bar, and a
        /// full bar is a finished tank, whose tile reads "Tank complete!" - an ending, on a
        /// page about where the companion will go on living. Worked out from the ladder
        /// rather than written down, since ladders run from three stages to seven.
        static func lifetimeSteps(for species: Species) -> Int {
            let budget = ProgressionBudgets.stepsBudget(forTankOrdinal: tankOrdinal)
            let segments = max(1, species.stageCount - 1)
            let lastLineButOne = segments - 1
            // Rounded up, so the steps are never a step short of the line.
            let line = (budget * lastLineButOne + segments - 1) / segments
            return line + (budget - line) / 5
        }
    }

    /// The placement page's snapshot, drawn by its tile and by the watch under it, so the
    /// home screen and the wrist show one creature: `species` in `journeyID`'s water under
    /// `name`.
    ///
    /// **Without a companion it draws page one's betta**, which is what the widget page
    /// drew and what page one's phone shows. The tour always keeps a companion before this
    /// page, so that is a fallback.
    /// **Without a name** the tile and the glance draw the species' localized name, as they
    /// do for any unnamed creature.
    static func placementSnapshot(
        species: Species?,
        name: String?,
        journeyID: Journey.ID?,
        now: Date
    ) -> WatchTankSnapshot {
        guard let species = species ?? pageOneSpecies else { return .empty }
        let repository = BundledJourneyRepository()
        let journey = journeyID.flatMap { repository.journey(id: $0) } ?? repository.defaultJourney(for: species.theme)
        let startedAt = Calendar.current
            .date(byAdding: .day, value: -PlacementTank.startedDaysAgo, to: now) ?? now
        let tank = Tank(
            startedAt: startedAt,
            tankStartStepsSnapshot: 0,
            tankOrdinal: PlacementTank.tankOrdinal,
            companionSpecies: species,
            journeyID: journey.id,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: name ?? ""
        )
        return .make(
            tank: tank,
            currentLifetimeSteps: PlacementTank.lifetimeSteps(for: species),
            // The App Store frame's walk, a ring three quarters closed: the ring the
            // reader will get on the home screen, whichever place they choose.
            dailyWalk: TankWidgetShowcase.illustrativeWalk(on: DayKey(now)),
            creaturesRaised: 0,
            daysActive: PlacementTank.daysActive,
            now: now
        )
    }
}

// MARK: - Views

/// The placement page's picture: the widget tile, on the page's whole width.
///
/// **Bigger on an iPad.** The tile swaps the medium family for the extra-large one on a page
/// taller than any phone's (`OnboardingPitchArt.canvasSize`). It was drawn at a phone's size
/// everywhere, which on a 13-inch iPad left it a third of the page's width in a sea of water.
/// Every phone draws it as it always did.
///
/// **Dropped at accessibility text sizes.** The page needs every point the picture would take
/// for its words at those sizes.
///
/// **Decorative to VoiceOver.** The page's words say where the companion will live.
struct OnboardingPitchArtView: View {

    let art: OnboardingPitchArt
    /// What the page's height asks the picture to grow by, from
    /// `OnboardingPitchArt.Metrics.pictureScale`: 1 on every phone.
    let pictureScale: CGFloat
    /// The tank the widget tile draws: the placement page's companion
    /// (`OnboardingShowcase.placementSnapshot`).
    let widgetSnapshot: WatchTankSnapshot

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Spelled out because the private environment property above would otherwise make
    /// the memberwise initializer private, out of reach of the pages.
    init(art: OnboardingPitchArt, pictureScale: CGFloat, widgetSnapshot: WatchTankSnapshot = .empty) {
        self.art = art
        self.pictureScale = pictureScale
        self.widgetSnapshot = widgetSnapshot
    }

    var body: some View {
        if !dynamicTypeSize.isAccessibilitySize {
            OnboardingArtCanvasLayout(art: art, pictureScale: pictureScale) {
                picture
            }
            // Held to the default type size, so the widget tile's text cannot outgrow the
            // space its picture keeps.
            .dynamicTypeSize(...DynamicTypeSize.large)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var picture: some View {
        switch art {
        case .widget:
            // The canvas says which family: extra-large on an iPad-sized page, medium
            // everywhere else.
            GeometryReader { proxy in
                OnboardingWidgetTile(
                    snapshot: widgetSnapshot,
                    family: OnboardingPitchArt.widgetFamily(forCanvasWidth: proxy.size.width)
                )
            }
            .clipShape(RoundedRectangle(cornerRadius: OnboardingPitchArt.Metrics.widgetCornerRadius, style: .continuous))
            .shadow(color: .black.opacity(0.22), radius: 14, y: 6)
            // A widget is a dark-chrome surface: its text is white over its
            // journey's dark palette.
            .environment(\.colorScheme, .dark)
        }
    }
}

/// Creatures in the page's water: the companion on the naming, meet and rating pages.
///
/// **The canvas stays the laid-out footprint; the scene spills past it by `room`**, and lays
/// the creatures out inside the footprint again, so they rest where the page reserved space
/// for them. A `SpriteView` clips to its own bounds, and a dart, a plume or a flip all travel
/// past the creature, so the scene is that much bigger than the space it takes.
struct OnboardingCreatureCanvas: View {

    let creatures: [CreatureShowcaseView.Creature]
    var room: EdgeInsets = OnboardingPitchArt.Metrics.motionRoom
    let reduceMotion: Bool
    /// A reaction handed to the creatures rather than tapped for: the rating page's cheer.
    var cue: CreatureShowcaseView.Cue?
    let onGesture: @MainActor (CreatureShowcaseView.Creature, CreatureShowcaseView.Gesture) -> Void

    var body: some View {
        Color.clear
            .overlay {
                CreatureShowcaseView(
                    creatures: creatures,
                    contentInsets: room,
                    reduceMotion: reduceMotion,
                    cue: cue,
                    onGesture: onGesture
                )
                .padding(EdgeInsets(top: -room.top, leading: -room.leading, bottom: -room.bottom, trailing: -room.trailing))
            }
    }
}

/// The placement page's picture: the shipped widget view, not a drawing of one.
///
/// `TankWidgetShowcase` wraps the same `TankWidgetView` the home screen runs, so the
/// tile cannot show a widget the app does not actually render. It stays still, as a
/// widget on a home screen does.
private struct OnboardingWidgetTile: View {

    /// The tank it draws, which the page resolves once rather than on every render, and
    /// with it the day counter.
    let snapshot: WatchTankSnapshot
    /// Medium on a phone, extra-large on an iPad-sized page.
    let family: WidgetFamily

    var body: some View {
        TankWidgetShowcase(
            entry: TankWidgetEntry(date: snapshot.generatedAt, snapshot: snapshot),
            family: family
        )
    }
}

/// The placement page's second picture: an Apple Watch under the widget tile, showing the
/// tank on it.
///
/// It is `WatchGlanceMockup`, the App Store frame's own watch, so the glance on it is
/// the shipped watch page rather than a drawing of one.
///
/// **It fills the room it is given.** The page hands it the water it has to spare, and it
/// draws the watch that tall, between `Metrics.watchMinimumHeight` and
/// `Metrics.watchMaximumHeight`. Whether the page can spare even the minimum is the page's
/// call; this view only draws.
///
/// **Decorative to VoiceOver**, and held to the default type size so the glance's text
/// cannot outgrow its fixed canvas, for the reasons the tile above it is.
struct OnboardingWatchArtView: View {

    /// The tile's tank, which the page resolves once, so the home screen and the wrist show
    /// one creature on one day.
    let snapshot: WatchTankSnapshot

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

/// Sizes a pitch picture from the width it is offered and the page's `pictureScale`,
/// and from nothing else.
///
/// The height is derived from those, so the page's stack cannot trade the picture's
/// height against the length of the words around it. The scale comes from the page's
/// whole height, which the words do not change.
private struct OnboardingArtCanvasLayout: Layout {

    let art: OnboardingPitchArt
    let pictureScale: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Void
    ) -> CGSize {
        art.canvasSize(forAvailableWidth: proposal.width, pictureScale: pictureScale)
    }

    /// Reads the canvas back off `bounds` rather than the proposal, which a parent is
    /// free to hand back as the size this reported.
    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Void
    ) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}
