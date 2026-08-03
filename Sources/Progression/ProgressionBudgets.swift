import Foundation
import Models

/// Pure-rules namespace for the metric → growth math.
///
/// These functions are deterministic and side-effect-free; ProgressionFeature
/// composes them into reducer state, but TankFeature, WidgetFeature, and any
/// future progress-bar surface can call them directly to render values
/// without going through a reducer round-trip.
///
/// **Per-tank segment counts.** The water and steps bars no longer share a
/// global `segmentsPerBar` constant. Each tank carries its own
/// `waterSegmentsPerBar` (= the species's growth-stage count) and
/// `stepsSegmentsPerBar` (= the journey's segment count). The functions
/// here take those counts as parameters; nothing in this namespace assumes
/// a fixed bar density. The `defaultSegmentsPerBar` constant below is
/// retained as a *fallback default* for legacy call sites and for tests
/// that haven't been migrated to a per-tank-shape — no production tank
/// path should rely on it once `TankFeature` is wired through.
public enum ProgressionBudgets {

    /// Backwards-compatibility default for call sites that haven't yet been
    /// updated to pass per-tank segment counts. Production tanks created
    /// via `TankFeature.beginNewTank` snapshot the species's stage count
    /// and the journey's segment count into the tank itself, so this
    /// fallback only fires for legacy fixtures.
    public static let defaultSegmentsPerBar = 5

    // MARK: - Budgets per tank ordinal

    /// First tank is intentionally easier so the user reaches their first
    /// "tank complete" celebration around day 5 at target pace; second steps
    /// up; third+ settles into the steady-state 10-day pacing. Ordinal-based
    /// (not per-species, not per-journey) — the *total* effort to complete a
    /// tank is the same regardless of which species/journey the user picked;
    /// only the segment density (granularity of feedback) varies.
    public static func stepsBudget(forTankOrdinal n: Int) -> Int {
        switch n {
        case 1:  return 40_000
        case 2:  return 50_000
        default: return 60_000
        }
    }

    /// Mirrors the steps ramp on the manual-log side: 15 logs to fill the
    /// first tank's water bar (5 days at 3 logs/day target pace), 23 for the
    /// second, 30 for the third+. Same ordinal-based reasoning as
    /// `stepsBudget` — total logs to fill the bar are species-agnostic;
    /// a 7-stage species just spreads those logs across more visual
    /// thresholds.
    public static func waterLogsBudget(forTankOrdinal n: Int) -> Int {
        switch n {
        case 1:  return 15
        case 2:  return 23
        default: return 30
        }
    }

    // MARK: - Segment derivation

    /// Number of `1/segmentsPerBar` thresholds the water bar has crossed
    /// for the given log count, in `0...segmentsPerBar`. Integer division
    /// lands at canonical thresholds — for tank #1 with budget=15 and
    /// `segmentsPerBar=5` this gives 3/6/9/12/15 logs per segment; with
    /// `segmentsPerBar=7` it gives 2.14/4.28/… (floored).
    public static func waterSegment(
        logCount: Int,
        tankOrdinal: Int,
        segmentsPerBar: Int
    ) -> Int {
        let segments = max(1, segmentsPerBar)
        let budget = waterLogsBudget(forTankOrdinal: tankOrdinal)
        guard budget > 0, logCount > 0 else { return 0 }
        let raw = (logCount * segments) / budget
        return min(raw, segments)
    }

    /// Number of `1/segmentsPerBar` thresholds the steps bar has crossed for
    /// the given per-tank step delta (lifetime steps minus the tank's start
    /// snapshot), in `0...segmentsPerBar`. Clamped on both ends so an
    /// imported HealthKit history can't overflow and a (theoretically)
    /// negative delta can't underflow.
    public static func stepsSegment(
        stepDelta: Int,
        tankOrdinal: Int,
        segmentsPerBar: Int
    ) -> Int {
        let segments = max(1, segmentsPerBar)
        let budget = stepsBudget(forTankOrdinal: tankOrdinal)
        guard budget > 0 else { return 0 }
        let nonNegative = max(0, stepDelta)
        let raw = (nonNegative * segments) / budget
        return min(raw, segments)
    }

    // MARK: - Continuous progress

    /// Water progress across the *whole* bar as a `0...1` fraction — the
    /// un-quantized companion to `waterSegment`. Segment crossings are the
    /// milestone events (they advance the creature's stage), but the bar
    /// itself renders from this so every single log moves something visibly:
    /// 2 of 30 logs shows a sliver inside the first segment rather than an
    /// untouched bar. `floor(fraction * segmentsPerBar)` reproduces
    /// `waterSegment` exactly, so the two never disagree.
    public static func waterFraction(logCount: Int, tankOrdinal: Int) -> Double {
        let budget = waterLogsBudget(forTankOrdinal: tankOrdinal)
        guard budget > 0 else { return 0 }
        return min(1, max(0, Double(logCount) / Double(budget)))
    }

    /// Steps progress across the whole bar as a `0...1` fraction — the
    /// un-quantized companion to `stepsSegment`, on the same rationale as
    /// `waterFraction`. Clamped on both ends so an imported HealthKit history
    /// can't overflow and a negative delta can't underflow.
    public static func stepsFraction(stepDelta: Int, tankOrdinal: Int) -> Double {
        let budget = stepsBudget(forTankOrdinal: tankOrdinal)
        guard budget > 0 else { return 0 }
        return min(1, max(0, Double(stepDelta) / Double(budget)))
    }

    // MARK: - Stage derivation

    /// Maps a water-bar segment count to the growth stage the species is
    /// currently at. Segments and growth stages are 1:1 — the water bar IS
    /// the growth bar — so `species.growthStages[segment]` (clamped) is the
    /// answer. Convenience function lives here so callers don't need to
    /// import `Models` just to do the clamp themselves.
    public static func growthStage(
        forWaterSegment segment: Int,
        species: Species
    ) -> GrowthStage {
        species.growthStage(forWaterSegment: segment)
    }

    /// Index into the species's `growthStages` array for the current water
    /// segment, clamped to `[0, stageCount-1]`. Used by ProgressionFeature
    /// to track stage transitions: a "stage advance" happens whenever this
    /// index increases.
    public static func growthStageIndex(
        forWaterSegment segment: Int,
        species: Species
    ) -> Int {
        let count = max(1, species.growthStages.count)
        return max(0, min(count - 1, segment))
    }

    /// Locale-free mood key for the day-counter caption ("Day N · {mood}").
    /// Maps the user's water-bar progress fraction (segment / segmentsPerBar)
    /// onto a six-step mood label so the copy still cycles through the same
    /// six phrases (`sprouting` → `complete`) regardless of how many
    /// segments the bar has. A 5-segment bar hits each mood at one segment
    /// each; a 10-segment bar hits each mood at two segments each.
    public static func mood(
        forWaterSegment segment: Int,
        segmentsPerBar: Int
    ) -> ProgressionMood {
        let segments = max(1, segmentsPerBar)
        let clampedSegment = max(0, min(segments, segment))
        // Six mood buckets (sprouting…complete). Map the user's progress
        // fraction onto the bucket index. Use ceiling for the terminal
        // segment so the very last position lands on `complete`.
        let buckets = ProgressionMood.allCases.count   // 6
        if clampedSegment >= segments { return .complete }
        let idx = min(buckets - 1, (clampedSegment * (buckets - 1)) / segments)
        return ProgressionMood.allCases[idx]
    }
}

public enum ProgressionMood: String, Hashable, Sendable, CaseIterable {
    case sprouting
    case settling
    case reefForming
    case thriving
    case nearCompletion
    case complete
}
