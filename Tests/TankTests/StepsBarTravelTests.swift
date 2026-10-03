import Foundation
import Progression
import Testing

@testable import Tank

/// The bar's travel arithmetic, on its own: how fast it moves and where it stops. Every
/// number here is read by something the user sees at a specific moment - how long a
/// walk takes to fill in, where the bar pauses for a stage-up, where the water shifts -
/// so each is pinned rather than left to the arithmetic.
struct StepsBarTravelTests {

    /// Tank #1's budget over the goldfish's 4-segment bar: one segment is 10,000 steps.
    private static func duration(_ distance: Double, budget: Int = 40_000, segments: Int = 4) -> Double {
        var travel = StepsBarTravel()
        return travel.setOffLeg(
            from: 0,
            to: distance,
            toward: distance,
            stepBudget: budget,
            segmentsPerBar: segments
        )
    }

    /// Sets the next leg of `travel` off on tank #1's goldfish, toward the live count `target`,
    /// and returns how long it takes.
    private static func leg(
        of travel: inout StepsBarTravel,
        from: Double,
        to stop: Double,
        toward target: Double
    ) -> Double {
        travel.setOffLeg(from: from, to: stop, toward: target, stepBudget: 40_000, segmentsPerBar: 4)
    }

    /// Where the bar stops next on a tank #1 goldfish over a five-keyframe journey: growth
    /// lines at 10,000 / 20,000 / 30,000 / 40,000, scenery lines every 8,000.
    ///
    /// Stops are `Double`s, so the expectations below are float literals: `#expect` checks
    /// its two operands apart, and a bare integer literal on the right would be typed on its
    /// own rather than as the stop it is compared with.
    private static func nextStop(from: Double, toward to: Double) -> Double {
        StepsBarTravel.nextStop(
            from: from,
            toward: to,
            stepBudget: 40_000,
            growthSegments: 4,
            sceneSegments: 5
        )
    }

    /// Durations are a pace times a distance, and the pace is a division, so they are
    /// compared to a hair's tolerance rather than exactly.
    private static func isClose(_ lhs: Double, _ rhs: Double) -> Bool {
        abs(lhs - rhs) < 0.000_001
    }

    // MARK: - Pace

    /// The pace is per *segment*, not per step, so a delivery is timed against the
    /// creature's own ladder.
    @Test("a whole segment takes one beat")
    func wholeSegmentTakesOneBeat() {
        #expect(Self.isClose(Self.duration(10_000), StepsBarTravel.segmentSeconds))
    }

    /// The ordinary case after a walk: a few thousand steps read since the last delivery.
    @Test("a fraction of a segment takes a fraction of a beat")
    func partialSegmentIsProportional() {
        #expect(Self.isClose(Self.duration(5_000), StepsBarTravel.segmentSeconds / 2))
    }

    /// A tank #3 budget is half again a tank #1's, and a segment of it is half again as many
    /// steps - so the same *segment* takes the same time. Pace is what is held constant
    /// across the ramp, never step count.
    @Test("a segment takes one beat whatever the tank ordinal's budget is")
    func paceIsPerSegmentNotPerStep() {
        #expect(Self.isClose(Self.duration(15_000, budget: 60_000), Self.duration(10_000)))
    }

    @Test("a tiny delivery is floored, so it reads as movement rather than a flicker")
    func tinyDeliveryIsFloored() {
        #expect(Self.isClose(Self.duration(120), StepsBarTravel.minimumSeconds))
    }

    /// The reversal the whole travel rests on. A ceiling on the whole bar - 3.5 seconds, as it
    /// was - is kept only by running every segment faster, so the more a walk had earned the
    /// less of it anyone could see: a four-stage catch-up ran each segment in under a second.
    /// Every segment now takes its full beat, whatever else arrived with it.
    @Test("a whole budget arriving at once still spends a beat on every segment")
    func longCatchUpIsNotCompressed() {
        #expect(Self.isClose(Self.duration(40_000), StepsBarTravel.segmentSeconds * 4))
    }

    /// The floor is spent across the whole travel, never per leg: a short delivery that
    /// crosses a line takes the floor in total, split by distance - not the floor once for
    /// the few steps before the line and again for the few after it.
    ///
    /// The pace is worked out again at the line, and with the live count holding still it
    /// comes out the same: what is left of the floor over what is left of the distance.
    @Test("a floored travel keeps one pace across its legs")
    func flooredTravelKeepsOnePace() {
        var travel = StepsBarTravel()
        // 9,950 → 10,070 across the 10,000 line: 50 steps, then 70.
        let first = Self.leg(of: &travel, from: 9_950, to: 10_000, toward: 10_070)
        let second = Self.leg(of: &travel, from: 10_000, to: 10_070, toward: 10_070)
        #expect(Self.isClose(first + second, StepsBarTravel.minimumSeconds))
        #expect(Self.isClose(first / second, 50.0 / 70.0))
    }

    /// The crawl a marketing take caught. A travel that sets off on a single step spends the
    /// whole floor on it - half a second for one step - and the pace used to be fixed there,
    /// so a walk landing while that step was in flight went at half a second a step too:
    /// 5,000 steps took over forty minutes. Paced again at the stop, the walk goes at a
    /// segment's own pace.
    @Test("a walk landing behind a single step goes at its own pace, not the step's")
    func walkLandingBehindAStepGoesAtItsOwnPace() {
        var travel = StepsBarTravel()
        let step = Self.leg(of: &travel, from: 1_000, to: 1_001, toward: 1_001)
        #expect(Self.isClose(step, StepsBarTravel.minimumSeconds))

        // Half a segment, in half a segment's beat.
        let walk = Self.leg(of: &travel, from: 1_001, to: 6_001, toward: 6_001)
        #expect(Self.isClose(walk, StepsBarTravel.segmentSeconds / 2))
    }

    /// The floor belongs to a travel, not to a delivery. Deliveries landing one behind
    /// another are charged the half second once, and every leg after it goes at a segment's
    /// pace rather than buying the floor again.
    @Test("the floor is spent once, not again on every delivery")
    func floorIsSpentOnce() {
        var travel = StepsBarTravel()
        let first = Self.leg(of: &travel, from: 1_000, to: 1_100, toward: 1_100)
        #expect(Self.isClose(first, StepsBarTravel.minimumSeconds))

        // A hundred more steps: a hundredth of a segment, so a fiftieth of a second.
        let second = Self.leg(of: &travel, from: 1_100, to: 1_200, toward: 1_200)
        #expect(Self.isClose(second, StepsBarTravel.segmentSeconds / 100))
    }

    /// A delivery landing before the floor is spent is charged only what is left of it,
    /// spread across the distance it adds - so the whole travel still spends the floor, and
    /// no more.
    @Test("what is left of the floor is spread across a walk landing mid-travel")
    func floorLeftIsSpreadAcrossALateWalk() {
        var travel = StepsBarTravel()
        // 9,900 → 10,100, stopping at the 10,000 line: half the distance, so half the floor.
        let first = Self.leg(of: &travel, from: 9_900, to: 10_000, toward: 10_100)
        #expect(Self.isClose(first, StepsBarTravel.minimumSeconds / 2))

        // Five hundred more land while the bar is on its way to the line.
        let second = Self.leg(of: &travel, from: 10_000, to: 10_600, toward: 10_600)
        #expect(Self.isClose(first + second, StepsBarTravel.minimumSeconds))
    }

    /// Health samples can be deleted, and the creature follows its bar down. Travelling down
    /// beats cutting down, at the pace travelling up has.
    @Test("a backwards travel takes the forward pace")
    func backwardsTravelTakesTheForwardPace() {
        var travel = StepsBarTravel()
        let down = Self.leg(of: &travel, from: 20_000, to: 10_000, toward: 10_000)
        #expect(Self.isClose(down, StepsBarTravel.segmentSeconds))
    }

    // MARK: - Stops

    /// The bar stops wherever it has something to show: a scenery line on the way, then the
    /// growth line the stage-up is waiting at, then the live count.
    @Test("the bar stops at every line between its count and the live one, in order")
    func stopsAtEveryLineInOrder() {
        #expect(Self.nextStop(from: 5_000, toward: 15_000) == 8_000.0)   // the scenery's first line
        #expect(Self.nextStop(from: 8_000, toward: 15_000) == 10_000.0)  // the creature's first line
        #expect(Self.nextStop(from: 10_000, toward: 15_000) == 15_000.0) // nothing left between
    }

    /// A line that coincides for both bars - full, on every tank - is one stop, not two.
    @Test("a line both bars share is one stop")
    func sharedLineIsOneStop() {
        #expect(Self.nextStop(from: 32_000, toward: 40_000) == 40_000.0)
    }

    /// The live count is never overshot to reach a line past it.
    @Test("a line past the live count is not a stop")
    func linePastTheLiveCountIsNotAStop() {
        #expect(Self.nextStop(from: 1_000, toward: 7_000) == 7_000.0)
    }

    /// Nothing is owed on the way down - a stage lost emits no advance - so a backwards
    /// travel goes straight to the lower count.
    @Test("a backwards travel makes no stops")
    func backwardsTravelMakesNoStops() {
        #expect(Self.nextStop(from: 25_000, toward: 5_000) == 5_000.0)
    }

    /// The line is the first count at which progression credits the segment. A stop one step
    /// short of it - 13,333 on a guppy's first line - would park the bar a hair before the
    /// line and hold the creature back a whole leg.
    @Test("a guppy's first line is where its first segment lights, not a step before")
    func linesRoundUpToTheCreditedStep() {
        let stop = StepsBarTravel.nextStop(
            from: 0,
            toward: 20_000,
            stepBudget: 40_000,
            growthSegments: 3,
            sceneSegments: 1
        )
        #expect(stop == 13_334.0)
    }

    /// Every line, on every budget and every ladder the catalog ships, is exactly where
    /// progression's own segment count ticks over. The travel can only show a stage-up at the
    /// line progression counted it at if the two agree on where the line is.
    @Test(
        "every line is the step at which progression credits its segment",
        arguments: [1, 2, 3]
    )
    func linesAgreeWithProgression(ordinal: Int) {
        let budget = ProgressionBudgets.stepsBudget(forTankOrdinal: ordinal)
        for segments in 2...6 {
            for segment in 1...segments {
                let line = StepsBarTravel.lineSteps(segment, stepBudget: budget, segments: segments)
                #expect(ProgressionBudgets.stepsSegment(
                    stepDelta: line,
                    tankOrdinal: ordinal,
                    segmentsPerBar: segments
                ) == segment)
                #expect(ProgressionBudgets.stepsSegment(
                    stepDelta: line - 1,
                    tankOrdinal: ordinal,
                    segmentsPerBar: segments
                ) == segment - 1)
            }
        }
    }
}
