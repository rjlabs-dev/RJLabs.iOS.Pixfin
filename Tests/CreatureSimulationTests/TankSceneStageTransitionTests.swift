#if canImport(SpriteKit)
import Foundation
import Testing

@testable import CreatureSimulation

/// Pure-function coverage for the decision that starts the stage-transition
/// flourish (glow ring, bubble burst, sprite cross-fade).
///
/// Running the resulting `SKAction` is render-side SpriteKit with no reducer or
/// snapshot surface - verified manually on device by completing a tank and
/// watching the bloom play. What is pinned here is the reachability rule, which
/// is where the bug was: the decision used to be nested inside a "did the sprite
/// change" branch, so a bloom fired for the stage the creature was already at
/// could never run.
@MainActor
struct TankSceneStageTransitionTests {

    private let mature = "mature"
    private let subAdult = "sub-adult"

    private func shouldRun(
        initialOrSpeciesChange: Bool = false,
        transition: String?,
        stage: String,
        lastRunKey: String? = nil
    ) -> Bool {
        TankScene.shouldRunStageTransition(
            isInitialOrSpeciesChange: initialOrSpeciesChange,
            transitionStageID: transition,
            currentStageID: stage,
            lastRunKey: lastRunKey
        )
    }

    // MARK: - The regression

    @Test("a bloom for the stage the creature is ALREADY at still runs")
    func bloomWithoutASpriteChangeRuns() {
        // THE bug. completionBloom sets a transition at the terminal stage, and
        // on a completion nobody watched happen - one reconciled at launch, or
        // the completed scene simply appearing again - the creature is already
        // mature, so no sprite change accompanies it. The old control flow
        // reached this decision only via a sprite change, so the whole
        // celebration was silently skipped.
        #expect(shouldRun(transition: mature, stage: mature))
    }

    @Test("a fresh stage advance runs too - the sprite-change path is unaffected")
    func stageAdvanceStillRuns() {
        // The live completion - the delivery that lands the final segment
        // matures the creature in the same step - and every ordinary mid-tank
        // advance: the transition and the newly rendered stage agree.
        #expect(shouldRun(transition: subAdult, stage: subAdult))
    }

    // MARK: - When it must NOT run

    @Test("the initial appearance takes the instant swap, not a transition")
    func initialAppearanceDoesNotRun() {
        // Nothing to transition FROM - a creature cannot fade out of a stage it
        // was never shown in.
        #expect(shouldRun(initialOrSpeciesChange: true, transition: mature, stage: mature) == false)
    }

    @Test("no active transition means no flourish")
    func noTransitionDoesNotRun() {
        #expect(shouldRun(transition: nil, stage: mature) == false)
    }

    @Test("a transition for a different stage than the one being rendered is ignored")
    func mismatchedStageDoesNotRun() {
        // The two drifted apart, so the sprite about to be shown is not the one
        // the flourish was fired for. Better an instant swap than a celebration
        // of the wrong stage.
        #expect(shouldRun(transition: subAdult, stage: mature) == false)
    }

    // MARK: - Once per advance

    @Test("the same transition does not restart on every frame it is observed")
    func runsOnceWhileTheFlagIsHeld() {
        // The reducer holds the flag for its full duration, so this decision is
        // re-evaluated on ~90 frames. It must fire on the first and none after.
        let key = TankScene.stageTransitionRunKey(for: mature)
        #expect(shouldRun(transition: mature, stage: mature, lastRunKey: nil))
        #expect(shouldRun(transition: mature, stage: mature, lastRunKey: key) == false)
    }

    @Test("a later transition to a different stage runs even while a key is held")
    func laterStageRunsAgain() {
        // The key is per stage, so advancing again schedules a fresh flourish
        // rather than being suppressed by the previous one.
        let held = TankScene.stageTransitionRunKey(for: subAdult)
        #expect(shouldRun(transition: mature, stage: mature, lastRunKey: held))
    }

    @Test("clearing the key lets the same stage bloom again")
    func replayAfterKeyCleared() {
        // How re-appearance works: the scene clears the key when the reducer
        // clears the flag, so returning to the completed screen replays the
        // bloom at the same terminal stage.
        #expect(shouldRun(transition: mature, stage: mature, lastRunKey: nil))
    }

    // MARK: - The freeze window against the animation it exists for

    /// `StageTransition.duration` as seconds, for comparison against the beats.
    private var freezeSeconds: Double {
        let parts = StageTransition.duration.components
        return Double(parts.seconds) + Double(parts.attoseconds) * 1e-18
    }

    @Test("the freeze window is the flourish plus its settle margin, nothing more")
    func freezeWindowIsDerivedFromTheFlourish() {
        let expected = StageTransition.Beat.total + StageTransition.settleMargin
        #expect(abs(freezeSeconds - expected) < 0.001)
    }

    @Test("the creature is never left frozen once the flourish has finished")
    func noDeadTailAfterTheFlourish() {
        // The regression this guards. The window used to be a flat 1.5s against
        // a 0.96s animation, so every morph ended with more than half a second
        // of a pixel-identical creature: the action was over and the swim was
        // still suppressed. Holding still is precisely what makes the resumption
        // read as a glitch rather than as motion.
        let deadTail = freezeSeconds - StageTransition.Beat.total
        #expect(deadTail > 0, "the flourish must be able to finish inside the window")
        #expect(
            deadTail <= 0.25,
            "the creature sits frozen for \(deadTail)s after the flourish ends"
        )
    }

    @Test("the window covers both branches of the closing group")
    func flourishAccountsForTheLongerBranch() {
        // The fade-in and the scale pop run concurrently, so the flourish is
        // only over when the LONGER of them is. Summing the wrong one would cut
        // the animation off mid-pop.
        let beats = StageTransition.Beat.self
        #expect(beats.total >= beats.fadeOut + beats.fadeIn)
        #expect(beats.total >= beats.fadeOut + beats.popOut + beats.popBack)
    }

    @Test("every beat is a positive, sane length")
    func beatsArePositive() {
        let beats = StageTransition.Beat.self
        for beat in [beats.fadeOut, beats.fadeIn, beats.popOut, beats.popBack] {
            #expect(beat > 0)
            #expect(beat < 2)
        }
        #expect(StageTransition.settleMargin > 0)
    }

    // MARK: - Key

    @Test("the run key is stable per stage and distinct between stages")
    func runKeyIsPerStage() {
        #expect(TankScene.stageTransitionRunKey(for: mature)
                == TankScene.stageTransitionRunKey(for: mature))
        #expect(TankScene.stageTransitionRunKey(for: mature)
                != TankScene.stageTransitionRunKey(for: subAdult))
    }
}
#endif
