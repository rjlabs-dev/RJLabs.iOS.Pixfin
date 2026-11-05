import CreatureSimulation
import Foundation
import SwiftUI
import Testing

@testable import Onboarding

/// The commit page's hold (`OnboardingCommitWater`, named for the water it used to fill): held,
/// it completes in seven seconds; let go, it runs back twice as fast, from wherever it got to; held
/// again, it rises from wherever that is. The hold button's default action completes it in about
/// half a second from anywhere. And the companion does a trick at every fifth of it while it is
/// held, each with its own haptic, before the finale the complete hold plays.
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

    @Test("a still hold stays where it is, and never comes to rest by itself, having never moved")
    func stillHoldStays() {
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

    @Test("a hold completes in seven seconds, at an even pace, and comes to rest complete")
    func holdingCompletesInSevenSeconds() throws {
        var hold = OnboardingCommitWater.empty
        hold.rise(at: Self.start)
        #expect(hold.isMoving)
        #expect(Self.close(hold.level(at: Self.at(1.75)), 0.25))
        #expect(Self.close(hold.level(at: Self.at(3.5)), 0.5))
        #expect(Self.close(hold.level(at: Self.at(7)), 1))
        // Never past the end.
        #expect(hold.level(at: Self.at(20)) == 1.0)

        let wait = try #require(hold.secondsToRest(from: Self.start))
        #expect(Self.close(wait, OnboardingCommitWater.fillSeconds))
        #expect(Self.close(OnboardingCommitWater.fillSeconds, 7))
    }

    @Test("let go, the hold runs back from where it got to, twice as fast as it rose, and comes to rest at the start")
    func releasingRunsBackTwiceAsFast() throws {
        var hold = OnboardingCommitWater.empty
        hold.rise(at: Self.start)
        hold.drain(at: Self.at(5.25))
        #expect(Self.close(hold.level(at: Self.at(5.25)), 0.75))
        // A second and three quarters of running back takes as much as three and a half of
        // holding put in.
        #expect(Self.close(hold.level(at: Self.at(7)), 0.25))
        #expect(hold.level(at: Self.at(40)) == 0.0)

        let wait = try #require(hold.secondsToRest(from: Self.at(5.25)))
        #expect(Self.close(wait, 2.625))
        #expect(Self.close(OnboardingCommitWater.drainSeconds, OnboardingCommitWater.fillSeconds / 2))
    }

    @Test("held again, the hold rises from wherever it had run back to, and needs only the rest of the seven seconds")
    func holdingAgainRisesFromWhereItGotTo() throws {
        var hold = OnboardingCommitWater.empty
        hold.rise(at: Self.start)
        hold.drain(at: Self.at(3.5))
        hold.rise(at: Self.at(4.375))
        // Up to a half in three and a half seconds, back to a quarter in 0.875, and up again.
        #expect(Self.close(hold.level(at: Self.at(4.375)), 0.25))
        #expect(Self.close(hold.level(at: Self.at(6.125)), 0.5))

        let wait = try #require(hold.secondsToRest(from: Self.at(4.375)))
        #expect(Self.close(wait, 5.25))
    }

    @Test("the default action completes the hold in about half a second, from wherever it is")
    func theDefaultActionRisesQuickly() throws {
        var fromEmpty = OnboardingCommitWater.empty
        fromEmpty.riseQuickly(at: Self.start)
        #expect(Self.close(fromEmpty.level(at: Self.at(0.25)), 0.5))
        #expect(Self.close(fromEmpty.level(at: Self.at(OnboardingCommitWater.quickFillSeconds)), 1))
        let fromEmptyWait = try #require(fromEmpty.secondsToRest(from: Self.start))
        #expect(Self.close(fromEmptyWait, OnboardingCommitWater.quickFillSeconds))

        // From a hold run back to a half, still about half a second, whatever is left.
        var fromHalf = OnboardingCommitWater.empty
        fromHalf.rise(at: Self.start)
        fromHalf.drain(at: Self.at(3.5))
        fromHalf.riseQuickly(at: Self.at(3.5))
        let fromHalfWait = try #require(fromHalf.secondsToRest(from: Self.at(3.5)))
        #expect(Self.close(fromHalfWait, OnboardingCommitWater.quickFillSeconds))
        #expect(Self.close(fromHalf.level(at: Self.at(3.75)), 0.75))

        // Complete already, there is nothing left to rise: it is at rest at once.
        var fromFull = OnboardingCommitWater.full
        fromFull.riseQuickly(at: Self.start)
        let fromFullWait = try #require(fromFull.secondsToRest(from: Self.start))
        #expect(fromFullWait == 0.0)
        #expect(fromFull.level(at: Self.at(1)) == 1.0)
    }

    @Test("a moment before the hold changed course reads as that moment")
    func timeBeforeTheChangeReadsAsTheChange() {
        var hold = OnboardingCommitWater.empty
        hold.rise(at: Self.start)
        #expect(hold.level(at: Self.at(-3)) == 0.0)
    }

    // MARK: The tricks

    @Test("five tricks, all different, none of them the finale, which is the loop-the-loop")
    func fiveTricksBeforeTheFinale() {
        let tricks = OnboardingCommitWater.tricks
        #expect(tricks.count == 5)
        #expect(Set(tricks).count == tricks.count)
        #expect(!tricks.contains(OnboardingCommitWater.finale))
        #expect(OnboardingCommitWater.finale == .loop)
    }

    @Test("a trick is reached at every fifth of the hold, and the end of it is left to the finale")
    func tricksFallAtEveryFifth() {
        #expect(OnboardingCommitWater.trick(forLevel: 0) == 0)
        #expect(OnboardingCommitWater.trick(forLevel: 0.19) == 0)
        #expect(OnboardingCommitWater.trick(forLevel: 0.21) == 1)
        #expect(OnboardingCommitWater.trick(forLevel: 0.5) == 2)
        #expect(OnboardingCommitWater.trick(forLevel: 0.81) == 4)
        #expect(OnboardingCommitWater.trick(forLevel: 1) == 4)
        // Past either end the level reads as that end.
        #expect(OnboardingCommitWater.trick(forLevel: -0.3) == 0)
        #expect(OnboardingCommitWater.trick(forLevel: 1.4) == 4)
    }

    /// Drawn frame by frame at 120 a second, as a ProMotion screen draws the hold button, a hold
    /// held to the end passes each fifth once and in order. The first trick plays as the finger
    /// lands, which is the button's press rather than a fifth passed.
    @Test("a hold held to the end plays the tricks after the first once each, in order")
    func aHoldPlaysEachTrickInOrder() {
        var hold = OnboardingCommitWater.empty
        hold.rise(at: Self.start)
        var played: [Int] = []
        var last = OnboardingCommitWater.trick(forLevel: hold.level(at: Self.start))
        for frame in 1...1_200 {
            let trick = OnboardingCommitWater.trick(forLevel: hold.level(at: Self.at(Double(frame) / 120)))
            if let index = OnboardingCommitWater.trickToPlay(from: last, to: trick, motion: hold.motion) {
                played.append(index)
            }
            last = trick
        }
        #expect(played == [1, 2, 3, 4])
    }

    @Test("only a hold plays a trick: not one running back, not the default action's rise, not a still hold")
    func onlyAHoldPlaysATrick() {
        #expect(OnboardingCommitWater.trickToPlay(from: 1, to: 2, motion: .rising) == 2)
        #expect(OnboardingCommitWater.trickToPlay(from: 2, to: 1, motion: .draining) == nil)
        #expect(OnboardingCommitWater.trickToPlay(from: 1, to: 2, motion: .risingQuickly) == nil)
        #expect(OnboardingCommitWater.trickToPlay(from: 1, to: 2, motion: .still) == nil)
        // The same trick again is no fifth passed, and there is no trick past the last.
        #expect(OnboardingCommitWater.trickToPlay(from: 2, to: 2, motion: .rising) == nil)
        #expect(OnboardingCommitWater.trickToPlay(from: 4, to: 5, motion: .rising) == nil)
    }

    @Test("every trick has played out before the next is due, and the rating waits for the finale")
    func eachTrickHasTimeToPlay() {
        let interval = Duration.milliseconds(Int(OnboardingCommitWater.fillSeconds / Double(OnboardingCommitWater.tricks.count) * 1_000))
        for trick in OnboardingCommitWater.tricks {
            #expect(trick.duration < interval, "\(trick)")
        }
        #expect(OnboardingFeature.reviewPromptDelay >= OnboardingCommitWater.finale.duration)
    }

    // MARK: The ticks

    @Test("the marks fall at every hundredth of the hold, and the end is none of them")
    func marksFallAtEveryHundredth() {
        #expect(OnboardingCommitWater.ticksPerHold == 100)
        #expect(OnboardingCommitWater.tick(forLevel: 0) == 0)
        #expect(OnboardingCommitWater.tick(forLevel: 0.009) == 0)
        #expect(OnboardingCommitWater.tick(forLevel: 0.011) == 1)
        #expect(OnboardingCommitWater.tick(forLevel: 0.5) == 50)
        // The end is left to the complete hold's pattern.
        #expect(OnboardingCommitWater.tick(forLevel: 1) == 99)
        #expect(OnboardingCommitWater.tick(forLevel: -0.3) == 0)
        #expect(OnboardingCommitWater.tick(forLevel: 1.4) == 99)
    }

    /// Drawn frame by frame at 120 a second, a hold held to the end plays a haptic at every mark
    /// but the end, once and in order: the trick's own hit at the four fifths after the first,
    /// whose hit is the press's, and a tick at every other mark.
    @Test("a hold held to the end plays one haptic at every mark but the end: a trick's hit at the fifths, a tick at the rest")
    func aHoldPlaysAHapticAtEveryMark() {
        var hold = OnboardingCommitWater.empty
        hold.rise(at: Self.start)
        var marks: [Int] = []
        var trickMarks: [Int] = []
        var last = OnboardingCommitWater.tick(forLevel: hold.level(at: Self.start))
        for frame in 1...1_200 {
            let level = hold.level(at: Self.at(Double(frame) / 120))
            let tick = OnboardingCommitWater.tick(forLevel: level)
            if let feedback = OnboardingCommitWater.holdFeedback(from: last, to: tick, motion: hold.motion, level: level) {
                marks.append(tick)
                if feedback == OnboardingCommitWater.trickFeedback(tick / 20) { trickMarks.append(tick) }
            }
            last = tick
        }
        #expect(marks == Array(1...99))
        #expect(trickMarks == [20, 40, 60, 80])
    }

    @Test("only a hold ticks: not one running back, not the default action's rise, not a still hold")
    func onlyAHoldTicks() {
        #expect(OnboardingCommitWater.holdFeedback(from: 3, to: 4, motion: .rising, level: 0.04) != nil)
        #expect(OnboardingCommitWater.holdFeedback(from: 4, to: 3, motion: .draining, level: 0.039) == nil)
        #expect(OnboardingCommitWater.holdFeedback(from: 3, to: 4, motion: .risingQuickly, level: 0.04) == nil)
        #expect(OnboardingCommitWater.holdFeedback(from: 3, to: 4, motion: .still, level: 0.04) == nil)
        #expect(OnboardingCommitWater.holdFeedback(from: 4, to: 4, motion: .rising, level: 0.041) == nil)
    }

    @Test("the ticks firm up evenly as the hold goes on, from the floor's firmness to full at its end")
    func ticksFirmUpAsTheHoldGoesOn() {
        let floor = OnboardingCommitWater.floorTickIntensity
        #expect(OnboardingCommitWater.tickIntensity(atLevel: 0) == floor)
        #expect(Self.close(OnboardingCommitWater.tickIntensity(atLevel: 0.5), floor + (1 - floor) / 2))
        #expect(OnboardingCommitWater.tickIntensity(atLevel: 1) == 1.0)
        #expect(OnboardingCommitWater.tickIntensity(atLevel: -0.3) == floor)
        #expect(OnboardingCommitWater.tickIntensity(atLevel: 1.4) == 1.0)

        let halfway = OnboardingCommitWater.tickIntensity(atLevel: 0.5)
        #expect(
            OnboardingCommitWater.holdFeedback(from: 49, to: 51, motion: .rising, level: 0.51)
                == .impact(weight: .heavy, intensity: OnboardingCommitWater.tickIntensity(atLevel: 0.51))
        )
        #expect(halfway < 1)
    }

    @Test("the haptic under every trick is a full-strength heavy impact")
    func trickHapticsClimb() {
        for index in OnboardingCommitWater.tricks.indices {
            #expect(OnboardingCommitWater.trickFeedback(index) == .impact(weight: .heavy, intensity: 1), "\(index)")
        }
    }
}
