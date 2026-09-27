#if os(iOS)
import Foundation
import Models
import Progression
import Testing

@testable import AppDependencies
@testable import Progress

/// Pins what the 06_Progress App Store frame draws from the DEBUG HealthKit mock's curated history,
/// and what the hero frames draw under their tanks from it.
///
/// A listing image is a claim about the product, and every number on this one is the tab's own
/// arithmetic over the curated days - so the claim is checked here, against the same models the
/// tab draws, rather than on a screenshot nobody measures: a plan that started at 4,800 a day and
/// is half the way to 8,000 at 6,400, 31 goals met, this week mostly met and today's met, Changes
/// up over every period, activity on its way to moderate, and a companion partway up its ladder
/// with every stage it has reached dated.
///
/// The frame is captured on whatever day the lane runs, so the week is checked from every weekday
/// in both week orders. On a pinned calendar: UTC, with Sunday 27 September 2026 at noon as now.
struct CuratedHistoryTests {

    // MARK: - The plan

    /// The plan the 06_Progress seed seats six weeks back starts at 4,800 a day and has come half
    /// the way to 8,000: today's goal is 6,400, met, with 23 days of the plan left to walk.
    @Test("the plan started at 4,800 and today's 6,400 is half the way to 8,000")
    func planIsHalfway() throws {
        let plan = ProgressPlan(history: Self.history(), today: Self.today(), startedOn: Self.planStart())

        let start = try #require(plan.start)
        #expect(start.day == Self.today().adding(days: -42, in: Self.calendar))
        #expect(start.goal == 4_800)
        #expect(plan.todayGoal == 6_400)
        #expect(plan.percentOfTheWay == 50)
        #expect(plan.daysToTarget == 23)
        #expect(plan.walk.isMet)
    }

    /// The solid line on Plan progress only ever rises: a dip would read as the plan going back,
    /// which the history was shaped never to show.
    @Test("the plan's line only rises")
    func planLineOnlyRises() throws {
        let plan = ProgressPlan(history: Self.history(), today: Self.today(), startedOn: Self.planStart())

        let goals = plan.walked.map(\.steps)
        #expect(goals.count == 43)
        #expect(goals.first == 4_800)
        #expect(goals.last == 6_400)
        #expect(zip(goals, goals.dropFirst()).allSatisfy { $0 <= $1 }, "\(goals)")
    }

    // MARK: - Goals met

    /// Five of every seven days meet their goal and two fall short, keyed on days ago rather than on
    /// weekdays: so whichever day the capture runs on, the count is 31, today is met, and the week
    /// shown so far holds at most two days partway - mostly met.
    @Test(
        "31 goals met and this week mostly met, from any weekday in either week order",
        arguments: 0..<7, [1, 2]
    )
    func goalsMetFromAnyWeekday(daysLater: Int, firstWeekday: Int) throws {
        var calendar = Self.calendar
        calendar.firstWeekday = firstWeekday
        let now = try #require(calendar.date(byAdding: .day, value: daysLater, to: Self.now))
        let today = DayKey(now, calendar: calendar)
        let history = Self.history(now: now, calendar: calendar)

        let goalsMet = ProgressGoalsMet(
            history: history,
            today: today,
            startedOn: MockHealthKitService.curatedPlanStart(calendar: calendar, now: now)
        )

        #expect(goalsMet.count == 31)
        let shown = goalsMet.week.filter { $0.day <= today }
        #expect(shown.last?.isToday == true)
        #expect(shown.last?.isMet == true)
        #expect(shown.filter { !$0.isMet }.count <= 2, "\(shown.map(\.status))")
    }

    /// The last seven days: two short of their goal, three and six days ago, and the rest met.
    @Test("the last week: five met, two part of the way")
    func lastWeek() throws {
        let history = Self.history()
        let met = try (0...6).map { daysAgo in
            try history.isGoalMet(on: #require(Self.today().adding(days: -daysAgo, in: Self.calendar)))
        }
        #expect(met == [true, true, true, false, true, true, false])
    }

    // MARK: - Changes and Activity level

    /// Up over the last 7, 30 and 90 days against the days before them, and 1,600 a day since the
    /// plan started: the week before today at 5,900 against the week before the plan at 4,300.
    @Test("changes are up over every period, and 1,600 a day since the plan started")
    func changesAreUp() throws {
        let changes = ProgressChanges(history: Self.history(), today: Self.today(), startedOn: Self.planStart())

        #expect(changes.rows.map(\.period) == [.days(7), .days(30), .days(90), .sincePlanStarted])
        #expect(changes.rows.allSatisfy { $0.direction == .up })
        let since = try #require(changes.sincePlanStarted)
        #expect(since.recentAverage == 5_900)
        #expect(since.earlierAverage == 4_300)
        #expect(since.difference == 1_600)
    }

    /// The last 30 days are light activity, and the plan's 8,000 takes the reader to moderate.
    @Test("the last 30 days are light activity, and the plan takes the reader to moderate")
    func activityLevel() throws {
        let level = try #require(ProgressActivityLevel(history: Self.history(), today: Self.today()))

        #expect(level.yourSteps == 5_500)
        #expect(level.yourBand == .light)
        #expect(level.headline == .takesYouTo(.moderate))
    }

    /// Personal bests' best day is the history's one big outing, eight weeks back - recent, and
    /// before the plan's first goal was set, so it moves nothing on the plan.
    @Test("the best day is the outing eight weeks back")
    func bestDay() throws {
        let series = Self.history().dailyCounts
        let best = try #require(ProgressFeature.metricBests(from: series, today: Self.today(), calendar: Self.calendar).bestDay)

        #expect(best.day == Self.today().adding(days: -58, in: Self.calendar))
        #expect(best.value > 14_000)
    }

    /// A little more every week makes the last seven days the best week in the history, so the
    /// frame's Personal bests tags it New, from whichever day the capture runs on; the outing
    /// eight weeks back is never new. Whether the best month is new depends on the date - this
    /// month once it outwalks the last, or the last in the first days after it ends - so it is left
    /// to the date.
    @Test("the best week is the last seven days, and new; the best day is not", arguments: 0..<7)
    func newRecords(daysLater: Int) throws {
        let now = try #require(Self.calendar.date(byAdding: .day, value: daysLater, to: Self.now))
        let today = DayKey(now, calendar: Self.calendar)
        let series = Self.history(now: now).dailyCounts
        let bests = ProgressFeature.metricBests(from: series, today: today, calendar: Self.calendar)

        #expect(bests.bestWeek?.day == today.adding(days: -6, in: Self.calendar))
        #expect(bests.isNew(.week))
        #expect(bests.bestDay?.day == today.adding(days: -58, in: Self.calendar))
        #expect(!bests.isNew(.day))
    }

    // MARK: - Your companion

    /// The seed's goldfish, a week into tank #15, started at half past seven six days ago, its live
    /// count the steps the history holds since then: a juvenile reached yesterday, the fry two days
    /// after the tank started, and the sub-adult due tomorrow - partway up its ladder, every stage it
    /// has reached dated.
    @Test("the goldfish is a juvenile, every stage reached dated, the sub-adult due tomorrow")
    func companionIsPartwayUp() throws {
        let tank = try Self.goldfish()
        let history = Self.history()
        let today = Self.today()
        let tomorrow = try #require(Self.calendar.date(byAdding: .day, value: 1, to: Self.calendar.startOfDay(for: Self.now)))

        let companion = ProgressCompanion(
            tank: tank,
            dailySteps: MockHealthKitService.curatedStepsSeries(
                since: tank.startedAt, to: tomorrow, calendar: Self.calendar, now: Self.now
            ),
            stepDelta: MockHealthKitService.curatedSteps(since: tank.startedAt, calendar: Self.calendar, now: Self.now),
            walk: DailyWalk(day: today, steps: history.steps(on: today), goal: history.goal(on: today)),
            today: today,
            daysToComplete: nil,
            calendar: Self.calendar
        )

        func daysAgo(_ days: Int) -> DayKey? { today.adding(days: -days, in: Self.calendar) }
        #expect(companion.currentIndex == 2)
        #expect(companion.stages.map(\.status) == [
            .reached(daysAgo(6)),
            .reached(daysAgo(4)),
            .reached(daysAgo(1)),
            .next(daysFromToday: 1),
            .later,
        ])
        #expect(companion.stages.map(\.isCurrent) == [false, false, true, false, false])
    }

    /// The live count the seed gives the tank is the sum of the days Your companion reads, so the
    /// tank and the card agree about the stage.
    @Test("the tank's count is the sum of its days")
    func tankCountIsItsDays() throws {
        let tank = try Self.goldfish()
        let tomorrow = try #require(Self.calendar.date(byAdding: .day, value: 1, to: Self.calendar.startOfDay(for: Self.now)))
        let days = MockHealthKitService.curatedStepsSeries(
            since: tank.startedAt, to: tomorrow, calendar: Self.calendar, now: Self.now
        )

        #expect(days.count == 7)
        #expect(MockHealthKitService.curatedSteps(since: tank.startedAt, calendar: Self.calendar, now: Self.now)
                == days.reduce(0) { $0 + $1.count })
    }

    // MARK: - The hero frames

    /// 01_Hero and 04_FloodedForest draw today's walk under their tanks from the same history, read
    /// the way the tank reads it: today is over its goal, so the frames show the check.
    @Test("today's walk under a tank is met")
    func todaysWalkIsMet() {
        let window = DailyWalk.window(endingAt: Self.now, calendar: Self.calendar)
        let walk = DailyWalk(
            dailyCounts: MockHealthKitService.curatedStepsSeries(
                from: window.from, to: window.to, calendar: Self.calendar, now: Self.now
            ),
            today: Self.now,
            calendar: Self.calendar,
            activity: nil
        )

        #expect(walk.goal == 6_400)
        #expect(walk.isMet)
    }

    // MARK: - Fixtures

    /// Sunday, 27 September 2026, at noon, in UTC.
    private static let now = Date(timeIntervalSince1970: 1_790_510_400)

    /// Gregorian in UTC, so no day in the history is 23 or 25 hours long.
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }

    private static func today() -> DayKey {
        DayKey(now, calendar: calendar)
    }

    /// The day the seed seats as the plan's start.
    private static func planStart() -> DayKey {
        MockHealthKitService.curatedPlanStart(calendar: calendar, now: now)
    }

    /// The curated history over the tab's ten-year read, through today.
    private static func history(now: Date = Self.now, calendar: Calendar = Self.calendar) -> WalkPlanHistory {
        let todayStart = calendar.startOfDay(for: now)
        let from = calendar.date(byAdding: .year, value: -10, to: todayStart) ?? todayStart
        let to = calendar.date(byAdding: .day, value: 1, to: todayStart) ?? todayStart
        return WalkPlanHistory(
            dailyCounts: MockHealthKitService.curatedStepsSeries(from: from, to: to, calendar: calendar, now: now),
            activity: nil,
            calendar: calendar
        )
    }

    /// The seed's tank: a goldfish, tank #15, started at half past seven six days before now.
    private static func goldfish() throws -> Tank {
        let species = try #require(BundledSpeciesRepository().species(id: "goldfish"))
        let journey = BundledJourneyRepository().defaultJourney(for: .freshwater)
        let sixDaysAgo = try #require(calendar.date(byAdding: .day, value: -6, to: now))
        let startedAt = try #require(calendar.date(bySettingHour: 7, minute: 30, second: 0, of: sixDaysAgo))
        return Tank(
            startedAt: startedAt,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 15,
            companionSpecies: species,
            journeyID: journey.id,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: "Goldie"
        )
    }
}
#endif
