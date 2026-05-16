import Foundation
import Models

/// The visible per-stage transformation that plays when the creature
/// advances one growth stage (a water-bar segment crossing).
///
/// Lifecycle is reducer-canonical, mirroring `Reaction`: `TankFeature`
/// forwards `ProgressionFeature`'s authoritative `creatureAdvanced`
/// delegate into `CreatureSimulationFeature.stageAdvanced`, which sets
/// `state.activeStageTransition`, runs an effect that sleeps for
/// `duration`, then dispatches `.stageTransitionFinished` to clear it.
/// The SKScene observes the flag each render tick and plays the 3-beat
/// glow + sprite cross-fade once per non-nil edge (keyed by `stage.id`),
/// freezing swim motion for the duration so the transformation reads
/// cleanly. It is a sprite swap at a constant on-screen size — the
/// creature never changes size between stages.
public struct StageTransition: Hashable, Sendable {

    /// The growth stage the creature just reached. The scene cross-fades
    /// to this stage's sprite at the midpoint of the sequence; `id` also
    /// keys the SKAction so the flourish runs once per advance and a later
    /// advance to a different stage starts a fresh one.
    public let stage: GrowthStage

    /// Position of `stage` in the species's `growthStages` (0 = newborn).
    /// Carried for future per-stage haptic-intensity tuning / analytics;
    /// unused by the v1 visual.
    public let index: Int

    public init(stage: GrowthStage, index: Int) {
        self.stage = stage
        self.index = index
    }

    /// How long the reducer holds `activeStageTransition` before clearing
    /// it — the ~1.5s in-place transformation moment. The scene's SKAction
    /// sequence (glow ring + bubble burst, old-sprite fade, new-sprite
    /// cross-fade) is tuned to complete inside this window.
    ///
    /// `static` (not per-instance like `Reaction.duration`) because the
    /// window is fixed regardless of which stage was reached — `stage` /
    /// `index` are payload for the scene + future tuning, not timing.
    public static let duration: Duration = .milliseconds(1500)
}
