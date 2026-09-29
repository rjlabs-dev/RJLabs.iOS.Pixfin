import Foundation
import Models
import Progression

/// The reader's plan as the Progress tab's two plan cards draw it: where it started, where it is
/// today, where it goes and when it gets there - the plan page's promise, kept.
///
/// **Every number is the plan's own arithmetic**, worked out in `Progression`: the goal on a day is
/// `WalkPlanHistory`'s, set exactly as the tank sets today's; the rise and the day it reaches 8,000
/// are `WalkPlanProjection`'s, as on the plan page; and how far it has come is
/// `WalkPlanProjection.percentOfTheWay(fromGoal:toGoal:)`. Nothing here is stored and nothing
/// leaves the device: the plan's start is kept as a day, and its goal is worked out again from the
/// steps whenever the tab draws it.
struct ProgressPlan: Equatable {

    /// The day the plan started, and the goal it had that day.
    struct Start: Equatable {
        let day: DayKey
        let goal: Int
    }

    /// Today's walk: today's steps against today's goal, which is the number Your plan leads with
    /// and the goal under the tank's steps bar.
    let walk: DailyWalk
    /// Where the plan started, or `nil` until that day is known - the first seconds of a first
    /// launch, before the launch restore has answered and the day is seated.
    let start: Start?
    /// How many days from today walking the plan takes today's goal to 8,000 a day, or `nil` once
    /// it is there (`WalkPlanProjection.daysToTarget(fromGoal:)`).
    let daysToTarget: Int?
    /// Today, counted in days from the plan's first day; `0` on its first day, and until it is
    /// known.
    let todayIndex: Int
    /// The goal on each day from the plan's first day through today, one point a day, oldest
    /// first: the solid line on Plan progress. Empty until the start is known.
    let walked: [WalkPlanProjection.Point]
    /// Where walking the plan leads from today: the plan page's rise (`WalkPlanProjection.curve`)
    /// from today's goal to the day it reaches 8,000, counted from the plan's first day - the
    /// dashed line. Empty once the goal is there.
    ///
    /// **Always from today**, never from what the tour first promised, so a reader who is behind
    /// that is never shown a gap for it: only where walking the plan from here leads.
    let rise: [WalkPlanProjection.Point]

    /// `startedOn` is the plan's first day (`@Shared(.planStartedOn)`), or `nil` until it is known.
    /// A first day after `today` - a clock put back, or a flight west - is taken as today.
    init(history: WalkPlanHistory, today: DayKey, startedOn: DayKey?) {
        let goal = history.goal(on: today)
        let daysToTarget = WalkPlanProjection.daysToTarget(fromGoal: goal)
        self.walk = DailyWalk(day: today, steps: history.steps(on: today), goal: goal)
        self.daysToTarget = daysToTarget

        if let startedOn {
            let first = min(startedOn, today)
            let goals = history.goals(from: first, through: today)
            self.start = Start(day: first, goal: goals.first?.count ?? goal)
            self.walked = goals.enumerated().map { WalkPlanProjection.Point(day: $0.offset, steps: $0.element.count) }
            self.todayIndex = max(0, goals.count - 1)
        } else {
            self.start = nil
            self.walked = []
            self.todayIndex = 0
        }

        let todayIndex = self.todayIndex
        self.rise = daysToTarget == nil ? [] : WalkPlanProjection.curve(startingAt: goal).map {
            WalkPlanProjection.Point(day: todayIndex + $0.day, steps: $0.steps)
        }
    }

    /// Today's goal: the number Your plan leads with.
    var todayGoal: Int { walk.goal }

    /// How far today's goal has come from the start's toward 8,000, in whole percent - Plan
    /// progress's pill. `nil` until the start is known, and for a plan that started at 8,000 or
    /// more, which had no way to go.
    var percentOfTheWay: Int? {
        start.flatMap { WalkPlanProjection.percentOfTheWay(fromGoal: $0.goal, toGoal: todayGoal) }
    }

    /// How much of Your plan's bar is filled: the same distance unrounded, `0...1`, never below
    /// the start. `nil` until the start is known, when the bar waits.
    var barFraction: Double? {
        start.map { WalkPlanProjection.fractionOfTheWay(fromGoal: $0.goal, toGoal: todayGoal) }
    }

    /// Whether the plan started at 8,000 a day or past it, and so never had a way to go. Your plan
    /// then draws today's goal against the target on a scale, not a bar from the start: that bar
    /// would read "Start: 11,100" under its left end and "Target: 8,000" under its right, a fall
    /// from the one to the other. The share card draws what the tab does. `false` until the start
    /// is known, while the bar waits.
    var startedAtOrPastTarget: Bool {
        start.map { $0.goal >= WalkPlanProjection.targetSteps } ?? false
    }

    /// The day the dashed rise reaches 8,000, counted from the plan's first day, or `nil` once the
    /// goal is there.
    var arrivalIndex: Int? {
        daysToTarget.map { todayIndex + $0 }
    }
}
