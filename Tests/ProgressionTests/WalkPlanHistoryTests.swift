import Foundation
import Models
import Testing

@testable import Progression

/// Covers the plan over time: the goal on any day, whether a day met it, how many days did,
/// and an average over a stretch of days. The Progress tab's own tests cover the read it is
/// built from; these cover the numbers.
struct WalkPlanHistoryTests {

    // MARK: - The goal on a day

    /// The tank and the tab must never show two goals for today, so the history sets today's
    /// exactly the way `DailyWalk` does from the same read - whatever the week holds and
    /// whatever the reader answered.
    @Test(
        "today's goal, steps and whether it is met match DailyWalk's for the same read",
        arguments: [
            // A full week.
            [4_200, 4_400, 0, 4_300, 4_250, 4_350, 4_300],
            // A thin week: two days with steps, so the starter goal.
            [0, 0, 0, 0, 0, 3_000, 2_800],
            // Nothing at all.
            [0, 0, 0, 0, 0, 0, 0],
            // A big week, and a today over it.
            [11_800, 12_600, 9_900, 13_100, 12_400, 10_700, 12_000],
        ],
        [nil, .sitting, .very] as [OnboardingProfile.Activity?]
    )
    func todayMatchesDailyWalk(week: [Int], activity: OnboardingProfile.Activity?) {
        for todaySteps in [0, 4_800, 12_600] {
            let counts = Self.series(week + [todaySteps], endingOn: Self.today)
            let history = WalkPlanHistory(dailyCounts: counts, activity: activity, calendar: Self.calendar)
            let walk = DailyWalk(dailyCounts: counts, today: Self.now, calendar: Self.calendar, activity: activity)

            #expect(history.goal(on: Self.today) == walk.goal)
            #expect(history.steps(on: Self.today) == walk.steps)
            #expect(history.isGoalMet(on: Self.today) == walk.isMet)
        }
    }

    /// A day in the past is measured against the goal it had then: the one the tank would
    /// have set that day, from the week before it - not today's.
    @Test("a past day's goal is the one DailyWalk would have set that day")
    func pastDayMatchesDailyWalkThatDay() throws {
        let values = [6_100, 5_900, 7_200, 0, 6_800, 7_400, 6_600, 8_100, 5_200, 9_300, 7_700, 6_400, 8_800, 7_100]
        let counts = Self.series(values, endingOn: Self.today)
        let history = WalkPlanHistory(dailyCounts: counts, activity: .onFeet, calendar: Self.calendar)

        let day = Self.day(-5)
        // The read the tank makes on that day: the week before it, and the day itself.
        let dayStart = try #require(day.start(in: Self.calendar))
        let window = DailyWalk.window(endingAt: dayStart, calendar: Self.calendar)
        let read = counts.filter { count in
            guard let date = count.day.start(in: Self.calendar) else { return false }
            return window.from <= date && date < window.to
        }
        let walk = DailyWalk(dailyCounts: read, today: dayStart, calendar: Self.calendar, activity: .onFeet)

        #expect(read.count == 8)
        #expect(history.goal(on: day) == walk.goal)
        #expect(history.isGoalMet(on: day) == walk.isMet)
        // Not today's goal: the weeks differ.
        #expect(history.goal(on: day) != history.goal(on: Self.today))
    }

    /// Until the week before a day has three days with steps, its goal is the starter goal for
    /// the reader's answer - including the first days a series holds, which have no week
    /// before them at all.
    @Test(
        "the starter goal while the week before has fewer than three days with steps",
        arguments: [nil, .sitting, .someWalking, .onFeet, .very] as [OnboardingProfile.Activity?]
    )
    func starterGoalWhileTheWeekIsThin(activity: OnboardingProfile.Activity?) {
        let starter = DailyWalkGoal.starterSteps(for: activity)
        let thin = WalkPlanHistory(
            dailyCounts: Self.series([0, 0, 0, 0, 0, 3_000, 2_800, 9_000], endingOn: Self.today),
            activity: activity,
            calendar: Self.calendar
        )
        #expect(thin.goal(on: Self.today) == starter)

        // Three days with steps are enough: the week then sets the goal whatever the answer.
        let enough = WalkPlanHistory(
            dailyCounts: Self.series([0, 0, 0, 0, 4_300, 4_300, 4_300, 9_000], endingOn: Self.today),
            activity: activity,
            calendar: Self.calendar
        )
        #expect(enough.goal(on: Self.today) == 4_800)

        // The series' first day has nothing before it.
        #expect(enough.goal(on: Self.day(-7)) == starter)
    }

    /// The week a day's goal is set from is the seven days before it, oldest first, and never
    /// the day itself.
    @Test("the week before a day is the seven days before it, oldest first")
    func weekBeforeADay() {
        let history = WalkPlanHistory(
            dailyCounts: Self.series([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], endingOn: Self.today),
            activity: nil,
            calendar: Self.calendar
        )
        let week = history.week(before: Self.today)
        #expect(week.map(\.day) == (1...7).reversed().map { Self.day(-$0) })
        #expect(week.map(\.count) == [3, 4, 5, 6, 7, 8, 9])
    }

    // MARK: - The goal on every day of a range

    /// The plan's line is the goal on each day, worked out in one pass rather than day by day -
    /// and it must be exactly the goal each day would have had on its own, through the first days
    /// of the series (the starter goal, with too little of a week before them) and on into days
    /// the series does not reach.
    @Test(
        "the goals over a range are each day's own goal, in one pass",
        arguments: [nil, .sitting, .onFeet] as [OnboardingProfile.Activity?]
    )
    func goalsOverARangeMatchEachDay(activity: OnboardingProfile.Activity?) {
        let values = [
            0, 3_100, 0, 4_200, 5_600, 0, 4_900, 6_300, 7_100, 5_200,
            8_400, 0, 6_900, 7_700, 9_800, 6_100, 5_400, 8_800, 7_300, 6_600,
        ]
        let history = WalkPlanHistory(
            dailyCounts: Self.series(values, endingOn: Self.today),
            activity: activity,
            calendar: Self.calendar
        )
        // From three days before the series begins to three days past its end.
        let from = Self.day(-22)
        let through = Self.day(3)
        let goals = history.goals(from: from, through: through)

        #expect(goals.count == 26)
        #expect(goals.first?.day == from)
        #expect(goals.last?.day == through)
        for goal in goals {
            #expect(goal.count == history.goal(on: goal.day), "the goal on \(goal.day)")
        }
        // The series' first days have too little before them, so they start at the starter goal.
        #expect(goals.first?.count == DailyWalkGoal.starterSteps(for: activity))
    }

    @Test("a range of one day is that day's goal, and a backwards range has none")
    func goalsOverADayAndABackwardsRange() {
        let history = WalkPlanHistory(
            dailyCounts: Self.series([4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 2_000], endingOn: Self.today),
            activity: nil,
            calendar: Self.calendar
        )
        #expect(history.goals(from: Self.today, through: Self.today) == [DayCount(day: Self.today, count: 4_800)])
        #expect(history.goals(from: Self.today, through: Self.day(-1)).isEmpty)
    }

    /// A day the series does not reach walked nothing, which is what Health would have said,
    /// and which never counts as a goal met.
    @Test("a day the series does not reach has no steps and is never met")
    func dayOutsideTheSeries() {
        let history = WalkPlanHistory(
            dailyCounts: Self.series([4_300, 4_300, 4_300], endingOn: Self.day(-1)),
            activity: nil,
            calendar: Self.calendar
        )
        #expect(history.steps(on: Self.today) == 0)
        #expect(!history.isGoalMet(on: Self.today))
        #expect(history.steps(on: Self.day(-40)) == 0)
    }

    // MARK: - Goals met

    /// Ten days: seven at 4,300, then 5,000, then 4,000, then today. The seven are each short of
    /// their goal (the starter 5,000 for the first three, then 4,800), the eighth meets its
    /// 4,800, the ninth misses its 4,900 (the week before it averages 4,400), and today's goal
    /// is 4,900 (the week before it averages 4,357, which rounds to 4,400).
    @Test("goals met across a range, today counted from the moment it is met")
    func goalsMetAcrossARange() {
        let first = Self.day(-9)
        let eighth = Self.day(-2)
        let ninth = Self.day(-1)
        let walked = [4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 4_300, 5_000, 4_000]

        let short = WalkPlanHistory(
            dailyCounts: Self.series(walked + [4_899], endingOn: Self.today),
            activity: nil,
            calendar: Self.calendar
        )
        #expect(short.goal(on: eighth) == 4_800)
        #expect(short.goal(on: ninth) == 4_900)
        #expect(short.goal(on: Self.today) == 4_900)
        #expect(short.goalsMet(from: first, through: Self.today) == 1)

        // Today reaches its goal - at it, not over it - and counts.
        let met = WalkPlanHistory(
            dailyCounts: Self.series(walked + [4_900], endingOn: Self.today),
            activity: nil,
            calendar: Self.calendar
        )
        #expect(met.goalsMet(from: first, through: Self.today) == 2)

        // Both ends are included, and a range that leaves a met day out does not count it.
        #expect(met.goalsMet(from: eighth, through: eighth) == 1)
        #expect(met.goalsMet(from: ninth, through: Self.today) == 1)
        #expect(met.goalsMet(from: first, through: ninth) == 1)
        #expect(met.goalsMet(from: first, through: Self.day(-3)) == 0)
        // Days past the series' end walked nothing, so a range reaching into them adds none.
        #expect(met.goalsMet(from: first, through: Self.day(30)) == 2)
    }

    @Test("a range that ends before it starts meets nothing")
    func backwardsRangeMeetsNothing() {
        let history = WalkPlanHistory(
            dailyCounts: Self.series([9_000, 9_000, 9_000, 9_000], endingOn: Self.today),
            activity: .sitting,
            calendar: Self.calendar
        )
        #expect(history.goalsMet(from: Self.today, through: Self.day(-3)) == 0)
        #expect(history.daysMeetingGoal(from: Self.today, through: Self.day(-3)).isEmpty)
        #expect(history.averageSteps(from: Self.today, through: Self.day(-3)) == nil)
    }

    /// The count is worked out in one pass rather than a day at a time, and must still be exactly
    /// the days `isGoalMet(on:)` says met their goal - over a week, and over months of walking
    /// that rises, dips and misses whole days, with the starter goal at its start.
    @Test(
        "the goals met over a week and over months are the days that met their own goal",
        arguments: [nil, .sitting, .very] as [OnboardingProfile.Activity?]
    )
    func goalsMetOverAWeekAndOverMonths(activity: OnboardingProfile.Activity?) {
        // A hundred and twenty days, oldest first: walking that swings around a slow rise, with
        // a day in nine left on the desk.
        let values = (0..<120).map { day -> Int in
            if day % 9 == 4 { return 0 }
            return 3_500 + day * 30 + (day * 7_919) % 2_600
        }
        let history = WalkPlanHistory(
            dailyCounts: Self.series(values, endingOn: Self.today),
            activity: activity,
            calendar: Self.calendar
        )

        // A week, three months, and the whole series.
        for daysBack in [6, 89, 119] {
            let dayByDay = (-daysBack...0).map { Self.day($0) }.filter { history.isGoalMet(on: $0) }
            #expect(history.daysMeetingGoal(from: Self.day(-daysBack), through: Self.today) == dayByDay)
            #expect(history.goalsMet(from: Self.day(-daysBack), through: Self.today) == dayByDay.count)
        }

        // Some met and some not, so the counts above were counting something.
        let months = history.goalsMet(from: Self.day(-89), through: Self.today)
        #expect(months > 0 && months < 90)
        // A count that only goes up: every day added to the range adds one or nothing.
        var previous = 0
        for offset in -29...0 {
            let count = history.goalsMet(from: Self.day(-29), through: Self.day(offset))
            #expect(count == previous || count == previous + 1)
            previous = count
        }
    }

    // MARK: - Average

    /// `StepPace`'s reading of any stretch of days: the days with steps, at least three, rounded
    /// to the nearest hundred - so a phone left on a desk does not drag the number down.
    @Test("the average reads the days with steps, at least three, rounded to the nearest hundred")
    func averageOverARange() {
        let history = WalkPlanHistory(
            dailyCounts: Self.series([4_300, 4_300, 0, 6_000, 6_200, 6_450, 0, 2_000], endingOn: Self.today),
            activity: nil,
            calendar: Self.calendar
        )
        // The first two days only: fewer than three with steps.
        #expect(history.averageSteps(from: Self.day(-7), through: Self.day(-6)) == nil)
        // Three with steps and a zero between them: (6,000 + 6,200 + 6,450) / 3 = 6,216.67.
        #expect(history.averageSteps(from: Self.day(-5), through: Self.day(-1)) == 6_200)
        // Both ends included: 4,300 + 4,300 + 6,000 + 6,200 + 6,450 + 2,000 over six days.
        #expect(history.averageSteps(from: Self.day(-7), through: Self.today) == 4_900)
        // Days the series does not reach add nothing.
        #expect(history.averageSteps(from: Self.day(-60), through: Self.day(20)) == 4_900)
    }
}

// MARK: - Fixtures

extension WalkPlanHistoryTests {

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }()

    /// 2026-09-23 15:30 UTC.
    private static let now = Date(timeIntervalSince1970: 1_790_177_400)

    private static var today: DayKey { DayKey(now, calendar: calendar) }

    /// The day `offset` days from today.
    private static func day(_ offset: Int) -> DayKey {
        let start = calendar.startOfDay(for: now)
        return DayKey(calendar.date(byAdding: .day, value: offset, to: start) ?? start, calendar: calendar)
    }

    /// One entry a day, oldest first, the last one on `last`: the shape one read of
    /// `HealthKitService.dailySteps(from:to:)` returns.
    private static func series(_ counts: [Int], endingOn last: DayKey) -> [DayCount] {
        let lastStart = last.start(in: calendar) ?? calendar.startOfDay(for: now)
        return counts.enumerated().map { offset, count in
            let date = calendar.date(byAdding: .day, value: offset - (counts.count - 1), to: lastStart) ?? lastStart
            return DayCount(day: DayKey(date, calendar: calendar), count: count)
        }
    }
}
