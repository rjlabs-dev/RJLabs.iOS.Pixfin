import Foundation
import Testing

@testable import Progression

/// Covers the continuous `0...1` progress fractions the bars / rings render
/// from. The segment functions stay the milestone math (they drive growth
/// stages); these make the travel *between* milestones visible.
struct ProgressionBudgetsFractionTests {

    // MARK: - Water

    @Test("waterFraction: a partial first segment is non-zero, not floored away")
    func waterFractionPartialFirstSegment() {
        // Tank #3 budget = 30 logs, so 2 logs sit inside the first segment of
        // any species — the case that used to render an untouched bar.
        let fraction = ProgressionBudgets.waterFraction(logCount: 2, tankOrdinal: 3)
        #expect(fraction > 0)
        #expect(abs(fraction - 2.0 / 30.0) < 0.0001)

        // And it is genuinely below one segment on the densest v1 bar
        // (7-stage moray → 6 segments): 0.0667 × 6 ≈ 0.4 of a segment.
        #expect(fraction * 6 < 1)
    }

    @Test("waterFraction: every extra log moves the value")
    func waterFractionAdvancesPerLog() {
        let ordinal = 3
        var previous = ProgressionBudgets.waterFraction(logCount: 0, tankOrdinal: ordinal)
        #expect(previous == 0)
        for logs in 1...30 {
            let next = ProgressionBudgets.waterFraction(logCount: logs, tankOrdinal: ordinal)
            #expect(next > previous)
            previous = next
        }
        #expect(previous == 1)
    }

    @Test("waterFraction: clamps at both ends")
    func waterFractionClamps() {
        #expect(ProgressionBudgets.waterFraction(logCount: -5, tankOrdinal: 1) == 0)
        // Surplus logs against a completed tank can't push the bar past full.
        #expect(ProgressionBudgets.waterFraction(logCount: 99, tankOrdinal: 1) == 1)
    }

    @Test("waterFraction: ramps with the tank ordinal")
    func waterFractionFollowsRamp() {
        // Same 15 logs: fills tank #1 (budget 15), just over half of tank #3 (30).
        #expect(ProgressionBudgets.waterFraction(logCount: 15, tankOrdinal: 1) == 1)
        #expect(abs(ProgressionBudgets.waterFraction(logCount: 15, tankOrdinal: 3) - 0.5) < 0.0001)
    }

    // MARK: - Steps

    @Test("stepsFraction: a short walk is visible well below the first segment")
    func stepsFractionPartialFirstSegment() {
        // Tank #1 budget = 40,000 steps across a 5-segment journey bar; 1,200
        // steps is 15% of the first segment and must still show.
        let fraction = ProgressionBudgets.stepsFraction(stepDelta: 1_200, tankOrdinal: 1)
        #expect(fraction > 0)
        #expect(abs(fraction - 0.03) < 0.0001)
        #expect(fraction * 5 < 1)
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

    // MARK: - Agreement with the segment math

    @Test("fractions agree with the segment thresholds they render alongside")
    func fractionsAgreeWithSegments() {
        let ordinal = 1
        let segments = 4        // 5-stage species → 4 water segments
        for logs in 0...15 {
            let segment = ProgressionBudgets.waterSegment(
                logCount: logs,
                tankOrdinal: ordinal,
                segmentsPerBar: segments
            )
            let filled = ProgressionBudgets.waterFraction(logCount: logs, tankOrdinal: ordinal)
                * Double(segments)
            // The bar draws `filled` segments' worth of tint; it must never
            // disagree with the milestone count by a visible amount (binary
            // float division can land a hair under an exact threshold).
            #expect(filled >= Double(segment) - 0.0001)
            #expect(filled < Double(segment) + 1)
        }
    }
}
