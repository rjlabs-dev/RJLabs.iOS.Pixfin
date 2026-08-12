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
        // on the completion where the steps bar lands second the creature has
        // been mature for a while - no sprite change accompanies it. The old
        // control flow reached this decision only via a sprite change, so the
        // whole celebration was silently skipped.
        #expect(shouldRun(transition: mature, stage: mature))
    }

    @Test("a fresh stage advance runs too - the sprite-change path is unaffected")
    func stageAdvanceStillRuns() {
        // The other completion path (water bar lands second) and every ordinary
        // mid-tank advance: the transition and the newly rendered stage agree.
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
