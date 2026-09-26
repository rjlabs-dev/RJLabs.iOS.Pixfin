import Foundation

/// Pure-Foundation helper for the day-number computation. Counts whole
/// calendar days from `startedAt` to `now` and adds 1 so the tank's first
/// day reads "Day 1". Clamped at 1.
///
/// Here rather than beside the tank's day line, which is where it started,
/// because two screens count a tank's days and must never disagree: the
/// completed tank's "days to complete" and the Progress tab's "grew up in 6
/// days", which says that same number again. Neither feature may import the
/// other, and both import this module.
public enum TankDayCounter {

    public static func dayNumber(
        startedAt: Date,
        now: Date,
        calendar: Calendar = .current
    ) -> Int {
        let startOfStart = calendar.startOfDay(for: startedAt)
        let startOfNow = calendar.startOfDay(for: now)
        let components = calendar.dateComponents([.day], from: startOfStart, to: startOfNow)
        return max(1, (components.day ?? 0) + 1)
    }
}
