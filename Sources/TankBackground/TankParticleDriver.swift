#if canImport(SpriteKit)
import Foundation
import Models
import SharedUI
import SpriteKit

/// Per-tick driver for the reusable background's ambient particle layer.
///
/// It owns the **unified speed ramp**: every particle kind, in every journey,
/// peaks at `minSpeed` on a fresh tank and `maxSpeed` on a full one. Pace is a
/// property of progress here, not of which scene the user picked.
///
/// The rest began as a **faithful copy** of the creature-scene's `applyParticles`
/// logic (birth-rate ramp, spawn-box area normalization, per-kind base capture,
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

    /// The kind's authored motion profile, captured from
    /// `ParticleEmitterFactory.make` when the emitter is (re)created.
    ///
    /// Every per-tick value is derived from these, never by reading back the
    /// live emitter — reassigning `base * scale` each frame is idempotent,
    /// whereas `current * scale` would compound toward 0 or blow up within a
    /// second.
    ///
    /// All four are needed because the tick normalizes the kind's *whole*
    /// trajectory, not just its launch speed: the peak velocity a particle
    /// reaches depends on where it is aimed, what is accelerating it, and how
    /// long it lives.
    private var particleBaseSpeed: CGFloat = 30
    private var particleBaseYAcceleration: CGFloat = 0
    private var particleBaseLifetime: CGFloat = 1
    private var particleBaseEmissionAngle: CGFloat = 0

    /// Per-kind base `xAcceleration` captured from `ParticleEmitterFactory.make`,
    /// so the steps-driven parallax current can be **composed onto** a kind's own
    /// horizontal drift instead of replacing it.
    ///
    /// This used to be missing, and the effect was silent: the tick below
    /// assigned `xAcceleration` outright, so every kind that ships its own
    /// sideways carry — `.petals` (−3), `.leaves` (+3), `.snow` (+6),
    /// `.baitfish` (−6), `.seedfall` (+2), `.lilypetal` (+2) — had it
    /// overwritten on the first frame. At `stepsFraction` 0 the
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

    /// Shape of the steps-driven "current" (scene-points/sec², composed onto the
    /// kind's own `xAcceleration`). Negative = leftward flow = creature reads as
    /// moving rightward.
    ///
    /// **This no longer sets how fast anything moves.** It biases the field's
    /// *direction* with steps; the magnitude is normalized away by `speedTarget`
    /// below, so changing this number changes how sideways the flow is, not how
    /// quick. Before the unified ramp it was the dominant speed term — it acted
    /// for a particle's whole life, so it contributed ~185 pt/s by the time one
    /// left frame and swamped every per-journey speed the catalog authored.
    private static let maxParallaxCurrent: CGFloat = -90

    /// The unified speed ramp: **every journey, every particle kind** peaks at
    /// `minSpeed` on a fresh tank and `maxSpeed` on a full one, interpolated
    /// linearly on the steps fraction.
    ///
    /// This is the one place particle pace is decided. It replaced a two-layer
    /// scheme — a per-kind base speed (a 10x spread, 3 for `.eyeshine` up to 30
    /// for `.bubbles`) multiplied by a per-journey `ParticleConfig.speed` — under
    /// which no two journeys moved alike and none of the numbers predicted what
    /// you actually saw, because the parallax current above dominated both.
    private static let minSpeed: CGFloat = 30
    private static let maxSpeed: CGFloat = 150

    /// Per-particle speed variance, as a fraction of the tick's speed. A fixed
    /// fraction (rather than each kind's authored range) is what makes the
    /// *spread* uniform across journeys too, not just the average — and scaling
    /// it with the ramp keeps the field from tightening into lockstep as it
    /// speeds up. 0.5 is the ratio almost every kind was already authored at.
    private static let speedVarianceFraction: CGFloat = 0.5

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
            particleBaseSpeed = emitter.particleSpeed         // capture the per-kind
            particleBaseXAcceleration = emitter.xAcceleration  // motion profile once,
            particleBaseYAcceleration = emitter.yAcceleration  // before the tick below
            particleBaseEmissionAngle = emitter.emissionAngle  // starts rescaling it.
            // The longest-lived particle: the one that spends the most time under
            // acceleration, and therefore the one that sets the layer's peak.
            particleBaseLifetime = emitter.particleLifetime + emitter.particleLifetimeRange / 2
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
        // ambient motion. It also pins the speed ramp to its calm floor, so a
        // full tank never accelerates the field for a user who asked it not to.
        let f = reduceMotion ? 0 : max(0, min(1, stepsFraction))
        let flow = particleBaseXAcceleration + CGFloat(f) * Self.maxParallaxCurrent

        // The unified speed ramp. Every kind is normalized to the same peak, so
        // a full tank looks equally quick whichever scene it is swimming in.
        //
        // Setting `particleSpeed` to the target directly would not do this:
        // launch speed is only one of three things that decide how fast a
        // particle ends up moving, alongside the current above and the kind's own
        // `yAcceleration` — and those dominate. Aiming `.whitewater` downward at
        // 150 and then letting a −28 gravity plus the current work on it for 2.6s
        // lands it near 320, while `.eyeshine` at 150 with no acceleration stays
        // at 150. So the tick measures the peak the kind's *authored* profile
        // reaches and scales the whole profile — speed, variance and both
        // accelerations — by one factor to land that peak on the target.
        //
        // Scaling all four together is what makes this safe: multiplying a
        // trajectory's velocity and acceleration by the same number leaves its
        // shape untouched and only changes its size. `.rainstrike` still stalls
        // and reverses at the same point in its life, `.whitewater` still gathers
        // speed as it falls, `.snow` still blows sideways. They simply do it
        // across more or less of the screen.
        let angle = particleBaseEmissionAngle
        let life = particleBaseLifetime
        let terminal = hypot(
            particleBaseSpeed * cos(angle) + flow * life,
            particleBaseSpeed * sin(angle) + particleBaseYAcceleration * life
        )
        // |velocity| is a norm of an affine function of time, so it is convex and
        // peaks at one end of the particle's life — never in the middle. Birth and
        // death are therefore the only two candidates worth measuring.
        let authoredPeak = max(particleBaseSpeed, terminal)
        let target = (Self.minSpeed + (Self.maxSpeed - Self.minSpeed) * CGFloat(f))
            * CGFloat(max(0, config.speed))
        let scale = authoredPeak > 0 ? target / authoredPeak : 0

        particleEmitter?.particleSpeed = particleBaseSpeed * scale
        particleEmitter?.particleSpeedRange = particleBaseSpeed * scale * Self.speedVarianceFraction
        particleEmitter?.xAcceleration = flow * scale
        particleEmitter?.yAcceleration = particleBaseYAcceleration * scale
    }
}
#endif
