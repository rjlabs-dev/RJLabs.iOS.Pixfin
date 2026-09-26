import Foundation
import Models

/// The plan kept over time: the goal on any day, the steps walked on it, and whether the one
/// reached the other.
///
/// **A day's goal is set exactly the way the tank sets today's**: `DailyWalkGoal.steps(history:
/// activity:)` over the seven days before that day, which is what `DailyWalk` reads from its
/// one query. So the tank and the Progress tab can never show two goals for the same day, and a
/// day in the past is measured against the goal it had then, never against today's.
///
/// **Built from one Health read**: a daily series, oldest first, one entry a day - the shape
/// `HealthKitService.dailySteps(from:to:)` returns. A day the series does not reach counts as a
/// day with no steps, which is what Health would have answered for it, and which `StepPace`
/// leaves out of an average anyway.
///
/// **Nothing here is stored, and nothing leaves the device.** The day the plan started is kept
/// as a day (`@Shared(.planStartedOn)`), and its goal is worked out again from this whenever it
/// is asked: the plan's numbers are read, shown and dropped. The cost is that steps a Watch
/// syncs late can move a past day's goal a little.
public struct WalkPlanHistory: Equatable, Sendable {

    /// The steps read, one entry a day, oldest first.
    public let dailyCounts: [DayCount]
    /// How active the reader said their days are, on the onboarding tour: what sets a day's
    /// goal while the week before it has too little in it (`DailyWalkGoal.starterSteps(for:)`).
    public let activity: OnboardingProfile.Activity?
    /// The calendar the series' days were counted in, and so the one "the seven days before" a
    /// day is counted in.
    public let calendar: Calendar

    private let stepsByDay: [DayKey: Int]

    public init(dailyCounts: [DayCount], activity: OnboardingProfile.Activity?, calendar: Calendar) {
        self.dailyCounts = dailyCounts
        self.activity = activity
        self.calendar = calendar
        self.stepsByDay = Dictionary(
            dailyCounts.map { ($0.day, max(0, $0.count)) },
            uniquingKeysWith: { _, latest in latest }
        )
    }

    /// Steps walked on `day`, and `0` for a day the series does not reach. Today's are the
    /// steps walked so far.
    public func steps(on day: DayKey) -> Int {
        stepsByDay[day] ?? 0
    }

    /// The goal on `day`: the reader's average over the seven days before it plus a few minutes
    /// of walking, or the starter goal for their answer while those days have fewer than three
    /// with steps. Never set from `day` itself, which would move the finish line while somebody
    /// was walking towards it.
    public func goal(on day: DayKey) -> Int {
        DailyWalkGoal.steps(history: week(before: day), activity: activity)
    }

    /// The goal on every day from `from` through `through`, both included, oldest first: exactly
    /// `goal(on:)` for each, which the Progress tab draws as the plan's line.
    ///
    /// **One pass**, the week sliding forward a day at a time, rather than `goal(on:)` counting
    /// seven days back with the calendar for every day: a line over a plan a year old would
    /// otherwise be a few thousand date sums each time the tab draws it.
    public func goals(from: DayKey, through: DayKey) -> [DayCount] {
        guard from <= through, var cursor = from.start(in: calendar) else { return [] }
        var window = week(before: from)
        var goals: [DayCount] = []
        while true {
            let day = DayKey(cursor, calendar: calendar)
            guard day <= through else { break }
            goals.append(DayCount(day: day, count: DailyWalkGoal.steps(history: window, activity: activity)))
            // The day just set joins the week the next day's goal is read from, and the week's
            // oldest day leaves it.
            if window.count >= StepPace.windowDays { window.removeFirst() }
            window.append(DayCount(day: day, count: steps(on: day)))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return goals
    }

    /// Whether `day`'s steps reached its goal. Today counts from the moment it is met, since its
    /// steps are the ones walked so far; a day with none is never met, as every goal is at least
    /// `DailyWalkGoal.minimumSteps`.
    public func isGoalMet(on day: DayKey) -> Bool {
        steps(on: day) >= goal(on: day)
    }

    /// How many days from `from` through `through`, both included, met their goal: the Progress
    /// tab's Goals met. Only ever counts up as days are walked - a day short of its goal adds
    /// nothing and takes nothing away, and no run of days in a row is kept for one to break.
    public func goalsMet(from: DayKey, through: DayKey) -> Int {
        daysMeetingGoal(from: from, through: through).count
    }

    /// The days from `from` through `through`, both included, whose steps reached their goal,
    /// oldest first: exactly `isGoalMet(on:)` for each. Today is among them from the moment it is
    /// met; a day the series does not reach never is.
    ///
    /// **One pass** (`goals(from:through:)`), for the reason that function gives: counted day by
    /// day, a plan a year old would be a few thousand date sums every time the tab drew its count.
    public func daysMeetingGoal(from: DayKey, through: DayKey) -> [DayKey] {
        goals(from: from, through: through).compactMap { goal in
            steps(on: goal.day) >= goal.count ? goal.day : nil
        }
    }

    /// The daily average from `from` through `through`, both included, read the way `StepPace`
    /// reads a week: over the days that recorded any steps, at least three of them, rounded to
    /// the nearest hundred. `nil` below three, where a number would be a guess.
    public func averageSteps(from: DayKey, through: DayKey) -> Int? {
        guard from <= through else { return nil }
        let days = stepsByDay
            .filter { from <= $0.key && $0.key <= through }
            .map { DayCount(day: $0.key, count: $0.value) }
        return StepPace.averageSteps(dailyCounts: days)
    }

    /// The seven days before `day`, oldest first: the week its goal is set from. The same days
    /// `StepPace.window(endingBefore:calendar:)` covers when `day` is today.
    func week(before day: DayKey) -> [DayCount] {
        guard let start = day.start(in: calendar) else { return [] }
        return (1...StepPace.windowDays).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: start) else { return nil }
            let key = DayKey(date, calendar: calendar)
            return DayCount(day: key, count: steps(on: key))
        }
    }
}
