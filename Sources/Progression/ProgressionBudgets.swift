import Foundation
import Models

/// Pure-rules namespace for the steps → growth math.
///
/// These functions are deterministic and side-effect-free; ProgressionFeature
/// composes them into reducer state, but TankFeature, the widget, the watch
/// and any future progress-bar surface can call them directly to render values
/// without going through a reducer round-trip.
///
/// **Steps are the only input.** Walking fills the tank's one bar, and the bar
/// is the creature's growth bar: it carries `tank.growthSegmentsPerBar`
/// segments (= the species's growth-stage count minus one, snapshotted at tank
/// creation), each segment walked advances the creature one stage, and the bar
/// fills exactly as the creature reaches its terminal stage - which is also
/// the moment the tank completes.
///
/// The functions take segment counts as parameters; nothing in this namespace
/// assumes a fixed bar density. `defaultSegmentsPerBar` is retained as a
/// *fallback default* for legacy fixtures only.
public enum ProgressionBudgets {

    /// Backwards-compatibility default for call sites that don't pass a
    /// per-tank segment count. Production tanks snapshot the species's stage
    /// transitions and the journey's segment count into the tank itself, so
    /// this fallback only fires for legacy fixtures.
    public static let defaultSegmentsPerBar = 5

    // MARK: - Budget per tank ordinal

    /// First tank is intentionally easier so the user reaches their first
    /// "tank complete" celebration around day 4 at a 10k-a-day pace; second
    /// steps up; third+ settles into the steady-state pacing. Ordinal-based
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

    // MARK: - Credited steps

    /// Per-tank step delta *credited toward progression* - the raw delta bounded
    /// to `stepsBudget(forTankOrdinal:)`, and floored at zero.
    ///
    /// It exists because an imported HealthKit history or a long walk on the
    /// last day overruns the budget, and unbounded the bar's own readout runs
    /// past its denominator: "48,000 / 40,000" over a full bar.
    ///
    /// Clamping cannot move progression, and doesn't need to: `stepsSegment` and
    /// `stepsFraction` below already clamp their own output, so a raw and a
    /// credited delta resolve to the same segment and the same fill. This is
    /// purely what makes the *printed* numbers agree with them.
    ///
    /// The raw delta never leaves the device. It once rode a since-retired
    /// progression event as `step_delta`, which put a HealthKit-derived
    /// measurement in front of a third-party processor: forbidden by Apple's
    /// HealthKit terms, special category under GDPR Article 9, and against this
    /// app's own stated position. Analytics reports steps only as a bucketed
    /// segment index (`steps_segment` on `tank_viewed`), which is app state
    /// rather than a measurement of the user.
    public static func creditedStepDelta(stepDelta: Int, tankOrdinal: Int) -> Int {
        min(max(0, stepDelta), stepsBudget(forTankOrdinal: tankOrdinal))
    }

    // MARK: - Segment derivation

    /// Number of `1/segmentsPerBar` thresholds the steps bar has crossed for
    /// the given per-tank step delta (lifetime steps minus the tank's start
    /// snapshot), in `0...segmentsPerBar`. Clamped on both ends so an
    /// imported HealthKit history can't overflow and a (theoretically)
    /// negative delta can't underflow.
    ///
    /// Called with `tank.growthSegmentsPerBar` for the creature's growth - the
    /// segment count the bar is drawn with, where every crossing is a stage
    /// advance - and with `tank.stepsSegmentsPerBar` for the journey's scene
    /// pacing, which moves at the journey's own resolution.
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

    /// Steps progress across the whole bar as a `0...1` fraction — the
    /// un-quantized companion to `stepsSegment`. Segment crossings are the
    /// milestone events (they advance the creature's stage), but the bar
    /// itself renders from this so every walk moves something visibly.
    /// `floor(fraction * segmentsPerBar)` reproduces `stepsSegment` exactly,
    /// so the two never disagree. Clamped on both ends so an imported
    /// HealthKit history can't overflow and a negative delta can't underflow.
    public static func stepsFraction(stepDelta: Int, tankOrdinal: Int) -> Double {
        let budget = stepsBudget(forTankOrdinal: tankOrdinal)
        guard budget > 0 else { return 0 }
        return min(1, max(0, Double(stepDelta) / Double(budget)))
    }

    // MARK: - Stage derivation

    /// Maps a stage index to the species's growth stage, clamped to its
    /// ladder. Convenience function lives here so callers don't need to reach
    /// into `Models` just to do the clamp themselves.
    public static func growthStage(
        at index: Int,
        species: Species
    ) -> GrowthStage {
        species.growthStage(at: index)
    }
}
