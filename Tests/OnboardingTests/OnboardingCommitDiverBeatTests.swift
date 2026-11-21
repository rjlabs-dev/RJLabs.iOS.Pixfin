import Diver
import Testing

@testable import Onboarding

/// Pixfin on the commit page (`OnboardingCommitDiverBeat`): what it says and does at each moment of
/// the hold, read from the hold's level and how it is moving. It waves an invitation before the
/// hold, cheers the reader on through the thirds of the ring with its arms up, waves a gentle
/// "Hold again!" when the button is let go early, and cheers once the hold is complete.
struct OnboardingCommitDiverBeatTests {

    @Test("before the hold, Pixfin waves and invites the reader to hold")
    func readyBeforeTheHold() {
        let beat = OnboardingCommitDiverBeat(level: 0, motion: .still, isFull: false)
        #expect(beat == .ready)
        #expect(beat.line(name: "Pip") == .commitReady(name: "Pip"))
        #expect(beat.pose == .wave)
        #expect(beat.expression == .happy)
    }

    @Test(
        "while the button is held, Pixfin's line follows the thirds of the ring, arms up",
        arguments: [
            (0.0, OnboardingCommitDiverBeat.holding),
            (0.2, .holding),
            (1.0 / 3, .halfway),
            (0.5, .halfway),
            (2.0 / 3, .almost),
            (0.95, .almost),
        ]
    )
    func holdingFollowsTheRing(level: Double, expected: OnboardingCommitDiverBeat) {
        let beat = OnboardingCommitDiverBeat(level: level, motion: .rising, isFull: false)
        #expect(beat == expected)
        #expect(beat.pose == .raised)
    }

    @Test("the faces go from happy to amazed to cheering as the ring fills")
    func facesClimb() {
        #expect(OnboardingCommitDiverBeat.holding.expression == .happy)
        #expect(OnboardingCommitDiverBeat.halfway.expression == .amazed)
        #expect(OnboardingCommitDiverBeat.almost.expression == .cheering)
    }

    /// The button's default action rises quickly through the same thirds.
    @Test("the quick rise of the button's default action reads like a hold")
    func quickRiseReadsLikeAHold() {
        #expect(OnboardingCommitDiverBeat(level: 0.1, motion: .risingQuickly, isFull: false) == .holding)
        #expect(OnboardingCommitDiverBeat(level: 0.8, motion: .risingQuickly, isFull: false) == .almost)
    }

    /// A snapshot pins the hold still part of the way, which reads as the line for that stretch.
    @Test("a hold pinned still part of the way reads as that stretch of the hold")
    func stillPartWay() {
        #expect(OnboardingCommitDiverBeat(level: 0.5, motion: .still, isFull: false) == .halfway)
    }

    @Test("let go before the hold is complete, Pixfin waves and asks for another go, while the ring runs back and after")
    func letGoIsAGentleNudge() {
        for level in [0.6, 0.1, 0] {
            let beat = OnboardingCommitDiverBeat(level: level, motion: .draining, isFull: false)
            #expect(beat == .letGo, "\(level)")
        }
        #expect(OnboardingCommitDiverBeat.letGo.line(name: "Pip") == .commitLetGo(name: "Pip"))
        #expect(OnboardingCommitDiverBeat.letGo.pose == .wave)
        #expect(OnboardingCommitDiverBeat.letGo.expression == .happy)
    }

    @Test("once the hold is complete, Pixfin cheers, whatever the ring is doing")
    func doneOnceComplete() {
        for motion in [OnboardingCommitWater.Motion.still, .rising, .draining] {
            #expect(OnboardingCommitDiverBeat(level: 1, motion: motion, isFull: true) == .done)
        }
        #expect(OnboardingCommitDiverBeat.done.line(name: "Pip") == .commitDone(name: "Pip"))
        #expect(OnboardingCommitDiverBeat.done.pose == .raised)
        #expect(OnboardingCommitDiverBeat.done.expression == .cheering)
    }

    @Test("every stretch of the hold has a line, the last one naming no one")
    func lines() {
        #expect(OnboardingCommitDiverBeat.holding.line(name: "Pip") == .commitHolding(name: "Pip"))
        #expect(OnboardingCommitDiverBeat.halfway.line(name: "Pip") == .commitHalfway(name: "Pip"))
        #expect(OnboardingCommitDiverBeat.almost.line(name: "Pip") == .commitAlmost)
    }

    @Test("the lamps brighten with the ring, are brightest once it is complete, and hold steady under Reduce Motion")
    func lamps() {
        #expect(OnboardingCommitDiverBeat.lampBrightness(level: 0, isFull: false, time: 0.3, moves: true) == 1.0)
        #expect(abs(OnboardingCommitDiverBeat.lampBrightness(level: 0.5, isFull: false, time: 0, moves: false) - 1.4) < 1e-9)
        #expect(OnboardingCommitDiverBeat.lampBrightness(level: 1, isFull: true, time: 0.3, moves: true) == 2.0)
        for time in stride(from: 0.0, through: 2, by: 0.05) {
            let lamps = OnboardingCommitDiverBeat.lampBrightness(level: 0.9, isFull: false, time: time, moves: true)
            #expect(lamps >= 0.0 && lamps <= 2.0)
        }
    }

    @Test("Pixfin hops only while the button is held, and higher as the ring fills")
    func hop() {
        let time = 0.25
        #expect(OnboardingCommitDiverBeat.hop(level: 0.5, motion: .still, time: time) == 0.0)
        #expect(OnboardingCommitDiverBeat.hop(level: 0.5, motion: .draining, time: time) == 0.0)
        #expect(OnboardingCommitDiverBeat.hop(level: 0.5, motion: .risingQuickly, time: time) == 0.0)
        let low = (0..<200).map { OnboardingCommitDiverBeat.hop(level: 0, motion: .rising, time: Double($0) / 100) }.max() ?? 0
        let high = (0..<200).map { OnboardingCommitDiverBeat.hop(level: 1, motion: .rising, time: Double($0) / 100) }.max() ?? 0
        #expect(low > 0.0)
        #expect(high > low)
    }
}
