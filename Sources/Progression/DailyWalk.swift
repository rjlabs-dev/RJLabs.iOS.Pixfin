import Foundation
import Models

/// The walking goal for one day, set from the reader's own week.
///
/// **It exists because the tank's own goal is too far away to act on.** A tank asks for
/// 40,000 to 60,000 steps over a week or two, and a stage for ten to twenty thousand of
/// them - several days at the pace real users walk. Nothing on the tank answered "what
/// should I do today?", and a target that far off does not change anyone's afternoon.
///
/// **Set from the reader's own week, never a fixed 10,000.** Ten thousand is out of reach
/// for someone who walks three thousand and means nothing to someone who walks twelve, so
/// the goal is the reader's recent average plus a few minutes of walking. It moves with
/// them: the week it is read from slides a day at a time, so days that meet it lift the
/// next goal a little and days that miss it lower it, and nobody is ever told which.
///
/// **The average is `StepPace`'s**, the same reading onboarding's plan page and the
/// paywall's walking card make, so the plan those two show before the price is the goal
/// the tank sets the day after. Without a week to read, the plan page reads the same
/// `starterSteps(for:)` the tank does.
public enum DailyWalkGoal {

    /// Added to the reader's own average: about five minutes of walking at
    /// `stepsPerMinute`. Enough to be a goal rather than a description of what they
    /// already do, small enough to be met on an ordinary day.
    public static let stretchSteps = 500

    /// The goal until Health has three days of the last week to read - a new phone, or one
    /// that stayed on a desk - set from how active the reader said their days are, on the
    /// onboarding tour's activity page. 5,000, roughly what an average person walks, for a
    /// reader who was never asked: one who installed before the tour asked it, or a returning
    /// subscriber, whose tour asks nothing.
    ///
    /// **Only ever a starting point.** A week that has something to say always wins over the
    /// answer (`steps(history:activity:)`): it is what the reader actually walks, where the
    /// answer is how they see their days.
    public static func starterSteps(for activity: OnboardingProfile.Activity?) -> Int {
        switch activity {
        case .sitting:          3_500
        case .someWalking, nil: 5_000
        case .onFeet:           7_500
        case .very:             10_000
        }
    }

    /// The smallest goal ever set, so a week of phone-on-a-desk days cannot produce a goal
    /// that is met by walking to the kettle.
    public static let minimumSteps = 1_000

    /// Steps in a minute of ordinary walking. What turns steps left into the minutes the
    /// tank shows - people plan a walk in minutes, not in steps.
    public static let stepsPerMinute = 100

    /// The goal for a reader who averages `average` steps a day.
    public static func steps(forAverage average: Int) -> Int {
        max(minimumSteps, average + stretchSteps)
    }

    /// The goal a week of history sets, or the starter goal for `activity` when the week has
    /// too little in it to say anything (`StepPace.averageSteps`).
    public static func steps(history: [DayCount], activity: OnboardingProfile.Activity?) -> Int {
        guard let average = StepPace.averageSteps(dailyCounts: history) else {
            return starterSteps(for: activity)
        }
        return steps(forAverage: average)
    }
}

/// Today's walk: the steps taken since midnight against the day's goal.
///
/// Read from Health in one query (`window(endingAt:)`) that covers the goal's week and
/// today together, so the two numbers the tank draws beside each other always come from
/// the same read.
///
/// **Nothing about it outlives the day, and nothing happens when a day falls short.** No
/// streak, no count of missed days, no message: tomorrow simply starts a new walk. That
/// is the app's first design rule - never punish the user - applied to a goal that could
/// otherwise have become a daily verdict.
///
/// **It never leaves the device.** Today's steps and the goal are both measurements of
/// the user read from Health, so neither rides an analytics event.
public struct DailyWalk: Equatable, Sendable {

    /// The day these numbers describe. The tank draws them only on that day, so a walk
    /// read yesterday is never shown as today's.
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

    /// From one read of `window(endingAt:)`: the day matching `today` is today's steps,
    /// and every other day is the week the goal is set from. `activity` is how active the
    /// reader said their days are, which sets the goal while that week has too little in it.
    public init(
        dailyCounts: [DayCount],
        today: Date,
        calendar: Calendar,
        activity: OnboardingProfile.Activity?
    ) {
        let todayKey = DayKey(today, calendar: calendar)
        let todaySteps = dailyCounts.first { $0.day == todayKey }?.count ?? 0
        self.init(
            day: todayKey,
            steps: max(0, todaySteps),
            goal: DailyWalkGoal.steps(
                history: dailyCounts.filter { $0.day != todayKey },
                activity: activity
            )
        )
    }

    public var isMet: Bool { steps >= goal }

    /// Steps still to walk today, never negative.
    public var stepsLeft: Int { max(0, goal - steps) }

    /// How much of the goal is walked, `0...1`.
    public var fraction: Double {
        guard goal > 0 else { return 1 }
        return min(1, Double(steps) / Double(goal))
    }

    /// The walk still to do, in minutes at `DailyWalkGoal.stepsPerMinute`; `0` once the
    /// goal is met.
    ///
    /// Rounded up, so a few steps short never reads as no minutes at all. Past ten minutes
    /// it rounds up to a multiple of five: the tank says "about", and "about 23 min"
    /// claims a precision that a pace of roughly a hundred steps a minute does not have.
    public var minutesLeft: Int {
        guard stepsLeft > 0 else { return 0 }
        let exact = (stepsLeft + DailyWalkGoal.stepsPerMinute - 1) / DailyWalkGoal.stepsPerMinute
        guard exact > 10 else { return exact }
        return (exact + 4) / 5 * 5
    }

    /// The half-open window one read covers: `StepPace`'s week before today, and today.
    /// `from` is a day start, which `HealthKitService.dailySteps(from:to:)` requires.
    public static func window(endingAt now: Date, calendar: Calendar) -> (from: Date, to: Date) {
        let week = StepPace.window(endingBefore: now, calendar: calendar)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: week.to) ?? week.to
        return (week.from, tomorrow)
    }
}

/// What today's walk buys, kept up: the day the creature reaches its next stage if the
/// reader walks the goal every day from here, today's remainder included.
///
/// **This is the line that ties the goal to the creature.** A number of steps is a chore;
/// "keep this up and Sunny reaches the next stage by Thursday" is a reason. It is also
/// honest, because it is exactly the arithmetic the bar will do.
///
/// **Only ever the next stage.** A stage is ten to twenty thousand steps, which is why the
/// daily goal exists at all, and projecting further than the next one would be making a
/// promise about a week nobody has planned.
public struct DailyWalkProjection: Equatable, Sendable {

    public enum Milestone: Equatable, Sendable {
        /// The creature's next growth stage.
        case nextStage
        /// Its last stage, which matures it and completes the tank in the same step.
        case growsUp
    }

    public let milestone: Milestone
    /// Whole days from today: `0` is today, `1` tomorrow.
    public let daysFromToday: Int

    /// The furthest projection stated. A week out is too far to change what anyone does
    /// today - the reason the goal exists in the first place - so a slower pace than that
    /// gets no line rather than a discouraging one.
    public static let longestDays = 6

    public init(milestone: Milestone, daysFromToday: Int) {
        self.milestone = milestone
        self.daysFromToday = daysFromToday
    }

    /// `nil` when there is nothing honest to project: a tank already full, no goal, or a
    /// next stage more than `longestDays` away at this goal.
    ///
    /// `stepDelta` is the tank's live count, not the bar's drawn one: this is a statement
    /// about the tank, like every other number derived from it.
    public init?(walk: DailyWalk, stepDelta: Int, tankOrdinal: Int, growthSegmentsPerBar: Int) {
        let budget = ProgressionBudgets.stepsBudget(forTankOrdinal: tankOrdinal)
        let segments = max(1, growthSegmentsPerBar)
        let credited = ProgressionBudgets.creditedStepDelta(stepDelta: stepDelta, tankOrdinal: tankOrdinal)
        guard walk.goal > 0, budget > 0, credited < budget else { return nil }

        let reached = ProgressionBudgets.stepsSegment(
            stepDelta: credited,
            tankOrdinal: tankOrdinal,
            segmentsPerBar: segments
        )
        let next = min(reached + 1, segments)
        // The first step count at which segment `next` is lit - the ceiling of
        // `next * budget / segments`, since `stepsSegment` floors the other way.
        let line = (next * budget + segments - 1) / segments
        let remaining = line - credited
        guard remaining > 0 else { return nil }

        let days: Int
        if remaining <= walk.stepsLeft {
            // Finishing today's walk crosses the line.
            days = 0
        } else {
            let afterToday = remaining - walk.stepsLeft
            days = (afterToday + walk.goal - 1) / walk.goal
        }
        guard days <= Self.longestDays else { return nil }

        self.init(milestone: next == segments ? .growsUp : .nextStage, daysFromToday: days)
    }
}
