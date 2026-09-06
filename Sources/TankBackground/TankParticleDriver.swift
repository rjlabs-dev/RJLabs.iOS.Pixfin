#if canImport(SpriteKit)
import CoreGraphics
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

    /// One entry per tint the kind is drawn in — almost always a single emitter.
    ///
    /// A kind wanting several discrete colours has to be several emitters, since
    /// `particleColor` belongs to the emitter rather than the particle. The tick
    /// treats them as one layer: identical motion, and the birth rate split
    /// between them so the colour count never changes the density.
    private var particleEmitters: [SKEmitterNode] = []
    private var lastParticleKind: ParticleKind?

    /// Set when the emitters are (re)built, cleared once they have been run
    /// forward to steady state. See `preRollIfNeeded`.
    private var needsPreRoll = false

    /// The spawn box the field was last run forward at, and the one seen on the
    /// previous tick. Together they debounce the resize re-roll — see
    /// `shouldPreRoll`.
    private var preRolledSize: CGSize = .zero
    private var lastSeenSize: CGSize = .zero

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
    private var particleBaseEmissionAngle: CGFloat = 0

    /// Two different lifetimes, for two different jobs. The **mean** is what
    /// sets how many particles are on screen at once (steady state is birth rate
    /// times mean lifetime), and the **longest** is what sets the layer's peak
    /// speed, since that particle spends the most time under acceleration.
    private var particleBaseMeanLifetime: CGFloat = 1
    private var particleBaseMaxLifetime: CGFloat = 1

    /// Area one particle actually inks over, in points², at this kind's own
    /// `particleScale` — the texture's footprint weighted by its mean alpha,
    /// measured off the rendered texture rather than assumed.
    ///
    /// The weighting is the whole point. Every shaped kind is a silhouette on a
    /// 32pt canvas, and the fraction of that canvas it fills varies enormously:
    /// `.eyeshine` is two narrow lenses with almost nothing between them, so its
    /// bounding box overstates its ink several times over. Sizing the layer off
    /// the box would have handed the sparsest, most deliberate scene in the
    /// catalog the smallest particle count in it.
    /// Ink at **unit** scale — mean alpha times footprint, with no
    /// `particleScale` folded in. A falling band rescales its texture every tick
    /// to match the fall, so the scale has to be applied live rather than baked
    /// into the cached measurement.
    private var particleBaseInkUnit: CGFloat = 1
    private var particleBaseScale: CGFloat = 1

    /// The falling-band layer. Allocated once and left empty until a journey
    /// asks for it, so an ambient scene carries no cost for it.
    let rainCurtain = RainCurtain()

    /// Per-kind base `xAcceleration` captured from `ParticleEmitterFactory.make`,
    /// so the steps-driven parallax current can be **composed onto** a kind's own
    /// horizontal drift instead of replacing it.
    ///
    /// This used to be missing, and the effect was silent: the tick below
    /// assigned `xAcceleration` outright, so every kind that ships its own
    /// sideways carry — `.petals` (−3), `.leaves` (+3), `.snow` (+6),
    /// `.baitfish` (−6), `.seedfall` (+2), `.lilypetal` (+2), `.duckweed` (−2) —
    /// had it overwritten on the first frame. At `stepsFraction` 0 the
    /// replacement value is 0, so on day one those kinds fell in dead vertical
    /// lines, which is precisely the difference that is supposed to separate
    /// wind-blown `.snow` from the near-vertical `.marineSnow` column.
    private var particleBaseXAcceleration: CGFloat = 0

    /// Reduce Motion holds the field to a fraction of the ramp's floor — enough
    /// that the scene doesn't read as broken (a few particles drifting) and far
    /// too sparse to register as full-field optical flow.
    private static let reduceMotionCoverageFraction: CGFloat = 0.5

    /// Edge of the original fixed spawn box (`ParticleEmitterFactory.make` ships
    /// 320×320). Retained only to bound the scene area below, so a large iPad
    /// cannot drive an unbounded particle count.
    static let particleSpawnReferenceExtent: CGFloat = 320

    /// The unified **density** ramp, as the fraction of the scene the particle
    /// layer inks over: every journey covers `minCoverage` of the screen on a
    /// fresh tank and `maxCoverage` on a full one.
    ///
    /// Coverage rather than particle *count* is the target because rendered
    /// particle size spans more than 4x — 3.6pt for `.marineSnow` up to 27.2pt
    /// for `.eyeshine` — so equal counts look nothing like equal density. This
    /// is the automatic form of the rule the catalog previously asked authors to
    /// apply by hand: tune relative to a reference, with bigger or busier
    /// particles taking proportionally less.
    ///
    /// The two numbers are `deep-sea-descent` measured at its authored ramp
    /// (0.048 → 0.208 intensity, a 4s mean lifetime, a 6pt dot), so the baseline
    /// journey renders as it always did and every other one is brought onto it.
    /// Being a *fraction*, it is resolution-independent by construction — the
    /// scene-area term cancels — which the old birth-rate-times-area-factor form
    /// only approximated.
    static let minCoverage: CGFloat = 0.0064
    static let maxCoverage: CGFloat = 0.0276

    /// Ceiling on the spawn-area multiplier so a large landscape iPad can't
    /// drive an unbounded particle count — past this the density is allowed
    /// to thin rather than the count to explode.
    static let particleMaxAreaFactor: CGFloat = 4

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

    // MARK: Falling band

    /// Ceiling on how many rain columns exist at once.
    ///
    /// An ambient field's particles are nearly free — one emitter draws
    /// thousands — but every column here is an `SKNode` *and* an `SKEmitterNode`,
    /// so the count is a real allocation. Coverage lands near a dozen on a phone;
    /// this only bites on a very large scene, and thinning rain is a better
    /// failure than a scene full of emitters.
    static let maxRainColumns = 24

    /// Ink the surface-aeration field gets, as a fraction of what the shared
    /// coverage ramp already gives the strip's rain columns.
    ///
    /// **A surcharge on top of the columns, not a slice out of them** — and so
    /// the one place in the app where two layers deliberately occupy the same
    /// space. Rain does not fall into still water: it churns the layer it lands
    /// in, so the strip carries the tracks *and* the froth those tracks leave
    /// behind. Splitting the existing budget instead would have bought the froth
    /// by thinning the rain, which trades one for the other rather than drawing
    /// what a storm actually looks like.
    ///
    /// The consequence is worth stating plainly: the storm's strip is the
    /// densest thing in the catalog by area, on purpose. That is a real
    /// deviation from "one coverage ramp for every journey", which is why it
    /// lives here as a named number with a reason rather than buried in the
    /// arithmetic below. **It is not the lever for making the band busier or
    /// calmer as a whole** — the journey's own `intensity` trim is, and that one
    /// moves the columns and the froth together, which is what you almost always
    /// want. Reach for this only to change the *balance* between them.
    static let aerationCoverageShare: CGFloat = 0.5

    /// How far the wind carries a drop sideways over its whole fall, as a
    /// fraction of the fall's distance — so it is the **tangent of the slant
    /// angle**, and −0.3 is about 17° off vertical.
    ///
    /// **Negative is leftward, matching `maxParallaxCurrent`.** Every coherent
    /// flow in the app travels the same way, so if a falling band ever coexists
    /// with an ambient field the two will agree rather than shearing against
    /// each other.
    ///
    /// It exists because rain with no shear is a shower, not a squall: dead
    /// vertical is the one thing a curtain of drops can do that no weather does.
    /// The slant is what makes the layer read as wind rather than as fall.
    ///
    /// **Read it as a slope, and keep it modest.** The shear is applied
    /// proportionally to the distance fallen, so the drop's path is a straight
    /// line at a constant angle — which is also what isotropic drag actually
    /// produces, since it scales a velocity without turning it. Past roughly
    /// 0.5 the band stops reading as rain and starts reading as a wipe, and the
    /// spawn widening below starts costing more than the slant buys.
    static let rainShearFraction: CGFloat = -0.3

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
            teardownEmitters()
            rainCurtain.tearDown()
            return
        }

        // A falling band is not an emitter field at all — it is a curtain of
        // real nodes, because a drop and the wake it sheds move differently and
        // one particle can only have one motion. It shares this class only for
        // the ramps that decide how fast and how many.
        if case let .fallingBand(travelFraction, rampProgress) = config.motion {
            teardownEmitters()
            applyFallingBand(
                config,
                travelFraction: travelFraction,
                rampProgress: rampProgress,
                reduceMotion: reduceMotion,
                in: scene
            )
            return
        }
        rainCurtain.tearDown()

        if particleEmitters.isEmpty || lastParticleKind != config.kind {
            particleEmitters.forEach { $0.removeFromParent() }
            // One emitter per variant, or a single one when the kind names none.
            // A kind can vary by *tint* (`.combJelly`, `.lilypetal`) or by *shape*
            // (`.driftingCreatures`); either way the emitters are identical apart
            // from that one property, so the motion profile is captured from the
            // first and applied to all, and the birth rate is divided between them
            // further down — variants change the mix on screen, never the density.
            let tints = ParticleEmitterFactory.tintVariants(for: config.kind)
            let shapes = ParticleEmitterFactory.shapeVariants(for: config.kind)
            let variantCount = max(1, max(tints.count, shapes.count))
            particleEmitters = (0..<variantCount).map { index in
                let emitter = ParticleEmitterFactory.make(kind: config.kind)
                if index < tints.count { emitter.particleColor = tints[index] }
                if index < shapes.count { emitter.particleTexture = shapes[index] }
                scene.addChild(emitter)
                return emitter
            }
            let emitter = particleEmitters[0]
            particleBaseSpeed = emitter.particleSpeed         // capture the per-kind
            particleBaseXAcceleration = emitter.xAcceleration  // motion profile once,
            particleBaseYAcceleration = emitter.yAcceleration  // before the tick below
            particleBaseEmissionAngle = emitter.emissionAngle  // starts rescaling it.
            particleBaseMeanLifetime = emitter.particleLifetime
            particleBaseMaxLifetime = emitter.particleLifetime + emitter.particleLifetimeRange / 2
            particleBaseScale = emitter.particleScale
            if let cached = Self.inkAreaCache[config.kind] {
                particleBaseInkUnit = cached
            } else {
                // **Averaged across the variants, not read off the first.** A
                // tint split leaves every emitter the same texture so the average
                // is the value; a *shape* split does not, and pricing three
                // silhouettes as whichever happened to be first would skew the
                // whole layer's density by however much they differ.
                let measured = particleEmitters.map { Self.inkAreaUnitScale(of: $0) }
                particleBaseInkUnit = measured.reduce(0, +) / CGFloat(max(1, measured.count))
                Self.inkAreaCache[config.kind] = particleBaseInkUnit
            }
            lastParticleKind = config.kind
            needsPreRoll = true
        }

        // Fill the tank edge-to-edge: spawn the ambient field across the whole
        // scene. The emitter sits at the centered origin (anchorPoint 0.5/0.5),
        // so a position range equal to the scene size covers [-size/2, +size/2]
        // on both axes. Recomputed each tick because the scene resizes to its
        // SpriteView bounds — much wider on iPad, where the centred 320pt box
        // only reached the middle third.
        let positionRange = CGVector(dx: scene.size.width, dy: scene.size.height)
        particleEmitters.forEach { $0.particlePositionRange = positionRange }

        // One progress term for both ramps. Reduce Motion pins it to zero, which
        // is what holds pace at its floor; density needs the extra step down
        // below the floor, since a full-field shimmer reads as flow even slow.
        let f = reduceMotion ? 0 : max(0, min(1, CGFloat(stepsFraction)))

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
        let flow = particleBaseXAcceleration + f * Self.maxParallaxCurrent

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
        // shape untouched and only changes its size. `.whitewater` still gathers
        // speed as it falls, `.snow` still blows sideways. They simply do it
        // across more or less of the screen.
        let angle = particleBaseEmissionAngle
        let life = particleBaseMaxLifetime
        let terminal = hypot(
            particleBaseSpeed * cos(angle) + flow * life,
            particleBaseSpeed * sin(angle) + particleBaseYAcceleration * life
        )
        // |velocity| is a norm of an affine function of time, so it is convex and
        // peaks at one end of the particle's life — never in the middle. Birth and
        // death are therefore the only two candidates worth measuring.
        let authoredPeak = max(particleBaseSpeed, terminal)
        let target = Self.rampedSpeed(f) * CGFloat(max(0, config.speed))
        let scale = authoredPeak > 0 ? target / authoredPeak : 0

        // The unified density ramp. Solved backwards from how much of the screen
        // the layer should ink over, rather than set as a birth rate, because a
        // birth rate says nothing on its own about how busy a scene looks: what
        // is on screen at any moment is `rate × mean lifetime`, and lifetimes
        // span 2.2s to 11s. `dragon-gate` had one of the catalog's highest birth
        // rates and its second-lowest particle count for exactly that reason.
        //
        // Reduce Motion holds the field near the floor whatever the tank says —
        // a layer that thickens as you walk is the coherent, full-field change
        // the setting exists to suppress.
        let coverage = Self.rampedCoverage(f, reduceMotion: reduceMotion)
            * CGFloat(max(0, config.intensity))
        let inkArea = particleBaseInkUnit * particleBaseScale * particleBaseScale
        let onScreen = coverage * Self.boundedArea(of: scene) / max(inkArea, 0.0001)
        // Split between the tints, so a kind drawn in three colours puts the same
        // number of particles on screen as one drawn in a single colour.
        let birthRate = onScreen / max(particleBaseMeanLifetime, 0.0001)
            / CGFloat(max(1, particleEmitters.count))

        for emitter in particleEmitters {
            emitter.particleBirthRate = birthRate
            emitter.particleSpeed = particleBaseSpeed * scale
            emitter.particleSpeedRange = particleBaseSpeed * scale * Self.speedVarianceFraction
            emitter.xAcceleration = flow * scale
            emitter.yAcceleration = particleBaseYAcceleration * scale
        }

        preRollIfNeeded(in: scene)
    }

    /// Runs a freshly-built field forward to steady state before its first frame.
    ///
    /// An emitter starts **empty** and fills over one particle lifetime, and the
    /// lifetimes here are long: 22 s for `.driftingCreatures` (25.5 s counting
    /// the range), 11 s for `.marineSnow`, `.duckweed` and `.salpChain`. So the
    /// water every screen opens on was arriving at roughly a tenth of its
    /// intended density and thickening for the next half minute — which reads as
    /// the scene switching on rather than as water you swam into. It is worst
    /// exactly where it is most visible: the empty tank has no creature to look
    /// at, and it draws the longest-lived kind in the catalog.
    ///
    /// Advancing by the **maximum** lifetime (mean + half the range) is what
    /// guarantees a full field: every particle that could still be alive has by
    /// then been born. The mean would leave the long tail of the distribution
    /// under-represented.
    ///
    /// Deliberately at the END of the tick, not at creation: the factory's birth
    /// rate is a placeholder, and the loop above is what lands the ramped values
    /// for this scene's size and progress. Pre-rolling before that would bake a
    /// field at the wrong density and the wrong pace, then leave it to decay into
    /// the right one — a slower version of the bug.
    ///
    /// Same move `RainCurtain` makes for its aeration field, for the same reason.
    /// Its *drops* need a walked variant instead — `targetNode` deposits a bubble
    /// where the emitter was when it was born, so a drop's column has to be
    /// reconstructed by moving it rather than advanced in place.
    ///
    /// **A resize has to re-roll, and that is not obvious.** `particlePositionRange`
    /// decides where a particle is *born*, so widening it leaves every particle
    /// already simulated sitting in the old, smaller box while the newly exposed
    /// margins fill over a whole lifetime — the exact artifact this exists to
    /// remove, back again on a rotation or an iPad Split View drag. Re-rolling is
    /// safe rather than doubling: advancing a full max lifetime retires every
    /// particle that was already alive.
    private func preRollIfNeeded(in scene: SKScene) {
        let size = scene.size
        defer { lastSeenSize = size }
        guard !particleEmitters.isEmpty else { return }
        // A scene that hasn't been sized yet would pre-roll against a 1×1 spawn
        // box and bake every particle at the origin. Wait a tick; SpriteView
        // sizes the scene in `didMove(to:)` and the driver re-checks each frame,
        // so this is a first-frame guard, not a lasting one.
        guard size.width > 1, size.height > 1 else { return }
        guard Self.shouldPreRoll(
            needsPreRoll: needsPreRoll,
            size: size,
            lastSeen: lastSeenSize,
            preRolled: preRolledSize
        ) else { return }

        needsPreRoll = false
        preRolledSize = size
        for emitter in particleEmitters {
            emitter.advanceSimulationTime(TimeInterval(particleBaseMaxLifetime))
        }
    }

    /// Whether this tick should run the field forward — the whole of the resize
    /// debounce, extracted so it can be tested without a live SpriteKit scene
    /// (the simulation itself leaves no trace on the emitter to assert against).
    ///
    /// A fresh build always rolls. After that it rolls only when the spawn box
    /// has **settled** at a size the field wasn't built for: equal to last tick's
    /// and different from the one it was rolled at. Settling rather than a size
    /// delta is what bounds a continuous drag to a single roll — a drag never
    /// presents the same bounds on two consecutive frames, so this fires once,
    /// when the user lets go. It costs one frame of latency after a rotation,
    /// which is invisible against the 25.5 s artifact it prevents.
    ///
    /// A *shrink* re-rolls too. It buys nothing on screen by itself, but it keeps
    /// `preRolledSize` honest, so growing back to the original size is still
    /// recognised as a size the current field wasn't built for.
    static func shouldPreRoll(
        needsPreRoll: Bool,
        size: CGSize,
        lastSeen: CGSize,
        preRolled: CGSize
    ) -> Bool {
        if needsPreRoll { return true }
        return size == lastSeen && size != preRolled
    }

    private func teardownEmitters() {
        particleEmitters.forEach { $0.removeFromParent() }
        particleEmitters = []
        lastParticleKind = nil
        needsPreRoll = false
        preRolledSize = .zero
        lastSeenSize = .zero
    }

    // MARK: - Falling band

    /// Lays out the rain curtain. Everything here is the *shared* ramps applied
    /// to a layer that happens to be nodes: the pinned progress decides pace and
    /// density exactly as `stepsFraction` would for an ambient field, and the
    /// count comes out of the same coverage budget.
    private func applyFallingBand(
        _ config: ParticleConfig,
        travelFraction: Double,
        rampProgress: Double,
        reduceMotion: Bool,
        in scene: SKScene
    ) {
        // A falling band pins the ramps to its own constant instead of reading
        // the steps bar — weather does not get heavier because you walked.
        // Reduce Motion still outranks that pin, because a full-width curtain
        // all travelling one way is precisely the coherent optical flow the
        // setting exists to suppress. Note it slows the fall without shortening
        // it: the distance is fixed and the duration is solved from the pace.
        let f = reduceMotion ? 0 : max(0, min(1, CGFloat(rampProgress)))
        let travel = CGFloat(max(0, min(1, travelFraction)))
        let distance = scene.size.height * travel
        // The ramp's speed is the fall's **mean** pace, not its entry speed: the
        // curtain brakes each drop hard on the way down, so it arrives at roughly
        // 3.5× this and is down to about an eighth of it by the time it dies.
        let speed = Self.rampedSpeed(f) * CGFloat(max(0, config.speed))
        let duration = speed > 0 ? Double(distance / speed) : 0

        // The wind, and it rides `f` exactly as the pace and the count do — so a
        // band pinned lower is lighter weather in every sense, and Reduce Motion
        // blows the storm out to vertical.
        //
        // **Zeroing it under Reduce Motion is the deliberate choice**, and the
        // precedent is two screens up: the step-driven parallax current is
        // suppressed outright for the ambient field, because a *horizontal*
        // flow across the whole width is the strongest vection this renderer can
        // produce. Shear is exactly that current, applied to the rain. The band
        // still falls, still sheds, still froths — it just stops streaming
        // sideways, which is the part the setting exists to remove.
        let shear = distance * Self.rainShearFraction * f

        // How many columns fit the coverage budget for the strip the rain falls
        // through. Priced per *column* — one drop plus the bubbles it sheds over
        // a whole fall — because that is the thing the budget buys.
        let coverage = Self.rampedCoverage(f, reduceMotion: reduceMotion)
            * CGFloat(max(0, config.intensity))
        let strip = Self.boundedArea(of: scene) * travel
        // Sheared drops are spawned across a band wider than the screen, so that
        // the wind has somewhere to blow them in *from* and the upwind edge is
        // not a widening wedge of clear water. Only `width` of that band is ever
        // visible, so without this correction the same budget would buy
        // proportionally fewer visible columns — a 0.3 slant over a third-height
        // fall thins a phone's rain by well over a tenth, which is the coverage
        // ramp being quietly undone by a geometry change it cannot see.
        //
        // Floored, because `Int(_:)` traps on a non-finite value: a scene whose
        // bounds have not landed yet is zero-wide, which would otherwise divide
        // a zero strip by a zero share and hand `Int` a NaN on the first frame.
        let visibleShare = max(
            scene.size.width / max(scene.size.width + abs(shear), 1),
            0.0001
        )
        let count = Int(
            (coverage * strip / max(Self.rainColumnInkArea(), 0.0001) / visibleShare).rounded()
        )
        // The froth in the strip, priced the same way and off the same bubble —
        // so it thins under Reduce Motion and follows the strip's depth exactly
        // as the columns do, and a bigger scene gets more of it rather than the
        // same amount stretched thinner.
        //
        // No cap here, unlike the columns: this is one emitter whose particles
        // are nearly free, where every column is a real node *plus* a real
        // emitter. The cap exists to bound allocations, and there is nothing
        // here to bound.
        let aeration = Int(
            (coverage * Self.aerationCoverageShare * strip
                / max(Self.rainBubbleInkArea(), 0.0001)).rounded()
        )

        rainCurtain.update(
            RainCurtain.Settings(
                // Capped because every drop here is a node *and* an emitter, so
                // an unbounded count is an unbounded allocation — unlike an
                // emitter field, where more particles are nearly free.
                dropCount: max(0, min(Self.maxRainColumns, count)),
                aerationCount: max(0, aeration),
                distance: distance,
                shear: shear,
                duration: duration,
                sceneSize: scene.size
            ),
            in: scene
        )
    }

    // MARK: - Shared ramps

    private static func rampedSpeed(_ f: CGFloat) -> CGFloat {
        minSpeed + (maxSpeed - minSpeed) * f
    }

    private static func rampedCoverage(_ f: CGFloat, reduceMotion: Bool) -> CGFloat {
        reduceMotion
            ? minCoverage * reduceMotionCoverageFraction
            : minCoverage + (maxCoverage - minCoverage) * f
    }

    /// Bounded so a large landscape iPad thins rather than multiplying the count
    /// without limit; below that ceiling coverage is resolution-free, because the
    /// scene area cancels against the count it implies.
    private static func boundedArea(of scene: SKScene) -> CGFloat {
        let referenceArea = particleSpawnReferenceExtent * particleSpawnReferenceExtent
        return min(scene.size.width * scene.size.height, referenceArea * particleMaxAreaFactor)
    }

    /// What one bubble costs the coverage budget, at its own particle scale and
    /// discounted by the mean alpha it carries over its life.
    ///
    /// Measured once and spent twice — by the column below, and by the aeration
    /// field, which is the same bubble scattered through the same strip. Pricing
    /// them off one measurement is what keeps the two halves of the band honest
    /// against each other: the share above then means what it says.
    private static var cachedRainBubbleInk: CGFloat?
    private static func rainBubbleInkArea() -> CGFloat {
        if let cached = cachedRainBubbleInk { return cached }
        let emitter = ParticleEmitterFactory.make(kind: .rainstrike)
        var value: CGFloat = 0
        if let texture = emitter.particleTexture {
            let scale = emitter.particleScale
            value = inkAreaUnitScale(of: texture) * scale * scale * RainCurtain.meanBubbleAlpha
        }
        cachedRainBubbleInk = value
        return value
    }

    /// What one rain column costs the coverage budget: the drop, plus every
    /// bubble it sheds over a fall. Measured once — the textures are procedural
    /// and immutable.
    private static var cachedRainColumnInk: CGFloat?
    private static func rainColumnInkArea() -> CGFloat {
        if let cached = cachedRainColumnInk { return cached }
        let bulb = inkAreaUnitScale(of: ParticleEmitterFactory.raindropBulbTexture)
        let value = bulb + CGFloat(RainCurtain.bubblesPerFall) * rainBubbleInkArea()
        cachedRainColumnInk = value
        return value
    }

    // MARK: - Ink area

    /// Cache keyed by kind. The per-texture measurement itself lives in
    /// `ParticleEmitterFactory` (and caches there too) because the share cards'
    /// `StaticParticleField` prices its still field off the same numbers — one
    /// measurement is what keeps the live layer and the card at equal density.
    /// This cache stays here because it keys the *averaged* figure for a kind
    /// drawn as several shapes, which is a renderer concern.
    private static var inkAreaCache: [ParticleKind: CGFloat] = [:]

    /// The emitter overload — reads the texture the emitter is currently drawing.
    private static func inkAreaUnitScale(of emitter: SKEmitterNode) -> CGFloat {
        guard let texture = emitter.particleTexture else { return 1 }
        return ParticleEmitterFactory.inkAreaUnitScale(of: texture)
    }

    /// The texture overload. Split out because the rain curtain prices a *sprite*
    /// — its drop is not a particle and so has no emitter to read it from.
    private static func inkAreaUnitScale(of texture: SKTexture) -> CGFloat {
        ParticleEmitterFactory.inkAreaUnitScale(of: texture)
    }
}

#endif
