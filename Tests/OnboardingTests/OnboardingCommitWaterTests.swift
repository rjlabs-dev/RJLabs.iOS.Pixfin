import CreatureCarousel
import Foundation
import Testing

@testable import Onboarding

/// The commit page's water (`OnboardingCommitWater`): held, it fills an empty tank in two
/// seconds; let go, it drains twice as fast, from wherever it got to; held again, it rises from
/// wherever that is. The hold button's default action raises it to the top in about half a second
/// from anywhere. And the companion fades in once the water passes the middle of the tank, where
/// it rests.
///
/// Levels are compared within a hair, since they are worked out from times.
struct OnboardingCommitWaterTests {

    /// A moment to measure from.
    private static let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private static func at(_ seconds: Double) -> Date {
        start.addingTimeInterval(seconds)
    }

    private static func close(_ a: Double, _ b: Double) -> Bool {
        abs(a - b) < 0.000_001
    }

    @Test("still water stays where it is, and never comes to rest by itself, having never moved")
    func stillWaterStays() {
        let empty = OnboardingCommitWater.empty
        #expect(empty.level(at: Self.at(5)) == 0.0)
        #expect(!empty.isMoving)
        #expect(empty.secondsToRest(from: Self.at(5)) == nil)

        let half = OnboardingCommitWater(still: 0.5)
        #expect(half.level(at: Self.at(100)) == 0.5)
        #expect(!half.isMoving)

        // A level past either end is held at that end.
        #expect(OnboardingCommitWater(still: 1.4).level(at: Self.at(0)) == 1.0)
        #expect(OnboardingCommitWater(still: -0.3).level(at: Self.at(0)) == 0.0)
    }

    @Test("a hold fills an empty tank in two seconds, at an even pace, and comes to rest at the top")
    func holdingFillsInTwoSeconds() throws {
        var water = OnboardingCommitWater.empty
        water.rise(at: Self.start)
        #expect(water.isMoving)
        #expect(Self.close(water.level(at: Self.at(0.5)), 0.25))
        #expect(Self.close(water.level(at: Self.at(1)), 0.5))
        #expect(Self.close(water.level(at: Self.at(2)), 1))
        // Never past the top.
        #expect(water.level(at: Self.at(9)) == 1.0)

        let wait = try #require(water.secondsToRest(from: Self.start))
        #expect(Self.close(wait, OnboardingCommitWater.fillSeconds))
        #expect(Self.close(OnboardingCommitWater.fillSeconds, 2))
    }

    @Test("let go, the water drains from where it got to, twice as fast as it rose, and comes to rest at the floor")
    func releasingDrainsTwiceAsFast() throws {
        var water = OnboardingCommitWater.empty
        water.rise(at: Self.start)
        water.drain(at: Self.at(1.5))
        #expect(Self.close(water.level(at: Self.at(1.5)), 0.75))
        // Half a second of draining takes as much water as a second of holding put in.
        #expect(Self.close(water.level(at: Self.at(2)), 0.25))
        #expect(water.level(at: Self.at(9)) == 0.0)

        let wait = try #require(water.secondsToRest(from: Self.at(1.5)))
        #expect(Self.close(wait, 0.75))
        #expect(Self.close(OnboardingCommitWater.drainSeconds, OnboardingCommitWater.fillSeconds / 2))
    }

    @Test("held again, the water rises from wherever it had drained to, and needs only the rest of the two seconds")
    func holdingAgainRisesFromWhereItGotTo() throws {
        var water = OnboardingCommitWater.empty
        water.rise(at: Self.start)
        water.drain(at: Self.at(1))
        water.rise(at: Self.at(1.25))
        // Up to a half in a second, down to a quarter in a quarter of a second, and up again.
        #expect(Self.close(water.level(at: Self.at(1.25)), 0.25))
        #expect(Self.close(water.level(at: Self.at(1.75)), 0.5))

        let wait = try #require(water.secondsToRest(from: Self.at(1.25)))
        #expect(Self.close(wait, 1.5))
    }

    @Test("the default action raises the water to the top in about half a second, from wherever it is")
    func theDefaultActionRisesQuickly() throws {
        var fromEmpty = OnboardingCommitWater.empty
        fromEmpty.riseQuickly(at: Self.start)
        #expect(Self.close(fromEmpty.level(at: Self.at(0.25)), 0.5))
        #expect(Self.close(fromEmpty.level(at: Self.at(OnboardingCommitWater.quickFillSeconds)), 1))
        let fromEmptyWait = try #require(fromEmpty.secondsToRest(from: Self.start))
        #expect(Self.close(fromEmptyWait, OnboardingCommitWater.quickFillSeconds))

        // From a drained half, still about half a second, whatever is left.
        var fromHalf = OnboardingCommitWater.empty
        fromHalf.rise(at: Self.start)
        fromHalf.drain(at: Self.at(1))
        fromHalf.riseQuickly(at: Self.at(1))
        let fromHalfWait = try #require(fromHalf.secondsToRest(from: Self.at(1)))
        #expect(Self.close(fromHalfWait, OnboardingCommitWater.quickFillSeconds))
        #expect(Self.close(fromHalf.level(at: Self.at(1.25)), 0.75))

        // From the top, there is nothing left to rise: it is at rest at once.
        var fromFull = OnboardingCommitWater.full
        fromFull.riseQuickly(at: Self.start)
        let fromFullWait = try #require(fromFull.secondsToRest(from: Self.start))
        #expect(fromFullWait == 0.0)
        #expect(fromFull.level(at: Self.at(1)) == 1.0)
    }

    @Test("a moment before the water changed course reads as that moment")
    func timeBeforeTheChangeReadsAsTheChange() {
        var water = OnboardingCommitWater.empty
        water.rise(at: Self.start)
        #expect(water.level(at: Self.at(-3)) == 0.0)
    }

    @Test("the companion rests in the middle of its tank")
    func theCompanionRestsInTheMiddle() {
        #expect(Self.close(OnboardingCommitScreen.creatureRestingLevel, 0.5))
    }

    /// Nothing of the companion shows until the water passes the middle of the tank, where it
    /// rests; then it fades in, and is all there by the time the water covers most of it.
    @Test("the companion is hidden until the water passes its resting level, then fades in over a stretch of rising water")
    func theCompanionFadesInPastTheMiddle() {
        let rest = OnboardingCommitScreen.creatureRestingLevel
        let rise = OnboardingCommitScreen.Metrics.creatureFadeRise
        #expect(OnboardingCommitScreen.creatureOpacity(forLevel: 0) == 0.0)
        #expect(OnboardingCommitScreen.creatureOpacity(forLevel: rest) == 0.0)
        #expect(Self.close(OnboardingCommitScreen.creatureOpacity(forLevel: rest + rise / 2), 0.5))
        #expect(Self.close(OnboardingCommitScreen.creatureOpacity(forLevel: rest + rise), 1))
        #expect(OnboardingCommitScreen.creatureOpacity(forLevel: 1) == 1.0)
    }
}
