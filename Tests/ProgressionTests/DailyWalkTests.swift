import Foundation
import Models
import Testing

@testable import Progression

/// Covers today's walk: the goal a week of history sets (`DailyWalkGoal`), the walk the
/// tank draws under its steps bar (`DailyWalk`), and what keeping it up buys the creature
/// (`DailyWalkProjection`). The tank's own tests cover when the walk is read and cheered;
/// these cover the numbers it shows.
struct DailyWalkTests {

    // MARK: - Goal

    /// A few minutes more than the reader already walks: enough to be a goal, small enough
    /// to be met on an ordinary day - and never a fixed number that is out of reach for one
    /// reader and meaningless to another.
    @Test("the goal is the reader's average plus five minutes of walking, never under the floor")
    func goalFollowsTheAverage() {
        #expect(DailyWalkGoal.steps(forAverage: 4_300) == 4_800)
        #expect(DailyWalkGoal.steps(forAverage: 12_000) == 12_500)
        // A week of desk days cannot set a goal met by walking to the kettle.
        #expect(DailyWalkGoal.steps(forAverage: 300) == DailyWalkGoal.minimumSteps)
    }

    /// The goal reads the week the same way onboarding's plan page and the paywall's walking card
    /// do, so the plan shown before the price is the goal the tank sets.
    @Test("a week with too little in it sets the starter goal")
    func goalFromHistory() {
        #expect(DailyWalkGoal.steps(history: Self.days([4_200, 4_400, 0, 4_300, 4_250, 4_350, 4_300]), activity: nil) == 4_800)
        #expect(DailyWalkGoal.steps(history: Self.days([5_000, 5_000]), activity: nil) == DailyWalkGoal.starterSteps(for: nil))
        #expect(DailyWalkGoal.steps(history: [], activity: nil) == DailyWalkGoal.starterSteps(for: nil))
    }

    /// Until Health has a week to read, the goal starts where the reader said their days are,
    /// on the onboarding tour's activity page - and at roughly what an average person walks
    /// for a reader who was never asked, who answered "some walking" in all but name.
    @Test(
        "the starter goal follows how active the reader said their days are, and is 5,000 without an answer",
        arguments: [
            (nil, 5_000),
            (.sitting, 3_500),
            (.someWalking, 5_000),
            (.onFeet, 7_500),
            (.very, 10_000),
        ] as [(OnboardingProfile.Activity?, Int)]
    )
    func starterGoalFollowsTheAnswer(activity: OnboardingProfile.Activity?, goal: Int) {
        #expect(DailyWalkGoal.starterSteps(for: activity) == goal)
        #expect(DailyWalkGoal.steps(history: Self.days([5_000, 5_000]), activity: activity) == goal)
        #expect(DailyWalkGoal.steps(history: [], activity: activity) == goal)
    }

    /// The answer is how the reader sees their days; a week of steps is what they actually
    /// walk. So a week that has something to say always sets the goal, whatever the answer -
    /// above it or below it.
    @Test("a week of history always wins over the answer", arguments: OnboardingProfile.Activity.allCases)
    func historyWinsOverTheAnswer(activity: OnboardingProfile.Activity) {
        #expect(DailyWalkGoal.steps(history: Self.days([4_300, 4_300, 4_300, 4_300]), activity: activity) == 4_800)
        #expect(DailyWalkGoal.steps(history: Self.days([12_000, 12_000, 12_000]), activity: activity) == 12_500)
    }

    // MARK: - Today's walk

    /// One read covers the week and today; today is the steps, the rest sets the goal - and a
    /// big today does not lift today's own goal, which would move the finish line while
    /// somebody was walking towards it.
    @Test("one read: today's bucket is the steps, the week before it sets the goal")
    func walkSplitsTheRead() {
        let counts = Self.days([4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 4_300], today: 9_000)
        let walk = DailyWalk(dailyCounts: counts, today: Self.now, calendar: Self.calendar, activity: nil)
        #expect(walk == DailyWalk(day: Self.today, steps: 9_000, goal: 4_800))
    }

    @Test("no bucket for today reads as nothing walked yet")
    func walkWithoutToday() {
        let counts = Self.days([4_300, 4_300, 4_300])
        let walk = DailyWalk(dailyCounts: counts, today: Self.now, calendar: Self.calendar, activity: nil)
        #expect(walk.steps == 0)
        #expect(walk.goal == 4_800)
        #expect(!walk.isMet)
    }

    /// A new phone has today and little else. Today's steps are still today's, and the goal
    /// they are measured against comes from the answer - and never from today, which would
    /// move the finish line while somebody was walking towards it.
    @Test("a read with too little of the week before today takes its goal from the answer, never from today")
    func walkWithAThinWeekTakesTheAnswer() {
        let counts = Self.days([0, 0, 0, 0, 0, 3_000, 2_800], today: 9_000)
        let walk = DailyWalk(dailyCounts: counts, today: Self.now, calendar: Self.calendar, activity: .onFeet)
        #expect(walk == DailyWalk(day: Self.today, steps: 9_000, goal: 7_500))
    }

    @Test("met at the goal, and the ring never overfills")
    func metAndFraction() {
        let under = DailyWalk(day: Self.today, steps: 2_400, goal: 4_800)
        #expect(!under.isMet)
        #expect(under.stepsLeft == 2_400)
        #expect(under.fraction == 0.5)

        let exact = DailyWalk(day: Self.today, steps: 4_800, goal: 4_800)
        #expect(exact.isMet)
        #expect(exact.stepsLeft == 0)

        let over = DailyWalk(day: Self.today, steps: 9_600, goal: 4_800)
        #expect(over.stepsLeft == 0)
        #expect(over.fraction == 1)
    }

    /// Rounded up so a few steps short is never "no minutes", and past ten minutes to a
    /// multiple of five, because the line says "about".
    @Test(
        "minutes left round up, and to fives past ten",
        arguments: [
            (4_799, 1),
            (3_850, 10),
            (3_750, 15),
            (2_900, 20),
            (4_800, 0),
        ]
    )
    func minutesLeft(steps: Int, minutes: Int) {
        #expect(DailyWalk(day: Self.today, steps: steps, goal: 4_800).minutesLeft == minutes)
    }

    /// The week `StepPace` reads, plus today: from a day start seven days back to the start
    /// of tomorrow, so today's partial count comes out of the same read.
    @Test("the read covers the week before today, and today")
    func windowCoversWeekAndToday() {
        let window = DailyWalk.window(endingAt: Self.now, calendar: Self.calendar)
        let startOfToday = Self.calendar.startOfDay(for: Self.now)
        #expect(window.from == Self.calendar.date(byAdding: .day, value: -7, to: startOfToday))
        #expect(window.to == Self.calendar.date(byAdding: .day, value: 1, to: startOfToday))
    }

    // MARK: - Projection

    /// A first tank of a five-stage creature: four segments over 40,000 steps, so lines at
    /// 10,000, 20,000, 30,000 and 40,000.
    private static func projection(
        steps: Int = 2_900,
        goal: Int = 4_800,
        stepDelta: Int,
        tankOrdinal: Int = 1,
        segments: Int = 4
    ) -> DailyWalkProjection? {
        DailyWalkProjection(
            walk: DailyWalk(day: today, steps: steps, goal: goal),
            stepDelta: stepDelta,
            tankOrdinal: tankOrdinal,
            growthSegmentsPerBar: segments
        )
    }

    @Test("finishing today's walk crosses the line: today")
    func projectionToday() {
        // 1,000 to the 10,000 line, and 1,900 of today's walk still to go.
        #expect(Self.projection(stepDelta: 9_000)
            == DailyWalkProjection(milestone: .nextStage, daysFromToday: 0))
    }

    @Test("past today, the rest is walked at the goal a day")
    func projectionDaysOut() {
        // 8,000 to the line: 1,900 today, then 6,100 at 4,800 a day - two days.
        #expect(Self.projection(stepDelta: 2_000)
            == DailyWalkProjection(milestone: .nextStage, daysFromToday: 2))
        // Met already, so nothing more today: 4,000 to the line is tomorrow.
        #expect(Self.projection(steps: 5_200, stepDelta: 26_000)
            == DailyWalkProjection(milestone: .nextStage, daysFromToday: 1))
    }

    /// Standing on a line counts as having reached it, so the next one is a whole segment
    /// away - the same floor `stepsSegment` takes.
    @Test("a count on a line projects to the next one")
    func projectionFromALine() {
        #expect(Self.projection(stepDelta: 10_000)
            == DailyWalkProjection(milestone: .nextStage, daysFromToday: 2))
    }

    @Test("the last line is the creature growing up")
    func projectionGrowsUp() {
        #expect(Self.projection(stepDelta: 30_000)
            == DailyWalkProjection(milestone: .growsUp, daysFromToday: 2))
    }

    /// A budget that does not divide by its segments: the line has to be the first count
    /// `stepsSegment` actually lights, not the floor of the division, or the projection
    /// would promise a stage one step early.
    @Test("an uneven budget projects to the first count that lights the segment")
    func projectionUnevenBudget() {
        // A second tank's 50,000 over three segments lights the first at 16,667.
        #expect(ProgressionBudgets.stepsSegment(stepDelta: 16_666, tankOrdinal: 2, segmentsPerBar: 3) == 0)
        #expect(ProgressionBudgets.stepsSegment(stepDelta: 16_667, tankOrdinal: 2, segmentsPerBar: 3) == 1)
        #expect(Self.projection(steps: 4_799, stepDelta: 16_666, tankOrdinal: 2, segments: 3)
            == DailyWalkProjection(milestone: .nextStage, daysFromToday: 0))
        // One step on, the next line is 33,334 - a whole segment out.
        #expect(Self.projection(steps: 4_799, stepDelta: 16_667, tankOrdinal: 2, segments: 3)
            == DailyWalkProjection(milestone: .nextStage, daysFromToday: 4))
    }

    /// Nothing honest to say: a full bar, no goal, or a stage further off than a week - a
    /// slow pace gets no line rather than a discouraging one.
    @Test("no projection for a full bar, no goal, or a stage more than six days out")
    func noProjection() {
        #expect(Self.projection(stepDelta: 40_000) == nil)
        #expect(Self.projection(stepDelta: 55_000) == nil)
        #expect(Self.projection(steps: 0, goal: 0, stepDelta: 2_000) == nil)
        // 10,000 to the first line at 1,300 a day, today's included: seven days, not said.
        #expect(Self.projection(steps: 0, goal: 1_300, stepDelta: 0) == nil)
        // At 1,500 a day it is six, the furthest that is.
        #expect(Self.projection(steps: 0, goal: 1_500, stepDelta: 0)
            == DailyWalkProjection(milestone: .nextStage, daysFromToday: DailyWalkProjection.longestDays))
    }

    // MARK: - Fixtures

    /// UTC, so day boundaries do not move with the machine the suite runs on.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }()

    /// 2026-09-23 15:30 UTC.
    private static let now = Date(timeIntervalSince1970: 1_790_177_400)

    private static var today: DayKey { DayKey(now, calendar: calendar) }

    /// The days before today, oldest first, then today when `today` is given - the shape
    /// one read of `DailyWalk.window(endingAt:calendar:)` returns.
    private static func days(_ history: [Int], today todaySteps: Int? = nil) -> [DayCount] {
        let startOfToday = calendar.startOfDay(for: now)
        var counts = history.enumerated().map { offset, count in
            let day = calendar.date(byAdding: .day, value: offset - history.count, to: startOfToday) ?? startOfToday
            return DayCount(day: DayKey(day, calendar: calendar), count: count)
        }
        if let todaySteps {
            counts.append(DayCount(day: DayKey(startOfToday, calendar: calendar), count: todaySteps))
        }
        return counts
    }
}
