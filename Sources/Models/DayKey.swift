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

    /// The day as one number, `20260924`, for storage that holds a plain integer
    /// (`@Shared(.dailyWalkCheeredDay)`). Exact and ordered like the day itself, and
    /// never `0`, which is what that storage uses for "no day yet".
    public var compactValue: Int { year * 10_000 + month * 100 + day }
}
