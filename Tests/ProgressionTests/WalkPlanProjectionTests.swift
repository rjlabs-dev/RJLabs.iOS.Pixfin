import Foundation
import Testing

@testable import Progression

/// Covers `WalkPlanProjection` - where the reader's daily goal goes if they walk it, which
/// onboarding's plan page draws as a line, a date and a number of weeks - and the one rule
/// every surface counts a creature's days by (`StepPace.daysToGrowUp`).
struct WalkPlanProjectionTests {

    /// The plan the page leads with rises 500 a week to 8,000 a day. 4,800 is 3,200 short: six
    /// and two fifths weeks, 44.8 days, rounded up so the day named is never early.
    @Test("the day the target is reached, for a few plans")
    func daysToTargetForAFewPlans() {
        #expect(WalkPlanProjection.daysToTarget(fromGoal: 4_800) == 45)
        // 3,000 short: exactly six weeks.
        #expect(WalkPlanProjection.daysToTarget(fromGoal: 5_000) == 42)
        // A sitting reader's starting goal, and the lowest goal the tank ever sets.
        #expect(WalkPlanProjection.daysToTarget(fromGoal: 3_500) == 63)
        #expect(WalkPlanProjection.daysToTarget(fromGoal: DailyWalkGoal.minimumSteps) == 98)
        // A hundred short is a day and two fifths: the second day.
        #expect(WalkPlanProjection.daysToTarget(fromGoal: 7_900) == 2)
    }

    /// A plan already at 8,000 a day, or past it, has nowhere to rise to: the page says to
    /// keep it there instead of naming a day.
    @Test("no day for a plan already at the target or past it")
    func noDayAtOrPastTheTarget() {
        #expect(WalkPlanProjection.daysToTarget(fromGoal: WalkPlanProjection.targetSteps) == nil)
        #expect(WalkPlanProjection.daysToTarget(fromGoal: 10_300) == nil)
    }

    @Test("the goal rises 500 a week, and stops at the target")
    func goalRisesAndStops() {
        #expect(WalkPlanProjection.goal(onDay: 0, startingAt: 4_800) == 4_800)
        #expect(WalkPlanProjection.goal(onDay: 7, startingAt: 4_800) == 5_300)
        #expect(WalkPlanProjection.goal(onDay: 14, startingAt: 4_800) == 5_800)
        #expect(WalkPlanProjection.goal(onDay: 45, startingAt: 4_800) == 8_000)
        #expect(WalkPlanProjection.goal(onDay: 200, startingAt: 4_800) == 8_000)
        // Past the target already, it stays where it is: nothing here raises it further.
        #expect(WalkPlanProjection.goal(onDay: 21, startingAt: 10_300) == 10_300)
    }

    /// The line: the goal once a week, and the day it arrives as the last point - which is
    /// the target, whether or not that day falls on a week's mark.
    @Test("the line runs weekly to the day the target is reached")
    func curveRunsToTheTarget() {
        let points = WalkPlanProjection.curve(startingAt: 4_800)
        #expect(points.map(\.day) == [0, 7, 14, 21, 28, 35, 42, 45])
        #expect(points.map(\.steps) == [4_800, 5_300, 5_800, 6_300, 6_800, 7_300, 7_800, 8_000])
        // Exactly six weeks: the last point is the sixth week's, not a seventh.
        #expect(WalkPlanProjection.curve(startingAt: 5_000).map(\.day) == [0, 7, 14, 21, 28, 35, 42])
        #expect(WalkPlanProjection.curve(startingAt: 7_900) == [
            .init(day: 0, steps: 7_900), .init(day: 2, steps: 8_000),
        ])
    }

    @Test("a plan already past the target is drawn flat for four weeks")
    func curveIsFlatPastTheTarget() {
        let points = WalkPlanProjection.curve(startingAt: 10_300)
        #expect(points.map(\.day) == [0, 7, 14, 21, 28])
        #expect(points.allSatisfy { $0.steps == 10_300 })
    }

    /// The first three creatures: 40,000, 50,000 and 60,000 steps, 150,000 in all, walked at the
    /// rising plan - today counted as a whole day, as `StepPace` counts.
    @Test("the days to walk the first three tanks at the rising plan, and the weeks said for them")
    func firstThreeTanksAtTheRisingPlan() {
        let firstThree = [1, 2, 3].map(ProgressionBudgets.stepsBudget(forTankOrdinal:)).reduce(0, +)
        #expect(firstThree == 150_000)
        // 4,800 rising: 26 days walk 148,000 and some, 27 walk past it. About four weeks.
        #expect(WalkPlanProjection.days(toWalk: firstThree, startingAt: 4_800) == 27)
        #expect(WalkPlanProjection.weeks(forDays: 27) == 4)
        // A sitting reader's 3,500: 33 days, about five weeks.
        #expect(WalkPlanProjection.days(toWalk: firstThree, startingAt: 3_500) == 33)
        #expect(WalkPlanProjection.weeks(forDays: 33) == 5)
        // Past the target, the plan is walked flat: 10,300 a day is 15 days, about two weeks.
        #expect(WalkPlanProjection.days(toWalk: firstThree, startingAt: 10_300) == 15)
        #expect(WalkPlanProjection.weeks(forDays: 15) == 2)
        // A first tank alone at 4,800 rising is still about eight days, as at 4,800 flat.
        #expect(WalkPlanProjection.days(toWalk: 40_000, startingAt: 4_800) == 8)
    }

    @Test("weeks: rounded to the nearest, and never fewer than one")
    func weeksAreRoundedAndAtLeastOne() {
        #expect(WalkPlanProjection.weeks(forDays: 3) == 1)
        #expect(WalkPlanProjection.weeks(forDays: 10) == 1)
        #expect(WalkPlanProjection.weeks(forDays: 11) == 2)
        #expect(WalkPlanProjection.weeks(forDays: 43) == 6)
    }

    /// Nothing to walk takes no days; a plan of no steps walks nothing.
    @Test("no steps to walk, or no goal, is no days")
    func nothingToWalkIsNoDays() {
        #expect(WalkPlanProjection.days(toWalk: 0, startingAt: 4_800) == 0)
        #expect(WalkPlanProjection.days(toWalk: 40_000, startingAt: 0) == 0)
    }

    /// The rule every number of days is said by: rounded, at least one, and none past two
    /// weeks - `StepPace`'s own, now shared with the plan page's other projections.
    @Test("days to grow up: rounded, at least one, none past two weeks or without a goal")
    func daysToGrowUpFollowsTheOneRule() {
        #expect(StepPace.daysToGrowUp(steps: 40_000, goal: 4_800) == 8)
        #expect(StepPace.daysToGrowUp(steps: 40_000, goal: 5_000) == 8)
        // A tank one stride from full is still about a day, never none.
        #expect(StepPace.daysToGrowUp(steps: 0, goal: 5_000) == 1)
        #expect(StepPace.daysToGrowUp(steps: 1_200, goal: 5_000) == 1)
        // 40,000 at 2,900 is 13.8, about 14; at 2,700 it is 14.8, about 15, past two weeks.
        #expect(StepPace.daysToGrowUp(steps: 40_000, goal: 2_900) == 14)
        #expect(StepPace.daysToGrowUp(steps: 40_000, goal: 2_700) == nil)
        #expect(StepPace.daysToGrowUp(steps: 40_000, goal: 0) == nil)
    }
}
