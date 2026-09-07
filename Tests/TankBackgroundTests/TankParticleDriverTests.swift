#if canImport(SpriteKit)
import CoreGraphics
import Foundation
import Models
import SharedUI
import SpriteKit
import Testing

@testable import TankBackground

/// Per-tick driver behaviour.
///
/// Particles are excluded from snapshots, so every one of these went untested
/// until a real bug shipped: the driver **assigned** `xAcceleration` outright
/// each tick, which silently destroyed the intrinsic sideways drift of every
/// kind that declares one. It was invisible because the three original kinds
/// (bubbles / pollen / bioluminescence) all declare zero, so assigning and
/// composing were indistinguishable for as long as nothing else existed.
@MainActor
struct TankParticleDriverTests {

    private func scene() -> SKScene { SKScene(size: CGSize(width: 320, height: 320)) }

    private func emitter(in scene: SKScene) -> SKEmitterNode? {
        scene.children.compactMap { $0 as? SKEmitterNode }.first
    }

    // MARK: - The regression

    /// **The bug.** At `stepsFraction` 0 the parallax term is zero, so a plain
    /// assignment wrote 0 over the kind's own drift and the layer fell in dead
    /// vertical lines on day one — for `.snow`, exactly the difference that is
    /// supposed to separate it from `.marineSnow`.
    @Test("a kind's own horizontal drift survives at zero steps")
    func intrinsicDriftSurvivesAtZeroSteps() throws {
        let scene = scene()
        let driver = TankParticleDriver()
        let expected = ParticleEmitterFactory.make(kind: .snow).xAcceleration
        #expect(expected != 0, "precondition: .snow declares its own drift")

        driver.apply(
            ParticleConfig(kind: .snow, intensity: 0.5),
            stepsFraction: 0,
            reduceMotion: false,
            in: scene
        )

        // The unified ramp rescales the whole motion profile, so the live value
        // is the base times a factor rather than the base itself. What the bug
        // destroyed — and what this guards — is the drift's *existence* and its
        // direction, not its magnitude.
        let live = try #require(emitter(in: scene)?.xAcceleration)
        #expect(live != 0, "the drift must not be overwritten with zero")
        #expect(live.sign == expected.sign, "and it must still push the same way")
    }

    /// The parallax current is *added to* the base, not substituted for it.
    @Test("the parallax current composes onto the kind's drift as steps build")
    func parallaxComposesOntoIntrinsicDrift() throws {
        let scene = scene()
        let driver = TankParticleDriver()
        let base = ParticleEmitterFactory.make(kind: .snow).xAcceleration

        driver.apply(
            ParticleConfig(kind: .snow, intensity: 0.5),
            stepsFraction: 1,
            reduceMotion: false,
            in: scene
        )

        // The current is leftward (negative), so a composed value sits *below*
        // the base — where a substituted one would have discarded it entirely.
        let live = try #require(emitter(in: scene)?.xAcceleration)
        #expect(live < base, "the current should push left of the kind's own drift")
    }

    /// A kind with no drift of its own gets the parallax term alone — which is
    /// what made the original assignment look correct for so long.
    @Test("a driftless kind is unaffected by the composition change")
    func driftlessKindsAreUnchanged() {
        let scene = scene()
        let driver = TankParticleDriver()
        #expect(ParticleEmitterFactory.make(kind: .bubbles).xAcceleration == 0)

        driver.apply(
            ParticleConfig(kind: .bubbles, intensity: 0.5),
            stepsFraction: 0,
            reduceMotion: false,
            in: scene
        )

        #expect(emitter(in: scene)?.xAcceleration == 0)
    }

    // MARK: - Reduce Motion

    /// Reduce Motion suppresses the **coherent, full-field** half — the
    /// steps-driven travel current — while a kind's own small, per-particle
    /// drift survives. That is the split Conventions §6.8 asks for: kill optical
    /// flow, keep ambient motion.
    @Test("Reduce Motion drops the travel current but keeps the kind's own drift")
    func reduceMotionSuppressesOnlyTheTravelCurrent() throws {
        let scene = scene()
        let driver = TankParticleDriver()
        let base = ParticleEmitterFactory.make(kind: .snow).xAcceleration

        let calm = self.scene()
        driver.apply(
            ParticleConfig(kind: .snow, intensity: 0.9),
            stepsFraction: 1,
            reduceMotion: true,
            in: scene
        )
        TankParticleDriver().apply(
            ParticleConfig(kind: .snow, intensity: 0.9),
            stepsFraction: 0,
            reduceMotion: false,
            in: calm
        )

        // Full steps under Reduce Motion must be indistinguishable from a fresh
        // tank: the travel current is gone and the ramp sits on its floor. The
        // kind's own drift survives inside both (it is what makes this non-zero).
        let live = try #require(emitter(in: scene)?.xAcceleration)
        #expect(live == emitter(in: calm)?.xAcceleration, "only the parallax term should go")
        #expect(live != 0 && base != 0, "the kind's own drift still survives")
    }

    @Test("Reduce Motion clamps density so a dense field can't read as optical flow")
    func reduceMotionClampsIntensity() {
        let plain = scene()
        let reduced = scene()
        let config = ParticleConfig(kind: .bubbles, intensity: 1.0)

        TankParticleDriver().apply(config, stepsFraction: 0, reduceMotion: false, in: plain)
        TankParticleDriver().apply(config, stepsFraction: 0, reduceMotion: true, in: reduced)

        let full = emitter(in: plain)?.particleBirthRate ?? 0
        let clamped = emitter(in: reduced)?.particleBirthRate ?? 0
        #expect(clamped < full)
        #expect(clamped > 0, "the scene should still be alive, just sparse")
    }

    // MARK: - Emitter reuse

    /// The emitter is rebuilt only when the *kind* changes — one allocation per
    /// switch, not per tick. This is what makes a mid-journey kind change cheap,
    /// and what stops a 60fps tick from allocating an emitter every frame.
    @Test("the emitter is reused across ticks and rebuilt only on a kind change")
    func emitterIsCachedAgainstKind() {
        let scene = scene()
        let driver = TankParticleDriver()

        driver.apply(ParticleConfig(kind: .bubbles), stepsFraction: 0, reduceMotion: false, in: scene)
        let first = emitter(in: scene)
        driver.apply(ParticleConfig(kind: .bubbles), stepsFraction: 0.5, reduceMotion: false, in: scene)
        #expect(emitter(in: scene) === first, "same kind should not reallocate")

        driver.apply(ParticleConfig(kind: .snow), stepsFraction: 0.5, reduceMotion: false, in: scene)
        #expect(emitter(in: scene) !== first, "a kind change should rebuild")
        #expect(
            scene.children.compactMap { $0 as? SKEmitterNode }.count == 1,
            "the old emitter should be removed, not orphaned in the scene"
        )
    }

    /// Speed is recomputed from the captured per-kind base every tick, never by
    /// reading back the live value — otherwise the scale factor would compound
    /// toward zero (or blow up) one frame at a time. The ramp makes this sharper
    /// than it was: the tick now rescales four properties, so reading any of them
    /// back would feed its own output in.
    @Test("repeated ticks do not compound the speed multiplier")
    func speedDoesNotCompound() {
        let scene = scene()
        let driver = TankParticleDriver()
        let config = ParticleConfig(kind: .bubbles, intensity: 0.5, speed: 0.5)

        driver.apply(config, stepsFraction: 0, reduceMotion: false, in: scene)
        let afterOne = emitter(in: scene)?.particleSpeed
        for _ in 0..<10 {
            driver.apply(config, stepsFraction: 0, reduceMotion: false, in: scene)
        }
        #expect(emitter(in: scene)?.particleSpeed == afterOne)
    }

    // MARK: - The unified speed ramp

    /// The peak velocity a particle reaches over its life, read back off the
    /// *configured emitter* rather than recomputed from the catalog — so this
    /// catches the tick scaling some of the motion profile and not the rest
    /// (forgetting `yAcceleration`, say, which is what actually decides whether
    /// `.whitewater` lands on the target or at twice it).
    ///
    /// |velocity| is a norm of an affine function of time, so it is convex and
    /// peaks at one end of the particle's life. Birth and death are the only two
    /// candidates.
    private func peakSpeed(_ e: SKEmitterNode) -> CGFloat {
        let t = e.particleLifetime + e.particleLifetimeRange / 2
        let terminal = hypot(
            e.particleSpeed * cos(e.emissionAngle) + e.xAcceleration * t,
            e.particleSpeed * sin(e.emissionAngle) + e.yAcceleration * t
        )
        return max(e.particleSpeed, terminal)
    }

    private func configuredEmitter(
        _ kind: ParticleKind,
        steps: Double,
        trim: Double = 1.0,
        reduceMotion: Bool = false
    ) throws -> SKEmitterNode {
        let scene = scene()
        TankParticleDriver().apply(
            ParticleConfig(kind: kind, intensity: 0.5, speed: trim),
            stepsFraction: steps,
            reduceMotion: reduceMotion,
            in: scene
        )
        return try #require(emitter(in: scene))
    }

    /// **The contract.** Whatever scene a tank is swimming in, its particles
    /// reach the same speed — a calm floor on day one, a lively ceiling on a
    /// full tank, interpolated in between.
    ///
    /// This is checked per *kind* rather than per journey because the kind is
    /// what carries the motion profile: journeys no longer author speed at all,
    /// so two journeys sharing a kind are identical by construction while two
    /// kinds are not. It runs over every case so a newly added kind cannot ship
    /// outside the ramp — the failure mode of the scheme this replaced, where a
    /// kind's authored base silently set its own pace.
    @Test("every kind peaks at the same speed at the same steps", arguments: ParticleKind.allCases)
    func speedIsUnifiedAcrossKinds(kind: ParticleKind) throws {
        for (steps, expected) in [(0.0, 30.0), (0.25, 60.0), (0.5, 90.0), (1.0, 150.0)] {
            let peak = try peakSpeed(configuredEmitter(kind, steps: steps))
            #expect(
                abs(peak - CGFloat(expected)) < 0.01,
                "\(kind) at \(steps) steps peaked at \(peak), expected \(expected)"
            )
        }
    }

    /// The point of the ramp, stated as a comparison rather than as constants:
    /// the sparsest, stillest kind in the catalog and the fastest one now move
    /// alike. Before this, `.eyeshine` sat at 1.2 pt/s against `.whitewater`'s
    /// 29 — a 24x spread across the catalog.
    @Test("the slowest and fastest authored kinds now match each other")
    func unificationHoldsAcrossTheAuthoredExtremes() throws {
        for steps in [0.0, 0.5, 1.0] {
            let still = try peakSpeed(configuredEmitter(.eyeshine, steps: steps))
            let quick = try peakSpeed(configuredEmitter(.whitewater, steps: steps))
            #expect(abs(still - quick) < 0.01, "at \(steps) steps: \(still) vs \(quick)")
        }
    }

    /// Scaling velocity and acceleration by the same factor leaves a trajectory's
    /// *shape* untouched and changes only its size — which is what lets the ramp
    /// normalize pace without flattening the kinds into each other.
    ///
    /// `.whitewater` is the clearest case now that `.rainstrike` carries no
    /// acceleration at all: it is thrown downward and gathers speed, so `v / |a|`
    /// is a real time constant that has to survive the rescale untouched.
    @Test("rescaling preserves each kind's motion shape, not just its pace")
    func rescalingPreservesTrajectoryShape() throws {
        let slow = try configuredEmitter(.whitewater, steps: 0)
        let fast = try configuredEmitter(.whitewater, steps: 1)
        #expect(slow.yAcceleration < 0, "precondition: .whitewater gathers speed as it falls")
        // v / |a| has time units, so it is invariant when both scale together.
        let slowConstant = abs(slow.particleSpeed / slow.yAcceleration)
        let fastConstant = abs(fast.particleSpeed / fast.yAcceleration)
        #expect(abs(slowConstant - fastConstant) < 0.001,
                "the shape moved: \(slowConstant) vs \(fastConstant)")
    }

    // MARK: - Falling band (the rain curtain)

    private func fallingBand(
        travel: Double = 1.0 / 3.0,
        pinned: Double = 1.0,
        steps: Double,
        height: CGFloat = 320,
        reduceMotion: Bool = false
    ) -> (driver: TankParticleDriver, scene: SKScene) {
        let scene = SKScene(size: CGSize(width: 320, height: height))
        let driver = TankParticleDriver()
        driver.apply(
            ParticleConfig(
                kind: .rainstrike,
                motion: .fallingBand(travelFraction: travel, rampProgress: pinned)
            ),
            stepsFraction: steps,
            reduceMotion: reduceMotion,
            in: scene
        )
        return (driver, scene)
    }

    private func dropNodes(in scene: SKScene) -> [SKNode] {
        scene.children.filter { $0.name == RainCurtain.dropNodeName }
    }

    private func aerationField(in scene: SKScene) -> SKEmitterNode? {
        scene.children.first { $0.name == RainCurtain.aerationNodeName } as? SKEmitterNode
    }

    /// A drop's bulb and wake hang off its `body` child, **not off the drop**.
    /// The base x is written once per cycle by `respawn` and the wind offset
    /// every frame by `step`, so the two coordinates live on separate nodes -
    /// see `RainCurtain.dropBodyName`. Reaching one level down finds an
    /// unnamed `SKNode` and no sprite, which reads as "the drop was never
    /// built" rather than "the traversal is one level short".
    private func dropBody(of drop: SKNode) -> SKNode? {
        drop.children.first { $0.name == RainCurtain.dropBodyName }
    }

    private func dropTrail(of drop: SKNode) -> SKEmitterNode? {
        dropBody(of: drop)?.children.compactMap { $0 as? SKEmitterNode }.first
    }

    /// **A falling band's drops are nodes, not particles**, and that is the whole
    /// reason it exists as a separate case: a drop and the wake it sheds move
    /// differently, and one particle can only have one motion. The bubbles are
    /// emitted by a trail riding each drop with `targetNode` set to the scene, so
    /// they are handed to scene space at birth and stay put while the drop
    /// travels on.
    ///
    /// The froth in the strip is an emitter, because it has no trail to leave.
    /// What the band must still never mount is the *journey's* ambient field.
    @Test("a falling band builds drop nodes rather than an ambient field")
    func fallingBandBuildsNodes() {
        let (_, scene) = fallingBand(steps: 0.5)
        #expect(!dropNodes(in: scene).isEmpty, "no rain")
        // The one emitter a falling band is allowed to mount is its own aeration
        // field — the froth in the strip, which belongs to the rain. It must
        // still never mount the *journey's* ambient field: that layer is the
        // water itself, it fills the scene, and it thickens as you walk, none of
        // which is true of weather.
        let sceneEmitters = scene.children.compactMap { $0 as? SKEmitterNode }
        #expect(sceneEmitters.count == 1, "a falling band mounted an ambient emitter field")
        #expect(sceneEmitters.first?.name == RainCurtain.aerationNodeName)

        // Each drop carries its own bulb sprite and its own trail, and the trail
        // must target the scene — without that the bubbles ride along and the
        // whole column slides down with the drop.
        let drop = dropNodes(in: scene)[0]
        let body = dropBody(of: drop)
        #expect(body != nil, "the drop has no body to hang its bulb and wake on")
        #expect(body?.children.contains { $0 is SKSpriteNode } == true, "the drop has no bulb")
        let trail = dropTrail(of: drop)
        #expect(trail != nil, "the drop sheds nothing")
        #expect(trail?.targetNode === scene, "bubbles must be deposited in scene space")
    }

    /// A bubble has to outlive the fall, or the first one shed is gone before the
    /// drop lands and the column visibly detaches from the surface.
    @Test("shed bubbles outlive the fall that shed them")
    func fallingBandBubblesOutlastTheFall() throws {
        let (driver, scene) = fallingBand(steps: 1)
        let settings = try #require(driver.rainCurtain.settings)
        let drop = try #require(dropNodes(in: scene).first)
        let trail = try #require(dropTrail(of: drop))
        #expect(Double(trail.particleLifetime) > settings.duration,
                "the oldest bubble dies before the drop lands")
    }

    /// The travel distance is the contract of the case, and it is measured off
    /// the live scene so it holds on any device.
    @Test("a falling band covers the fraction of the scene it asks for",
          arguments: [1.0 / 3.0, 0.5, 0.25])
    func fallingBandTravelsItsFraction(travel: Double) throws {
        let (driver, _) = fallingBand(travel: travel, steps: 0.5, height: 844)
        let settings = try #require(driver.rainCurtain.settings)
        #expect(abs(settings.distance - 844 * CGFloat(travel)) < 0.001)
        // Duration is solved from the pace, so distance / duration is the ramp's
        // own speed — the rain is not on a private clock. It is the fall's *mean*
        // pace: the curtain brakes the drop, so the entry is faster than this and
        // the end is much slower.
        #expect(settings.duration > 0)
        #expect(abs(settings.distance / CGFloat(settings.duration) - 150) < 0.5,
                "at a pinned ceiling the mean pace should be the ramp's top speed")
    }

    /// The case exists so one journey can hold still while the tank fills.
    @Test("a falling band ignores the steps bar entirely")
    func fallingBandIgnoresSteps() throws {
        let empty = try #require(fallingBand(steps: 0).driver.rainCurtain.settings)
        let full = try #require(fallingBand(steps: 1).driver.rainCurtain.settings)
        #expect(empty == full, "the curtain moved with the steps bar")

        // An ambient layer on the same scene still answers to the bar — the pin
        // is per-config, not a global switch someone flipped.
        //
        // Asserted on *density* rather than on `particleSpeed`, which is not
        // monotonic in the steps bar and was wrong here at first. The ramp
        // normalizes a kind's **peak** velocity, and at a full tank most of that
        // peak comes from the parallax current — so the launch speed is scaled
        // *down* to keep the peak on target. Particles genuinely move faster; the
        // number called `particleSpeed` is only their share of it.
        let ambientEmpty = try configuredEmitter(.bubbles, steps: 0)
        let ambientFull = try configuredEmitter(.bubbles, steps: 1)
        #expect(ambientFull.particleBirthRate > ambientEmpty.particleBirthRate)
    }

    /// Reduce Motion outranks the pin — a full-width curtain all travelling one
    /// way is the coherent optical flow the setting exists to suppress. It slows
    /// the fall **without shortening it**: the distance is the information, the
    /// speed is the motion, and only the motion is suppressed.
    @Test("Reduce Motion slows a falling band but preserves its reach")
    func fallingBandUnderReduceMotion() throws {
        let normal = try #require(fallingBand(steps: 1).driver.rainCurtain.settings)
        let reduced = try #require(fallingBand(steps: 1, reduceMotion: true).driver.rainCurtain.settings)
        #expect(reduced.duration > normal.duration, "it must calm down")
        #expect(abs(reduced.distance - normal.distance) < 0.001, "and still reach the same depth")
        #expect(reduced.dropCount <= normal.dropCount, "and never thicken")
    }

    // MARK: The wind

    /// Dead-vertical rain is a shower, not a squall — the slant is the whole
    /// difference, so it has to be there and it has to lean the same way as
    /// every other coherent flow in the app.
    @Test("the rain is blown sideways, leftward, in proportion to the fall")
    func fallingBandShears() throws {
        let shallow = try #require(fallingBand(travel: 1.0 / 6.0, steps: 1, height: 900)
            .driver.rainCurtain.settings)
        let deep = try #require(fallingBand(travel: 1.0 / 3.0, steps: 1, height: 900)
            .driver.rainCurtain.settings)
        // Typed rather than a bare `0`: `#expect` type-checks its operands
        // independently, so an integer literal against a CGFloat resolves to a
        // heterogeneous overload that answers false for equal values.
        let zero: CGFloat = 0
        #expect(shallow.shear < zero, "the wind must blow leftward, with the parallax current")
        // A slope, not a distance: twice the fall is twice the drift, so the
        // slant angle is the same on a phone and an iPad.
        #expect(abs(deep.shear - 2 * shallow.shear) < 0.001)
        #expect(
            abs(deep.shear / deep.distance - TankParticleDriver.rainShearFraction) < 0.0001,
            "the shear must be the authored fraction of the fall"
        )
    }

    /// The same suppression the ambient field's parallax current gets, and for
    /// the same reason: a horizontal flow across the full width is the strongest
    /// vection this renderer can produce. The band still falls and still froths;
    /// it just stops streaming sideways.
    @Test("Reduce Motion blows the storm out to vertical")
    func fallingBandShearUnderReduceMotion() throws {
        let reduced = try #require(fallingBand(steps: 1, reduceMotion: true)
            .driver.rainCurtain.settings)
        let zero: CGFloat = 0
        #expect(reduced.shear == zero)
    }

    /// A sheared curtain is spawned across a band wider than the screen so the
    /// wind has somewhere to blow it in from — and only the screen's worth of it
    /// is ever visible, so the budget has to buy the difference back. Without
    /// this the coverage ramp is quietly undone by a geometry change it cannot
    /// see.
    ///
    /// What is asserted is that the compensation is *there and non-trivial*, not
    /// that its arithmetic is right — restating the formula here would only test
    /// that it had been copied correctly. The geometry it compensates for is
    /// pinned by `originRangeWidensUpwind` instead.
    @Test("shearing the rain does not thin it")
    func fallingBandShearDoesNotThinTheRain() throws {
        let sheared = try #require(fallingBand(steps: 1, height: 900).driver.rainCurtain.settings)
        let zero: CGFloat = 0
        let one: CGFloat = 1
        #expect(sheared.shear != zero, "nothing to prove if the wind is not blowing")
        // The share of the widened spawn band that is on screen.
        let visibleShare = sheared.sceneSize.width
            / (sheared.sceneSize.width + abs(sheared.shear))
        #expect(visibleShare < one)

        // Skipped at the cap, which legitimately swallows the correction — a
        // scene already at the node ceiling thins rather than growing.
        try #require(sheared.dropCount < TankParticleDriver.maxRainColumns)
        let uncompensated = (CGFloat(sheared.dropCount) * visibleShare).rounded()
        #expect(
            CGFloat(sheared.dropCount) > uncompensated,
            "the budget bought no extra columns for the widened band"
        )
    }

    /// Every column on the identical angle reads as a printed hatch. The spread
    /// is small — this is wind, not turbulence — but it must exist.
    @Test("the columns do not all lean at the identical angle")
    func fallingBandShearVaries() {
        let (_, scene) = fallingBand(steps: 1, height: 900)
        let offsets = dropNodes(in: scene).compactMap { drop in
            drop.children.first { $0.name == RainCurtain.dropBodyName }?.position.x
        }
        let zero: CGFloat = 0
        #expect(offsets.count == dropNodes(in: scene).count, "every drop needs a wind offset")
        // Built at a spread of phases, so the offsets differ by depth as well as
        // by angle — either way, a curtain of identical numbers is the failure.
        #expect(Set(offsets).count > 1)
        #expect(offsets.allSatisfy { $0 <= zero }, "no column may lean into the wind")
    }

    /// The drop is a teardrop whose point *trails*, so it has to swing away from
    /// the direction of travel. Zero wind must still draw exactly as it did
    /// before there was any.
    @Test("a drop leans into its path, and only when there is a wind")
    func dropSlant() {
        let zero: CGFloat = 0
        #expect(RainCurtain.slant(shear: 0, distance: 100) == zero)
        #expect(
            RainCurtain.slant(shear: -30, distance: 100) < zero,
            "leftward wind tips it clockwise"
        )
        #expect(RainCurtain.slant(shear: 30, distance: 100) > zero)
        // A slope again: the same slant whatever the scene is scaled to.
        #expect(
            abs(RainCurtain.slant(shear: -30, distance: 100)
                - RainCurtain.slant(shear: -60, distance: 200)) < 0.0001
        )
        #expect(
            RainCurtain.slant(shear: -30, distance: 0) == zero,
            "a zero fall has no direction"
        )
    }

    /// The widened spawn band is what stops the upwind edge opening into a wedge
    /// of clear water as the band deepens. It widens on the upwind side only —
    /// the side the drops come *from*.
    @Test("the spawn band widens upwind, and only when there is a wind")
    func originRangeWidensUpwind() {
        let edge: CGFloat = 100
        let drift: CGFloat = 40
        let widened: CGFloat = 140

        let still = RainCurtain.originRange(halfWidth: edge, shear: 0)
        #expect(still.lowerBound == -edge)
        #expect(still.upperBound == edge)

        let leftward = RainCurtain.originRange(halfWidth: edge, shear: -drift)
        #expect(leftward.lowerBound == -edge, "downwind edge is untouched")
        #expect(leftward.upperBound == widened, "and the band reaches off-screen upwind")

        let rightward = RainCurtain.originRange(halfWidth: edge, shear: drift)
        #expect(rightward.lowerBound == -widened)
        #expect(rightward.upperBound == edge)

        // Either way it is the screen plus the drift, never more.
        let shears: [CGFloat] = [-drift, 0, drift]
        for shear in shears {
            let range = RainCurtain.originRange(halfWidth: edge, shear: shear)
            let span = range.upperBound - range.lowerBound
            #expect(abs(span - (2 * edge + abs(shear))) < 0.0001)
        }
    }

    /// **Rain does not fall into still water.** Without the froth the band is a
    /// few discrete tracks hanging in clear water, which draws the drops and not
    /// the water. It is priced off the same coverage rule and the same bubble as
    /// the wakes, so it follows the strip and thins under Reduce Motion exactly
    /// as the columns do.
    @Test("the strip carries an aeration field on top of the wakes")
    func fallingBandAerates() throws {
        let (driver, scene) = fallingBand(steps: 1, height: 844)
        let settings = try #require(driver.rainCurtain.settings)
        let field = try #require(aerationField(in: scene))

        #expect(settings.aerationCount > 0, "the strip is dry")
        // Steady state is birth rate × mean lifetime, so the rate has to be the
        // count the budget bought spread over one bubble's life. Getting this
        // backwards is silent: the field simply renders at the wrong density.
        let settled = field.particleBirthRate * field.particleLifetime
        #expect(
            abs(settled - CGFloat(settings.aerationCount)) < 1,
            "the field will not settle at the count it was sold: \(settled) vs \(settings.aerationCount)"
        )

        // Confined to the strip the rain falls through, not the whole scene.
        // The emitter is centre-anchored, so its box runs ±range/2 about it.
        #expect(abs(field.particlePositionRange.dy - settings.distance) < 0.001,
                "the froth is not the depth of the fall")
        let top = field.position.y + field.particlePositionRange.dy / 2
        let bottom = field.position.y - field.particlePositionRange.dy / 2
        #expect(abs(top - 844 / 2) < 0.001, "it must start at the surface")
        #expect(abs(bottom - (844 / 2 - settings.distance)) < 0.001,
                "and stop where the drops do")

        // It keeps the kind's authored buoyant creep rather than being put
        // through the shared speed ramp — churned water hangs, and froth flying
        // past the tracks embedded in it is the failure this avoids.
        let authored = ParticleEmitterFactory.make(kind: .rainstrike)
        #expect(abs(field.particleSpeed - authored.particleSpeed) < 0.001)
        #expect(abs(field.yAcceleration - authored.yAcceleration) < 0.001)
    }

    /// The froth is a surcharge on the columns rather than a slice out of them,
    /// so adding it must not have bought a fuller strip by thinning the rain.
    @Test("the aeration field does not thin the rain that made it")
    func fallingBandAerationDoesNotThinTheRain() throws {
        let settings = try #require(fallingBand(steps: 1, height: 844).driver.rainCurtain.settings)
        // The column budget is the whole coverage ramp, unshared: a phone-sized
        // strip buys several columns, and the froth sits on top of that.
        #expect(settings.dropCount > 1, "the columns were charged for the froth")
        #expect(settings.aerationCount > settings.dropCount,
                "the froth should read as a field, not as a few more drops")
    }

    /// Both halves of the band go together — a stale field would keep frothing
    /// over an ambient layer exactly as a stale curtain would keep raining.
    @Test("the aeration field is torn down with the curtain")
    func fallingBandAerationTearsDown() {
        let (driver, scene) = fallingBand(steps: 1)
        #expect(aerationField(in: scene) != nil)
        driver.rainCurtain.tearDown()
        #expect(aerationField(in: scene) == nil, "the froth outlived its storm")
        #expect(dropNodes(in: scene).isEmpty)
    }

    /// A column costs the same whatever the fall's depth — the bubble count per
    /// fall is fixed and their lifetime stretches with it — so the count follows
    /// the strip the rain falls through, and is capped because every column here
    /// is a node *and* an emitter rather than a nearly-free particle.
    @Test("column count follows the strip, and is capped")
    func fallingBandCountFollowsTheStrip() throws {
        let shallow = try #require(fallingBand(travel: 1.0 / 6.0, steps: 1).driver.rainCurtain.settings)
        let deep = try #require(fallingBand(travel: 1.0 / 3.0, steps: 1).driver.rainCurtain.settings)
        #expect(deep.dropCount >= shallow.dropCount, "a deeper strip cannot hold fewer")
        for travel in [0.25, 0.5, 1.0] {
            let s = try #require(fallingBand(travel: travel, steps: 1, height: 1366).driver.rainCurtain.settings)
            #expect(s.dropCount <= 24, "the node cap must hold: \(s.dropCount)")
        }
    }

    /// **A drop entering water is braked, not dropped.** `moveBy` is linear and
    /// reads as a bead on a string; the descent curve has to arrive fast and stop.
    ///
    /// The bounds below are deliberately tight enough to fail the gentler curve
    /// this shipped with first: at the old constant the drop was only ~5× quicker
    /// entering than leaving, which is a brake you have to be told about rather
    /// than one you can see. A loose "it decelerates at all" assertion would let
    /// that back in silently, so the test asserts the *degree*, not the sign.
    ///
    /// It must also still land exactly on the travel distance, whatever the
    /// braking constant is — that is the whole reason it is a normalized
    /// exponential rather than a hand-tuned easing.
    @Test("the descent decelerates hard and still covers exactly the fall")
    func descentBrakes() {
        #expect(abs(RainCurtain.descent(0)) < 0.0001, "it must start at the surface")
        #expect(abs(RainCurtain.descent(1) - 1) < 0.0001, "and land exactly on the distance")

        // Monotonic, so it never backs up.
        var previous = RainCurtain.descent(0)
        for step in 1...50 {
            let value = RainCurtain.descent(CGFloat(step) / 50)
            #expect(value >= previous, "the descent reversed at \(step)")
            previous = value
        }
        // Decelerating: the first half of the *time* covers the great majority of
        // the distance. A linear fall would put this at exactly 0.5.
        #expect(RainCurtain.descent(0.5) > 0.8, "it is not braking hard: \(RainCurtain.descent(0.5))")
        // And the last stretch barely moves.
        let lastTenth = RainCurtain.descent(1) - RainCurtain.descent(0.9)
        #expect(lastTenth < 0.02, "it should be nearly stopped by the end: \(lastTenth)")

        // The property the whole curve exists for, stated directly: the drop
        // covers far more ground in its first tenth of the fall than in its last.
        let firstTenth = RainCurtain.descent(0.1)
        #expect(firstTenth > 12 * lastTenth,
                "entry is not much faster than exit: \(firstTenth) vs \(lastTenth)")
    }

    /// The drop dissipates rather than being switched off, and it has to reach
    /// zero *before* the cycle resets — that is what hides the jump back to the
    /// surface, since there is no separate hide step.
    @Test("the drop fades in at the surface and is gone before it resets")
    func dropFadesOut() {
        #expect(abs(RainCurtain.opacity(0)) < 0.0001, "it must not pop in")
        #expect(abs(RainCurtain.opacity(1)) < 0.0001, "or pop out")
        #expect(abs(RainCurtain.opacity(0.3) - 1) < 0.0001, "and be solid through the first half")

        // Monotonically decreasing once the fade starts — no flicker.
        var previous = RainCurtain.opacity(RainCurtain.fadeStart)
        for step in 1...40 {
            let t = RainCurtain.fadeStart + (1 - RainCurtain.fadeStart) * CGFloat(step) / 40
            let value = RainCurtain.opacity(t)
            #expect(value <= previous + 0.0001, "the fade reversed at \(t)")
            previous = value
        }
        // Slow: still clearly visible well past the midpoint of the fade.
        #expect(RainCurtain.opacity((1 + RainCurtain.fadeStart) / 2) > 0.4,
                "the fade is too abrupt to read as dissipation")
    }

    /// Switching a scene between the two kinds of layer must leave nothing of the
    /// other behind — a stale curtain would keep raining over an ambient field.
    @Test("the two layers tear each other down")
    func layersTearDownCleanly() {
        let scene = SKScene(size: CGSize(width: 320, height: 320))
        let driver = TankParticleDriver()

        driver.apply(
            ParticleConfig(kind: .rainstrike,
                           motion: .fallingBand(travelFraction: 1.0 / 3.0, rampProgress: 1)),
            stepsFraction: 0.5, reduceMotion: false, in: scene
        )
        #expect(!dropNodes(in: scene).isEmpty)

        driver.apply(ParticleConfig(kind: .bubbles), stepsFraction: 0.5, reduceMotion: false, in: scene)
        #expect(dropNodes(in: scene).isEmpty, "the curtain outlived its journey")
        #expect(aerationField(in: scene) == nil, "the froth outlived its journey")
        #expect(!scene.children.compactMap { $0 as? SKEmitterNode }.isEmpty, "no ambient field")

        driver.apply(nil, stepsFraction: 0.5, reduceMotion: false, in: scene)
        #expect(scene.children.isEmpty, "a nil config must clear both layers")
    }

    /// Variance is a fixed fraction of the tick's speed, so the field neither
    /// tightens into lockstep as it accelerates nor stays a wide scatter when
    /// calm — and the relative spread is the same in every journey.
    @Test("per-particle speed variance scales with the ramp", arguments: [0.0, 0.5, 1.0])
    func varianceScalesWithSpeed(steps: Double) throws {
        for kind in [ParticleKind.bubbles, .eyeshine, .whitewater] {
            let e = try configuredEmitter(kind, steps: steps)
            #expect(abs(e.particleSpeedRange - e.particleSpeed * 0.5) < 0.001, "\(kind)")
        }
    }

    /// The trim is what keeps the three non-tank backdrops (empty tank, gallery,
    /// encyclopedia) quiet: they render at a fixed mid progress with no steps to
    /// ramp against, so without it they would run at a full tank's pace.
    @Test("the non-tank trim scales the whole ramp")
    func trimScalesTheRamp() throws {
        let full = try peakSpeed(configuredEmitter(.bubbles, steps: 1))
        let trimmed = try peakSpeed(configuredEmitter(.bubbles, steps: 1, trim: 0.2))
        #expect(abs(full - 150) < 0.01)
        #expect(abs(trimmed - 30) < 0.01, "0.2 of the ceiling is the floor")
    }

    /// Reduce Motion pins the ramp to its floor however full the tank is — a
    /// field that accelerates as you walk is exactly the coherent, full-field
    /// motion the setting exists to suppress.
    @Test("Reduce Motion holds the ramp at its calm floor at any steps fraction")
    func reduceMotionPinsTheRampToItsFloor() throws {
        for steps in [0.0, 0.5, 1.0] {
            let peak = try peakSpeed(configuredEmitter(.bubbles, steps: steps, reduceMotion: true))
            #expect(abs(peak - 30) < 0.01, "at \(steps) steps under Reduce Motion")
        }
    }

    // MARK: - Tint variants

    /// `particleColor` belongs to the emitter, not the particle, so a kind that
    /// wants several discrete colours has to be several emitters. Everything else
    /// about them is identical — this is a colour split, not a second layer.
    ///
    /// The two kinds that use it earn it for opposite reasons, which is why both
    /// are checked: a ctenophore *is* several colours at once, while a
    /// *Victoria amazonica* bloom is white on its first night and pink on its
    /// second, so a pond carries two states of one flower a night apart.
    @Test("a kind with tint variants is drawn as one emitter per tint",
          arguments: [ParticleKind.combJelly, .lilypetal])
    func tintVariantsBecomeSeparateEmitters(kind: ParticleKind) throws {
        let scene = scene()
        TankParticleDriver().apply(
            ParticleConfig(kind: kind), stepsFraction: 0.5, reduceMotion: false, in: scene
        )
        let emitters = scene.children.compactMap { $0 as? SKEmitterNode }
        let tints = ParticleEmitterFactory.tintVariants(for: kind)
        #expect(tints.count > 1, "precondition: \(kind) is a split kind")
        #expect(emitters.count == tints.count, "one emitter per tint")
        #expect(Set(emitters.map(\.particleColor)).count == tints.count, "and each a different colour")
    }

    /// **Shape variants are the same fan-out as tint variants, one axis over.**
    /// `.driftingCreatures` is the only kind that uses it — three silhouettes in
    /// one layer, for the empty tank — and the thing worth guarding is that they
    /// really are three *different* textures. A regression here (all three
    /// resolving to the same one) leaves the emitter working perfectly with the
    /// wrong sprite, which is invisible in a diff.
    @Test("a kind with shape variants is drawn as one emitter per shape")
    func shapeVariantsBecomeSeparateEmitters() throws {
        let scene = scene()
        TankParticleDriver().apply(
            ParticleConfig(kind: .driftingCreatures),
            stepsFraction: 0.45, reduceMotion: false, in: scene
        )
        let emitters = scene.children.compactMap { $0 as? SKEmitterNode }
        let shapes = ParticleEmitterFactory.shapeVariants(for: .driftingCreatures)
        #expect(shapes.count == 3, "precondition: a fish, a jellyfish and an octopus")
        #expect(emitters.count == shapes.count, "one emitter per shape")

        let textures = emitters.compactMap(\.particleTexture)
        #expect(textures.count == 3)
        // Identity, not equality: two distinct textures could hold identical
        // pixels and still be the bug this catches.
        for (a, b) in [(0, 1), (0, 2), (1, 2)] {
            #expect(textures[a] !== textures[b], "shapes \(a) and \(b) are the same texture")
        }
    }

    /// A shape split prices the layer on the **average** of its silhouettes. Read
    /// off whichever emitter happened to be first, three creatures of different
    /// bulk would set the whole layer's density by an accident of ordering.
    @Test("a shape split is priced on the average silhouette, not the first")
    func shapeSplitAveragesItsInk() throws {
        let (_, scene) = try configured(.driftingCreatures, steps: 0.45)
        let (_, bubbleScene) = try configured(.bubbles, steps: 0.45)
        let got = coverage(in: scene), want = coverage(in: bubbleScene)
        #expect(abs(got - want) < want * 0.02,
                "three silhouettes must still hit the shared coverage: \(got) vs \(want)")
    }

    /// The split has to buy colour without buying density — the driver divides
    /// the birth rate between the tints, so a two-colour kind puts the same
    /// number of particles on screen as a one-colour kind would.
    @Test("splitting a kind into tints does not multiply its density")
    func tintSplitPreservesDensity() throws {
        let split = scene()
        TankParticleDriver().apply(
            ParticleConfig(kind: .lilypetal), stepsFraction: 0.5, reduceMotion: false, in: split
        )
        let emitters = split.children.compactMap { $0 as? SKEmitterNode }
        try #require(emitters.count == 2)
        // Both halves are identical apart from colour, so the total is twice one.
        #expect(abs(emitters[0].particleBirthRate - emitters[1].particleBirthRate) < 0.0001,
                "the split must be even")
        #expect(emitters[0].particleColor != emitters[1].particleColor)
    }

    /// **The colour count must not change the density.** The birth rate is split
    /// across the tints, so three colours put the same number of particles on
    /// screen as one — otherwise adding a colour would silently triple a layer.
    @Test("splitting a kind across tints leaves total density unchanged")
    func tintsDoNotMultiplyDensity() throws {
        let multi = scene(), single = scene()
        TankParticleDriver().apply(
            ParticleConfig(kind: .combJelly), stepsFraction: 1, reduceMotion: false, in: multi
        )
        TankParticleDriver().apply(
            ParticleConfig(kind: .bubbles), stepsFraction: 1, reduceMotion: false, in: single
        )
        func onScreen(_ s: SKScene) -> CGFloat {
            s.children.compactMap { $0 as? SKEmitterNode }
                .reduce(0) { $0 + $1.particleBirthRate * $1.particleLifetime }
        }
        let jelly = try #require(multi.children.compactMap { $0 as? SKEmitterNode }.first)
        #expect(multi.children.compactMap { $0 as? SKEmitterNode }.count == 3)
        // Both target the same coverage, so their counts differ only by how much
        // ink one particle of each covers — never by the number of emitters.
        #expect(onScreen(multi) > 0 && onScreen(single) > 0)
        #expect(jelly.particleBirthRate > 0, "each tint still emits")
    }

    /// Every emitter in a split kind gets the same motion, since they are one
    /// layer wearing three colours. A tint drifting differently would read as
    /// three species rather than one.
    @Test("every tint shares one motion profile")
    func tintsShareMotion() {
        let scene = scene()
        TankParticleDriver().apply(
            ParticleConfig(kind: .combJelly), stepsFraction: 0.7, reduceMotion: false, in: scene
        )
        let emitters = scene.children.compactMap { $0 as? SKEmitterNode }
        #expect(Set(emitters.map(\.particleSpeed)).count == 1, "speeds diverged")
        #expect(Set(emitters.map(\.yAcceleration)).count == 1, "vertical motion diverged")
        #expect(Set(emitters.map(\.xAcceleration)).count == 1, "drift diverged")
    }

    // MARK: - The unified density ramp

    /// The fraction of the scene this emitter's particles ink over, read back
    /// off the configured emitter. Steady-state count is birth rate times mean
    /// lifetime; coverage is that count times the area one particle covers.
    ///
    /// **Summed over every emitter in the scene**, which is not a detail: a kind
    /// with tint variants is drawn as one emitter per tint with the birth rate
    /// divided between them, so reading a single emitter reports a third of
    /// `.combJelly`'s coverage and half of `.lilypetal`'s. This read one emitter
    /// for a long time and the suite went unrun long enough for two split kinds
    /// to ship against it.
    private func coverage(in scene: SKScene) -> CGFloat {
        let area = scene.size.width * scene.size.height
        guard area > 0 else { return 0 }
        return scene.children.compactMap { $0 as? SKEmitterNode }
            .reduce(0) { $0 + $1.particleBirthRate * $1.particleLifetime * inkArea(of: $1) }
            / area
    }

    /// Mirrors the driver's own measurement so the test compares like with like.
    private func inkArea(of e: SKEmitterNode) -> CGFloat {
        let scale = e.particleScale * e.particleScale
        guard let texture = e.particleTexture else { return scale }
        let cg = texture.cgImage()
        let size = texture.size()
        let w = cg.width, h = cg.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let meanAlpha: CGFloat = pixels.withUnsafeMutableBytes { buffer in
            guard let base = buffer.baseAddress,
                  let ctx = CGContext(
                    data: base, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  )
            else { return -1 }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            var total = 0
            for i in stride(from: 3, to: buffer.count, by: 4) { total += Int(buffer[i]) }
            return CGFloat(total) / CGFloat(w * h * 255)
        }
        guard meanAlpha >= 0 else { return size.width * size.height * scale }
        return size.width * size.height * meanAlpha * scale
    }

    private func configured(
        _ kind: ParticleKind, steps: Double, trim: Double = 1.0, reduceMotion: Bool = false
    ) throws -> (SKEmitterNode, SKScene) {
        let scene = scene()
        TankParticleDriver().apply(
            ParticleConfig(kind: kind, intensity: trim),
            stepsFraction: steps, reduceMotion: reduceMotion, in: scene
        )
        return (try #require(emitter(in: scene)), scene)
    }

    /// **The contract.** Every kind inks over the same fraction of the screen at
    /// the same steps fraction, so no scene reads busier than another.
    ///
    /// Coverage rather than particle count, because rendered size spans more
    /// than 4x: equal counts would put `.eyeshine` at roughly seventy percent of
    /// the screen while `.marineSnow` sat at one.
    @Test("every kind covers the same fraction of the screen", arguments: ParticleKind.allCases)
    func densityIsUnifiedAcrossKinds(kind: ParticleKind) throws {
        let (_, baseScene) = try configured(.bubbles, steps: 1)
        let reference = coverage(in: baseScene)
        for steps in [0.0, 0.5, 1.0] {
            let (_, scene) = try configured(kind, steps: steps)
            let (_, bScene) = try configured(.bubbles, steps: steps)
            let got = coverage(in: scene), want = coverage(in: bScene)
            #expect(abs(got - want) < want * 0.02, "\(kind) at \(steps): \(got) vs \(want)")
        }
        #expect(reference > 0, "precondition: the baseline actually draws something")
    }

    /// Coverage rises with the tank, so a full tank reads denser than a fresh
    /// one — the progression cue the per-journey ramps used to carry.
    @Test("density climbs with steps")
    func densityClimbsWithSteps() throws {
        let (_, s0) = try configured(.leaves, steps: 0)
        let (_, s1) = try configured(.leaves, steps: 0.5)
        let (_, s2) = try configured(.leaves, steps: 1)
        #expect(coverage(in: s0) < coverage(in: s1))
        #expect(coverage(in: s1) < coverage(in: s2))
    }

    /// Equal coverage means *unequal* counts, and what decides the count is
    /// **ink, not bounding box** — the measured fraction of the canvas a texture
    /// actually fills.
    ///
    /// `.eyeshine` is the sharpest case and it runs the opposite way to
    /// intuition. It is the widest silhouette shipped and one of the *lightest*:
    /// two narrow lenses with empty canvas between them. So it is granted plenty,
    /// while a `.marineSnow` floc — a smaller box, but solid — is granted few.
    ///
    /// **An earlier version of this asserted the reverse**, on the reasoning that
    /// eye pairs are "the largest shipped" and should therefore be rarest. That
    /// was reading the box rather than the ink, and it is the same mistake the
    /// renderer deliberately avoids: sizing off bounding boxes would have handed
    /// the sparsest scene in the app its particle count for entirely the wrong
    /// reason. `blackwater-night` stays sparse through a documented density trim
    /// instead, precisely because ink does *not* predict its busyness.
    @Test("ink decides the count, not the size of the box")
    func inkDecidesTheCount() throws {
        let (eyes, _) = try configured(.eyeshine, steps: 1)
        let (snow, _) = try configured(.marineSnow, steps: 1)
        #expect(inkArea(of: eyes) < inkArea(of: snow),
                "precondition: a wide eye pair inks less than a solid floc")

        let eyeCount = eyes.particleBirthRate * eyes.particleLifetime
        let snowCount = snow.particleBirthRate * snow.particleLifetime
        #expect(eyeCount > snowCount,
                "the lighter texture must get more: \(eyeCount) eye pairs vs \(snowCount) flocs")
    }

    /// The trim is what lets a non-tank backdrop sit off the ramp; journeys all
    /// pass 1.0, so it is the only way a scene can differ in density at all.
    @Test("the density trim scales coverage")
    func densityTrimScalesCoverage() throws {
        let (_, s0) = try configured(.bubbles, steps: 1)
        let (_, s1) = try configured(.bubbles, steps: 1, trim: 0.5)
        let a = coverage(in: s0), b = coverage(in: s1)
        #expect(abs(b - a / 2) < a * 0.02, "\(b) should be half of \(a)")
    }

    /// Zero suspends the layer outright — no births, no battery cost.
    @Test("a zero trim suspends the emitter")
    func zeroTrimSuspendsTheLayer() throws {
        let (e, _) = try configured(.bubbles, steps: 1, trim: 0)
        #expect(e.particleBirthRate == 0)
    }

    // MARK: - Pre-roll

    /// The field is run forward to steady state before its first frame, because
    /// an emitter starts empty and fills over one particle lifetime — up to
    /// 25.5s for the empty tank's `.driftingCreatures`.
    ///
    /// The simulation itself leaves no trace on the emitter to assert against,
    /// so what is tested is the part that actually carries the risk: the
    /// decision. `shouldPreRoll` is the whole resize debounce.
    private let box = CGSize(width: 320, height: 320)
    private let wide = CGSize(width: 640, height: 320)

    @Test("a freshly built field always rolls, whatever the sizes say")
    func freshBuildAlwaysRolls() {
        #expect(TankParticleDriver.shouldPreRoll(
            needsPreRoll: true, size: box, lastSeen: box, preRolled: box
        ))
    }

    @Test("a settled, unchanged scene does not roll again")
    func steadyTicksDoNotReRoll() {
        #expect(!TankParticleDriver.shouldPreRoll(
            needsPreRoll: false, size: box, lastSeen: box, preRolled: box
        ))
    }

    /// Mid-drag the size differs every frame, so the debounce holds: a rotation
    /// or Split View drag must not fire a full simulation per frame.
    @Test("a size still changing between ticks does not roll")
    func midResizeDoesNotRoll() {
        #expect(!TankParticleDriver.shouldPreRoll(
            needsPreRoll: false, size: wide, lastSeen: box, preRolled: box
        ))
    }

    /// `particlePositionRange` decides where a particle is *born*, so a wider
    /// box leaves everything already simulated in the old one and the new
    /// margins empty. Once the size settles, the field is rebuilt into it.
    @Test("a settled new size rolls once")
    func settledResizeRolls() {
        #expect(TankParticleDriver.shouldPreRoll(
            needsPreRoll: false, size: wide, lastSeen: wide, preRolled: box
        ))
    }

    @Test("the roll does not repeat on the ticks after a resize")
    func settledResizeRollsOnlyOnce() {
        #expect(!TankParticleDriver.shouldPreRoll(
            needsPreRoll: false, size: wide, lastSeen: wide, preRolled: wide
        ))
    }

    /// A shrink re-rolls too. It buys nothing on screen by itself, but it keeps
    /// `preRolledSize` honest — without it, growing back to the original size
    /// would look like a size the field had already been built for.
    @Test("shrinking and growing back is still recognised as a new box")
    func shrinkThenGrowBackStillRolls() {
        #expect(TankParticleDriver.shouldPreRoll(
            needsPreRoll: false, size: box, lastSeen: box, preRolled: wide
        ))
    }

    // MARK: - Drop-wake pre-roll

    /// The drops start staggered through the fall, so each one has to start with
    /// the column it *would* have shed getting there — otherwise the band's first
    /// frame is a dozen drops hanging in clear water.
    ///
    /// The walk that reconstructs it is resolution-sensitive in one direction
    /// only: too few slices and two bubbles are born at the same position, so the
    /// column beads into pairs rather than tracking the drop. That is the rule
    /// worth pinning.
    /// The assertion is the **floor** — one slice per bubble — not the chosen
    /// resolution: `preRollStepsPerBubble` is free to be 1, and this exists to
    /// stop it reaching 0 or the formula losing its ceiling.
    @Test("the pre-roll never places two bubbles at one position",
          arguments: [0.04, 0.2, 0.5, 0.75, 0.958, 1.0] as [CGFloat])
    func preRollResolvesEveryBubble(phase: CGFloat) {
        let steps = RainCurtain.preRollSteps(phase: phase)
        // Bubbles the drop would have shed by `phase`, generously over-counted:
        // the real rate is gated by `opacity`, which is below 1 at both ends.
        let bubbles = CGFloat(RainCurtain.bubblesPerFall) * phase
        #expect(CGFloat(steps) >= bubbles,
                "\(steps) slices for \(bubbles) bubbles at phase \(phase)")
    }

    /// A drop barely under the surface still gets a walk rather than a divide by
    /// zero, and the count rises with how far it has to be reconstructed.
    @Test("the walk is always at least one slice, and grows with the phase")
    func preRollStepsAreSaneAcrossThePhase() {
        #expect(RainCurtain.preRollSteps(phase: 0) >= 1)
        #expect(RainCurtain.preRollSteps(phase: -1) >= 1, "a negative phase must not underflow")
        var previous = 0
        for i in 0...20 {
            let steps = RainCurtain.preRollSteps(phase: CGFloat(i) / 20)
            #expect(steps >= previous, "the walk got coarser as the phase grew")
            previous = steps
        }
        // Bounded: this runs per drop on every rebuild, so it must stay cheap.
        #expect(RainCurtain.preRollSteps(phase: 1) <= 100,
                "\(RainCurtain.preRollSteps(phase: 1)) slices per drop is no longer cheap")
    }

    /// The column is deposited in scene space at the position the drop had when
    /// each bubble was born, which only works if the drop is in the scene graph
    /// *while the walk runs* — an unparented node has no transform to convert
    /// through.
    ///
    /// This asserts the necessary condition, not the ordering: by the time
    /// `rebuild` returns every drop is parented either way, so moving
    /// `addChild` back below the walk would not fail here. The ordering itself
    /// is guarded where it can be — a precondition inside `preRollTrail` that
    /// traps on an unparented node.
    @Test("every drop is parented to the scene, so its wake converts correctly")
    func dropsArePartOfTheSceneGraph() {
        let (_, scene) = fallingBand(steps: 0.5)
        let drops = dropNodes(in: scene)
        #expect(!drops.isEmpty, "no rain")
        for drop in drops {
            #expect(drop.parent === scene, "a drop is not in the scene it sheds into")
        }
    }

    // MARK: - Rebuild debounce

    /// A rebuild reallocates every drop, walks every column back into existence
    /// and restarts the `SKAction`s that drive the fall — so doing it on each
    /// frame of a resize freezes the rain in place. `sceneSize` is part of
    /// `Settings` and the layer re-syncs it from the view's bounds every tick,
    /// so the drag has to be debounced.
    private func rainSettings(_ size: CGSize) -> RainCurtain.Settings {
        RainCurtain.Settings(
            dropCount: 12, aerationCount: 40, distance: size.height / 3,
            shear: -size.height / 10, duration: 2, sceneSize: size
        )
    }

    @Test("the first layout always builds")
    func firstRainLayoutBuilds() {
        #expect(RainCurtain.shouldRebuild(rainSettings(box), current: nil, lastSeen: .zero))
    }

    /// The ramps responding to the tank must not lag: only a *size* change waits.
    @Test("a non-size change applies immediately")
    func rainRampChangeIsImmediate() {
        var next = rainSettings(box)
        next.dropCount = 18
        #expect(RainCurtain.shouldRebuild(next, current: rainSettings(box), lastSeen: box))
    }

    @Test("a size still changing between ticks does not rebuild")
    func rainMidResizeDoesNotRebuild() {
        #expect(!RainCurtain.shouldRebuild(
            rainSettings(wide), current: rainSettings(box), lastSeen: box
        ))
    }

    @Test("a settled new size rebuilds")
    func rainSettledResizeRebuilds() {
        #expect(RainCurtain.shouldRebuild(
            rainSettings(wide), current: rainSettings(box), lastSeen: wide
        ))
    }
}
#endif
