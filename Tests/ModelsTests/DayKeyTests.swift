import Foundation
import Testing

@testable import Models

/// `DayKey`'s order is what a range of days and a sorted daily series are built on - the
/// Progress tab's step history, the plan's goals met - so it has to run the way the calendar
/// does, across a month and a year as well as within one.
struct DayKeyTests {

    @Test("days order by year, then month, then day")
    func daysOrderLikeTheCalendar() {
        let day = DayKey(year: 2026, month: 5, day: 19)
        #expect(day < DayKey(year: 2026, month: 5, day: 20))
        // Across a month: the 31st comes before the 1st of the next.
        #expect(DayKey(year: 2026, month: 5, day: 31) < DayKey(year: 2026, month: 6, day: 1))
        // Across a year: December before January.
        #expect(DayKey(year: 2025, month: 12, day: 31) < DayKey(year: 2026, month: 1, day: 1))
        #expect(!(day < day))
        #expect(day <= day)
    }

    /// A day read back as a date is the start of that same day, so a round trip through it -
    /// which is how a history counts back the week before a day - lands where it started.
    @Test("start(in:) is the start of the day, and reads back as the same day")
    func startReadsBackAsTheSameDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let day = DayKey(year: 2026, month: 3, day: 8)   // a spring-forward day there
        let start = try #require(day.start(in: calendar))
        #expect(start == calendar.startOfDay(for: start))
        #expect(DayKey(start, calendar: calendar) == day)
        let dayBefore = try #require(calendar.date(byAdding: .day, value: -1, to: start))
        #expect(DayKey(dayBefore, calendar: calendar) == DayKey(year: 2026, month: 3, day: 7))
    }

    /// Counting days runs across a month, a year and a clock change as the calendar does, and back
    /// as well as forward - how the Progress tab finds a week's days and the days before a period.
    @Test("adding(days:in:) counts calendar days, forward and back, across months, years and a clock change")
    func addingCountsCalendarDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let day = DayKey(year: 2026, month: 5, day: 19)
        #expect(day.adding(days: 0, in: calendar) == day)
        #expect(day.adding(days: 13, in: calendar) == DayKey(year: 2026, month: 6, day: 1))
        #expect(day.adding(days: -19, in: calendar) == DayKey(year: 2026, month: 4, day: 30))
        #expect(DayKey(year: 2026, month: 1, day: 3).adding(days: -7, in: calendar)
            == DayKey(year: 2025, month: 12, day: 27))
        // Across the spring-forward day there, which is 23 hours long.
        #expect(DayKey(year: 2026, month: 3, day: 7).adding(days: 2, in: calendar)
            == DayKey(year: 2026, month: 3, day: 9))
        #expect(DayKey(year: 2026, month: 3, day: 9).adding(days: -1, in: calendar)
            == DayKey(year: 2026, month: 3, day: 8))
    }

    /// The same order `compactValue` has, which is what storage holding a plain integer keys
    /// off - so a day stored that way and a day compared this way can never disagree.
    @Test("the order agrees with compactValue")
    func orderAgreesWithCompactValue() {
        let days = [
            DayKey(year: 2026, month: 6, day: 1),
            DayKey(year: 2025, month: 12, day: 31),
            DayKey(year: 2026, month: 5, day: 19),
            DayKey(year: 2026, month: 1, day: 1),
        ]
        #expect(days.sorted() == days.sorted { $0.compactValue < $1.compactValue })
        #expect(days.sorted().first == DayKey(year: 2025, month: 12, day: 31))
        #expect(days.max() == DayKey(year: 2026, month: 6, day: 1))
    }
}
