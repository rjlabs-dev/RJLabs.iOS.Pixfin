#if canImport(SpriteKit)
import Testing

@testable import CreatureSimulation

/// The showcase's rule for a reaction handed to it rather than tapped for: a `Cue` plays once
/// for each id, however often the view configures the scene with it.
///
/// Playing it is render-side SpriteKit with no snapshot surface - it is watched on device, on
/// onboarding's commit page, where the companion does a trick at every fifth of the reader's hold. What is pinned here is
/// which cue the scene queues when the view hands one in, since the view hands the same cue in on
/// every configure: its creatures changing, its insets settling, Reduce Motion flipping.
@MainActor
struct CreatureShowcaseCueTests {

    private let cheer = CreatureShowcaseView.Cue(id: 1, reaction: .loop)

    @Test("a cue with a new id is queued")
    func newCueIsQueued() {
        #expect(CreatureShowcaseScene.cueToQueue(cheer, lastCueID: nil) == cheer)
        #expect(CreatureShowcaseScene.cueToQueue(cheer, lastCueID: 0) == cheer)
    }

    /// The view configures the scene again whenever anything it holds changes, handing in the
    /// cue it already handed in; the creature must not cheer again each time.
    @Test("the same id handed in again queues nothing")
    func sameCueQueuesNothing() {
        #expect(CreatureShowcaseScene.cueToQueue(cheer, lastCueID: cheer.id) == nil)
    }

    @Test("a new id plays again, whatever the reaction")
    func nextCuePlaysAgain() {
        let again = CreatureShowcaseView.Cue(id: 2, reaction: .loop)
        let other = CreatureShowcaseView.Cue(id: 3, reaction: .wiggle)
        #expect(CreatureShowcaseScene.cueToQueue(again, lastCueID: cheer.id) == again)
        #expect(CreatureShowcaseScene.cueToQueue(other, lastCueID: again.id) == other)
    }

    /// Before a cue is handed in, and under Reduce Motion, where the commit page hands none.
    @Test("no cue queues nothing")
    func noCueQueuesNothing() {
        #expect(CreatureShowcaseScene.cueToQueue(nil, lastCueID: nil) == nil)
        #expect(CreatureShowcaseScene.cueToQueue(nil, lastCueID: cheer.id) == nil)
    }
}
#endif
