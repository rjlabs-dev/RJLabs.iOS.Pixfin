import Foundation
import Models

/// The visible per-stage transformation that plays when the creature
/// advances one growth stage (a steps-bar segment crossing).
///
/// Lifecycle is reducer-canonical, mirroring `Reaction`: when `TankFeature`'s
/// steps bar reaches the line of an advance `ProgressionFeature` reported, it
/// sends `CreatureSimulationFeature.stageAdvanced`, which sets
/// `state.activeStageTransition`, runs an effect that sleeps for
/// `duration`, then dispatches `.stageTransitionFinished` to clear it. The
/// bar stays stopped at its line for exactly that window, and sets off again
/// on the same `.stageTransitionFinished` - so `duration` is also how long a
/// stage-up holds the bar.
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

    /// The scene's flourish, beat by beat, in seconds. `TankScene` builds its
    /// `SKAction` sequence from exactly these values, so the window below and
    /// the animation it is sized for cannot drift apart.
    public enum Beat {

        /// Old sprite fades back behind the glow.
        public static let fadeOut: Double = 0.40

        /// Next stage's sprite fades in, at the same resting size.
        public static let fadeIn: Double = 0.50

        /// Scale-pop out - a flourish, not a stage size change.
        public static let popOut: Double = 0.22

        /// ...and back to the constant resting scale.
        public static let popBack: Double = 0.34

        /// Wall time the whole flourish occupies. The fade-in and the scale pop
        /// run as a group, so the longer of the two branches decides the end.
        public static var total: Double { fadeOut + max(fadeIn, popOut + popBack) }
    }

    /// Held past the end of the flourish, so the animation is certainly
    /// finished before per-frame swim takes the transform back. Mirrors the
    /// margin `Reaction.duration` documents for the same handoff, and for the
    /// same reason: the reducer's clock and the scene's `SKAction` run on
    /// independent timelines, and the action starts a frame after the flag is
    /// set.
    public static let settleMargin: Double = 0.20

    /// How long the reducer holds `activeStageTransition` before clearing it.
    ///
    /// Derived from the flourish rather than picked, because picking it is what
    /// went wrong. This was a flat 1.5s against an animation that runs 0.96s,
    /// so every single morph ended with **0.54 seconds of a completely frozen
    /// creature**: no action left running, and the swim still suppressed by the
    /// freeze guard, which meant a pixel-identical creature for a third of the
    /// window. The eye locks onto a stationary object, and the longer it holds
    /// still the more the resumption reads as a glitch rather than as motion.
    /// Deriving the window means lengthening a beat cannot silently reintroduce
    /// a dead tail, and shortening one cannot cut the animation off.
    ///
    /// `static` (not per-instance like `Reaction.duration`) because the window
    /// is fixed regardless of which stage was reached - `stage` / `index` are
    /// payload for the scene + future tuning, not timing.
    public static let duration: Duration = .seconds(Beat.total + settleMargin)
}
