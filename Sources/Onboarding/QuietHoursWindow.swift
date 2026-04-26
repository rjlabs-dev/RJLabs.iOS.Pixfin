// TODO: move to Models target once it is fleshed out (STACK.md §4.1).

import Foundation

public struct QuietHoursWindow: Hashable, Codable, Sendable {

    public var startMinuteOfDay: Int
    public var endMinuteOfDay: Int

    public init(startMinuteOfDay: Int, endMinuteOfDay: Int) {
        self.startMinuteOfDay = Self.clamp(startMinuteOfDay)
        self.endMinuteOfDay = Self.clamp(endMinuteOfDay)
    }

    public static let `default` = QuietHoursWindow(
        startMinuteOfDay: 22 * 60,
        endMinuteOfDay: 7 * 60
    )

    private static func clamp(_ value: Int) -> Int {
        ((value % 1_440) + 1_440) % 1_440
    }
}

extension QuietHoursWindow {

    public init(start: Date, end: Date, calendar: Calendar = .current) {
        self.init(
            startMinuteOfDay: Self.minuteOfDay(start, calendar: calendar),
            endMinuteOfDay: Self.minuteOfDay(end, calendar: calendar)
        )
    }

    public func startDate(on day: Date = Date(), calendar: Calendar = .current) -> Date {
        Self.date(byAddingMinutes: startMinuteOfDay, to: day, calendar: calendar)
    }

    public func endDate(on day: Date = Date(), calendar: Calendar = .current) -> Date {
        Self.date(byAddingMinutes: endMinuteOfDay, to: day, calendar: calendar)
    }

    private static func minuteOfDay(_ date: Date, calendar: Calendar) -> Int {
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
    }

    private static func date(byAddingMinutes minutes: Int, to day: Date, calendar: Calendar) -> Date {
        let startOfDay = calendar.startOfDay(for: day)
        return calendar.date(byAdding: .minute, value: minutes, to: startOfDay) ?? startOfDay
    }
}
