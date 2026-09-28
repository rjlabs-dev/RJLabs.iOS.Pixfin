import AppDependencies
import Models
import Progression
import SharedUI
import SwiftUI

// MARK: - The slides

/// The three screens page one's phone turns through, each with the label and headline under it:
/// the tank, the plan and the collection - what walking grows, what it asks of the reader, and
/// where the creatures go once they are grown.
///
/// **The reference app's first page, with Pixfin's screens in the phone.** A drawn iPhone on a
/// wheel whose hub is far below it: every `OnboardingConceptCarousel.interval` it swings out to
/// the left and the next slide's phone swings in from the right, while the words under it
/// crossfade in place. Always the same way round, so the last slide turns on to the first rather
/// than back through the middle.
enum OnboardingConceptSlide: Int, CaseIterable, Hashable, Sendable {
    case tank, plan, collection

    /// The slide on the phone after `turns` turns from the first. A VoiceOver swipe can turn the
    /// wheel back past the first, so the remainder is taken the way that wraps a negative count
    /// round to the last slide, where Swift's own `%` would leave it negative.
    init(turns: Int) {
        let count = Self.allCases.count
        self = Self(rawValue: ((turns % count) + count) % count) ?? .tank
    }

    /// The small line over the headline, in the accent colour: what the slide is about.
    var labelKey: LocalizedStringKey {
        switch self {
        case .tank:       "Onboarding.Concept.Tank.Label"
        case .plan:       "Onboarding.Concept.Plan.Label"
        case .collection: "Onboarding.Concept.Collection.Label"
        }
    }

    /// The headline: what the slide promises, in two lines where the language breaks it.
    var headlineKey: LocalizedStringKey {
        switch self {
        case .tank:       "Onboarding.Concept.Tank.Headline"
        case .plan:       "Onboarding.Concept.Plan.Headline"
        case .collection: "Onboarding.Concept.Collection.Headline"
        }
    }
}

// MARK: - The wheel

/// How page one's wheel turns, measured off the reference recording (a 430 x 932 pt phone):
/// a turn every two and a half seconds, a swing that starts fast and settles long with no
/// overshoot, and the words under it crossfading in about 0.2 s as it starts. The swing is the
/// one number taken slower than the reference's (`turnDuration`).
///
/// **The phones stand on a wheel whose hub is well below them.** Each is rotated about that hub,
/// `spacing` apart, so the one on screen swings out down and to the left, turning
/// counterclockwise, while the next comes in from the right tilted the other way and settles
/// upright. Only three phones are ever drawn: the one on screen and one either side of it, and
/// the two either side sit off the page at rest (`hubDistance`), so the one a turn adds and the
/// one it drops appear and go where nobody can see them.
enum OnboardingConceptCarousel {

    /// How long a slide stays before the wheel turns on: from one turn starting to the next.
    static let interval: Duration = .seconds(2.5)

    /// The swing: fast off the mark and a long settle, with no bounce at the end, which is what
    /// the reference's phone does.
    ///
    /// **Half again as long as the reference's, by product call.** Its phone swings in about
    /// 0.4 s, which read as too quick here. The words keep the reference's crossfade, so they have
    /// changed before the phone has settled.
    static let turnDuration: Double = 0.6
    static var turnAnimation: Animation { .smooth(duration: turnDuration) }

    /// The label and headline crossfading in place as the wheel starts to turn: the old words
    /// and the new overlap and neither moves.
    static let textFadeDuration: Double = 0.2
    static var textFade: Animation { .easeInOut(duration: textFadeDuration) }

    /// Under Reduce Motion the phone does not swing. It stays upright, and its screen crossfades
    /// to the next slide's a little slower than the words, so the change still reads as one.
    static var screenFade: Animation { .easeInOut(duration: 0.3) }

    /// The angle between two phones on the wheel. Wide enough that the phones either side of the
    /// one on screen sit off the page, near enough that a turn is a swing rather than a spin.
    static let spacingDegrees: Double = 70
    static var spacing: Angle { .degrees(spacingDegrees) }

    /// How far below the phone's centre the hub is, in phone heights. The reference's phone
    /// drops about a quarter of its own height as it leaves, which a hub this far down gives.
    static let hubRatio: CGFloat = 1.2

    /// The room past the page's edge a neighbouring phone keeps at rest, so neither its band's
    /// highlight nor the anti-aliasing of its corner shows along the edge.
    static let edgeMargin: CGFloat = 12

    /// The phone's size at `height`: the drawn iPhone's own proportions.
    static func phoneSize(forHeight height: CGFloat) -> CGSize {
        let size = PhoneMockupGeometry.size
        return CGSize(width: height * size.width / size.height, height: height)
    }

    /// The turns the wheel draws a phone for, around `turns`: the one on screen and one either
    /// side of it.
    static func renderedTurns(around turns: Int) -> ClosedRange<Int> {
        (turns - 1)...(turns + 1)
    }

    /// How far round the wheel the phone for turn `turn` is when the wheel is at `turns`: none
    /// for the one on screen, `spacing` clockwise for the next and counterclockwise for the last.
    static func angle(ofTurn turn: Int, at turns: Int) -> Angle {
        .degrees(spacingDegrees * Double(turn - turns))
    }

    /// How far below the phone's centre the hub is: `hubRatio` phone heights, or more where that
    /// would leave a neighbouring phone at rest on a page `pageWidth` wide.
    ///
    /// **Only a page wide for its phone moves it.** A neighbour is `spacing` round the wheel, so
    /// its centre is `sin(spacing)` hub distances across from the phone on screen, less half the
    /// width of the neighbour turned that far. On most phones `hubRatio` already carries it past
    /// the edge. An SE-sized phone's short screen holds its phone down to about 330 pt, and an
    /// iPad's page is twice as wide for a phone not twice as tall; on both the hub goes further
    /// down until the neighbours clear the edge too, which flattens the swing a little.
    static func hubDistance(phone: CGSize, pageWidth: CGFloat) -> CGFloat {
        let sine = sin(spacing.radians)
        let cosine = cos(spacing.radians)
        // Half the width of a phone turned `spacing`: its bounding box, which is what reaches
        // across towards the page.
        let turnedHalfWidth = (phone.width * cosine + phone.height * sine) / 2
        let clearing = (pageWidth / 2 + turnedHalfWidth + edgeMargin) / sine
        return max(hubRatio * phone.height, clearing)
    }

    /// The hub as a point in the phone's own frame, for `rotationEffect(_:anchor:)`: centred
    /// across it, and `hubDistance` below its middle, well past its bottom edge.
    static func hubAnchor(phone: CGSize, hubDistance: CGFloat) -> UnitPoint {
        guard phone.height > 0 else { return .center }
        return UnitPoint(x: 0.5, y: 0.5 + hubDistance / phone.height)
    }
}

// MARK: - What the screens show

/// The numbers the three screens in the phone draw, in one place so the screens tell one story:
/// the tank's walk is the plan's goal for today, and the plan's week ends on that walk.
///
/// **Every figure is the app's own arithmetic on an example reader**, which is the rule for any
/// number the tour shows. The tank is the placement page's sample tank - page one's betta a stage
/// short of grown, four days into a first tank, three quarters of the way through a walk of
/// 4,800 of 6,400 steps - and the plan rises from 4,800 a day to that 6,400 by the plan's own
/// rise, which is half the way to 8,000.
enum OnboardingConceptSample {

    /// The first slide's tank: page one's betta in the water its carousel tank is drawn in,
    /// `quiet-pond`, as the placement page builds its tank.
    static var tank: WatchTankSnapshot {
        OnboardingShowcase.placementSnapshot(
            species: OnboardingShowcase.pageOneSpecies,
            name: nil,
            journeyID: BundledJourneyRepository.JourneyID.quietPond,
            now: PhoneMockupClock.date
        )
    }

    /// Today's walk on the tank, which the plan's week ends on.
    static var walk: DailyWalk {
        tank.dailyWalk ?? DailyWalk(day: DayKey(PhoneMockupClock.date), steps: 4_800, goal: 6_400)
    }

    /// What keeping today's walk up buys the betta, which the tank writes under the walk: the
    /// tank's own `DailyWalkProjection`, for this tank and this walk. The betta grows up tomorrow.
    static var projection: DailyWalkProjection? {
        let snapshot = Self.tank
        guard let running = snapshot.tank else { return nil }
        return DailyWalkProjection(
            walk: walk,
            stepDelta: snapshot.tankStepDelta,
            tankOrdinal: running.tankOrdinal,
            growthSegmentsPerBar: running.growthSegmentsPerBar
        )
    }

    /// The daily goal the plan started at, the tour's own example on its plan page.
    static let planStartGoal = 4_800

    /// Today's goal: the walk's.
    static var planTodayGoal: Int { walk.goal }

    /// How far the plan's bar is filled: from where it started to 8,000, the Progress tab's rule.
    static var planFraction: Double {
        WalkPlanProjection.fractionOfTheWay(fromGoal: planStartGoal, toGoal: planTodayGoal)
    }

    /// The goals met since the plan started: two and a half weeks of a plan mostly walked.
    static let goalsMet = 12

    /// One day of the Progress tab's week, as its ring draws it.
    struct Day: Hashable, Sendable {
        /// How much of the day's goal was walked.
        let fraction: Double
        /// The day met its goal, which draws the check.
        let isMet: Bool
        /// Today, whose initial is drawn bold.
        let isToday: Bool
    }

    /// This week in the locale's order: four days met, one short of its goal, today as far as the
    /// tank's walk has got, and a day still to come.
    static var week: [Day] {
        [
            Day(fraction: 1, isMet: true, isToday: false),
            Day(fraction: 1, isMet: true, isToday: false),
            Day(fraction: 0.6, isMet: false, isToday: false),
            Day(fraction: 1, isMet: true, isToday: false),
            Day(fraction: 1, isMet: true, isToday: false),
            Day(fraction: walk.fraction, isMet: walk.isMet, isToday: true),
            Day(fraction: 0, isMet: false, isToday: false),
        ]
    }

    /// The Gallery's count: eleven species raised of every one in the catalog.
    static let speciesCollected = 11
    static var speciesTotal: Int { BundledSpeciesRepository().allSpecies().count }

    /// Which of the Gallery's first nine slots have been raised, in the grid's own order.
    private static let collectedPattern = [true, true, true, true, false, true, false, true, false]

    /// The Gallery's first nine slots: the catalog in the grid's order - biome by biome, each
    /// biome's species in catalog order - and whether each has been raised.
    static var galleryTiles: [(species: Species, isCollected: Bool)] {
        let repository = BundledSpeciesRepository()
        let species = SpeciesTheme.allCases.flatMap { repository.species(in: $0) }
        return zip(species.prefix(collectedPattern.count), collectedPattern).map { (species: $0, isCollected: $1) }
    }
}
