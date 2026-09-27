import Foundation
import Testing

@testable import Models

/// Covers today's walk as every surface reads it: whether the goal is met, what is left of it, how
/// far round the ring is, the minutes the tank says are left, and the walk carried onto a later day,
/// which is how the widget and the watch start a new day at midnight without reading Health. How
/// the walk is read from Health, and the goal it is read against, are `Progression`'s and tested
/// there.
struct DailyWalkTests {

    // MARK: - Readings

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

    // MARK: - Carried to another day

    /// On its own day a walk is itself: a surface re-projecting the phone's snapshot onto an entry
    /// later the same day draws exactly what the phone read.
    @Test("carried to its own day, a walk is unchanged")
    func carriedToItsOwnDay() {
        let walk = DailyWalk(day: Self.today, steps: 2_900, goal: 4_800)
        #expect(walk.carried(to: Self.today) == walk)
    }

    /// Past midnight nothing has been read yet, so the new day has no steps - and the goal is the
    /// last one read, which the phone's next read corrects if the week moved it. Never yesterday's
    /// steps passed off as today's.
    @Test("carried to a later day, a walk has no steps yet against the same goal")
    func carriedToALaterDay() {
        let walk = DailyWalk(day: Self.today, steps: 6_000, goal: 4_800)
        let tomorrow = DayKey(year: 2026, month: 9, day: 24)
        #expect(walk.carried(to: tomorrow) == DailyWalk(day: tomorrow, steps: 0, goal: 4_800))
        // A week later is still just a later day: nothing carries over but the goal.
        let weekLater = DayKey(year: 2026, month: 9, day: 30)
        #expect(walk.carried(to: weekLater) == DailyWalk(day: weekLater, steps: 0, goal: 4_800))
    }

    /// Days order by year, then month, then day, so a month's end and a year's end are just the
    /// next day like any other.
    @Test("a later day across a month's end, or a year's, starts the new day")
    func carriedAcrossAMonthAndAYear() {
        let endOfMonth = DailyWalk(day: DayKey(year: 2026, month: 9, day: 30), steps: 3_000, goal: 5_000)
        let october = DayKey(year: 2026, month: 10, day: 1)
        #expect(endOfMonth.carried(to: october) == DailyWalk(day: october, steps: 0, goal: 5_000))

        let endOfYear = DailyWalk(day: DayKey(year: 2026, month: 12, day: 31), steps: 3_000, goal: 5_000)
        let newYear = DayKey(year: 2027, month: 1, day: 1)
        #expect(endOfYear.carried(to: newYear) == DailyWalk(day: newYear, steps: 0, goal: 5_000))
    }

    /// A clock set back lands on a day before the walk was read. There is nothing honest to say
    /// about that day's walk, so there is none - rather than today's steps on yesterday.
    @Test("carried to an earlier day, there is no walk")
    func carriedToAnEarlierDay() {
        let walk = DailyWalk(day: DayKey(year: 2026, month: 10, day: 1), steps: 2_900, goal: 4_800)
        #expect(walk.carried(to: DayKey(year: 2026, month: 9, day: 30)) == nil)
        #expect(walk.carried(to: DayKey(year: 2025, month: 12, day: 31)) == nil)
    }

    // MARK: - Codable

    /// The walk is persisted (`@Shared(.dailyWalk)`) and rides the snapshot to the widget and the
    /// watch, so it has to come back exactly as it went.
    @Test("a walk survives being encoded and decoded")
    func codableRoundTrip() throws {
        let walk = DailyWalk(day: Self.today, steps: 2_900, goal: 4_800)
        let decoded = try JSONDecoder().decode(DailyWalk.self, from: JSONEncoder().encode(walk))
        #expect(decoded == walk)
    }

    // MARK: - Fixtures

    /// 2026-09-23.
    private static let today = DayKey(year: 2026, month: 9, day: 23)
}
