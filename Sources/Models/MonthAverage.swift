import Foundation

/// A calendar month paired with a metric value — a daily-average step count
/// for that month.
///
/// `month` is the first day of the month (day == 1); `value` is that month's
/// total divided by the days elapsed in the month (full days for past months,
/// days-so-far for the current partial month), so the latest bar reflects the
/// running pace rather than being dragged down by days that haven't happened
/// yet. Worked out on the Progress tab from its one daily read of Health, for
/// the "Monthly average" card's steps chart.
///
/// Identified by `month`, so a `[MonthAverage]` plots directly in SwiftUI
/// Charts / `ForEach` without an explicit `id:` keypath.
public struct MonthAverage: Hashable, Codable, Sendable, Identifiable {

    public var id: DayKey { month }
    public let month: DayKey
    public let value: Int

    public init(month: DayKey, value: Int) {
        self.month = month
        self.value = value
    }
}
