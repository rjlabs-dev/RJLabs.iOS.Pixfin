import Foundation
import Models
import Progression
import Testing

@testable import Progress

/// Covers Your steps as the tab draws it: the week's days in the locale's order, each against its
/// own goal from the plan's first day on, and the week's average a day - today left out while it is
/// still going, today's steps so far on the week's first day, and nothing to say for a past week
/// with no steps in it.
///
/// On a pinned calendar, so the week falls on the same days whatever the machine's region and
/// time zone: UTC, with Thursday 21 May 2026 as today.
struct ProgressStepsTests {

    // MARK: - This week

    /// A plan that started on Tuesday. The week before it walked 4,300 a day, then:
    ///
    /// - Monday, before the plan, walked 6,000: its bar, and no goal to be measured against.
    /// - Tuesday, the plan's first day, walked 5,000 against a goal of 5,000: met.
    /// - Wednesday walked 3,060 against 5,100.
    /// - Thursday, today, has walked 2,500 of its 5,000 so far.
    /// - Friday to Sunday are still to come: no bar and no goal.
    ///
    /// The average is Monday's, Tuesday's and Wednesday's - 4,686.7, so 4,700 - with today left out.
    @Test("a week that starts on Monday: its days, their goals from the plan's first day, and the average")
    func weekStartingOnMonday() {
        let steps = Self.steps(today: 2_500, calendar: Self.calendar(firstWeekday: 2))

        #expect(steps.weeksAgo == 0)
        #expect(steps.days == [
            .init(day: Self.may(18), steps: 6_000, goal: nil, isToday: false, isToCome: false),
            .init(day: Self.may(19), steps: 5_000, goal: 5_000, isToday: false, isToCome: false),
            .init(day: Self.may(20), steps: 3_060, goal: 5_100, isToday: false, isToCome: false),
            .init(day: Self.may(21), steps: 2_500, goal: 5_000, isToday: true, isToCome: false),
            .init(day: Self.may(22), steps: 0, goal: nil, isToday: false, isToCome: true),
            .init(day: Self.may(23), steps: 0, goal: nil, isToday: false, isToCome: true),
            .init(day: Self.may(24), steps: 0, goal: nil, isToday: false, isToCome: true),
        ])
        #expect(steps.days.map(\.isMet) == [false, true, false, false, false, false, false])
        #expect(steps.headline == .dailyAverage(4_700))
    }

    /// The same walking, in a week that starts on Sunday: Sunday's 4,300 joins the week and its
    /// average - 4,590, so 4,600 - and Saturday is the last day still to come.
    @Test("a week that starts on Sunday: the same days, from Sunday")
    func weekStartingOnSunday() {
        let steps = Self.steps(today: 2_500, calendar: Self.calendar(firstWeekday: 1))

        #expect(steps.days.map(\.day) == (17...23).map { Self.may($0) })
        #expect(steps.days.first == .init(day: Self.may(17), steps: 4_300, goal: nil, isToday: false, isToCome: false))
        #expect(steps.days.map(\.goal) == [nil, nil, 5_000, 5_100, 5_000, nil, nil])
        #expect(steps.headline == .dailyAverage(4_600))
    }

    /// Today's steps are left out of the average while it is still going, however far it has got:
    /// the morning would otherwise drag the week down. Today still counts as met from the moment
    /// its steps reach its goal.
    @Test("today is left out of the average, and met from the moment it reaches its goal")
    func todayIsLeftOutOfTheAverage() {
        let monday = Self.calendar(firstWeekday: 2)
        let early = Self.steps(today: 200, calendar: monday)
        let late = Self.steps(today: 18_000, calendar: monday)
        #expect(early.headline == .dailyAverage(4_700))
        #expect(late.headline == .dailyAverage(4_700))

        #expect(Self.steps(today: 4_999, calendar: monday).days.first(where: \.isToday)?.isMet == false)
        #expect(Self.steps(today: 5_000, calendar: monday).days.first(where: \.isToday)?.isMet == true)
    }

    /// On the week's first day nothing of the week has finished, so the number is today's steps so
    /// far - and it says so - rather than no number at all.
    @Test("on the week's first day, the number is today's steps so far", arguments: [2, 1])
    func firstDayOfTheWeekIsTodaySoFar(firstWeekday: Int) {
        let calendar = Self.calendar(firstWeekday: firstWeekday)
        // Monday the 18th in a week from Monday; Sunday the 17th in one from Sunday.
        let today = firstWeekday == 2 ? Self.may(18) : Self.may(17)
        let steps = ProgressSteps(
            history: Self.history(today: 2_500, calendar: calendar),
            today: today,
            startedOn: today,
            weeksAgo: 0
        )
        #expect(steps.days.first?.isToday == true)
        #expect(steps.headline == .todaySoFar(firstWeekday == 2 ? 6_000 : 4_300))
    }

    /// A week whose finished days recorded nothing - a phone left on a desk - has no average to
    /// state, so this week falls back on today's steps so far, even when that is none yet.
    @Test("this week with nothing recorded on its finished days: today's steps so far")
    func thisWeekWithNothingRecordedIsTodaySoFar() {
        let calendar = Self.calendar(firstWeekday: 2)
        let counts = [
            DayCount(day: Self.may(18), count: 0),
            DayCount(day: Self.may(19), count: 0),
            DayCount(day: Self.may(20), count: 0),
            DayCount(day: Self.may(21), count: 0),
        ]
        let history = WalkPlanHistory(dailyCounts: counts, activity: nil, calendar: calendar)
        let steps = ProgressSteps(history: history, today: Self.today, startedOn: nil, weeksAgo: 0)
        #expect(steps.headline == .todaySoFar(0))
    }

    /// Until the plan's first day is known - the first seconds of a first launch - no day carries a
    /// goal: the steps are known, and what they are measured against is not.
    @Test("before the plan's first day is known, no day carries a goal")
    func noGoalsBeforeThePlansStartIsKnown() {
        let calendar = Self.calendar(firstWeekday: 2)
        let steps = ProgressSteps(history: Self.history(today: 2_500, calendar: calendar), today: Self.today, startedOn: nil, weeksAgo: 0)
        #expect(steps.days.allSatisfy { $0.goal == nil })
        #expect(steps.days.allSatisfy { !$0.isMet })
        #expect(steps.headline == .dailyAverage(4_700))
    }

    /// A first day after today - a clock put back, or a flight west - is taken as today: today has
    /// its goal, and no day before it does.
    @Test("a first day after today is taken as today")
    func startAfterTodayIsToday() {
        let calendar = Self.calendar(firstWeekday: 2)
        let steps = ProgressSteps(history: Self.history(today: 2_500, calendar: calendar), today: Self.today, startedOn: Self.may(23), weeksAgo: 0)
        #expect(steps.days.map(\.goal) == [nil, nil, nil, 5_000, nil, nil, nil])
    }

    // MARK: - Weeks back

    /// Last week is a week that has finished: every day of it counts toward its average, and every
    /// day from the plan's first day on carries its goal. A plan started on the 11th has its first
    /// three goals at the starter 5,000 - the weeks before them have too few days with steps - and
    /// then 4,800, from a week at 4,300. None was met.
    @Test("last week: every day in its average, and its goals from the plan's first day")
    func lastWeek() {
        let calendar = Self.calendar(firstWeekday: 2)
        let steps = ProgressSteps(history: Self.history(today: 2_500, calendar: calendar), today: Self.today, startedOn: Self.may(11), weeksAgo: 1)

        #expect(steps.weeksAgo == 1)
        #expect(steps.days.map(\.day) == (11...17).map { Self.may($0) })
        #expect(steps.days.map(\.steps) == Array(repeating: 4_300, count: 7))
        #expect(steps.days.map(\.goal) == [5_000, 5_000, 5_000, 4_800, 4_800, 4_800, 4_800])
        #expect(steps.days.allSatisfy { !$0.isMet && !$0.isToday && !$0.isToCome })
        #expect(steps.headline == .dailyAverage(4_300))
    }

    /// A week before the plan started carries no goals at all, only its steps.
    @Test("a week before the plan started: its steps, and no goals")
    func weekBeforeThePlan() {
        let calendar = Self.calendar(firstWeekday: 2)
        let steps = ProgressSteps(history: Self.history(today: 2_500, calendar: calendar), today: Self.today, startedOn: Self.may(19), weeksAgo: 1)
        #expect(steps.days.allSatisfy { $0.goal == nil })
        #expect(steps.headline == .dailyAverage(4_300))
    }

    /// Two and three weeks back the history has nothing: a week with no steps recorded on any day
    /// of it says so, rather than drawing an average of nothing.
    @Test("a past week with no steps recorded says so", arguments: [2, 3])
    func pastWeekWithNothingRecorded(weeksAgo: Int) {
        let calendar = Self.calendar(firstWeekday: 2)
        let steps = ProgressSteps(history: Self.history(today: 2_500, calendar: calendar), today: Self.today, startedOn: Self.may(19), weeksAgo: weeksAgo)
        let first = Self.may(18).adding(days: -7 * weeksAgo, in: calendar)
        #expect(steps.days.first?.day == first)
        #expect(steps.days.allSatisfy { $0.steps == 0 && $0.goal == nil })
        #expect(steps.headline == .noSteps)
    }

    /// The tab offers this week and the three before it; anything else is held to those.
    @Test("weeks back are held to the four the tab offers")
    func weeksAgoIsClamped() {
        #expect(ProgressSteps.weeksShown == 4)
        #expect(ProgressSteps.clamped(weeksAgo: -1) == 0)
        #expect(ProgressSteps.clamped(weeksAgo: 2) == 2)
        #expect(ProgressSteps.clamped(weeksAgo: 9) == 3)

        let calendar = Self.calendar(firstWeekday: 2)
        let history = Self.history(today: 2_500, calendar: calendar)
        let far = ProgressSteps(history: history, today: Self.today, startedOn: Self.may(19), weeksAgo: 9)
        let three = ProgressSteps(history: history, today: Self.today, startedOn: Self.may(19), weeksAgo: 3)
        #expect(far == three)
    }
}

// MARK: - Fixtures

extension ProgressStepsTests {

    /// Thursday, 21 May 2026.
    private static let today = DayKey(year: 2026, month: 5, day: 21)

    private static func may(_ day: Int) -> DayKey {
        DayKey(year: 2026, month: 5, day: day)
    }

    /// Gregorian in UTC, with the week starting on `firstWeekday` (1 is Sunday, 2 Monday).
    private static func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    /// Eleven days to today, oldest first: a week at 4,300 a day (11 to 17 May), then Monday's
    /// 6,000, Tuesday's 5,000, Wednesday's 3,060, and `today`'s steps so far. Nothing before the
    /// 11th.
    private static func history(today steps: Int, calendar: Calendar) -> WalkPlanHistory {
        let values = Array(repeating: 4_300, count: 7) + [6_000, 5_000, 3_060, steps]
        let counts = values.enumerated().map { offset, count in
            DayCount(day: may(11 + offset), count: count)
        }
        return WalkPlanHistory(dailyCounts: counts, activity: nil, calendar: calendar)
    }

    /// This week's steps for a plan that started on Tuesday, 19 May.
    private static func steps(today steps: Int, calendar: Calendar) -> ProgressSteps {
        ProgressSteps(history: history(today: steps, calendar: calendar), today: today, startedOn: may(19), weeksAgo: 0)
    }
}
