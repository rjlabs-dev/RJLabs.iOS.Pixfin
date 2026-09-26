import Foundation
import Models
import Progression
import Testing

@testable import Progress

/// Covers Goals met as the tab's first card draws it: the count, and this week a day at a time -
/// in a week that starts on Monday and one that starts on Sunday, with days before the plan, days
/// short of their goal, today, and days still to come.
///
/// On a pinned calendar, so the week falls on the same days whatever the machine's region and
/// time zone: UTC, with Thursday 21 May 2026 as today.
struct ProgressGoalsMetTests {

    // MARK: - The week

    /// The week today falls in, from the calendar's own first weekday: Monday to Sunday in most of
    /// the world, Sunday to Saturday in the US.
    @Test("the week starts on the calendar's first weekday")
    func weekStartsOnTheFirstWeekday() {
        let monday = ProgressGoalsMet.week(of: Self.today, calendar: Self.calendar(firstWeekday: 2))
        #expect(monday == (18...24).map { DayKey(year: 2026, month: 5, day: $0) })

        let sunday = ProgressGoalsMet.week(of: Self.today, calendar: Self.calendar(firstWeekday: 1))
        #expect(sunday == (17...23).map { DayKey(year: 2026, month: 5, day: $0) })
    }

    /// A today that is the week's first day starts it, and one that is its last ends it; a week
    /// that runs into the next month runs on into it.
    @Test("a week today begins or ends, and one across the end of a month")
    func weekAtItsEdges() {
        let monday = Self.calendar(firstWeekday: 2)
        #expect(ProgressGoalsMet.week(of: DayKey(year: 2026, month: 5, day: 18), calendar: monday).first
                == DayKey(year: 2026, month: 5, day: 18))
        #expect(ProgressGoalsMet.week(of: DayKey(year: 2026, month: 5, day: 24), calendar: monday).last
                == DayKey(year: 2026, month: 5, day: 24))
        // Tuesday, 2 June, in a week that starts on Sunday: from 31 May.
        let sunday = Self.calendar(firstWeekday: 1)
        #expect(ProgressGoalsMet.week(of: DayKey(year: 2026, month: 6, day: 2), calendar: sunday)
                == [Self.may(31)] + (1...6).map { DayKey(year: 2026, month: 6, day: $0) })
    }

    // MARK: - The count and the days

    /// A plan that started on Tuesday. The week before it walked 4,300 a day, then:
    ///
    /// - Monday, the day before the plan, walked 6,000 against a goal of 4,800 - met, but before
    ///   the plan, so it is neither counted nor drawn as met.
    /// - Tuesday, the plan's first day, walked 5,000 against 5,000: met, and counted.
    /// - Wednesday walked 3,060 against 5,100: 60% of the way.
    /// - Thursday, today, has walked 2,500 of its 5,000 so far.
    /// - Friday to Sunday are still to come.
    @Test("a week that starts on Monday: before the plan, met, part of the way, today and to come")
    func weekStartingOnMonday() {
        let goals = Self.goalsMet(today: 2_500, calendar: Self.calendar(firstWeekday: 2))

        #expect(goals.count == 1)
        #expect(goals.week == [
            .init(day: Self.may(18), status: .beforePlan, isToday: false),
            .init(day: Self.may(19), status: .met, isToday: false),
            .init(day: Self.may(20), status: .partway(0.6), isToday: false),
            .init(day: Self.may(21), status: .partway(0.5), isToday: true),
            .init(day: Self.may(22), status: .toCome, isToday: false),
            .init(day: Self.may(23), status: .toCome, isToday: false),
            .init(day: Self.may(24), status: .toCome, isToday: false),
        ])
    }

    /// The same walking, in a week that starts on Sunday: two days before the plan, and one day
    /// fewer still to come.
    @Test("a week that starts on Sunday: the same days, from Sunday")
    func weekStartingOnSunday() {
        let goals = Self.goalsMet(today: 2_500, calendar: Self.calendar(firstWeekday: 1))

        #expect(goals.count == 1)
        #expect(goals.week == [
            .init(day: Self.may(17), status: .beforePlan, isToday: false),
            .init(day: Self.may(18), status: .beforePlan, isToday: false),
            .init(day: Self.may(19), status: .met, isToday: false),
            .init(day: Self.may(20), status: .partway(0.6), isToday: false),
            .init(day: Self.may(21), status: .partway(0.5), isToday: true),
            .init(day: Self.may(22), status: .toCome, isToday: false),
            .init(day: Self.may(23), status: .toCome, isToday: false),
        ])
    }

    /// Today counts from the moment its steps reach its goal - at it, not only past it - and not a
    /// step before.
    @Test("today counts once it is met, and not before")
    func todayCountsOnceMet() {
        let monday = Self.calendar(firstWeekday: 2)

        let short = Self.goalsMet(today: 4_999, calendar: monday)
        #expect(short.count == 1)
        #expect(short.week.first(where: \.isToday)?.status == .partway(0.9998))

        let met = Self.goalsMet(today: 5_000, calendar: monday)
        #expect(met.count == 2)
        #expect(met.week.first(where: \.isToday)?.status == .met)
    }

    /// Today with nothing walked yet is today, at none of the way: not a day to come.
    @Test("today with no steps yet is today at none of the way")
    func todayWithNoStepsYet() {
        let goals = Self.goalsMet(today: 0, calendar: Self.calendar(firstWeekday: 2))
        #expect(goals.count == 1)
        #expect(goals.week.first(where: \.isToday)?.status == .partway(0))
    }

    /// A plan that started today has nothing behind it this week: every earlier day is before it,
    /// and a day before it that met its own goal still counts for nothing.
    @Test("a plan that started today: the days before it count for nothing, met or not")
    func planStartedToday() {
        let calendar = Self.calendar(firstWeekday: 2)
        let goals = ProgressGoalsMet(history: Self.history(today: 5_000, calendar: calendar), today: Self.today, startedOn: Self.today)

        #expect(goals.count == 1)
        #expect(goals.week.prefix(3).allSatisfy { $0.status == .beforePlan })
        #expect(goals.week[3] == .init(day: Self.today, status: .met, isToday: true))
    }

    /// A first day after today - a clock put back, or a flight west - is taken as today, as the
    /// plan cards take it.
    @Test("a first day after today is taken as today")
    func startAfterTodayIsToday() {
        let calendar = Self.calendar(firstWeekday: 2)
        let history = Self.history(today: 5_000, calendar: calendar)
        let later = ProgressGoalsMet(history: history, today: Self.today, startedOn: Self.may(23))
        let today = ProgressGoalsMet(history: history, today: Self.today, startedOn: Self.today)
        #expect(later == today)
    }

    /// Weeks back, the count is every goal met since the plan started, and only this week is
    /// drawn: the week's first days are counted from the plan's own goals, not started over.
    @Test("a plan weeks old counts every goal met since it started")
    func planWeeksOld() {
        let calendar = Self.calendar(firstWeekday: 2)
        let history = Self.history(today: 2_500, calendar: calendar)
        let goals = ProgressGoalsMet(history: history, today: Self.today, startedOn: Self.may(11))

        // The seven days at 4,300 before Monday: the first three against the starter 5,000, then
        // against goals set from them, which they never reach. Monday meets its 4,800, and Tuesday
        // its 5,000.
        #expect(goals.count == 2)
        #expect(goals.count == history.goalsMet(from: Self.may(11), through: Self.today))
        #expect(goals.week.first?.status == .met)
    }

    /// While the read or the plan's first day is on its way, the card is laid out as a week of
    /// empty tracks with no count.
    @Test("the placeholder is this week, every day an empty track, and no count")
    func placeholder() {
        let placeholder = ProgressGoalsMet.placeholder(today: Self.today, calendar: Self.calendar(firstWeekday: 2))
        #expect(placeholder.count == 0)
        #expect(placeholder.week.map(\.day) == (18...24).map { Self.may($0) })
        #expect(placeholder.week.allSatisfy { $0.status == .toCome })
        #expect(placeholder.week.filter(\.isToday).map(\.day) == [Self.today])
    }
}

// MARK: - Fixtures

extension ProgressGoalsMetTests {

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
    /// 6,000, Tuesday's 5,000, Wednesday's 3,060, and `today`'s steps so far.
    private static func history(today steps: Int, calendar: Calendar) -> WalkPlanHistory {
        let values = Array(repeating: 4_300, count: 7) + [6_000, 5_000, 3_060, steps]
        let counts = values.enumerated().map { offset, count in
            DayCount(day: may(11 + offset), count: count)
        }
        return WalkPlanHistory(dailyCounts: counts, activity: nil, calendar: calendar)
    }

    /// Goals met for a plan that started on Tuesday, 19 May.
    private static func goalsMet(today steps: Int, calendar: Calendar) -> ProgressGoalsMet {
        ProgressGoalsMet(history: history(today: steps, calendar: calendar), today: today, startedOn: may(19))
    }
}
