import Foundation
import Testing

@testable import Progression

/// Covers the continuous `0...1` progress fraction the steps bar renders from,
/// and the segment math it is drawn alongside. The segment function stays the
/// milestone math (every growth segment is a stage advance); the fraction makes
/// the travel *between* milestones visible.
struct ProgressionBudgetsFractionTests {

    // MARK: - Steps

    @Test("stepsFraction: a short walk is visible well below the first segment")
    func stepsFractionPartialFirstSegment() {
        // Tank #1 budget = 40,000 steps. On the densest growth bar the app draws
        // (a 7-stage species → 6 segments) 1,200 steps is under a fifth of the
        // first segment, and must still show.
        let fraction = ProgressionBudgets.stepsFraction(stepDelta: 1_200, tankOrdinal: 1)
        #expect(fraction > 0)
        #expect(abs(fraction - 0.03) < 0.0001)
        #expect(fraction * 6 < 1)
    }

    @Test("stepsFraction: clamps a negative delta and an imported history")
    func stepsFractionClamps() {
        #expect(ProgressionBudgets.stepsFraction(stepDelta: -2_000, tankOrdinal: 2) == 0)
        #expect(ProgressionBudgets.stepsFraction(stepDelta: 500_000, tankOrdinal: 2) == 1)
    }

    @Test("stepsFraction: ramps with the tank ordinal")
    func stepsFractionFollowsRamp() {
        #expect(ProgressionBudgets.stepsFraction(stepDelta: 40_000, tankOrdinal: 1) == 1)
        #expect(abs(ProgressionBudgets.stepsFraction(stepDelta: 30_000, tankOrdinal: 3) - 0.5) < 0.0001)
    }

    // MARK: - The growth bar

    /// The bar has one segment per stage transition, so its last segment IS the final
    /// transition: it has to fill at the budget exactly and not a step before, or the
    /// creature would mature with the tank still unfinished, or the other way round.
    /// Whatever the species' ladder (3 to 7 stages → 2 to 6 segments), on every ordinal.
    @Test(
        "the growth bar fills at the budget and not a step before, whatever the ladder",
        arguments: [2, 3, 4, 5, 6], [1, 2, 3]
    )
    func growthBarFillsExactlyAtTheBudget(segments: Int, ordinal: Int) {
        let budget = ProgressionBudgets.stepsBudget(forTankOrdinal: ordinal)

        #expect(ProgressionBudgets.stepsSegment(
            stepDelta: budget - 1,
            tankOrdinal: ordinal,
            segmentsPerBar: segments
        ) == segments - 1)
        #expect(ProgressionBudgets.stepsSegment(
            stepDelta: budget,
            tankOrdinal: ordinal,
            segmentsPerBar: segments
        ) == segments)
    }

    /// A first tank's 5-stage goldfish advances every 10,000 steps, and integer
    /// arithmetic floors between thresholds rather than rounding up early.
    @Test(
        "a first tank's goldfish advances one stage per 10,000 steps",
        arguments: [
            (9_999, 0), (10_000, 1), (19_999, 1), (20_000, 2),
            (30_000, 3), (39_999, 3), (40_000, 4), (48_000, 4),
        ]
    )
    func goldfishSegmentThresholds(stepDelta: Int, segment: Int) {
        #expect(ProgressionBudgets.stepsSegment(
            stepDelta: stepDelta,
            tankOrdinal: 1,
            segmentsPerBar: 4
        ) == segment)
    }

    // MARK: - Agreement with the segment math

    @Test(
        "the fraction agrees with the segment thresholds it renders alongside",
        arguments: [2, 3, 4, 5, 6]
    )
    func fractionsAgreeWithSegments(segments: Int) {
        let ordinal = 1
        for stepDelta in stride(from: 0, through: 40_000, by: 250) {
            let segment = ProgressionBudgets.stepsSegment(
                stepDelta: stepDelta,
                tankOrdinal: ordinal,
                segmentsPerBar: segments
            )
            let filled = ProgressionBudgets.stepsFraction(stepDelta: stepDelta, tankOrdinal: ordinal)
                * Double(segments)
            // The bar draws `filled` segments' worth of tint; it must never
            // disagree with the milestone count by a visible amount (binary
            // float division can land a hair under an exact threshold).
            #expect(filled >= Double(segment) - 0.0001)
            #expect(filled < Double(segment) + 1)
        }
    }
}
