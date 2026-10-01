import Foundation

/// A card on the Progress tab, by the id `progress_card_viewed` reports it under: how far down the
/// tab a visit reaches, one card at a time (`ProgressFeature.State.reportedCards`).
///
/// **Declared in the order the tab draws the cards**, which a card's `position` is read from
/// (`ProgressFeature.State.drawnCards`): a card moved on the tab moves here too. Three are drawn only
/// sometimes - Your companion with a tank, Changes and Activity level over the plan and with
/// something to say - so a card's place among the cards drawn moves with them.
///
/// **Raw values are the wire ids, frozen once shipped**, as the paywall's `GuidedStep`'s are: a
/// renamed id splits a card's history in two.
public enum ProgressCard: String, CaseIterable, Hashable, Sendable {
    case goalsMet         = "goals_met"
    case yourPlan         = "your_plan"
    case planProgress     = "plan_progress"
    case yourCompanion    = "your_companion"
    case yourSteps        = "your_steps"
    case changes          = "changes"
    case activityLevel    = "activity_level"
    case activityCalendar = "activity_calendar"
    case personalBests    = "personal_bests"
    case tankRecords      = "tank_records"
}
