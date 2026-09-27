import Foundation

/// Today's walk: the steps taken since midnight against the day's goal.
///
/// The tank reads it from Health (`init(dailyCounts:today:calendar:activity:)`, in
/// `Progression`, beside the goal it sets) and keeps the last read in
/// `@Shared(.dailyWalk)`, and every glance surface draws it from the snapshot the phone writes
/// (`WatchTankSnapshot.dailyWalk`). So the stored core and the readings every surface makes of
/// it live here, where the widget and the watch can reach them without the reading from Health.
///
/// **Nothing about it outlives the day, and nothing happens when a day falls short.** No
/// streak, no count of missed days, no message: tomorrow simply starts a new walk
/// (`carried(to:)`). That is the app's first design rule - never punish the user - applied to a
/// goal that could otherwise have become a daily verdict.
///
/// **It never leaves the user's devices.** Today's steps and the goal are both measurements of
/// the user read from Health, so neither rides an analytics event, and the slice is never
/// mirrored to iCloud: it goes to the App Group file the widget reads and, over
/// WatchConnectivity, to the paired watch, and nowhere else.
public struct DailyWalk: Equatable, Codable, Sendable {

    /// The day these numbers describe. The tank draws them only on that day, so a walk read
    /// yesterday is never shown as today's.
    public let day: DayKey
    /// Steps since midnight.
    public let steps: Int
    /// The day's goal (`DailyWalkGoal`).
    public let goal: Int

    public init(day: DayKey, steps: Int, goal: Int) {
        self.day = day
        self.steps = steps
        self.goal = goal
    }

    /// Steps in a minute of ordinary walking. What turns steps left into the minutes the tank
    /// shows - people plan a walk in minutes, not in steps.
    public static let stepsPerMinute = 100

    public var isMet: Bool { steps >= goal }

    /// Steps still to walk today, never negative.
    public var stepsLeft: Int { max(0, goal - steps) }

    /// How much of the goal is walked, `0...1`.
    public var fraction: Double {
        guard goal > 0 else { return 1 }
        return min(1, Double(steps) / Double(goal))
    }

    /// The walk still to do, in minutes at `stepsPerMinute`; `0` once the goal is met.
    ///
    /// Rounded up, so a few steps short never reads as no minutes at all. Past ten minutes
    /// it rounds up to a multiple of five: the tank says "about", and "about 23 min"
    /// claims a precision that a pace of roughly a hundred steps a minute does not have.
    public var minutesLeft: Int {
        guard stepsLeft > 0 else { return 0 }
        let exact = (stepsLeft + Self.stepsPerMinute - 1) / Self.stepsPerMinute
        guard exact > 10 else { return exact }
        return (exact + 4) / 5 * 5
    }

    /// This walk as it stands on `day`: itself on its own day, and on any later day no steps yet
    /// against the same goal - the goal last read, which the next read corrects if the week moved
    /// it. `nil` on an earlier day, which a clock set back can produce: there is no walk to say
    /// anything about there.
    ///
    /// What lets a surface that cannot read Health - the widget, the watch - start a new day at
    /// midnight on its own, rather than carrying yesterday's steps into today until the phone
    /// next reads.
    public func carried(to day: DayKey) -> DailyWalk? {
        if day == self.day { return self }
        guard day > self.day else { return nil }
        return DailyWalk(day: day, steps: 0, goal: goal)
    }
}
