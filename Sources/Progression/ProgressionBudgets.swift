import Foundation
import Models

/// Pure-rules namespace for the metric → growth math.
///
/// These functions are deterministic and side-effect-free; ProgressionFeature
/// composes them into reducer state, but TankFeature, WidgetFeature, and any
/// future progress-bar surface can call them directly to render values
/// without going through a reducer round-trip.
public enum ProgressionBudgets {

    /// Number of distinct creature stages from `.stage1` (newborn) to
    /// `.stage5` (mature). Stage5 is the visible-mature state; tank
    /// completion fires at the next water-bar segment past stage5.
    public static let stagesPerCreature = 5

    /// Both the steps bar and water bar render in 5 segments. The water bar
    /// drives creature stage; the steps bar is motivational only (small
    /// celebration when 5/5, but doesn't gate completion).
    public static let segmentsPerBar = 5

    // MARK: - Budgets per tank ordinal

    /// First tank is intentionally easier so the user reaches their first
    /// "tank complete" celebration around day 5 at target pace; second steps
    /// up; third+ settles into the steady-state 10-day pacing.
    public static func stepsBudget(forTankOrdinal n: Int) -> Int {
        switch n {
        case 1:  return  50_000
        case 2:  return  75_000
        default: return 100_000
        }
    }

    /// Mirrors the steps ramp on the manual-log side: 15 logs to fill the
    /// first tank's water bar (5 days at 3 logs/day target pace), 23 for the
    /// second, 30 for the third+.
    public static func waterLogsBudget(forTankOrdinal n: Int) -> Int {
        switch n {
        case 1:  return 15
        case 2:  return 23
        default: return 30
        }
    }

    // MARK: - Segment derivation

    /// Number of 1/5 thresholds the water bar has crossed for the given log
    /// count, in `0...5`. Integer division lands at the canonical thresholds:
    /// 3/6/9/12/15 for tank #1, floored fractional for tank #2, 6/12/18/24/30
    /// for tank #3+.
    public static func waterSegment(logCount: Int, tankOrdinal: Int) -> Int {
        let budget = waterLogsBudget(forTankOrdinal: tankOrdinal)
        guard budget > 0, logCount > 0 else { return 0 }
        let raw = (logCount * segmentsPerBar) / budget
        return min(raw, segmentsPerBar)
    }

    /// Number of 1/5 thresholds the steps bar has crossed for the given
    /// per-tank step delta (lifetime steps minus the tank's start snapshot),
    /// in `0...5`. Clamped on both ends so an imported HealthKit history
    /// can't overflow and a (theoretically) negative delta can't underflow.
    public static func stepsSegment(stepDelta: Int, tankOrdinal: Int) -> Int {
        let budget = stepsBudget(forTankOrdinal: tankOrdinal)
        guard budget > 0 else { return 0 }
        let nonNegative = max(0, stepDelta)
        let raw = (nonNegative * segmentsPerBar) / budget
        return min(raw, segmentsPerBar)
    }

    // MARK: - Stage derivation

    /// Maps a water-bar segment count to the creature's visible stage.
    /// Segments 0…4 map 1:1 to stages 1…5; segment 5 (tank-complete edge)
    /// keeps the creature at `.stage5` since stage5 is already mature.
    public static func creatureStage(forWaterSegment segment: Int) -> CreatureStage {
        switch segment {
        case ..<1: return .stage1
        case 1:    return .stage2
        case 2:    return .stage3
        case 3:    return .stage4
        default:   return .stage5
        }
    }

    /// Locale-free mood key for the day-counter caption ("Day N · {mood}").
    /// Tank's view maps the case to its localized phrase via the per-feature
    /// xcstrings. Kept here next to the segment math so adding a sixth mood
    /// (or shifting which segment maps to which mood) lives in one place.
    public static func mood(forWaterSegment segment: Int) -> ProgressionMood {
        switch segment {
        case ..<1: return .sprouting
        case 1:    return .settling
        case 2:    return .reefForming
        case 3:    return .coralThriving
        case 4:    return .nearCompletion
        default:   return .complete
        }
    }
}

public enum ProgressionMood: String, Hashable, Sendable, CaseIterable {
    case sprouting
    case settling
    case reefForming
    case coralThriving
    case nearCompletion
    case complete
}
