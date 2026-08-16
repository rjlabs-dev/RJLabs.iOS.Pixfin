#if canImport(SpriteKit)
import Models
import SharedUI
import SpriteKit

/// Per-tick driver for the reusable background's ambient particle layer.
///
/// This is a **faithful copy** of the creature-scene's `applyParticles` logic
/// (birth-rate ramp, spawn-box area normalization, per-kind base-speed capture,
/// and the steps-driven horizontal "current" parallax), extracted into a small
/// stateful object so a creature-less `SKScene` can drive the emitter the same
/// way the live tank does — identical density, speed, and flow. Any change to
/// that per-tick behavior still has to be mirrored in the creature-scene copy.
///
/// **The emitter *configurations* are no longer duplicated.** This driver used
/// to sit alongside a verbatim copy of the creature scene's emitter factory;
/// both now call the single `SharedUI.ParticleEmitterFactory`, so per-kind
/// colour, blend, drift and texture are authored exactly once. What remains
/// duplicated is only the per-tick driving logic above.
///
/// `@MainActor` because it allocates and mutates `SKEmitterNode`s, which are
/// main-actor-isolated under Swift 6 strict concurrency. The only caller is the
/// particle scene's `update(_:)`, which already runs on main.
@MainActor
final class TankParticleDriver {

    private var particleEmitter: SKEmitterNode?
    private var lastParticleKind: ParticleKind?

    /// Per-kind base `particleSpeed` captured from `ParticleEmitterFactory.make`
    /// when the emitter is (re)created. The per-tick speed is computed as
    /// `base * config.speed` from this — NOT by reading back the emitter's
    /// current `particleSpeed`, which would re-apply the multiplier every
    /// frame and compound toward 0 (speed < 1) or blow up (speed > 1) for any
    /// journey whose `speed != 1.0` (e.g. quiet-pond 0.6, moonlit-reef 0.4).
    private var particleBaseSpeed: CGFloat = 30

    /// Per-kind base `xAcceleration` captured from `ParticleEmitterFactory.make`,
    /// so the steps-driven parallax current can be **composed onto** a kind's own
    /// horizontal drift instead of replacing it.
    ///
    /// This used to be missing, and the effect was silent: the tick below
    /// assigned `xAcceleration` outright, so every kind that ships its own
    /// sideways carry — `.petals` (4), `.leaves` (3), `.snow` (6), `.rust` (3) —
    /// had it overwritten on the first frame. At `stepsFraction` 0 the
    /// replacement value is 0, so on day one those kinds fell in dead vertical
    /// lines, which is precisely the difference that is supposed to separate
    /// wind-blown `.snow` from the near-vertical `.marineSnow` column.
    private var particleBaseXAcceleration: CGFloat = 0

    /// `reduceMotionIntensityCeiling` (= 0.15) is high enough that the scene
    /// doesn't read as broken (a couple of particles drifting) and low enough
    /// that it can never approach the prior 0.85–0.90 ceilings that prompted
    /// the accessibility tuning.
    private static let reduceMotionIntensityCeiling: Double = 0.15

    /// Edge of the original fixed spawn box (`ParticleEmitterFactory.make` ships
    /// 320×320). Kept as the density anchor: the 120/sec max birth rate was
    /// tuned against this area, so birth rate scales by the live box area
    /// relative to it to hold density constant as the box grows with the scene.
    private static let particleSpawnReferenceExtent: CGFloat = 320

    /// Ceiling on the spawn-area multiplier so a large landscape iPad can't
    /// drive an unbounded particle count — past this the density is allowed
    /// to thin rather than the count to explode.
    private static let particleMaxAreaFactor: CGFloat = 4

    /// Peak horizontal particle "current" (scene-points/sec², applied as
    /// `xAcceleration`) at full steps progress. Negative = leftward flow =
    /// creature reads as moving rightward. Tuned subtle on purpose.
    private static let maxParallaxCurrent: CGFloat = -90

    /// Swaps the emitter when `kind` changes (one alloc per kind, not per
    /// tick), updates birth rate + speed from the per-tick intensity, and
    /// biases a horizontal "current" by `stepsFraction` so the medium streams
    /// *past* the (would-be) centered creature — the primary parallax cue that
    /// reads as "moving forward as you walk."
    ///
    /// Reduce Motion suppresses two layers here: (1) the step-driven horizontal
    /// current goes to zero (no translation cue), and (2) the per-tick intensity
    /// is clamped to a low ceiling so a dense full-field shimmer can never read
    /// as optical flow — only sparse ambient drift remains.
    func apply(
        _ config: ParticleConfig?,
        stepsFraction: Double,
        reduceMotion: Bool,
        in scene: SKScene
    ) {
        guard let config else {
            particleEmitter?.removeFromParent()
            particleEmitter = nil
            lastParticleKind = nil
            return
        }
        if particleEmitter == nil || lastParticleKind != config.kind {
            particleEmitter?.removeFromParent()
            let emitter = ParticleEmitterFactory.make(kind: config.kind)
            particleBaseSpeed = emitter.particleSpeed   // capture the per-kind bases once...
            particleBaseXAcceleration = emitter.xAcceleration   // ...including horizontal drift.
            scene.addChild(emitter)
            particleEmitter = emitter
            lastParticleKind = config.kind
        }
        // Fill the tank edge-to-edge: spawn the ambient field across the whole
        // scene rather than the fixed 320pt box `ParticleEmitterFactory.make`
        // ships. The emitter sits at the centered origin (anchorPoint 0.5/0.5),
        // so a position range equal to the scene size covers [-size/2, +size/2]
        // on both axes. Recomputed each tick because the scene resizes to its
        // SpriteView bounds — much wider on iPad, where the centred 320pt box
        // only reached the middle third.
        particleEmitter?.particlePositionRange = CGVector(dx: scene.size.width, dy: scene.size.height)
        // Birth rate ramps from 0 to ~120/sec across the 0...1 intensity range —
        // visible enough to read "more bubbles at later segments" without
        // flooding the scene. Under Reduce Motion the intensity is clamped so a
        // dense full-field layer (especially the additive biolum glow) can never
        // read as optical flow.
        let rawIntensity = max(0, min(1, config.intensity))
        let intensity = reduceMotion
            ? min(rawIntensity, Self.reduceMotionIntensityCeiling)
            : rawIntensity
        // Scale birth rate by spawn-box area so particle DENSITY stays constant
        // as the box grows with the scene. Anchored to the 320×320 box the
        // 120/sec was tuned against; capped so a large landscape iPad can't
        // drive an unbounded count.
        let referenceArea = Self.particleSpawnReferenceExtent * Self.particleSpawnReferenceExtent
        let areaFactor = min(
            Self.particleMaxAreaFactor,
            (scene.size.width * scene.size.height) / referenceArea
        )
        particleEmitter?.particleBirthRate = CGFloat(intensity * 120) * areaFactor
        // Speed multiplier scales the configured per-kind base speed. Always
        // computed from the captured `particleBaseSpeed`, never by reading back
        // the live value — reassigning `base * speed` each tick is idempotent,
        // whereas `current * speed` would compound every frame.
        particleEmitter?.particleSpeed = particleBaseSpeed * CGFloat(max(0.1, config.speed))
        // Parallax: a leftward current that strengthens with steps, so the
        // particle field flows past a stationary creature → reads as the
        // creature travelling rightward.
        //
        // **Composed onto the kind's own drift, not assigned over it.** The
        // original three kinds (bubbles / pollen / bioluminescence) carried no
        // intrinsic `xAcceleration`, so assigning directly was indistinguishable
        // from composing and this read as a plain assignment for a long time.
        // It stopped being harmless the moment kinds with real sideways carry
        // shipped: a straight assignment zeroed `.petals`, `.leaves` and
        // `.snow` on day one, and capped them at the parallax value thereafter.
        //
        // Reduce Motion suppresses the step-driven travel current entirely —
        // that is the coherent, full-field, vection-inducing half. A kind's own
        // drift is small, per-particle and incoherent, so it survives, which is
        // the split Conventions §6.8 asks for: suppress optical flow, keep
        // ambient motion.
        let f = reduceMotion ? 0 : max(0, min(1, stepsFraction))
        particleEmitter?.xAcceleration =
            particleBaseXAcceleration + CGFloat(f) * Self.maxParallaxCurrent
    }
}
#endif
