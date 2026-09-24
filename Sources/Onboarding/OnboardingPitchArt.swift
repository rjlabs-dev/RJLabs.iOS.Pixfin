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
/// **One idea per page, whatever the creature count.** The growth page draws one
/// creature growing up and the roster page four, but each says a single thing: a
/// creature grows as you walk, and there are real species worth raising.
///
/// The two permission pages keep their glyphs: their button is the whole job.
enum OnboardingPitchArt: Hashable, Sendable {
    /// Page one: one creature growing up while the tank's steps bar fills under it.
    case growth
    /// Page two: page one's creature again, on the real home-screen widget and on a
    /// watch under the copy.
    case widget
    /// Page three: a lineup of paywalled creatures.
    case roster
}

extension OnboardingPitchArt {

    /// The geometry the pitch pictures share, named once so the view and its tests
    /// read the same numbers.
    enum Metrics {

        /// A medium widget's canvas on a large phone. The widget page draws the real
        /// medium family, so it takes these proportions exactly.
        static let widgetCanvas = CGSize(width: 364, height: 170)

        /// The growth page's canvas, which holds its creature alone: the width the
        /// other two pages take, and tall enough that the adult fits at the width its
        /// slot gives every stage (`OnboardingShowcase.growthFrame`). The steps bar goes
        /// under it, `growthBarGap` below.
        ///
        /// **200 pt rather than a roomier creature, for the smallest page.** The
        /// Settings replay on an SE-sized phone leaves an estimated 570 pt. There this
        /// canvas narrows to about 180 pt tall, and with the bar, the headline, the
        /// button and the page's gaps it comes to about 480 pt, by the same estimate:
        /// the headline takes one line there in every language. The plan line under it
        /// adds about 34 pt, one line in every language at the default text size, so
        /// both fit. It is what the page gives up first when it runs out of room
        /// (`OnboardingPitchScreen`), so a roomier creature would cost that line rather
        /// than the water.
        static let growthCanvas = CGSize(width: 364, height: 200)

        /// The space between the growth page's creature and its steps bar, grown with
        /// the picture on an iPad the way the gap under the picture is.
        static let growthBarGap: CGFloat = 16

        /// How far the growth page's stage-up ring blooms, as a multiple of its
        /// starting radius. The tank blooms its ring 2.4 times, across a scene the size
        /// of the screen. The growth page's betta is drawn a little wider than the tank
        /// draws a creature on a phone, so its ring starts about 160 pt out, and at half
        /// again it is already wider than the phone.
        static let growthRingBloom: CGFloat = 1.5

        /// The roster page's canvas: the same width, and taller, because four creatures
        /// in a medium widget's height would each be too small to read as an animal.
        ///
        /// **226 pt again, back from the 284 the electric eel needed.** The eel's spark
        /// field reached past its body on every side, so while it swam under the other
        /// three the canvas held the part of the field below it, clear of the headline.
        /// The dolphin that replaced it carries no field, so the canvas ends just under
        /// it, and the three along the top keep the size they had.
        static let rosterCanvas = CGSize(width: 364, height: 226)

        /// The widget page's tile on an iPad-sized page: the extra-large family, at the
        /// canvas that family has on a 13-inch iPad, which is the tile the App Store
        /// frame draws too.
        static let extraLargeWidgetCanvas = TankWidgetShowcase.extraLargeCanvas

        /// The tallest page the pager gets on a phone: the 6.9-inch iPhone's 956 pt
        /// screen, less its 62 pt status bar and 34 pt home indicator. The canvases
        /// above were drawn for it, and a creature picture grows past them only on a
        /// page taller than this, so no phone's pictures change size.
        static let largestPhonePageHeight: CGFloat = 860

        /// The most a creature picture grows past its nominal canvas. A 13-inch iPad's
        /// page asks for about 2.1, so this binds only on a window taller than any
        /// iPad's, such as a Mac's. It is the largest size the pitch pictures are
        /// checked at: the growth page's stage-up ring grows with its picture, and the
        /// roster page's creatures grow while their swim does not.
        static let maximumPictureScale: CGFloat = 2.5

        /// How much bigger than its nominal canvas a creature picture is drawn on a page
        /// `height` points tall, past the tallest phone's: enough that the water around
        /// the page's content keeps the share of the page it has on that phone.
        ///
        /// **Twice as fast as the page, because the copy and the button do not grow.** It
        /// was worked out when the roster picture and the rest of its page's content - the
        /// copy, the button and the gaps between them - were about the same height, 284
        /// and 300 pt. For the water to keep its share of a page some fraction taller,
        /// the content has to grow by that fraction, and with half of it fixed the picture
        /// has to grow by twice it. Grown only in step with the page, which is where this
        /// began, the picture kept its own share and every point the copy and the button
        /// did not take went to the water: a 13-inch iPad drew it at 1.55× in a page that
        /// still read as mostly empty. This draws it at about 2.1×. Both creature pictures
        /// are shorter than that now, the roster's 226 pt since its eel left and the growth
        /// page's 200 pt, and they take the same scale, so the two creature pages grow
        /// together and keep a little more water on an iPad than the rule was tuned for.
        ///
        /// **By the height, not the width.** An iPad's page is more than twice as wide
        /// as a phone's but only about half again as tall, and the height is what the
        /// picture shares with the copy and the button. By the width a 13-inch iPad's
        /// roster picture would fill more than half its page's height. The width still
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

        /// The space a pitch page leaves between the parts of its stack. The gap a
        /// picture has to respect is the one under it: whatever its scene draws past the
        /// bottom of its canvas runs through this before it reaches the headline, which
        /// is why a creature picture that grows takes a gap that grows with it
        /// (`OnboardingPitchArt.gapBelow`).
        static let pageSpacing: CGFloat = 24

        /// Clearance from the screen edges: the forward button's own margin, so the
        /// picture, the growth page's headline and the button line up.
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
        /// growth page's stage-up ring does grow with its creature, which is why that
        /// page works its room out on its own (`growthMotionRoom`).
        static let motionRoom = EdgeInsets(top: 150, leading: 96, bottom: 44, trailing: 96)

        /// Room around the growth page's canvas: `motionRoom`, and more wherever the
        /// stage-up's ring needs it to bloom `growthRingBloom` times without meeting
        /// the scene's edge, where it would be cut off square while still bright. The
        /// ring is sized off the creature and the creature off the canvas, so unlike
        /// `motionRoom` this grows with the picture.
        ///
        /// **The extra room runs down over the steps bar and the headline**, and that is
        /// safe: the scene is transparent and draws nothing there but the passing ring,
        /// nothing it covers takes a tap, and a pager swipe that starts on it still turns
        /// the page. It stops short of the Next button, which is always the bar, a
        /// headline of at least two lines and two of the page's gaps further down.
        @MainActor
        static func growthMotionRoom(forCanvas canvas: CGSize) -> EdgeInsets {
            let creature = CreatureShowcaseView.restingBounds(
                of: OnboardingShowcase.growthCreatures(for: .grown),
                in: canvas
            )
            let size = creature.isNull ? CGSize.zero : creature.size
            let reach = CreatureShowcaseView.stageUpReach(forCreatureSize: size, bloom: growthRingBloom)
            let sideways = max(motionRoom.leading, reach - canvas.width / 2)
            let upAndDown = reach - canvas.height / 2
            return EdgeInsets(
                top: max(motionRoom.top, upAndDown),
                leading: sideways,
                bottom: max(motionRoom.bottom, upAndDown),
                trailing: sideways
            )
        }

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

    /// How far the headline keeps from the page's edges.
    ///
    /// **The growth page's keeps to the forward button's margin**, so its headline
    /// never runs wider than the button under it. Its first plan headline, a full
    /// sentence, ran edge to edge on two lines.
    ///
    /// **The other two pages' headlines keep the page's full width**, which they were
    /// written to fit. Inset, the roster page's English would wrap onto a second line of
    /// one word on every phone narrower than a Pro Max, its Japanese would split inside
    /// どの子, and the widget page's German would take a second line out of the watch's
    /// room on an SE-sized phone.
    var headlineMargin: CGFloat {
        switch self {
        case .growth: Metrics.horizontalMargin
        case .widget, .roster: 0
        }
    }

    /// The canvas this picture was drawn for, on the tallest phone.
    private var nominalCanvas: CGSize {
        switch self {
        case .growth: Metrics.growthCanvas
        case .widget: Metrics.widgetCanvas
        case .roster: Metrics.rosterCanvas
        }
    }

    /// The canvas this picture lays out at on a page `available` points wide, whose
    /// height asks for `pictureScale` (`Metrics.pictureScale`).
    ///
    /// **A creature picture** takes its nominal canvas grown by `pictureScale`,
    /// narrowed on a smaller page so the margins survive, always at its proportions. On
    /// every phone the scale is 1, which is the canvas it always had.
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
        case .growth, .roster:
            canvas = CGSize(
                width: nominalCanvas.width * pictureScale,
                height: nominalCanvas.height * pictureScale
            )
        }
        guard let room, room < canvas.width else { return canvas }
        return CGSize(width: room, height: room * canvas.height / canvas.width)
    }

    /// How much bigger than its nominal canvas this picture is drawn on a canvas
    /// `width` points wide: 1 on every phone, and on an iPad whatever `canvasSize` grew
    /// it by. The widget tile is never grown, only swapped for a bigger family, so it
    /// is always 1.
    func drawnScale(forCanvasWidth width: CGFloat) -> CGFloat {
        guard self != .widget, width.isFinite else { return 1 }
        return max(1, width / nominalCanvas.width)
    }

    /// The space between this picture, drawn on a canvas `width` points wide, and the
    /// copy under it.
    ///
    /// **It grows with a creature picture**, so a picture keeps the distance from its
    /// headline it has on a phone, in proportion, at every size. The growth page takes
    /// the same gap under its steps bar, so the two creature pages keep one rhythm.
    ///
    /// The widget tile draws nothing past its canvas, so its gap stays the page's.
    func gapBelow(forCanvasWidth width: CGFloat) -> CGFloat {
        Metrics.pageSpacing * drawnScale(forCanvasWidth: width)
    }

    /// How wide the growth page's steps bar is under a canvas `width` points wide: as
    /// wide as the creature above it, so it reads as that creature's bar rather than
    /// as the page's.
    static func growthBarWidth(forCanvasWidth width: CGFloat) -> CGFloat {
        width * OnboardingShowcase.growthFrame.width
    }

    /// The space between the growth page's creature and its bar on a canvas `width`
    /// points wide: `Metrics.growthBarGap` on a phone, grown with the picture on an
    /// iPad.
    func growthBarGap(forCanvasWidth width: CGFloat) -> CGFloat {
        Metrics.growthBarGap * drawnScale(forCanvasWidth: width)
    }

    /// The family the widget page's tile draws on a canvas `width` points wide.
    ///
    /// `canvasSize` only hands the tile a canvas wider than the phone's medium one when
    /// that canvas is the extra-large family's, so the width alone says which it is.
    static func widgetFamily(forCanvasWidth width: CGFloat) -> WidgetFamily {
        width > Metrics.widgetCanvas.width ? .systemExtraLarge : .systemMedium
    }

    /// The coordinate space a pitch page lays itself out in. Its origin is the top of
    /// the page, under the status bar, which is what the roster page centres its
    /// creatures against. The growth page measures from above it, at the top of the
    /// water (`growthLift`).
    static let pageCoordinateSpace = "OnboardingPitchPage"

    /// How far the roster page's picture is drawn from where the page lays it out, so
    /// its creatures sit centred in the water between the top of the page and the top
    /// of the copy under them. Negative is up. The growth page lifts its creature and
    /// its steps bar together instead (`growthLift`).
    ///
    /// **Only the drawing moves.** The canvas keeps its place in the page's stack, so
    /// the copy stays exactly where the stack puts it, and the picture floats up into
    /// the water the stack's top spacer holds.
    ///
    /// **Centred on the creatures, not on the canvas.** A canvas can hold water its
    /// creatures do not fill, and centring that would leave them off-centre. The roster
    /// canvas once held a spark field's worth of it under the animals.
    ///
    /// **Never down.** The page lays the picture out directly on the copy, so a picture
    /// drawn lower would reach into it.
    /// A page with too little water to centre in, on a small phone or under copy that
    /// runs long, keeps its picture where it is laid out.
    ///
    /// - Parameters:
    ///   - canvasFrame: The picture's laid-out frame, in `pageCoordinateSpace`.
    ///   - creatureBounds: Where its creatures rest, in the canvas's own coordinates.
    ///   - gapBelow: The space between the canvas and the copy: `gapBelow(forCanvasWidth:)`,
    ///     which is the page's spacing on a phone and grows with the picture on an iPad.
    static func creatureLift(
        canvasFrame: CGRect,
        creatureBounds: CGRect,
        gapBelow: CGFloat = Metrics.pageSpacing
    ) -> CGFloat {
        guard !creatureBounds.isNull, creatureBounds.height > 0 else { return 0 }
        let copyTop = canvasFrame.maxY + gapBelow
        let centredTop = (copyTop - creatureBounds.height) / 2
        return min(0, centredTop - (canvasFrame.minY + creatureBounds.minY))
    }

    /// How far the growth page's betta and its steps bar are drawn from where the page
    /// lays them out, so the two sit centred, as one, in the water between the top of
    /// the screen and the top of the headline. Negative is up.
    ///
    /// **The two move together.** The betta stands on its bar, and lifting the creature
    /// alone, the roster page's way, would pull it away from the bar that is growing it.
    ///
    /// **From the top of the screen, not of the page.** The water runs on up under the
    /// status bar, and in the Settings replay under the sheet's toolbar, so that is
    /// where the space the eye measures begins. `waterTopInset` is how far above the top
    /// of the page it is. The roster page centres from the top of the page instead.
    ///
    /// **Centred on the canvas, not on the betta.** A juvenile is shorter than an adult,
    /// and the pair must not move while the betta grows, so what is centred is the
    /// canvas, which is sized to the adult: the betta ends up centred as it finishes
    /// growing.
    ///
    /// **Never down**, for `creatureLift`'s reason: the page lays the pair out directly
    /// on the copy.
    ///
    /// - Parameters:
    ///   - pairFrame: The canvas and bar as the page lays them out, in
    ///     `pageCoordinateSpace`: the canvas layout's frame, which runs on past the bar
    ///     by whatever `gapBelow` adds to the page's spacing.
    ///   - waterTopInset: How far above the top of the page the water begins.
    ///   - gapBelow: The space between the bar and the copy: `gapBelow(forCanvasWidth:)`,
    ///     which is the page's spacing on a phone and grows with the picture on an iPad.
    static func growthLift(
        pairFrame: CGRect,
        waterTopInset: CGFloat,
        gapBelow: CGFloat = Metrics.pageSpacing
    ) -> CGFloat {
        let barBottom = pairFrame.maxY - (gapBelow - Metrics.pageSpacing)
        let copyTop = barBottom + gapBelow
        let waterTop = -waterTopInset
        let centredTop = (waterTop + copyTop - (barBottom - pairFrame.minY)) / 2
        return min(0, centredTop - pairFrame.minY)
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

    /// The growth page's creature. The betta, because its last three stages change the
    /// most at a glance - a pale, barred juvenile colours up blue and red, then grows
    /// the long fins it is known for - and because it is the creature real users pick
    /// most often.
    static let growthSpeciesID = "betta"

    /// Where the betta floats: centred, across most of the canvas. The page used to
    /// draw its first stage and its last side by side with an arrow between them; the
    /// one creature it draws now is about twice the size that adult was, because it is
    /// the whole picture.
    ///
    /// **Every stage is drawn at this width**, which is the tank's own rule: the
    /// creature changes form, never size. Each of the betta's sprites is wider in
    /// proportion than this slot, so aspect-fit binds on the width for all three of
    /// its looks, and `OnboardingPitchArtTests` holds that.
    static let growthFrame = CGRect(x: 0.10, y: 0.00, width: 0.80, height: 1.00)

    static var growthSpecies: Species? { catalog.species(id: growthSpeciesID) }

    /// Where the page's bar starts: 20,000 steps, half a first tank's budget. The tank
    /// draws the betta there as a juvenile, so the page opens on a fish rather than a
    /// see-through larva, with the bar already on its way.
    static let growthStartSteps = 20_000

    /// The steps the bar shows at each of the betta's three looks: where it starts,
    /// half-way from there to a full bar, and the full bar.
    static var growthSteps: [Int] {
        [growthStartSteps, (growthStartSteps + growthStepBudget) / 2, growthStepBudget]
    }

    /// The betta's three looks, in order: the stage the tank draws at each of
    /// `growthSteps`, read off the tank's own rule rather than written down. From
    /// 20,000 steps that is the juvenile, the sub-adult at 30,000 and the adult at
    /// 40,000 - the last two lines the tank's bar crosses, so the page skips no stage
    /// (`OnboardingFeature.ConceptGrowth`).
    static var growthStages: [GrowthStage] {
        guard let species = growthSpecies else { return [] }
        return growthSteps.map { steps in
            species.growthStage(at: ProgressionBudgets.stepsSegment(
                stepDelta: steps,
                tankOrdinal: 1,
                segmentsPerBar: growthSegments
            ))
        }
    }

    /// The creature to draw for `growth`: the betta in whichever look it has reached.
    /// Empty when the species or its stages stop resolving, which draws no creature
    /// rather than a placeholder.
    @MainActor
    static func growthCreatures(for growth: OnboardingFeature.ConceptGrowth) -> [CreatureShowcaseView.Creature] {
        let stages = growthStages
        guard let species = growthSpecies, stages.indices.contains(growth.lookIndex) else { return [] }
        return [CreatureShowcaseView.Creature(species: species, stage: stages[growth.lookIndex], frame: growthFrame)]
    }

    /// What the page's bar counts to: a first tank's budget, which is what the tank will
    /// ask of the person reading this.
    static let growthStepBudget = ProgressionBudgets.stepsBudget(forTankOrdinal: 1)

    /// The bar's segments: one per stage transition, as the tank's bar has for this
    /// creature.
    static var growthSegments: Int { max(1, (growthSpecies?.stageCount ?? 2) - 1) }

    // MARK: Widget page

    /// The widget page's creature: page one's betta, so the creature the reader has just
    /// watched grow is the one they find again on the home screen and the wrist. The
    /// page says it is always by their side, which needs a creature they already know,
    /// and most people leave the page within two seconds: no time to meet a new one.
    ///
    /// **It was a clownfish**, picked as a paywalled creature and the most recognisable
    /// fish the catalog has, while the free tier kept the betta. The hard paywall took
    /// the free tier away, so the betta is behind the same door as every other creature,
    /// and the reason to show a different one here went with it.
    static let widgetSpeciesID = growthSpeciesID

    static var widgetSpecies: Species? { catalog.species(id: widgetSpeciesID) }

    /// The tank on the widget page, which its tile and its watch both show: four days
    /// in, at a pace a little under the one the budgets are tuned for.
    enum WidgetTank {
        /// The budgets of a first tank.
        static let tankOrdinal = 1
        /// Three days ago, so the tile reads Day 4.
        static let startedDaysAgo = 3
        /// 32,000 of a first tank's 40,000 steps, 8,000 a day: past the third of the
        /// betta's four growth lines, so it is the blue and red sub-adult page one turns
        /// it into at 30,000. A reader who swipes on before that leaves the pale juvenile
        /// behind and finds it coloured up here.
        ///
        /// **Short of the adult, on purpose.** The adult is a full bar, and a full bar is
        /// a finished tank, whose tile reads "Tank complete!" - an ending, on the page
        /// that says the creature stays. 28,000 steps would have drawn the juvenile.
        static let lifetimeSteps = 32_000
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
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar
        )
        return .make(
            tank: tank,
            currentLifetimeSteps: WidgetTank.lifetimeSteps,
            creaturesRaised: 0,
            daysActive: WidgetTank.daysActive,
            now: now
        )
    }

    // MARK: Roster page

    /// The roster page's lineup: paywalled creatures, each an adult - three along the
    /// top, and an Amazon river dolphin beneath them.
    ///
    /// **Picked to be as different from each other as the catalog allows.** Four body
    /// plans - a cephalopod, an upright fish, a cnidarian and a cetacean - from three
    /// themes, and four of the tank's motion archetypes, so the page shows the swim at
    /// its most varied: the octopus undulates, the seahorse hovers, the jellyfish
    /// bell-pulses and the dolphin swims like a fish. The octopus was also among the
    /// creatures real users reached for most on the gallery's locked biomes.
    ///
    /// **The dolphin replaced the electric eel, by product call, and takes its row.**
    /// At nearly three times as long as it is tall it is the one creature that needs
    /// the width, and its pink is what the page's second fact points at. The eel's row
    /// sat low, over room for the spark field it carried; the dolphin carries none, so
    /// it sits about a page gap under the top row and the canvas ends just under it.
    /// The page's water is the flooded forest, where it lives.
    ///
    /// The seahorse, the narrowest of the three above, stands between the two widest.
    static let lineup: [(speciesID: String, frame: CGRect)] = [
        ("octopus", CGRect(x: 0.00, y: 0.00, width: 0.38, height: 0.49)),
        ("seahorse", CGRect(x: 0.42, y: 0.00, width: 0.16, height: 0.49)),
        ("jellyfish", CGRect(x: 0.62, y: 0.00, width: 0.38, height: 0.49)),
        ("river-dolphin", CGRect(x: 0.15, y: 0.60, width: 0.70, height: 0.40)),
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

/// A pitch page's picture: a creature growing over the tank's steps bar on the growth
/// page, floating creatures on the roster page, the widget tile on the widget page.
///
/// **Bigger on an iPad.** A creature picture grows with a page taller than any
/// phone's (`Metrics.pictureScale`), and the widget page swaps its medium tile for
/// the extra-large family (`OnboardingPitchArt.canvasSize`). They were drawn at a
/// phone's size everywhere, which on a 13-inch iPad left each a third of the page's
/// width in a sea of water. Every phone draws them as it always did.
///
/// **Dropped at accessibility text sizes.** The page does not scroll, and at those
/// sizes the headline and subhead need every point the picture would take.
///
/// **Decorative to VoiceOver.** The creatures react to touch as a delight, not as a
/// way to learn anything, and the headline under them says what they show.
struct OnboardingPitchArtView: View {

    let art: OnboardingPitchArt
    /// What the page's height asks the picture to grow by, from
    /// `OnboardingPitchArt.Metrics.pictureScale`: 1 on every phone.
    let pictureScale: CGFloat
    /// How far above the top of the page the water begins: the status bar on first
    /// launch, the sheet's toolbar in the Settings replay. Only the growth page reads
    /// it, to centre its betta and bar from the top of the screen
    /// (`OnboardingPitchArt.growthLift`).
    let waterTopInset: CGFloat
    /// Reduce Motion, passed down from the pager to the showcase, which calms a
    /// crackling creature's sparks with it. No pitch page has drawn one since the roster
    /// page's eel became a dolphin, so for now it changes nothing on screen.
    let reduceMotion: Bool
    /// Where the growth page's betta and bar are. The other pages ignore it.
    let growth: OnboardingFeature.ConceptGrowth
    /// Called when the growth page's creature is first on screen.
    let onGrowthReady: @MainActor () -> Void
    let onCreatureGesture: @MainActor (CreatureShowcaseView.Creature, CreatureShowcaseView.Gesture) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Spelled out because the private environment property above would otherwise make
    /// the memberwise initializer private, out of reach of the pitch screen.
    init(
        art: OnboardingPitchArt,
        pictureScale: CGFloat,
        waterTopInset: CGFloat = 0,
        reduceMotion: Bool,
        growth: OnboardingFeature.ConceptGrowth = .waiting,
        onGrowthReady: @escaping @MainActor () -> Void = {},
        onCreatureGesture: @escaping @MainActor (CreatureShowcaseView.Creature, CreatureShowcaseView.Gesture) -> Void
    ) {
        self.art = art
        self.pictureScale = pictureScale
        self.waterTopInset = waterTopInset
        self.reduceMotion = reduceMotion
        self.growth = growth
        self.onGrowthReady = onGrowthReady
        self.onCreatureGesture = onCreatureGesture
    }

    var body: some View {
        if !dynamicTypeSize.isAccessibilitySize {
            Group {
                if art == .growth {
                    liftedGrowth
                } else {
                    OnboardingArtCanvasLayout(art: art, pictureScale: pictureScale) {
                        picture
                    }
                }
            }
            // Held to the default type size, so neither the widget tile's text nor
            // the growth page's bar can outgrow the space their pictures keep.
            .dynamicTypeSize(...DynamicTypeSize.large)
            .accessibilityHidden(true)
        }
    }

    /// The growth page's betta and its steps bar, drawn higher as one so they sit
    /// centred between the top of the screen and the headline
    /// (`OnboardingPitchArt.growthLift`).
    ///
    /// **The page lays out a stand-in, and the pair is drawn over it.** The lift is read
    /// off where the page lays the pair out, in the same pass it is drawn, as the roster
    /// page's is, and that takes a reader exactly the pair's size. So the page's stack
    /// gets empty water the canvas's size with the bar hidden under it, which is the
    /// bar's height whatever the text size, and the reader over that draws the pair,
    /// lifted.
    ///
    /// **An `.offset`, not a `visualEffect`.** The betta answers taps through its
    /// scene's own recognizers, and an offset moves the scene they sit on with it.
    private var liftedGrowth: some View {
        OnboardingArtCanvasLayout(art: art, pictureScale: pictureScale) {
            Color.clear
            OnboardingGrowthBar(steps: Double(growth.barSteps))
                .hidden()
        }
        .overlay {
            GeometryReader { proxy in
                OnboardingArtCanvasLayout(art: art, pictureScale: pictureScale, fillsProposal: true) {
                    picture
                    // Under the creature, as wide as it: the canvas layout places a
                    // second view there.
                    OnboardingGrowthBar(steps: Double(growth.barSteps))
                }
                .offset(y: OnboardingPitchArt.growthLift(
                    pairFrame: proxy.frame(in: .named(OnboardingPitchArt.pageCoordinateSpace)),
                    waterTopInset: waterTopInset,
                    gapBelow: art.gapBelow(forCanvasWidth: proxy.size.width)
                ))
            }
        }
    }

    @ViewBuilder
    private var picture: some View {
        switch art {
        case .growth:
            // Lifted with its bar by `liftedGrowth`, not on its own as the roster
            // page's creatures are: it stands on the bar that is growing it.
            GeometryReader { proxy in
                creatures(
                    OnboardingShowcase.growthCreatures(for: growth),
                    room: OnboardingPitchArt.Metrics.growthMotionRoom(forCanvas: proxy.size),
                    stageTransitionTimeScale: OnboardingFeature.ConceptGrowth.stageUpTimeScale,
                    onReady: onGrowthReady
                )
            }
        case .widget:
            // The canvas says which family: extra-large on an iPad-sized page, medium
            // everywhere else.
            GeometryReader { proxy in
                OnboardingWidgetTile(family: OnboardingPitchArt.widgetFamily(forCanvasWidth: proxy.size.width))
            }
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
    /// The growth page's creature stands on its bar, so the two are lifted together
    /// (`liftedGrowth`).
    ///
    /// The geometry is read in the same pass it is drawn in, so the picture never shows
    /// a frame at its laid-out height first, and read in the page's own coordinate space,
    /// so it stays still while the pager slides the page sideways.
    private func liftedToCentre<Picture: View>(
        _ creatures: [CreatureShowcaseView.Creature],
        @ViewBuilder picture: @escaping () -> Picture
    ) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            picture().offset(y: OnboardingPitchArt.creatureLift(
                canvasFrame: proxy.frame(in: .named(OnboardingPitchArt.pageCoordinateSpace)),
                creatureBounds: CreatureShowcaseView.restingBounds(of: creatures, in: proxy.size),
                gapBelow: art.gapBelow(forCanvasWidth: width)
            ))
        }
    }

    /// The canvas stays the laid-out footprint; the scene spills past it by `room`, and
    /// lays the creatures out inside the footprint again, so they rest where the page
    /// reserved space for them, wherever `liftedToCentre` then draws that space.
    private func creatures(
        _ creatures: [CreatureShowcaseView.Creature],
        room: EdgeInsets = OnboardingPitchArt.Metrics.motionRoom,
        stageTransitionTimeScale: Double = 1,
        onReady: @escaping @MainActor () -> Void = {}
    ) -> some View {
        Color.clear
            .overlay {
                CreatureShowcaseView(
                    creatures: creatures,
                    contentInsets: room,
                    reduceMotion: reduceMotion,
                    stageTransitionTimeScale: stageTransitionTimeScale,
                    onReady: onReady,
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

    /// Medium on a phone, extra-large on an iPad-sized page.
    let family: WidgetFamily

    /// In `@State` so the fixture's `now`, and with it the day counter, is resolved
    /// once rather than on every render.
    @State private var snapshot = OnboardingShowcase.widgetSnapshot(now: Date())

    /// Spelled out because the private state above would otherwise make the memberwise
    /// initializer private, out of reach of the picture that draws the tile.
    init(family: WidgetFamily) {
        self.family = family
    }

    var body: some View {
        TankWidgetShowcase(
            entry: TankWidgetEntry(date: snapshot.generatedAt, snapshot: snapshot),
            family: family
        )
    }
}

/// The growth page's steps bar: the tank's own `StepsBarView`, counting from 20,000 to
/// a first tank's budget as the betta above it grows.
///
/// **The count runs rather than jumps**, because `AnimatedStepsBarView` interpolates
/// it: the reducer moves the bar's target at the start of each climb, inside an
/// animation, and SwiftUI hands that view every value in between, frame by frame. The
/// step count is read off that value, so it ticks up with the fill rather than landing
/// on 30,000 and then 40,000, and it holds at 30,000 while the betta grows there. The
/// tank fills its own bar through the same view - this page is where that shape was
/// worked out, and the tank is where it earns its keep.
///
/// **Without the glass panel the tank draws it in.** That panel keeps the bar legible
/// over the busiest part of the tank; here the bar sits on open water, as legible as
/// the headline under it, and the panel's 32 pt are what let the page fit the
/// Settings replay on an SE-sized phone.
private struct OnboardingGrowthBar: View {

    /// The steps the bar shows, fractional while it animates between beats.
    var steps: Double

    /// The same flag the headline's colour follows, so the bar's empty track goes
    /// dark over the page's bright water in Light mode, as the headline does.
    @Environment(\.sceneOverlayBackdropIsBrightInLight) private var backdropIsBright

    /// Spelled out because the private environment property above would otherwise
    /// make the memberwise initializer private.
    init(steps: Double) {
        self.steps = steps
    }

    var body: some View {
        AnimatedStepsBarView(
            steps: steps,
            stepBudget: OnboardingShowcase.growthStepBudget,
            segmentsPerBar: OnboardingShowcase.growthSegments,
            backdropIsBright: backdropIsBright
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

/// Sizes a pitch picture from the width it is offered and the page's `pictureScale`,
/// and from nothing else.
///
/// The height is derived from those, so the page's stack cannot trade the picture's
/// height against the length of the copy under it. The scale comes from the page's
/// whole height, which the copy does not change.
///
/// **It takes the gap under the picture with it.** It reports the canvas plus
/// whatever `OnboardingPitchArt.gapBelow` adds to the page's own spacing, and draws the
/// picture in the canvas at its top, which is how a creature picture that grows on an
/// iPad moves the copy down by the room its scene needs. On a phone that is nothing,
/// and it reports the canvas alone.
///
/// **A second view goes under the canvas**, which is how the growth page's steps bar
/// sits beneath its creature: centred, `growthBarGap` below, as wide as the creature
/// (`growthBarWidth`) and as tall as it asks to be. The first view is the picture.
private struct OnboardingArtCanvasLayout: Layout {

    let art: OnboardingPitchArt
    let pictureScale: CGFloat
    /// Take the size it is offered rather than work one out from the page's width: how
    /// the growth page draws its pair over the stand-in the page has already sized
    /// (`OnboardingPitchArtView.liftedGrowth`). Worked out from the stand-in's width,
    /// the canvas would come out narrower by the page's margins a second time.
    var fillsProposal = false

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Void
    ) -> CGSize {
        if fillsProposal, let width = proposal.width, let height = proposal.height {
            return CGSize(width: width, height: height)
        }
        let canvas = art.canvasSize(forAvailableWidth: proposal.width, pictureScale: pictureScale)
        return CGSize(
            width: canvas.width,
            height: canvas.height
                + footerSpace(of: subviews, canvasWidth: canvas.width)
                + extraGap(forCanvasWidth: canvas.width)
        )
    }

    /// Reads the canvas back off `bounds` rather than the proposal, which a parent is
    /// free to hand back as the size this reported.
    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout Void
    ) {
        let canvas = CGSize(
            width: bounds.width,
            height: max(
                0,
                bounds.height
                    - extraGap(forCanvasWidth: bounds.width)
                    - footerSpace(of: subviews, canvasWidth: bounds.width)
            )
        )
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(canvas))
        if let footer = footer(of: subviews) {
            let size = footerSize(of: footer, canvasWidth: bounds.width)
            footer.place(
                at: CGPoint(x: bounds.midX, y: bounds.minY + canvas.height + art.growthBarGap(forCanvasWidth: bounds.width)),
                anchor: .top,
                proposal: ProposedViewSize(size)
            )
        }
    }

    /// What the gap under the picture adds to the spacing the page's stack puts there
    /// already.
    private func extraGap(forCanvasWidth width: CGFloat) -> CGFloat {
        art.gapBelow(forCanvasWidth: width) - OnboardingPitchArt.Metrics.pageSpacing
    }

    private func footer(of subviews: Subviews) -> LayoutSubview? {
        subviews.count > 1 ? subviews[1] : nil
    }

    private func footerSize(of footer: LayoutSubview, canvasWidth: CGFloat) -> CGSize {
        let width = OnboardingPitchArt.growthBarWidth(forCanvasWidth: canvasWidth)
        let height = footer.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        return CGSize(width: width, height: height)
    }

    /// The height the view under the canvas takes, gap included: nothing without one.
    private func footerSpace(of subviews: Subviews, canvasWidth: CGFloat) -> CGFloat {
        guard let footer = footer(of: subviews) else { return 0 }
        return art.growthBarGap(forCanvasWidth: canvasWidth) + footerSize(of: footer, canvasWidth: canvasWidth).height
    }
}
