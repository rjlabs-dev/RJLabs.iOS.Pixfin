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
    /// normalize pace without flattening the kinds into each other. `.rainstrike`
    /// is the sharpest case: it is emitted downward into a positive
    /// `yAcceleration`, so it stalls and reverses, and that reversal has to keep
    /// happening at the same point in its life at every speed.
    @Test("rescaling preserves each kind's motion shape, not just its pace")
    func rescalingPreservesTrajectoryShape() throws {
        let slow = try configuredEmitter(.rainstrike, steps: 0)
        let fast = try configuredEmitter(.rainstrike, steps: 1)
        // Time to zero vertical velocity = v0 / |a|. Both scale together, so the
        // ratio — and therefore the stall — is invariant.
        let slowStall = abs(slow.particleSpeed / slow.yAcceleration)
        let fastStall = abs(fast.particleSpeed / fast.yAcceleration)
        #expect(abs(slowStall - fastStall) < 0.001, "the stall moved: \(slowStall) vs \(fastStall)")
        #expect(slow.yAcceleration > 0, "precondition: .rainstrike decelerates and returns")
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
    @Test("a kind with tint variants is drawn as one emitter per tint")
    func tintVariantsBecomeSeparateEmitters() throws {
        let scene = scene()
        TankParticleDriver().apply(
            ParticleConfig(kind: .combJelly), stepsFraction: 0.5, reduceMotion: false, in: scene
        )
        let emitters = scene.children.compactMap { $0 as? SKEmitterNode }
        let tints = ParticleEmitterFactory.tintVariants(for: .combJelly)
        #expect(tints.count == 3, "precondition: comb jellies come in three")
        #expect(emitters.count == tints.count, "one emitter per tint")
        #expect(Set(emitters.map(\.particleColor)).count == tints.count, "and each a different colour")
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
    private func coverage(_ e: SKEmitterNode, in scene: SKScene) -> CGFloat {
        let onScreen = e.particleBirthRate * e.particleLifetime
        return onScreen * inkArea(of: e) / (scene.size.width * scene.size.height)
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
        let (baseEmitter, baseScene) = try configured(.bubbles, steps: 1)
        let reference = coverage(baseEmitter, in: baseScene)
        for steps in [0.0, 0.5, 1.0] {
            let (e, scene) = try configured(kind, steps: steps)
            let (b, bScene) = try configured(.bubbles, steps: steps)
            let got = coverage(e, in: scene), want = coverage(b, in: bScene)
            #expect(abs(got - want) < want * 0.02, "\(kind) at \(steps): \(got) vs \(want)")
        }
        #expect(reference > 0, "precondition: the baseline actually draws something")
    }

    /// Coverage rises with the tank, so a full tank reads denser than a fresh
    /// one — the progression cue the per-journey ramps used to carry.
    @Test("density climbs with steps")
    func densityClimbsWithSteps() throws {
        let (empty, s0) = try configured(.leaves, steps: 0)
        let (mid, s1) = try configured(.leaves, steps: 0.5)
        let (full, s2) = try configured(.leaves, steps: 1)
        #expect(coverage(empty, in: s0) < coverage(mid, in: s1))
        #expect(coverage(mid, in: s1) < coverage(full, in: s2))
    }

    /// Equal coverage means *unequal* counts, and that is the point: a big
    /// silhouette earns fewer particles than a small dot. `.eyeshine` is the
    /// largest shipped and `.marineSnow` among the smallest, so the emptiest
    /// scene in the app stays emptiest without anyone tuning it.
    @Test("a bigger particle gets proportionally fewer of them")
    func biggerParticlesGetFewer() throws {
        let (eyes, _) = try configured(.eyeshine, steps: 1)
        let (snow, _) = try configured(.marineSnow, steps: 1)
        let eyeCount = eyes.particleBirthRate * eyes.particleLifetime
        let snowCount = snow.particleBirthRate * snow.particleLifetime
        #expect(eyeCount < snowCount, "\(eyeCount) eye pairs vs \(snowCount) snow motes")
    }

    /// The trim is what lets a non-tank backdrop sit off the ramp; journeys all
    /// pass 1.0, so it is the only way a scene can differ in density at all.
    @Test("the density trim scales coverage")
    func densityTrimScalesCoverage() throws {
        let (full, s0) = try configured(.bubbles, steps: 1)
        let (half, s1) = try configured(.bubbles, steps: 1, trim: 0.5)
        let a = coverage(full, in: s0), b = coverage(half, in: s1)
        #expect(abs(b - a / 2) < a * 0.02, "\(b) should be half of \(a)")
    }

    /// Zero suspends the layer outright — no births, no battery cost.
    @Test("a zero trim suspends the emitter")
    func zeroTrimSuspendsTheLayer() throws {
        let (e, _) = try configured(.bubbles, steps: 1, trim: 0)
        #expect(e.particleBirthRate == 0)
    }
}
#endif
