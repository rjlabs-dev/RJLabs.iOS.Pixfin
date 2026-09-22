import Foundation
import Testing

@testable import Tank

/// The bar's travel, on its own. Every number here is read by something the user
/// sees at a specific moment - a fill's length, a flourish's cue, a celebration's
/// wait - so each is pinned rather than left to the arithmetic.
struct StepsBarFillTests {

    private static let start = Date(timeIntervalSinceReferenceDate: 0)

    /// Tank #1's budget over the goldfish's 4-segment bar: one segment is 10,000 steps.
    private static func plan(from: Double, to: Double, segments: Int = 4) -> StepsBarFill? {
        StepsBarFill.plan(
            from: from,
            to: to,
            stepBudget: 40_000,
            segmentsPerBar: segments,
            now: start
        )
    }

    // MARK: - Duration

    /// The pace is per *segment*, not per step, so a delivery is timed against the
    /// creature's own ladder. A whole segment is one onboarding beat.
    @Test("a whole segment takes one beat")
    func wholeSegmentTakesOneBeat() {
        let fill = Self.plan(from: 0, to: 10_000)
        #expect(fill?.duration == StepsBarFill.segmentSeconds)
    }

    /// The ordinary case: a few thousand steps read since the last delivery. Fast
    /// enough not to be a wait, slow enough to be a travel.
    @Test("a fraction of a segment takes a fraction of a beat")
    func partialSegmentIsProportional() {
        let fill = Self.plan(from: 12_000, to: 14_400)
        // 2,400 of a 10,000-step segment.
        #expect(fill?.duration == StepsBarFill.segmentSeconds * 0.24)
    }

    /// A tank #3 budget is half again a tank #1's, and a segment of it is half again
    /// as many steps - so the same *segment* takes the same time. Pace is what is
    /// held constant across the ramp, never step count.
    @Test("a segment takes one beat whatever the tank ordinal's budget is")
    func paceIsPerSegmentNotPerStep() {
        let tankOne = Self.plan(from: 0, to: 10_000)
        let tankThree = StepsBarFill.plan(
            from: 0,
            to: 15_000,
            stepBudget: 60_000,
            segmentsPerBar: 4,
            now: Self.start
        )
        #expect(tankOne?.duration == tankThree?.duration)
    }

    @Test("a tiny delivery is floored, so it reads as movement rather than a flicker")
    func tinyDeliveryIsFloored() {
        let fill = Self.plan(from: 0, to: 120)
        #expect(fill?.duration == StepsBarFill.minimumSeconds)
    }

    @Test("a catch-up across most of the bar is capped, so it cannot hold the screen")
    func longCatchUpIsCapped() {
        let fill = Self.plan(from: 0, to: 40_000)
        #expect(fill?.duration == StepsBarFill.maximumSeconds)
    }

    /// Most deliveries to a phone sitting still repeat the count the bar already has.
    /// Planning nothing is what keeps `settleStepsBar` from thinking a travel is in
    /// flight when there is none.
    @Test("a delivery that moved nothing plans no travel")
    func unmovedDeliveryPlansNothing() {
        #expect(Self.plan(from: 12_000, to: 12_000) == nil)
    }

    /// Health samples can be deleted, and the creature follows its bar down. Travelling
    /// down beats cutting down, so it is planned like any other fill.
    @Test("a backwards delivery still travels")
    func backwardsDeliveryTravels() {
        let fill = Self.plan(from: 20_000, to: 10_000)
        #expect(fill?.duration == StepsBarFill.segmentSeconds)
    }

    // MARK: - Crossing times

    /// The reason the fill is modelled rather than just animated: a flourish has to
    /// wait for the line it is about. Here the bar crosses 20,000 exactly halfway.
    @Test("a line halfway along the travel is reached halfway through it")
    func lineHalfwayIsReachedHalfway() {
        let fill = Self.plan(from: 10_000, to: 30_000)
        #expect(fill?.delay(reaching: 20_000) == fill.map { $0.duration / 2 })
    }

    /// A delivery closing two stages at once paces them apart rather than firing both
    /// into the same frame - which is what used to happen, so only the last was seen.
    @Test("two lines in one delivery are reached in order, apart")
    func twoLinesArePacedApart() throws {
        let fill = try #require(Self.plan(from: 5_000, to: 25_000))
        let first = fill.delay(reaching: 10_000)
        let second = fill.delay(reaching: 20_000)
        #expect(first < second)
        #expect(first == fill.duration * 0.25)
        #expect(second == fill.duration * 0.75)
    }

    /// Neither should arise - a delivery emits advances for the lines it crossed - but
    /// a flourish that never plays is a worse failure than one a beat early.
    @Test("a line outside the travel is clamped into it rather than dropped")
    func lineOutsideTheTravelIsClamped() throws {
        let fill = try #require(Self.plan(from: 10_000, to: 20_000))
        #expect(fill.delay(reaching: 0) == 0)
        #expect(fill.delay(reaching: 99_000) == fill.duration)
    }

    @Test("a backwards travel paces nothing")
    func backwardsTravelPacesNothing() throws {
        let fill = try #require(Self.plan(from: 20_000, to: 10_000))
        #expect(fill.delay(reaching: 15_000) == 0)
    }

    // MARK: - Remaining

    @Test("remaining counts down and stops at zero")
    func remainingCountsDown() throws {
        let fill = try #require(Self.plan(from: 0, to: 10_000))
        #expect(fill.remaining(at: Self.start) == fill.duration)
        #expect(fill.isRunning(at: Self.start))

        let midway = Self.start.addingTimeInterval(fill.duration / 2)
        #expect(fill.remaining(at: midway) == fill.duration / 2)
        #expect(fill.isRunning(at: midway))

        let after = Self.start.addingTimeInterval(fill.duration + 1)
        #expect(fill.remaining(at: after) == 0)
        #expect(!fill.isRunning(at: after))
    }
}
