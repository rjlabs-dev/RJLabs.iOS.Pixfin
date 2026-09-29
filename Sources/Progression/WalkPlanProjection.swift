import Foundation

/// Where the reader's daily walking goal goes if they walk it: rising toward 8,000 steps a
/// day, and what that buys the creatures they raise on the way. Onboarding's plan page draws
/// it as a line, names the day it arrives, and counts the weeks to three creatures.
///
/// **The rise is the goal's own arithmetic, read at its most cautious.** The tank's goal is
/// the last seven days' average plus `DailyWalkGoal.stretchSteps` (500), so a week walked at
/// the goal averages the goal, and the week after it asks 500 more. That is the rise stated
/// here: 500 a week, spread evenly over the week's days. Walked day by day it comes sooner -
/// the goal is set again each day over a sliding week, so every day walked at it lifts the
/// next, and exact goal-walking climbs nearer 875 a week - so a day read off this line is
/// one a reader walking their plan reaches on or before it, which is what "by" promises.
///
/// **8,000 a day is where the benefit levels off.** A 2022 meta-analysis in The Lancet Public
/// Health (Paluch et al., 15 studies, 47,471 adults) found the risk of dying early kept
/// falling with more daily steps until about 6,000 to 8,000 a day for adults aged 60 and
/// over, and 8,000 to 10,000 for younger adults. The plan page cites it. A goal already at
/// or past it is not raised further here: the page draws it against 8,000 on a scale, and says
/// the plan is already there.
///
/// **Nothing here leaves the device**: every number is derived from the reader's steps or
/// from what they said about their days.
public enum WalkPlanProjection {

    /// The daily goal the plan rises toward.
    public static let targetSteps = 8_000

    /// How much the goal rises in a week of walking it: the stretch the goal adds to a week's
    /// average.
    public static let weeklyRise = DailyWalkGoal.stretchSteps

    /// How far the line runs when it has nowhere to rise to, for a goal already at the target
    /// or past it: four weeks, the span of a rising line toward a nearby target.
    public static let flatDays = 28

    /// One point on the line: `day` days from today, and the goal on that day.
    public struct Point: Hashable, Sendable {
        public let day: Int
        public let steps: Int

        public init(day: Int, steps: Int) {
            self.day = day
            self.steps = steps
        }
    }

    /// The goal `day` days into a plan that starts at `goal` today: risen by `weeklyRise` a
    /// week and capped at the target, or `goal` itself for a goal already there.
    public static func goal(onDay day: Int, startingAt goal: Int) -> Double {
        guard goal < targetSteps else { return Double(goal) }
        let risen = Double(goal) + Double(weeklyRise) * Double(max(0, day)) / 7
        return min(Double(targetSteps), risen)
    }

    /// How many days from today a plan starting at `goal` reaches the target, rounded up so
    /// the day named is never early; `nil` for a goal already there.
    public static func daysToTarget(fromGoal goal: Int) -> Int? {
        guard goal < targetSteps else { return nil }
        let short = targetSteps - max(0, goal)
        return (short * 7 + weeklyRise - 1) / weeklyRise
    }

    /// How many days of walking the rising plan it takes to walk `steps` in all, today counted
    /// as a whole day, the way `StepPace` counts its days.
    public static func days(toWalk steps: Int, startingAt goal: Int) -> Int {
        guard steps > 0, goal > 0 else { return 0 }
        var walked = 0.0
        var days = 0
        while walked < Double(steps) {
            walked += self.goal(onDay: days, startingAt: goal)
            days += 1
        }
        return days
    }

    /// `days` said in weeks: rounded to the nearest, and at least one.
    public static func weeks(forDays days: Int) -> Int {
        max(1, Int((Double(days) / 7).rounded()))
    }

    /// How far a plan that started at `startGoal` has come toward the target by the day its goal
    /// is `goal`, in whole percent: the Progress tab's "35% of the way".
    ///
    /// **Rounded down**, so 100 means the plan has arrived and never that it is a few steps short,
    /// and **held between 0 and 100**: a goal that fell below its start is at the start, not
    /// behind it, and one past the target is there. `nil` for a plan that started at the target
    /// or past it, which never had a way to go.
    public static func percentOfTheWay(fromGoal startGoal: Int, toGoal goal: Int) -> Int? {
        guard startGoal < targetSteps else { return nil }
        let percent = (goal - startGoal) * 100 / (targetSteps - startGoal)
        return min(100, max(0, percent))
    }

    /// The same distance as a fraction, `0...1` and not rounded, for a bar that fills with it: `1`
    /// for a plan that started at the target or past it, which is where its bar has nothing left
    /// to fill.
    public static func fractionOfTheWay(fromGoal startGoal: Int, toGoal goal: Int) -> Double {
        guard startGoal < targetSteps else { return 1 }
        let fraction = Double(goal - startGoal) / Double(targetSteps - startGoal)
        return min(1, max(0, fraction))
    }

    /// The line the plan page draws: the goal once a week from today, and the day it reaches
    /// the target as its last point; or, for a goal already there, the goal held flat for
    /// `flatDays`.
    public static func curve(startingAt goal: Int) -> [Point] {
        guard let arrival = daysToTarget(fromGoal: goal) else {
            return stride(from: 0, through: flatDays, by: 7).map { Point(day: $0, steps: goal) }
        }
        let weekly = stride(from: 0, to: arrival, by: 7).map { day in
            Point(day: day, steps: Int(self.goal(onDay: day, startingAt: goal).rounded()))
        }
        return weekly + [Point(day: arrival, steps: targetSteps)]
    }
}
