import Foundation
import Models
import Progression
import SharedUI

// MARK: - What Share posts

extension ProgressFeature {

    /// The share card's contents, packed from what the tab's own cards draw: Your plan's goal and
    /// bar, Changes' since-start row, Goals met's count and week, and Your companion's creature at
    /// today's stage. So the card cannot drift from the screen - every number on it is one a card
    /// above has already drawn, and none is worked out again here.
    ///
    /// **Never a drop and never a zero**, since the reader posts it: the rise is carried only when
    /// the since-start row went up, and Goals met only once one is met. The plan's goal and the
    /// creature are carried whatever they are, as the tab draws them.
    static func shareData(
        plan: ProgressPlan,
        goalsMet: ProgressGoalsMet?,
        changes: ProgressChanges,
        companion: ProgressCompanion?
    ) -> ProgressShareData {
        let rise = changes.sincePlanStarted.map(\.difference).flatMap { $0 > 0 ? $0 : nil }

        let bar: ProgressShareData.Bar? = {
            // Both or neither: the bar's fill is the way from the start's goal.
            guard let start = plan.start, let fraction = plan.barFraction else { return nil }
            // A plan that started at the target or past it never had a way to go: Your plan draws
            // today's goal against the target on a scale, and the card draws what the tab does.
            if plan.startedAtOrPastTarget {
                return ProgressShareData.Bar.againstTarget(
                    goal: plan.todayGoal,
                    target: WalkPlanProjection.targetSteps
                )
            }
            return ProgressShareData.Bar.fromStart(
                start: start.goal,
                target: WalkPlanProjection.targetSteps,
                fraction: fraction
            )
        }()

        let goalsMetShared = goalsMet.flatMap { goalsMet -> ProgressShareData.GoalsMet? in
            guard goalsMet.count > 0 else { return nil }
            return ProgressShareData.GoalsMet(
                count: goalsMet.count,
                week: goalsMet.week.map {
                    ProgressShareData.GoalsMet.Day(day: $0.day, fraction: $0.fraction, isMet: $0.isMet, isToday: $0.isToday)
                }
            )
        }

        let companionShared = companion.map {
            ProgressShareData.Companion(
                name: $0.name,
                species: $0.species,
                stageIndex: $0.currentIndex,
                variantID: $0.variantID
            )
        }

        return ProgressShareData(
            goal: plan.todayGoal,
            rise: rise,
            bar: bar,
            goalsMet: goalsMetShared,
            companion: companionShared
        )
    }
}

extension ProgressFeature.State {

    /// Whether Share has a plan to post: while the plan's cards draw it. With the Connect prompt up
    /// there is no plan to state, and while the read is on its way the numbers would be the starter
    /// goal rather than the reader's plan. The button is disabled otherwise.
    var canShare: Bool { planCards == .plan }

    /// What Share posts, cut from a history built once - or `nil` while there is no plan to post.
    func shareData(from history: WalkPlanHistory) -> ProgressShareData? {
        guard canShare else { return nil }
        return ProgressFeature.shareData(
            plan: plan(from: history),
            goalsMet: goalsMet(from: history),
            changes: changes(from: history),
            companion: companion(from: history)
        )
    }
}
