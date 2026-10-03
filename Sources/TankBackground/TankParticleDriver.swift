#if canImport(SpriteKit)
import CoreGraphics
import Foundation
import Models
import SharedUI
import SpriteKit

/// Per-tick driver for the reusable background's ambient particle layer.
///
/// It owns **the particle standard**: every particle kind, in every journey, is
/// drawn at one density (`standardCoverage`) and one pace (`standardSpeed`), at
/// every point of the journey. Nothing here reads the steps bar, so a full
/// tank's water is a fresh tank's water. The one layer off the standard is the
/// storm's rain (`rainSpeed` / `rainCoverage`).
///
/// **It used to be two ramps.** Density ran from 0.0064 of the screen on a
/// fresh tank to 0.0276 on a full one, and pace from 30 to 150 pt/s, with a
/// leftward current strengthening beside them - so every tank grew busier and
/// faster as it was walked. The standard is `blackwater-night` as it stood on
/// its first stage, chosen as the calmest scene in the catalog.
///
/// The emitter *configurations* live in the single
/// `SharedUI.ParticleEmitterFactory`, so per-kind colour, blend, drift and
/// texture are authored exactly once; this is only the per-tick work that
/// lands a kind on the standard for the scene it is in.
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
    /// How widely the kind's launches spread around `particleBaseEmissionAngle`, which decides
    /// how much of its launch speed is a drift the whole field shares (`drift`).
    private var particleBaseEmissionAngleRange: CGFloat = 0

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

    /// The share of the kind's field lit enough to read as a mark at any instant
    /// (`StaticParticleMetrics.litShare`), which a floor on its particles counts
    /// in. One figure for every variant, which share the alpha profile.
    private var particleBaseLitShare: CGFloat = 1

    /// The falling-band layer. Allocated once and left empty until a journey
    /// asks for it, so an ambient scene carries no cost for it.
    let rainCurtain = RainCurtain()

    /// Per-kind base `xAcceleration` captured from `ParticleEmitterFactory.make`,
    /// rescaled with the rest of the motion profile each tick.
    ///
    /// **It has to be carried, not assigned over.** An early tick wrote
    /// `xAcceleration` outright, which silently erased the sideways carry of
    /// every kind that ships one - `.petals` (−3), `.leaves` (+3), `.snow` (+6),
    /// `.baitfish` (−6), `.seedfall` (+2), `.lilypetal` (+2), `.duckweed` (−2) -
    /// so they fell in dead vertical lines, which is precisely the difference
    /// that is supposed to separate wind-blown `.snow` from the near-vertical
    /// `.marineSnow` column. Since the steps-driven current went, a kind's own
    /// drift is the whole of its sideways motion.
    private var particleBaseXAcceleration: CGFloat = 0

    /// Reduce Motion holds every layer to this fraction of the standard - enough
    /// that the scene doesn't read as broken (a few particles drifting) and far
    /// too sparse to register as full-field optical flow.
    private static let reduceMotionCoverageFraction: CGFloat = 0.5

    /// Edge of the original fixed spawn box (`ParticleEmitterFactory.make` ships
    /// 320×320). Retained only to bound the scene area below, so a large iPad
    /// cannot drive an unbounded particle count.
    static let particleSpawnReferenceExtent: CGFloat = 320

    /// **The one density every ambient layer is drawn at**, as the fraction of
    /// the scene the layer inks over. Every kind, every journey, every point of
    /// the journey.
    ///
    /// It is `blackwater-night` on its first stage: the old density ramp's floor,
    /// 0.0064, under that journey's 0.81 correction for its bright eye pairs on
    /// near-black water. That scene was chosen as the standard by eye, and the
    /// correction folded into it, so it looks exactly as it did and every other
    /// journey is brought onto it.
    ///
    /// Coverage rather than particle *count* is the target because rendered
    /// particle size spans more than 4x (3.6pt for `.marineSnow` up to 27.2pt
    /// for `.eyeshine`), so equal counts look nothing like equal density: a big
    /// silhouette earns proportionally fewer particles, automatically. Being a
    /// *fraction*, it is resolution-independent by construction, since the
    /// scene-area term cancels against the count it implies.
    ///
    /// **Of the scene, not of the box the field is born in.** A drifting field is
    /// born past the scene (`spawnRange`), and only the scene's share of it counts
    /// towards this.
    static let standardCoverage: CGFloat = 0.005184

    /// Ceiling on the spawn-area multiplier so a large landscape iPad can't
    /// drive an unbounded particle count — past this the density is allowed
    /// to thin rather than the count to explode.
    static let particleMaxAreaFactor: CGFloat = 4

    /// **The one pace every ambient layer moves at**: the peak speed, in
    /// points per second, any particle of any kind reaches over its life.
    ///
    /// The old speed ramp's floor, which is the pace `blackwater-night` moved at
    /// on its first stage. It was the only number that ever set a fresh tank's
    /// pace, so every journey's first stage keeps its look and only the
    /// quickening as the tank filled is gone.
    static let standardSpeed: CGFloat = 30

    /// Per-particle speed variance, as a fraction of the tick's speed. A fixed
    /// fraction (rather than each kind's authored range) is what makes the
    /// *spread* uniform across journeys too, not just the average. 0.5 is the
    /// ratio almost every kind was already authored at.
    private static let speedVarianceFraction: CGFloat = 0.5

    // MARK: Falling band

    /// The rain's own pace: the **mean** speed of a drop's fall, in points per
    /// second. The curtain brakes each drop hard, so it enters at roughly 3.5×
    /// this and dies at about an eighth of it.
    ///
    /// **The one layer off the standard, on purpose.** At `standardSpeed` a
    /// third of a phone's screen takes about ten seconds to fall, which reads as
    /// bubbles sinking rather than rain. So the band keeps the pace it always
    /// had - the old speed ramp's ceiling, where `river-storm` pinned it - and,
    /// like every other layer, holds it from the first step of the journey to
    /// the last.
    static let rainSpeed: CGFloat = 150

    /// The rain's own density, as the fraction of the strip it falls through
    /// that the columns ink over.
    ///
    /// Off the standard for the same reason as `rainSpeed`: a column is a drop
    /// plus every bubble it sheds over a fall, so at `standardCoverage` the strip
    /// buys two or three of them - a few tracks, not a storm. This is the old
    /// density ramp's ceiling, where the storm always sat, so it reads as it did:
    /// about a dozen columns on a phone.
    static let rainCoverage: CGFloat = 0.0276

    /// Ceiling on how many rain columns exist at once.
    ///
    /// An ambient field's particles are nearly free — one emitter draws
    /// thousands — but every column here is an `SKNode` *and* an `SKEmitterNode`,
    /// so the count is a real allocation. Coverage lands near a dozen on a phone;
    /// this only bites on a very large scene, and thinning rain is a better
    /// failure than a scene full of emitters.
    static let maxRainColumns = 24

    /// Ink the surface-aeration field gets, as a fraction of what `rainCoverage`
    /// already gives the strip's rain columns.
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
    /// deviation from the standard every other layer is drawn at, which is why it
    /// lives here as a named number with a reason rather than buried in the
    /// arithmetic below. **It is not the lever for making the band busier or
    /// calmer as a whole** - `rainCoverage` is, and that one moves the columns
    /// and the froth together, which is what you almost always want. Reach for
    /// this only to change the *balance* between them.
    static let aerationCoverageShare: CGFloat = 0.5

    /// How far the wind carries a drop sideways over its whole fall, as a
    /// fraction of the fall's distance — so it is the **tangent of the slant
    /// angle**, and −0.3 is about 17° off vertical.
    ///
    /// **Negative is leftward**, the way every coherent drift in the app runs -
    /// the baitfish school, the duckweed and the petal rafts - so if a falling
    /// band ever coexists with an ambient field the two will agree rather than
    /// shearing against each other.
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
    /// tick), and lands the standard density and pace on it for this scene's
    /// size. Takes no progress: nothing about the layer changes as a tank fills.
    ///
    /// Reduce Motion thins the field to a fraction of the standard, so a dense
    /// full-field shimmer can never read as optical flow - only sparse ambient
    /// drift remains. It leaves the pace alone: the standard is already the calm
    /// floor the setting used to hold a full tank to.
    ///
    /// `minimumMarks` lifts an ambient field the standard prices too sparse to
    /// read, as a tank drawn far smaller than any it was set for is
    /// (`onScreenCount`). Zero, as every full-size surface draws it, is the
    /// standard alone. Reduce Motion keeps it: a handful of particles in a small
    /// tank is never the full-field flow the setting exists to suppress. A
    /// falling band has its own pricing and ignores it.
    func apply(
        _ config: ParticleConfig?,
        reduceMotion: Bool,
        minimumMarks: Int = 0,
        in scene: SKScene
    ) {
        guard let config else {
            teardownEmitters()
            rainCurtain.tearDown()
            return
        }

        // A falling band is not an emitter field at all - it is a curtain of
        // real nodes, because a drop and the wake it sheds move differently and
        // one particle can only have one motion. It shares this class for the
        // coverage pricing that decides how many.
        if case let .fallingBand(travelFraction) = config.motion {
            teardownEmitters()
            applyFallingBand(
                config,
                travelFraction: travelFraction,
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
                #if DEBUG
                // A take recorded in slow motion (`TimeScale`). Before the profile below is
                // read, so the whole of what the tick derives from it comes out slowed - the
                // birth rate, the pace and the pre-roll - once the target pace is slowed too.
                emitter.dilate(by: CGFloat(TimeScale.factor))
                #endif
                scene.addChild(emitter)
                return emitter
            }
            let emitter = particleEmitters[0]
            particleBaseSpeed = emitter.particleSpeed         // capture the per-kind
            particleBaseXAcceleration = emitter.xAcceleration  // motion profile once,
            particleBaseYAcceleration = emitter.yAcceleration  // before the tick below
            particleBaseEmissionAngle = emitter.emissionAngle  // starts rescaling it.
            particleBaseEmissionAngleRange = emitter.emissionAngleRange
            particleBaseMeanLifetime = emitter.particleLifetime
            particleBaseMaxLifetime = emitter.particleLifetime + emitter.particleLifetimeRange / 2
            particleBaseScale = emitter.particleScale
            particleBaseLitShare = StaticParticleMetrics.litShare(of: emitter)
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

        // The sideways carry is the kind's own drift and nothing else. There
        // used to be a leftward current composed onto it that strengthened with
        // steps, so a filling tank streamed sideways past the creature; it went
        // with the ramps, and a kind's field now moves on a full tank exactly as
        // it does on a fresh one.
        let flow = particleBaseXAcceleration

        // The standard pace. Every kind is normalized to the same peak, so each
        // scene moves as quickly as every other.
        //
        // Setting `particleSpeed` to the target directly would not do this:
        // launch speed is only one of three things that decide how fast a
        // particle ends up moving, alongside the kind's own drift and its
        // `yAcceleration` - and those can dominate. Aiming `.whitewater`
        // downward at 30 and then letting its −28 gravity work on it for 2.6s
        // lands it near 100, while `.eyeshine` at 30 with no acceleration stays
        // at 30. So the tick measures the peak the kind's *authored* profile
        // reaches and scales the whole profile - speed, variance and both
        // accelerations - by one factor to land that peak on the target.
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
        #if DEBUG
        // Slowed with the profile it is measured against: the emitter was dilated when it was
        // built, so its authored peak comes out `factor` times lower, and a full-speed target
        // would scale it straight back up to real time.
        let target = Self.standardSpeed * CGFloat(max(0, config.speed)) / CGFloat(TimeScale.factor)
        #else
        let target = Self.standardSpeed * CGFloat(max(0, config.speed))
        #endif
        let scale = authoredPeak > 0 ? target / authoredPeak : 0

        // Fill the scene edge to edge, and past it by the distance the field drifts
        // over a life (`drift`). The emitter sits at the scene's centre (anchorPoint
        // 0.5/0.5), so the range is centred on the scene and covers
        // [-range/2, +range/2] on both axes. Recomputed each tick because the scene
        // resizes to its SpriteView bounds.
        //
        // **Born past the scene, because a field that drifts empties its upwind
        // side.** Born only inside the scene, every particle moves away from the edge
        // it drifts from and nothing comes in across it to replace them: the empty
        // tank's creatures, which cross a phone and more in a life, left the right
        // third of the screen bare and the rest at about a third of the standard.
        // Grown by the drift, the field flows in across that edge as it flows out
        // across the other.
        //
        // **On both sides, though only the upwind one needs it**, so the emitter
        // stays at the scene's centre rather than moving upwind of it: the view culls
        // non-visible nodes (`.shouldCullNonVisibleNodes`), and an emitter parked off
        // the view can take its particles with it. The downwind half costs particles
        // nobody sees, which are nearly free.
        let drift = Self.drift(
            speed: particleBaseSpeed * scale,
            emissionAngle: angle,
            emissionAngleRange: particleBaseEmissionAngleRange,
            xAcceleration: flow * scale,
            yAcceleration: particleBaseYAcceleration * scale,
            lifetime: life
        )
        let positionRange = Self.spawnRange(for: scene.size, drift: drift)
        particleEmitters.forEach { $0.particlePositionRange = positionRange }

        // The standard density. Solved backwards from how much of the screen the
        // layer should ink over, rather than set as a birth rate, because a
        // birth rate says nothing on its own about how busy a scene looks: what
        // is on screen at any moment is `rate × mean lifetime`, and lifetimes
        // span 2.2s to 11s. `dragon-gate` once had one of the catalog's highest
        // birth rates and its second-lowest particle count for exactly that
        // reason.
        let coverage = Self.coverage(Self.standardCoverage, reduceMotion: reduceMotion)
        let inkArea = particleBaseInkUnit * particleBaseScale * particleBaseScale
        let onScreen = Self.onScreenCount(
            priced: coverage * Self.boundedArea(of: scene) / max(inkArea, 0.0001),
            minimumMarks: minimumMarks,
            litShare: particleBaseLitShare
        )
        // Split between the tints, so a kind drawn in three colours puts the same
        // number of particles on screen as one drawn in a single colour. And raised
        // by what the spawn box adds past the scene: the field is spread over the
        // whole box, so only the scene's share of it is on screen.
        let birthRate = onScreen / max(particleBaseMeanLifetime, 0.0001)
            / CGFloat(max(1, particleEmitters.count))
            / Self.visibleShare(of: scene.size, spawnRange: positionRange)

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
    /// rate is a placeholder, and the loop above is what lands the standard
    /// values for this scene's size. Pre-rolling before that would bake a field
    /// at the wrong density and the wrong pace, then leave it to decay into the
    /// right one - a slower version of the bug.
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

    // MARK: - The floor

    /// How many particles an ambient field keeps on the scene: what its coverage
    /// prices, lifted until `minimumMarks` of them are lit.
    ///
    /// **The floor counts marks, not particles**, as the still field's does
    /// (`StaticParticleField`'s `minimumCount`): `litShare` is the share of the
    /// field lit enough to read, so a kind lit a quarter of its life keeps four
    /// particles for each mark. The share is floored at a tenth, so a kind that is
    /// barely ever lit cannot ask for a flood.
    ///
    /// **Nothing to lift until the scene has a size.** A scene not laid out yet
    /// prices nothing, and a floor applied to it would hand the birth rate a
    /// visible share of almost nothing to divide by: one frame of a flood.
    static func onScreenCount(priced: CGFloat, minimumMarks: Int, litShare: CGFloat) -> CGFloat {
        guard minimumMarks > 0, priced > 0 else { return priced }
        return max(priced, CGFloat(minimumMarks) / max(litShare, 0.1))
    }

    // MARK: - Drift

    /// How far a field's particles carry, as one vector, over the longest life any of them
    /// lives: the distance its spawn box has to reach past the scene so that what drifts in
    /// across the upwind edge replaces what drifts out across the other.
    ///
    /// The launch counts at the top of the speed range, since the fastest particle travels
    /// furthest, and at the **mean** of the emission spread - `sin(r/2)/(r/2)` of the speed,
    /// along the middle of the spread - so a field fired every way at once, like `.eyeshine`,
    /// drifts nowhere however fast each particle goes. A kind's own acceleration adds its
    /// half `a t²`.
    static func drift(
        speed: CGFloat,
        emissionAngle: CGFloat,
        emissionAngleRange: CGFloat,
        xAcceleration: CGFloat,
        yAcceleration: CGFloat,
        lifetime: CGFloat
    ) -> CGVector {
        let half = emissionAngleRange / 2
        let spread = half > 0.000_1 ? sin(half) / half : 1
        let launch = speed * (1 + speedVarianceFraction / 2) * spread
        let settle = lifetime * lifetime / 2
        return CGVector(
            dx: launch * cos(emissionAngle) * lifetime + xAcceleration * settle,
            dy: launch * sin(emissionAngle) * lifetime + yAcceleration * settle
        )
    }

    /// The box a field is born across on a scene `size` big: the scene, grown by the field's
    /// `drift` on both sides of each axis it drifts along.
    static func spawnRange(for size: CGSize, drift: CGVector) -> CGVector {
        CGVector(dx: size.width + 2 * abs(drift.dx), dy: size.height + 2 * abs(drift.dy))
    }

    /// The share of a field's particles that are on the scene at once: the scene's area over
    /// the spawn box's. In steady state the field is as dense over the scene as anywhere in the
    /// box, since every point on the scene has a full life's drift of box upwind of it.
    static func visibleShare(of size: CGSize, spawnRange: CGVector) -> CGFloat {
        guard spawnRange.dx > 0, spawnRange.dy > 0 else { return 1 }
        let share = size.width * size.height / (spawnRange.dx * spawnRange.dy)
        return min(1, max(0.000_1, share))
    }

    // MARK: - Falling band

    /// Lays out the rain curtain, at the rain's own pace and density rather than
    /// the standard (`rainSpeed`, `rainCoverage`), priced out of the same
    /// coverage rule every other layer is. Like the ambient field it reads no
    /// progress: a storm is a storm however far you have walked.
    private func applyFallingBand(
        _ config: ParticleConfig,
        travelFraction: Double,
        reduceMotion: Bool,
        in scene: SKScene
    ) {
        let travel = CGFloat(max(0, min(1, travelFraction)))
        let distance = scene.size.height * travel
        // The rain's pace is the fall's **mean** pace, not its entry speed: the
        // curtain brakes each drop hard on the way down, so it arrives at roughly
        // 3.5× this and is down to about an eighth of it by the time it dies.
        //
        // Reduce Motion drops it to the standard, the calm pace every other layer
        // moves at, because a full-width curtain all travelling one way is
        // precisely the coherent optical flow the setting exists to suppress. It
        // slows the fall without shortening it: the distance is fixed and the
        // duration is solved from the pace.
        let pace = reduceMotion ? Self.standardSpeed : Self.rainSpeed
        let speed = pace * CGFloat(max(0, config.speed))
        let duration = speed > 0 ? Double(distance / speed) : 0

        // The wind, blown out to vertical under Reduce Motion. **That is the
        // deliberate choice**: a *horizontal* flow across the whole width is the
        // strongest vection this renderer can produce, and shear is exactly that,
        // applied to the rain. The band still falls, still sheds, still froths -
        // it just stops streaming sideways, which is the part the setting exists
        // to remove.
        let shear = reduceMotion ? 0 : distance * Self.rainShearFraction

        // How many columns fit the coverage budget for the strip the rain falls
        // through. Priced per *column* — one drop plus the bubbles it sheds over
        // a whole fall — because that is the thing the budget buys.
        let coverage = Self.coverage(Self.rainCoverage, reduceMotion: reduceMotion)
        let strip = Self.boundedArea(of: scene) * travel
        // Sheared drops are spawned across a band wider than the screen, so that
        // the wind has somewhere to blow them in *from* and the upwind edge is
        // not a widening wedge of clear water. Only `width` of that band is ever
        // visible, so without this correction the same budget would buy
        // proportionally fewer visible columns - a 0.3 slant over a third-height
        // fall thins a phone's rain by well over a tenth, which is the rain's
        // coverage being quietly undone by a geometry change it cannot see.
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

    // MARK: - Coverage

    /// The coverage a layer is drawn at: its own under normal motion, and half
    /// the standard for **every** layer under Reduce Motion - the storm
    /// included, which drops to the same sparse field as the water around it.
    private static func coverage(_ layer: CGFloat, reduceMotion: Bool) -> CGFloat {
        reduceMotion ? standardCoverage * reduceMotionCoverageFraction : layer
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
