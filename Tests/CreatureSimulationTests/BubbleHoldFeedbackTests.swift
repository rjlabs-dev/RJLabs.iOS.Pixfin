import Testing

@testable import CreatureSimulation

/// The tank's hold ticks for as long as the creature is held, where onboarding's
/// commit hold stops at its last mark.
struct BubbleHoldFeedbackTests {

    @Test("the tank's ticks keep the onboarding hold's pace")
    func tankTicksKeepThePace() {
        #expect(BubbleHoldFeedback.tick(afterElapsed: 0) == 0)
        #expect(BubbleHoldFeedback.tick(afterElapsed: BubbleHoldFeedback.tickInterval * 0.5) == 0)
        #expect(BubbleHoldFeedback.tick(afterElapsed: BubbleHoldFeedback.tickInterval * 1.5) == 1)
        #expect(BubbleHoldFeedback.tick(afterElapsed: -1) == 0)
    }

    @Test("the tank's ticks do not stop at the end of the onboarding hold")
    func tankTicksOutlastTheOnboardingHold() {
        let pastTheEnd = BubbleHoldFeedback.duration + BubbleHoldFeedback.tickInterval * 10.5
        #expect(BubbleHoldFeedback.tick(afterElapsed: pastTheEnd) == BubbleHoldFeedback.ticksPerHold + 10)
        #expect(BubbleHoldFeedback.tick(afterElapsed: 60) > BubbleHoldFeedback.tick(afterElapsed: 59))
    }
}
