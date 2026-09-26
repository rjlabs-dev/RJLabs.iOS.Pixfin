import Foundation
import Models
import Progression
import Testing

@testable import Progress

/// Covers Changes as the tab draws it: each period's average a day against the same number of days
/// before it, in `StepPace`'s reading - days with steps, rounded to the nearest hundred, at least
/// three of them on each side or no row - and since the plan started, once the plan is seven days
/// old. Today is still going, so every period ends yesterday.
///
/// On a pinned calendar: UTC, with Thursday 21 May 2026 as today.
struct ProgressChangesTests {

    // MARK: - The last 7 days

    /// A week at 6,000 a day after a week at 5,000: up a thousand a day.
    @Test("7 days: a rise is up, by the difference between the two averages")
    func sevenDaysUp() throws {
        let row = try #require(Self.changes(recent: 6_000, earlier: 5_000).rows.first)
        #expect(row == .init(period: .days(7), recentAverage: 6_000, earlierAverage: 5_000))
        #expect(row.difference == 1_000)
        #expect(row.direction == .up)
    }

    /// A drop is a row too, stated as what it is: down, by how much.
    @Test("7 days: a drop is down")
    func sevenDaysDown() throws {
        let row = try #require(Self.changes(recent: 4_000, earlier: 5_000).rows.first)
        #expect(row.difference == -1_000)
        #expect(row.direction == .down)
    }

    /// The averages are rounded to the nearest hundred before they are compared, so two weeks that
    /// round alike are no change, and a change is always a whole number of hundreds.
    @Test("averages that round alike are no change, and a change is whole hundreds")
    func roundedAverages() throws {
        let same = try #require(Self.changes(recent: 5_040, earlier: 4_960).rows.first)
        #expect(same.recentAverage == 5_000)
        #expect(same.earlierAverage == 5_000)
        #expect(same.direction == .noChange)

        let rounded = try #require(Self.changes(recent: 5_260, earlier: 4_940).rows.first)
        #expect(rounded.difference == 400)
    }

    /// `StepPace`'s reading: a day with nothing recorded is a phone left on a desk, not a day of no
    /// walking, so it is left out of the average rather than counted as nothing.
    @Test("days with nothing recorded are left out of an average")
    func emptyDaysAreLeftOut() throws {
        let recent = [6_000, 0, 6_000, 0, 6_000, 0, 6_000]
        let earlier = Array(repeating: 5_000, count: 7)
        let row = try #require(Self.changes(days: earlier + recent + [0]).rows.first)
        #expect(row.recentAverage == 6_000)
    }

    /// Fewer than three days with steps on either side of the comparison hides the row: a change
    /// against a guess is not a change. With no row left, there is nothing for the card to draw.
    @Test("a period with fewer than three days with steps, on either side, hides its row")
    func tooFewDaysHideTheRow() {
        let twoDays = [5_000, 5_000, 0, 0, 0, 0, 0]
        let week = Array(repeating: 6_000, count: 7)
        #expect(Self.changes(days: twoDays + week + [0]).rows.isEmpty)
        #expect(Self.changes(days: week + twoDays + [0]).rows.isEmpty)
        #expect(Self.changes(days: []).rows.isEmpty)
    }

    /// Today is still going, so it is in no period: however far it has got, the rows are the same.
    @Test("today is in no period")
    func todayIsInNoPeriod() {
        let days = Array(repeating: 5_000, count: 7) + Array(repeating: 6_000, count: 7)
        #expect(Self.changes(days: days + [0]).rows == Self.changes(days: days + [40_000]).rows)
    }

    // MARK: - 30 and 90 days

    /// Six months of history: the last 90 days at 6,000 a day, the 90 before them at 5,000. The
    /// last 7 and the last 30 days sit inside the 90 and compare with days at the same 6,000, so
    /// they are no change; the 90 are up a thousand.
    @Test("30 and 90 days compare the same number of days before them")
    func thirtyAndNinetyDays() {
        let days = Array(repeating: 5_000, count: 90) + Array(repeating: 6_000, count: 90)
        let changes = Self.changes(days: days + [0])
        #expect(changes.rows.map(\.period) == [.days(7), .days(30), .days(90)])
        #expect(changes.rows.map(\.direction) == [.noChange, .noChange, .up])
        #expect(changes.rows.last == .init(period: .days(90), recentAverage: 6_000, earlierAverage: 5_000))
    }

    /// Thirty-two days of history reach all of the last 30 days but only two of the 30 before them,
    /// so there is no 30-day row, and no 90-day row, while the 7-day row stands.
    @Test("a row whose earlier days the history barely reaches is hidden")
    func historyTooShortForALongerPeriod() {
        let days = Array(repeating: 5_000, count: 32)
        #expect(Self.changes(days: days + [0]).rows.map(\.period) == [.days(7)])
    }

    // MARK: - Since your plan started

    /// Seven days old - the plan's first day a week ago - the last seven whole days are all the
    /// plan's, and they are compared with the week before its first day, the week it was set from.
    @Test("since the plan started: shown from the day the plan is seven days old")
    func sincePlanStartedFromDaySeven() throws {
        // The week before the plan at 4,300, and the plan's first week at 5,500.
        let days = Array(repeating: 4_300, count: 7) + Array(repeating: 5_500, count: 7)
        let changes = Self.changes(days: days + [0], startedOn: Self.may(14))
        let since = try #require(changes.sincePlanStarted)
        #expect(since == .init(period: .sincePlanStarted, recentAverage: 5_500, earlierAverage: 4_300))
        #expect(since.difference == 1_200)
        #expect(changes.rows.last == since)
    }

    /// Six days old, one of the last seven whole days is from before the plan, so there is no week
    /// of the plan's to compare yet.
    @Test("since the plan started: not before the plan is seven days old")
    func sincePlanStartedNotBeforeDaySeven() {
        let days = Array(repeating: 4_300, count: 7) + Array(repeating: 5_500, count: 7)
        #expect(Self.changes(days: days + [0], startedOn: Self.may(15)).sincePlanStarted == nil)
        #expect(Self.changes(days: days + [0], startedOn: Self.today).sincePlanStarted == nil)
    }

    /// Not before the plan's first day is known, and not for a first day after today, which is
    /// taken as today and so is no days old.
    @Test("since the plan started: not while its first day is unknown, or after today")
    func sincePlanStartedNeedsAStart() {
        let days = Array(repeating: 4_300, count: 7) + Array(repeating: 5_500, count: 7)
        #expect(Self.changes(days: days + [0], startedOn: nil).sincePlanStarted == nil)
        #expect(Self.changes(days: days + [0], startedOn: Self.may(24)).sincePlanStarted == nil)
    }

    /// A plan weeks old still compares its last seven whole days with the week before its first day.
    @Test("since the plan started: a plan weeks old compares its last week with the week before it began")
    func sincePlanStartedWeeksOld() throws {
        // The week before the plan at 4,000, then three weeks at 5,000 and a last week at 7,000.
        let days = Array(repeating: 4_000, count: 7) + Array(repeating: 5_000, count: 21) + Array(repeating: 7_000, count: 7)
        let changes = Self.changes(days: days + [0], startedOn: Self.may(21).adding(days: -28, in: Self.calendar))
        let since = try #require(changes.sincePlanStarted)
        #expect(since.recentAverage == 7_000)
        #expect(since.earlierAverage == 4_000)
        #expect(since.direction == .up)
    }
}

// MARK: - Fixtures

extension ProgressChangesTests {

    /// Thursday, 21 May 2026.
    private static let today = DayKey(year: 2026, month: 5, day: 21)

    private static func may(_ day: Int) -> DayKey {
        DayKey(year: 2026, month: 5, day: day)
    }

    /// Gregorian in UTC.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }()

    /// Changes over `values`, one a day, oldest first, the last one today.
    private static func changes(days values: [Int], startedOn: DayKey? = nil) -> ProgressChanges {
        let counts = values.enumerated().compactMap { offset, count -> DayCount? in
            today.adding(days: offset - (values.count - 1), in: calendar).map { DayCount(day: $0, count: count) }
        }
        let history = WalkPlanHistory(dailyCounts: counts, activity: nil, calendar: calendar)
        return ProgressChanges(history: history, today: today, startedOn: startedOn)
    }

    /// A week at `earlier` a day, then a week at `recent`, then today with nothing yet: only the
    /// 7-day row has days on both sides.
    private static func changes(recent: Int, earlier: Int) -> ProgressChanges {
        changes(days: Array(repeating: earlier, count: 7) + Array(repeating: recent, count: 7) + [0])
    }
}
