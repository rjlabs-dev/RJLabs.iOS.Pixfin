import AppDependencies
import Models
import Progression
import SharedUI
import SwiftUI

// MARK: - The slides

/// The three screens page one's device turns through, each with the label and headline under it:
/// the tank, the plan and the collection - what walking grows, what it asks of the reader, and
/// where the creatures go once they are grown.
///
/// **The reference app's first page, with Pixfin's screens in the device.** A drawn iPhone, or on
/// an iPad a drawn iPad, on a wheel whose hub is far below it: every
/// `OnboardingConceptCarousel.interval` it swings out to the left and the next slide's device
/// swings in from the right, while the words under it crossfade in place. Always the same way
/// round, so the last slide turns on to the first rather than back through the middle.
enum OnboardingConceptSlide: Int, CaseIterable, Hashable, Sendable {
    case tank, plan, collection

    /// The slide on the device after `turns` turns from the first. A VoiceOver swipe can turn the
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
///
/// **An iPad turns iPads on the same wheel.** Everything here is in the device's own size
/// (`deviceSize(forHeight:device:)`), so a squarer drawing only moves the hub further down, where
/// its wider neighbours still clear the page's edges.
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

    /// The device's size at `height`: the drawing's own proportions, a tall iPhone's or a squarer
    /// iPad's.
    static func deviceSize(forHeight height: CGFloat, device: MockupDevice) -> CGSize {
        let size = device.size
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

    /// How far below the device's centre the hub is: `hubRatio` device heights, or more where that
    /// would leave a neighbouring device at rest on a page `pageWidth` wide.
    ///
    /// **Only a page wide for its device moves it.** A neighbour is `spacing` round the wheel, so
    /// its centre is `sin(spacing)` hub distances across from the device on screen, less half the
    /// width of the neighbour turned that far. On most phones `hubRatio` already carries it past
    /// the edge. An SE-sized phone's short screen holds its phone down to about 330 pt, and an
    /// iPad's drawing is squarer than a phone's, so turned that far it reaches further across; on
    /// both the hub goes further down until the neighbours clear the edge too, which flattens the
    /// swing a little.
    static func hubDistance(device: CGSize, pageWidth: CGFloat) -> CGFloat {
        let sine = sin(spacing.radians)
        let cosine = cos(spacing.radians)
        // Half the width of a device turned `spacing`: its bounding box, which is what reaches
        // across towards the page.
        let turnedHalfWidth = (device.width * cosine + device.height * sine) / 2
        let clearing = (pageWidth / 2 + turnedHalfWidth + edgeMargin) / sine
        return max(hubRatio * device.height, clearing)
    }

    /// The hub as a point in the device's own frame, for `rotationEffect(_:anchor:)`: centred
    /// across it, and `hubDistance` below its middle, well past its bottom edge.
    static func hubAnchor(device: CGSize, hubDistance: CGFloat) -> UnitPoint {
        guard device.height > 0 else { return .center }
        return UnitPoint(x: 0.5, y: 0.5 + hubDistance / device.height)
    }
}

// MARK: - What the screens show

/// The numbers the three screens in the device draw, in one place so the screens tell one story:
/// an example reader five weeks into their plan, on the ninth day of raising a Shubunkin, with
/// every species in the catalog raised before it.
///
/// **Only the steps are written down** (`dailySteps`), and every figure on the screens is the
/// app's own arithmetic on them, which is the rule for any number the tour shows. The tank's
/// count and its day, the days its companion reached each stage, today's walk and its goal, the goal
/// the plan started at and every one since, how far it has come and the day it reaches 8,000 are
/// all worked out by the code the tank and the Progress tab run (`WalkPlanHistory`,
/// `WalkPlanProjection`, `StageDays`, `DailyWalkProjection`), so the screens agree with each other
/// and with the app, and change together. The Gallery adds the one other thing written down, which
/// creatures the reader raised (`timesRaised`, `latestColours`); its days active are worked out
/// from those and the steps (`daysActive(creaturesRaised:)`).
///
/// **Dated from the moment the device is drawn** (`now`), so the days on its screens are the
/// reader's own - the plan started five weeks before today, the goldfish became a sub-adult
/// yesterday, and the plan reaches 8,000 on a day still to come - rather than a fixed calendar
/// that ages with the build. The steps are kept by how many days ago they were walked, so the
/// numbers are the same on every day and only the dates move. Snapshots pin the moment
/// (`OnboardingScreenContent.forcedToday`).
///
/// **Shaped to read as somebody's real weeks**, since a plan that climbs in a straight line from
/// round number to round number reads as a demo: a short day or two every week and a long walk
/// most weeks, two quiet days in a row that pull the goal back for a week and a long walk that
/// lifts it again, and a morning's steps by the device's 9:41. So the goal climbs unevenly from
/// 4,900 a day to 6,300, 45% of the way to 8,000, and the goldfish is a stage short of grown on day
/// 9, with a day's walk to go.
struct OnboardingConceptSample: Sendable {

    // MARK: The reader's walking

    /// The steps the reader walked each day, oldest first, the last being today's by 9:41: the
    /// week before their plan, which set its first goal, then the plan's five weeks. A row a week,
    /// each starting on today's weekday.
    static let dailySteps = [
        4_210, 3_760, 4_830, 4_520, 5_340, 3_480, 4_660, // The week before the plan: 4,400 a day.
        5_710, 3_240, 5_880, 5_390, 6_620, 2_480, 5_510,
        6_090, 3_380, 6_170, 5_820, 6_790, 2_760, 5_870,
        6_240, 3_810, 6_460, 5_930, 7_020, 3_050, 3_870, // The last two: two quiet days in a row.
        6_330, 3_920, 6_540, 6_020, 7_310, 3_410, 6_940, // The last: a long walk, the tank's first day.
        6_610, 3_870, 6_720, 6_280, 7_390, 3_260, 6_560,
        3_120, // Today, so far.
    ]

    /// How many days ago the plan started: five weeks, the day after the first row.
    static let planAgeDays = 35

    /// The moment the device shows: the day its screens are dated from, and on an iPad the day
    /// its status bar shows.
    let now: Date
    /// The calendar the reader's days are counted in, as the tank and the Progress tab count them.
    let calendar: Calendar
    /// Today: `now`'s day.
    let today: DayKey
    /// The plan over the reader's days: the goal on each, set as the tank sets today's.
    let history: WalkPlanHistory

    init(now: Date, calendar: Calendar = .current) {
        let today = DayKey(now, calendar: calendar)
        let last = Self.dailySteps.count - 1
        let dailyCounts = Self.dailySteps.enumerated().compactMap { index, count in
            today.adding(days: index - last, in: calendar).map { DayCount(day: $0, count: count) }
        }
        self.now = now
        self.calendar = calendar
        self.today = today
        self.history = WalkPlanHistory(dailyCounts: dailyCounts, activity: nil, calendar: calendar)
    }

    /// The reader's days as Health would return them: one a day, oldest first, ending today.
    var dailyCounts: [DayCount] { history.dailyCounts }

    /// The day the plan started.
    var planStart: DayKey { today.adding(days: -Self.planAgeDays, in: calendar) ?? today }

    /// Today's walk, 3,120 of 6,300: the tank's ring and line under its steps bar, and the number
    /// Your plan leads with.
    var walk: DailyWalk {
        DailyWalk(day: today, steps: history.steps(on: today), goal: history.goal(on: today))
    }

    // MARK: The tank

    /// The goldfish's tank is the one after the 38 creatures the Gallery counts, so it asks for the
    /// 60,000 steps every tank from the third on does.
    static var tankOrdinal: Int { gallery.creaturesRaised + 1 }

    /// How many days ago the tank started: eight, the morning of a long walk, so today is
    /// its day 9.
    static let tankAgeDays = 8

    /// The same tank whenever the device is drawn, rather than a new one each time.
    private static let tankID = UUID(uuidString: "5A3B7C1E-9D24-4F6A-8B0E-2C7D1F4E6A93") ?? UUID()

    /// When it started: 7:52 that morning, before any of the day's steps.
    var tankStartedAt: Date {
        let day = today.adding(days: -Self.tankAgeDays, in: calendar)?.start(in: calendar) ?? now
        return calendar.date(byAdding: DateComponents(hour: 7, minute: 52), to: day) ?? day
    }

    /// The tank's days, from its first through today, as `HealthKitService.dailySteps(since:to:)`
    /// returns them. It started before the day's walking, so its first day holds all of it.
    var tankDays: [DayCount] {
        let first = DayKey(tankStartedAt, calendar: calendar)
        return dailyCounts.filter { $0.day >= first }
    }

    /// The first slide's tank after today's steps: a sub-adult Shubunkin at 50,750 of 60,000 steps.
    /// The screen uses the species' suggested name.
    var tank: WatchTankSnapshot {
        guard let species = OnboardingShowcase.pageOneSpecies else { return .empty }
        return tank(
            of: species,
            journeyID: BundledJourneyRepository.JourneyID.stillWater,
            variantID: OnboardingShowcase.pageOneVariantID
        )
    }

    /// Start the growth preview on day 8, when the goldfish was still a juvenile before its walk.
    var tankBeforeStageUp: WatchTankSnapshot {
        var snapshot = tank
        guard let walk = snapshot.dailyWalk, let previous = tankDays.dropLast().last else { return snapshot }
        snapshot.currentLifetimeSteps -= walk.steps + previous.count
        snapshot.dayNumber -= 1
        snapshot.dailyWalk = DailyWalk(day: previous.day, steps: 0, goal: history.goal(on: previous.day))
        return snapshot
    }

    /// The same tank with another creature in it, in `journeyID`'s water (its theme's default
    /// scene for one the catalog lacks) and under `name` (its species' suggestion for an empty
    /// one). 50,750 of 60,000 steps is the stage before the last on every ladder the catalog
    /// has, from three stages to seven.
    func tank(
        of species: Species,
        journeyID: Journey.ID?,
        name: String = "",
        variantID: String? = nil
    ) -> WatchTankSnapshot {
        let journeys = BundledJourneyRepository()
        let journey = journeyID.flatMap { journeys.journey(id: $0) }
            ?? journeys.defaultJourney(for: species.theme)
        let tank = Tank(
            id: Self.tankID,
            startedAt: tankStartedAt,
            tankStartStepsSnapshot: 0,
            tankOrdinal: Self.tankOrdinal,
            companionSpecies: species,
            journeyID: journey.id,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: name,
            variantID: variantID
        )
        return .make(
            tank: tank,
            currentLifetimeSteps: tankDays.reduce(0) { $0 + $1.count },
            dailyWalk: walk,
            creaturesRaised: Self.gallery.creaturesRaised,
            daysActive: Self.gallery.daysActive,
            now: now,
            calendar: calendar
        )
    }

    /// The reader's own first tank with `species` in it, at `progress`: started on the morning of
    /// its first day, `progress.tankSteps` into the first tank's budget, today's walk at
    /// `progress.walkSteps` of its goal, and nothing raised before it. The paywall's showcase.
    func tank(of species: Species, journeyID: Journey.ID?, name: String, progress: CompanionTankProgress) -> WatchTankSnapshot {
        let journeys = BundledJourneyRepository()
        let journey = journeyID.flatMap { journeys.journey(id: $0) }
            ?? journeys.defaultJourney(for: species.theme)
        let firstDay = today.adding(days: 1 - progress.dayNumber, in: calendar)?.start(in: calendar) ?? now
        let startedAt = calendar.date(byAdding: DateComponents(hour: 7, minute: 52), to: firstDay) ?? firstDay
        let tank = Tank(
            id: Self.tankID,
            startedAt: startedAt,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            journeyID: journey.id,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: name
        )
        return .make(
            tank: tank,
            currentLifetimeSteps: min(progress.tankSteps, ProgressionBudgets.stepsBudget(forTankOrdinal: 1)),
            dailyWalk: DailyWalk(day: today, steps: progress.walkSteps, goal: progress.walkGoal),
            creaturesRaised: 0,
            daysActive: progress.dayNumber,
            now: now,
            calendar: calendar
        )
    }

    /// What keeping today's walk up buys the goldfish, which grows up tomorrow.
    var projection: DailyWalkProjection? {
        Self.projection(for: tank)
    }

    /// The projection for `snapshot`, for a screen that already holds the tank.
    static func projection(for snapshot: WatchTankSnapshot) -> DailyWalkProjection? {
        guard let running = snapshot.tank, let walk = snapshot.dailyWalk else { return nil }
        return DailyWalkProjection(
            walk: walk,
            stepDelta: snapshot.tankStepDelta,
            tankOrdinal: running.tankOrdinal,
            growthSegmentsPerBar: running.growthSegmentsPerBar
        )
    }

    // MARK: The Progress tab

    /// Goals met, at the top of the Progress tab, which an iPad's screen shows: the days from the
    /// plan's first through today that met their goal, as the tab counts them (`ProgressGoalsMet`,
    /// which the device cannot link). 23 of the plan's 36 days - most of the reader's walks and
    /// none of their short days - and not yet today, whose morning is short of its goal.
    var goalsMet: Int {
        history.goalsMet(from: planStart, through: today)
    }

    /// Your plan and Plan progress, worked out as the Progress tab works them out (`ProgressPlan`,
    /// which the device cannot link): today's goal, the goal on the plan's first day, the goal on
    /// every day since, and where walking the plan leads from today.
    struct Plan: Equatable, Sendable {
        /// Today's walk, whose goal is the number Your plan leads with.
        let walk: DailyWalk
        /// The plan's first day, which the chart's first date is.
        let startDay: DayKey
        /// The goal on that day: the left end of Your plan's bar, and the chart's first point.
        let startGoal: Int
        /// The goal each day from the first through today, counted from the first: the chart's
        /// solid line.
        let walked: [WalkPlanProjection.Point]
        /// From today to the day the goal reaches 8,000, on the same count: the dashed line.
        let rise: [WalkPlanProjection.Point]
        let todayIndex: Int
        /// How many days from today walking the plan takes the goal to 8,000, or `nil` once there.
        let daysToTarget: Int?

        var todayGoal: Int { walk.goal }

        /// How far the goal has come toward 8,000, in whole percent: Plan progress's pill.
        var percentOfTheWay: Int? {
            WalkPlanProjection.percentOfTheWay(fromGoal: startGoal, toGoal: todayGoal)
        }

        /// How much of Your plan's bar is filled.
        var barFraction: Double {
            WalkPlanProjection.fractionOfTheWay(fromGoal: startGoal, toGoal: todayGoal)
        }

        /// The day the dashed line reaches 8,000, on the chart's count.
        var arrivalIndex: Int? {
            daysToTarget.map { todayIndex + $0 }
        }
    }

    /// The plan five weeks in: 4,900 a day on its first day, 6,300 today, 45% of the way, and 8,000
    /// in 24 days.
    var plan: Plan {
        let walk = self.walk
        let goals = history.goals(from: planStart, through: today)
        let todayIndex = max(0, goals.count - 1)
        let daysToTarget = WalkPlanProjection.daysToTarget(fromGoal: walk.goal)
        let rise = daysToTarget == nil ? [] : WalkPlanProjection.curve(startingAt: walk.goal).map {
            WalkPlanProjection.Point(day: todayIndex + $0.day, steps: $0.steps)
        }
        return Plan(
            walk: walk,
            startDay: planStart,
            startGoal: goals.first?.count ?? walk.goal,
            walked: goals.enumerated().map { WalkPlanProjection.Point(day: $0.offset, steps: $0.element.count) },
            rise: rise,
            todayIndex: todayIndex,
            daysToTarget: daysToTarget
        )
    }

    /// Your companion, worked out as the Progress tab works it out (`ProgressCompanion`): the goldfish
    /// at every stage of its ladder, each one reached with the day it was reached, and the next with
    /// the day walking the plan gets it there.
    struct Companion: Equatable, Sendable {

        enum Status: Equatable, Sendable {
            /// Reached, on this day.
            case reached(DayKey?)
            /// The stage after today's, and how many days walking the plan takes to reach it.
            case next(daysFromToday: Int?)
            /// Further up the ladder.
            case later
        }

        struct Stage: Equatable, Sendable, Identifiable {
            let index: Int
            let stage: GrowthStage
            let status: Status
            /// Today's stage, which the ladder rings.
            let isCurrent: Bool

            var id: Int { index }

            var isReached: Bool {
                if case .reached = status { true } else { false }
            }
        }

        let species: Species
        let variantID: String?
        /// The name the reader gave it, empty for the sample companion.
        let name: String
        let currentIndex: Int
        let stages: [Stage]

        var currentStage: GrowthStage { species.growthStage(at: currentIndex) }
    }

    /// The goldfish's ladder runs from a hatchling on the tank's first day to a sub-adult yesterday,
    /// with its final stage due tomorrow.
    var companion: Companion? {
        let snapshot = tank
        guard let running = snapshot.tank else { return nil }
        let growth = StageDays(
            dailySteps: tankDays,
            tank: running,
            stepDelta: snapshot.tankStepDelta,
            today: today,
            calendar: calendar
        )
        let next = Self.projection(for: snapshot)?.daysFromToday
        let stages = running.companionSpecies.growthStages.enumerated().map { index, stage in
            let status: Companion.Status
            if index <= growth.currentIndex {
                status = .reached(growth.days[index])
            } else if index == growth.currentIndex + 1 {
                status = .next(daysFromToday: next)
            } else {
                status = .later
            }
            return Companion.Stage(index: index, stage: stage, status: status, isCurrent: index == growth.currentIndex)
        }
        return Companion(
            species: running.companionSpecies,
            variantID: running.variantID,
            name: running.companionName,
            currentIndex: growth.currentIndex,
            stages: stages
        )
    }

    // MARK: The Gallery

    /// The Gallery as the reader sees it: every species in the catalog in the Gallery's sections,
    /// each with how many of it they have raised and the colours the latest one wore, and the days
    /// they have been walking toward a creature.
    struct Gallery: Equatable, Sendable {

        /// One slot: a species, how many of it the reader has raised, and the colour morph the
        /// latest one wore, which the Gallery draws the species in, or `nil` for its own colours.
        struct Cell: Equatable, Sendable, Identifiable {
            let species: Species
            let timesRaised: Int
            let variantID: String?

            var id: String { species.id }
            var isCollected: Bool { timesRaised > 0 }
        }

        /// A biome's species, in catalog order.
        struct Section: Equatable, Sendable, Identifiable {
            let theme: SpeciesTheme
            let cells: [Cell]

            var id: SpeciesTheme { theme }
            var total: Int { cells.count }
            var collected: Int { cells.filter(\.isCollected).count }
            /// Every species in it raised, as a habitat is complete on the Gallery's header.
            var isComplete: Bool { total > 0 && collected == total }
        }

        /// In the order every surface draws the biomes (`SpeciesTheme.allCases`).
        let sections: [Section]
        /// The days the reader has walked toward a creature (`daysActive(creaturesRaised:)`).
        let daysActive: Int

        var speciesTotal: Int { sections.reduce(0) { $0 + $1.total } }
        var speciesCollected: Int { sections.reduce(0) { $0 + $1.collected } }
        var habitatTotal: Int { sections.count }
        var habitatsComplete: Int { sections.filter(\.isComplete).count }
        /// Every creature the reader has raised, a species raised three times counting three.
        var creaturesRaised: Int {
            sections.reduce(0) { total, section in total + section.cells.reduce(0) { $0 + $1.timesRaised } }
        }
    }

    /// How many of a species the reader has raised, where they raised it more than once: the three
    /// Freshwater fish they started on and the Amazon's angelfish, the aquarium fish they came back
    /// to. Every other species once, which is what makes the Gallery read 32 of 32.
    static let timesRaised: [String: Int] = ["goldfish": 3, "betta": 3, "guppy": 2, "angelfish": 2]

    /// The Gallery shows a Marble betta and every other species in its standard colours.
    static let latestColours: [String: String] = ["betta": "marble"]

    /// The reader's Gallery: 32 of 32 species and 5 of 5 habitats, 38 creatures raised over 516 days
    /// active. The same whenever the device is drawn: nothing in it counts from today.
    static let gallery = makeGallery()

    /// The catalog in the Gallery's own sections (`SpeciesCollection`, the join the Gallery grid is
    /// built on, here with no records, for its biomes and their order), each species with the
    /// reader's creatures of it.
    private static func makeGallery() -> Gallery {
        let catalog = BundledSpeciesRepository().allSpecies()
        let sections = SpeciesCollection.make(catalog: catalog, records: []).sections.map { section in
            Gallery.Section(
                theme: section.theme,
                cells: section.entries.map { entry in
                    Gallery.Cell(
                        species: entry.species,
                        timesRaised: timesRaised[entry.species.id] ?? 1,
                        variantID: latestColours[entry.species.id]
                    )
                }
            )
        }
        let raised = sections.reduce(0) { total, section in total + section.cells.reduce(0) { $0 + $1.timesRaised } }
        return Gallery(sections: sections, daysActive: daysActive(creaturesRaised: raised))
    }

    /// The days active a reader who has raised `creaturesRaised` creatures has, which the Gallery
    /// counts as every day a tank was running, and the reader's have run back to back.
    ///
    /// **Worked out from the steps, like every other number here.** Every day of `dailySteps`
    /// counts, since the current tank and the tanks before it were walked through all of them. Before
    /// those days, the rest of the steps the creatures took, at the pace of the week before the plan:
    /// 38 creatures' 2,250,000 steps on the tanks' own budgets, less the 172,420 the history walked
    /// before the current tank, is 473 days at 4,400 a day, so 516 in all. That is about 4,500 steps
    /// a day over the whole of it, which is how the reader walks.
    static func daysActive(creaturesRaised: Int) -> Int {
        let stepsToRaise = (0..<max(0, creaturesRaised)).reduce(0) {
            $0 + ProgressionBudgets.stepsBudget(forTankOrdinal: $1 + 1)
        }
        let daysBeforeTank = dailySteps.count - 1 - tankAgeDays
        let walkedBeforeTank = dailySteps.prefix(daysBeforeTank).reduce(0, +)
        let daysBeforePlan = dailySteps.count - 1 - planAgeDays
        let pace = max(1, dailySteps.prefix(daysBeforePlan).reduce(0, +) / max(1, daysBeforePlan))
        let stillToWalk = max(0, stepsToRaise - walkedBeforeTank)
        return dailySteps.count + (stillToWalk + pace - 1) / pace
    }
}
