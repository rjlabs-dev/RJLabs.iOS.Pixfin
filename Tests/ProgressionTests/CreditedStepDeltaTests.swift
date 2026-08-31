import Foundation
import Testing

@testable import Progression

/// Covers `creditedStepDelta` - the bound that keeps the steps bar's printed
/// ratio inside its own denominator.
///
/// The steps counterpart of the water side's budget clamp, and the one that
/// bites more often: at target pace the steps bar fills FIRST (40k over 4 days
/// against water's 15 logs over 5), so a tank spends its last stretch
/// walked-out and waiting on water. An imported HealthKit history overruns the
/// budget on day one. Unbounded, that reads "48,000 / 40,000" over a bar that
/// is already visibly full.
struct CreditedStepDeltaTests {

    @Test("a delta inside the budget passes through untouched")
    func belowBudgetIsUnchanged() {
        #expect(ProgressionBudgets.creditedStepDelta(stepDelta: 18_400, tankOrdinal: 1) == 18_400)
    }

    /// The state most tanks reach: steps done, water still going.
    @Test("a delta past the budget is bounded by it")
    func aboveBudgetIsClamped() {
        let credited = ProgressionBudgets.creditedStepDelta(stepDelta: 48_000, tankOrdinal: 1)

        #expect(credited == ProgressionBudgets.stepsBudget(forTankOrdinal: 1))
        #expect(credited == 40_000)
    }

    /// A user who grants Health access mid-tank can hand the bar a whole
    /// history at once. The bar fills, and now says so honestly.
    @Test("an imported history can't overflow the readout")
    func importedHistoryIsBounded() {
        #expect(ProgressionBudgets.creditedStepDelta(stepDelta: 2_400_000, tankOrdinal: 3) == 60_000)
    }

    /// Floors at zero for the same defensive reason `stepDelta` does: a stale
    /// snapshot ahead of the live counter would otherwise go negative.
    @Test("a negative delta floors at zero")
    func negativeFloorsAtZero() {
        #expect(ProgressionBudgets.creditedStepDelta(stepDelta: -5_000, tankOrdinal: 1) == 0)
    }

    @Test(
        "the bound follows the ordinal ramp",
        arguments: [(1, 40_000), (2, 50_000), (3, 60_000), (9, 60_000)]
    )
    func boundFollowsTheRamp(ordinal: Int, budget: Int) {
        #expect(ProgressionBudgets.creditedStepDelta(stepDelta: 999_999, tankOrdinal: ordinal) == budget)
    }

    /// The property that makes the clamp safe: it cannot move progression,
    /// because both derived values already clamp their own output. Clamping the
    /// delta only changes what is *printed*.
    @Test(
        "a credited and a raw delta resolve to the same segment and fill",
        arguments: [0, 8_000, 39_999, 40_000, 48_000, 2_400_000]
    )
    func clampingDoesNotMoveProgression(stepDelta: Int) {
        let credited = ProgressionBudgets.creditedStepDelta(stepDelta: stepDelta, tankOrdinal: 1)

        #expect(
            ProgressionBudgets.stepsSegment(stepDelta: stepDelta, tankOrdinal: 1, segmentsPerBar: 5)
            == ProgressionBudgets.stepsSegment(stepDelta: credited, tankOrdinal: 1, segmentsPerBar: 5)
        )
        #expect(
            ProgressionBudgets.stepsFraction(stepDelta: stepDelta, tankOrdinal: 1)
            == ProgressionBudgets.stepsFraction(stepDelta: credited, tankOrdinal: 1)
        )
    }
}
