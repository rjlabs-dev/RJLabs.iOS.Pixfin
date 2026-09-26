import Foundation

/// A calendar day, stripped of time-of-day information.
///
/// Used as the element type of the `daysActive` set persisted across the app:
/// every calendar day on which the active tank's steps move, or a tank is
/// started, gets one `DayKey` inserted. The lifetime stats header counts these
/// to surface a "Days active" number.
///
/// Why not `Set<Date>`: midnight-stripped `Date`s round-trip through
/// `TimeInterval` doubles when JSON-encoded, which can drift across reads
/// and writes. Set membership is exact, but the underlying timestamp isn't.
///
/// Why not `Set<DateComponents>`: `DateComponents` carries 16+ optional
/// fields and its `Codable` shape encodes all of them, which is wasteful
/// and fragile (two semantically-equal day components can encode
/// differently if one fills `era` and the other doesn't).
///
/// `DayKey` is three `Int`s: year, month, day. Stable, exact, tiny.
public struct DayKey: Hashable, Codable, Sendable {

    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar = .current) {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.year = components.year ?? 1
        self.month = components.month ?? 1
        self.day = components.day ?? 1
    }

    /// The start of this day in `calendar` - the other way from `init(_:calendar:)`, for the
    /// arithmetic a day needs a `Date` for, such as the week before it. Read it in the
    /// calendar the key was made in. `nil` only for a day the calendar cannot place.
    public func start(in calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    /// The day `days` days after this one in `calendar`, or before it for a negative count: the
    /// seven days before a day, the same number of days before a period. Counted in calendar
    /// days, so a day a clock change shortens is still one day. `nil` only for a day the calendar
    /// cannot place.
    public func adding(days: Int, in calendar: Calendar) -> DayKey? {
        guard let start = start(in: calendar),
              let shifted = calendar.date(byAdding: .day, value: days, to: start)
        else { return nil }
        return DayKey(shifted, calendar: calendar)
    }

    /// The day as one number, `20260924`, for storage that holds a plain integer
    /// (`@Shared(.dailyWalkCheeredDay)`). Exact and ordered like the day itself, and
    /// never `0`, which is what that storage uses for "no day yet".
    public var compactValue: Int { year * 10_000 + month * 100 + day }
}

/// Days order the way the calendar runs: by year, then month, then day. It is what a range
/// of days (`from...through`) and a sorted daily series are built on, and it holds in any
/// calendar a `DayKey` is made in, since each counts its months and days up through a year.
extension DayKey: Comparable {

    public static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}
