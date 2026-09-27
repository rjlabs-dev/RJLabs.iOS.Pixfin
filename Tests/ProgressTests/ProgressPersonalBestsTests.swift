import Foundation
import Models
import Testing

@testable import Progress

/// Covers which personal bests are new: a record is new when its window - the day, the seven days
/// from a week's first, the month up to today for the one in progress - ended within the last seven
/// days, today included, and the history holds at least 28 days with steps before the window
/// starts. A tie keeps the older record, since equalling one is not setting one.
///
/// On a pinned calendar: UTC, with Tuesday 19 May 2026 as today unless a case says otherwise.
struct ProgressPersonalBestsTests {

    // MARK: - The last seven days

    /// Forty days at 5,000 and one at 12,000: set today or six days ago it is new, set seven days
    /// ago it is not. Far more than 28 days with steps come before any of them.
    @Test("a best day is new for seven days, today included", arguments: [(0, true), (6, true), (7, false)])
    func bestDay(daysAgo: Int, isNew: Bool) {
        var values = Array(repeating: 5_000, count: 40)
        values[values.count - 1 - daysAgo] = 12_000
        let bests = Self.bests(values)

        #expect(bests.bestDay == PersonalBest(value: 12_000, day: Self.day(-daysAgo)))
        #expect(bests.isNew(.day) == isNew)
    }

    /// Sixty days at 5,000 and one week at 9,000 a day. The week is dated by its first day and ends
    /// six days later: ending today or six days ago it is new, and seven or eight days after it
    /// ended it no longer is.
    @Test(
        "a best week is new until seven days after it ended",
        arguments: [(0, true), (6, true), (7, false), (8, false)]
    )
    func bestWeek(endedDaysAgo: Int, isNew: Bool) {
        var values = Array(repeating: 5_000, count: 60)
        let lastDay = values.count - 1 - endedDaysAgo
        for index in (lastDay - 6)...lastDay {
            values[index] = 9_000
        }
        let bests = Self.bests(values)

        #expect(bests.bestWeek == PersonalBest(value: 63_000, day: Self.day(-endedDaysAgo - 6)))
        #expect(bests.isNew(.week) == isNew)
    }

    /// The month in progress ends today: May, walked at 8,000 a day to the 19th, outwalks March and
    /// April at 3,000, and is new while it runs. Sixty-one days with steps come before its first.
    @Test("the month in progress is new")
    func monthInProgress() {
        let series = Self.series(from: DayKey(year: 2026, month: 3, day: 1), through: Self.today) { day in
            day.month == 5 ? 8_000 : 3_000
        }
        let bests = ProgressFeature.metricBests(from: series, today: Self.today, calendar: Self.calendar)

        #expect(bests.bestMonth == PersonalBest(value: 152_000, day: DayKey(year: 2026, month: 5, day: 1)))
        #expect(bests.isNew(.month))
    }

    /// A finished month ends on its last day. May at 8,000 a day is the best month, over March and
    /// April at 3,000 and the first days of June at 5,000: on June 3 it ended three days ago and is
    /// new, and on June 7 it ended seven days ago and is not.
    @Test("last month is new for its first days out", arguments: [(3, true), (7, false)])
    func lastMonth(dayOfJune: Int, isNew: Bool) {
        let today = DayKey(year: 2026, month: 6, day: dayOfJune)
        let series = Self.series(from: DayKey(year: 2026, month: 3, day: 1), through: today) { day in
            switch day.month {
            case 5: return 8_000
            case 6: return 5_000
            default: return 3_000
            }
        }
        let bests = ProgressFeature.metricBests(from: series, today: today, calendar: Self.calendar)

        #expect(bests.bestMonth == PersonalBest(value: 248_000, day: DayKey(year: 2026, month: 5, day: 1)))
        #expect(bests.isNew(.month) == isNew)
    }

    // MARK: - The history before

    /// The 28 are days with steps. Ten empty days and then 27 walked put 37 days before today's
    /// record, and it is still not new; with 28 walked, it is.
    @Test("a record needs 28 days with steps before it", arguments: [(27, false), (28, true)])
    func daysWithStepsBefore(walked: Int, isNew: Bool) {
        let values = Array(repeating: 0, count: 10) + Array(repeating: 5_000, count: walked) + [12_000]
        let bests = Self.bests(values)

        #expect(bests.bestDay == PersonalBest(value: 12_000, day: Self.today))
        #expect(bests.isNew(.day) == isNew)
    }

    /// A new phone: a week of walking, whose every record ends inside the last seven days. None is
    /// new, since nothing came before them to beat.
    @Test("a history of a few days sets no new record")
    func newPhone() {
        let bests = Self.bests([4_200, 6_100, 5_800, 7_300, 3_900, 6_600, 2_100])

        #expect(bests.bestDay != nil)
        #expect(bests.bestWeek != nil)
        #expect(bests.bestMonth != nil)
        #expect(bests.newRecords.isEmpty)
    }

    // MARK: - Ties

    /// Equalling a record is not setting one. Today's 12,000 equals the 12,000 of twenty days ago,
    /// so the record stays where it was set, and nothing is new.
    @Test("a day that equals the record keeps the older one")
    func dayTie() {
        var values = Array(repeating: 5_000, count: 40)
        values[values.count - 21] = 12_000
        values[values.count - 1] = 12_000
        let bests = Self.bests(values)

        #expect(bests.bestDay == PersonalBest(value: 12_000, day: Self.day(-20)))
        #expect(!bests.isNew(.day))
    }

    /// Two weeks at 9,000 a day, one that ended twenty days ago and one that ends today: the older
    /// holds the record.
    @Test("a week that equals the record keeps the older one")
    func weekTie() {
        var values = Array(repeating: 5_000, count: 60)
        for lastDay in [values.count - 21, values.count - 1] {
            for index in (lastDay - 6)...lastDay {
                values[index] = 9_000
            }
        }
        let bests = Self.bests(values)

        #expect(bests.bestWeek == PersonalBest(value: 63_000, day: Self.day(-26)))
        #expect(!bests.isNew(.week))
    }

    /// May, to the 19th at 6,000 a day, totals exactly what April did at 3,800: 114,000. The older
    /// month holds the record, and April, three weeks gone, is not new, where May would have been.
    /// The totals are a dictionary, so a tie is decided by the comparison and not by whichever
    /// month its order happened to meet first.
    @Test("a month that equals the record keeps the older one")
    func monthTie() {
        let series = Self.series(from: DayKey(year: 2026, month: 4, day: 1), through: Self.today) { day in
            day.month == 5 ? 6_000 : 3_800
        }
        let bests = ProgressFeature.metricBests(from: series, today: Self.today, calendar: Self.calendar)

        #expect(bests.bestMonth == PersonalBest(value: 114_000, day: DayKey(year: 2026, month: 4, day: 1)))
        #expect(!bests.isNew(.month))
    }

    // MARK: - The windows

    /// A record's window: the day itself; the seven days from a week's first, across a year's end;
    /// a month from its first to its last, whatever its length.
    @Test("a record's window runs from its day to the end of its day, week or month")
    func windows() {
        func window(_ period: MetricBests.Period, _ first: DayKey) -> ClosedRange<DayKey>? {
            ProgressFeature.recordWindow(period, startingOn: first, calendar: Self.calendar)
        }
        let may19 = DayKey(year: 2026, month: 5, day: 19)
        #expect(window(.day, may19) == may19...may19)
        #expect(window(.week, DayKey(year: 2026, month: 12, day: 28))
                == DayKey(year: 2026, month: 12, day: 28)...DayKey(year: 2027, month: 1, day: 3))
        #expect(window(.month, DayKey(year: 2028, month: 2, day: 1))
                == DayKey(year: 2028, month: 2, day: 1)...DayKey(year: 2028, month: 2, day: 29))
        #expect(window(.month, DayKey(year: 2026, month: 12, day: 1))
                == DayKey(year: 2026, month: 12, day: 1)...DayKey(year: 2026, month: 12, day: 31))
    }

    /// A record dated after today - the clock set back since it was read - is not new, though the
    /// same record is new read on its own day.
    @Test("a window after today is not new")
    func windowAfterToday() {
        let series = Self.series(Array(repeating: 5_000, count: 60), endingOn: Self.day(2))
        let tomorrow = Self.day(1)

        #expect(!ProgressFeature.isNewRecord(
            window: tomorrow...tomorrow, in: series, today: Self.today, calendar: Self.calendar
        ))
        #expect(ProgressFeature.isNewRecord(
            window: tomorrow...tomorrow, in: series, today: tomorrow, calendar: Self.calendar
        ))
    }
}

// MARK: - Fixtures

extension ProgressPersonalBestsTests {

    /// Tuesday, 19 May 2026.
    private static let today = DayKey(year: 2026, month: 5, day: 19)

    /// Gregorian in UTC.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }()

    /// The day `offset` days from today.
    private static func day(_ offset: Int) -> DayKey {
        today.adding(days: offset, in: calendar) ?? today
    }

    /// One entry a day, oldest first, the last one on `last`.
    private static func series(_ values: [Int], endingOn last: DayKey = today) -> [DayCount] {
        values.enumerated().compactMap { offset, count -> DayCount? in
            last.adding(days: offset - (values.count - 1), in: calendar).map { DayCount(day: $0, count: count) }
        }
    }

    /// One entry a day from `first` through `last`, each day's steps from `steps`.
    private static func series(from first: DayKey, through last: DayKey, steps: (DayKey) -> Int) -> [DayCount] {
        var days: [DayCount] = []
        var day = first
        while day <= last {
            days.append(DayCount(day: day, count: steps(day)))
            guard let next = day.adding(days: 1, in: calendar) else { break }
            day = next
        }
        return days
    }

    /// The bests of `values`, one a day ending today.
    private static func bests(_ values: [Int]) -> MetricBests {
        ProgressFeature.metricBests(from: series(values), today: today, calendar: calendar)
    }
}
