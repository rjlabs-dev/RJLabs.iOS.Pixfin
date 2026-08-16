#if canImport(SpriteKit)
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
    func intrinsicDriftSurvivesAtZeroSteps() {
        let scene = scene()
        let driver = TankParticleDriver()
        let expected = ParticleEmitterFactory.make(kind: .snow).xAcceleration
        #expect(expected != 0, "precondition: .snow declares its own drift")

        driver.apply(
            ParticleConfig(kind: .snow, intensity: 0.5, speed: 1.0),
            stepsFraction: 0,
            reduceMotion: false,
            in: scene
        )

        #expect(emitter(in: scene)?.xAcceleration == expected)
    }

    /// The parallax current is *added to* the base, not substituted for it.
    @Test("the parallax current composes onto the kind's drift as steps build")
    func parallaxComposesOntoIntrinsicDrift() throws {
        let scene = scene()
        let driver = TankParticleDriver()
        let base = ParticleEmitterFactory.make(kind: .snow).xAcceleration

        driver.apply(
            ParticleConfig(kind: .snow, intensity: 0.5, speed: 1.0),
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
            ParticleConfig(kind: .bubbles, intensity: 0.5, speed: 1.0),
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
    func reduceMotionSuppressesOnlyTheTravelCurrent() {
        let scene = scene()
        let driver = TankParticleDriver()
        let base = ParticleEmitterFactory.make(kind: .snow).xAcceleration

        driver.apply(
            ParticleConfig(kind: .snow, intensity: 0.9, speed: 1.0),
            stepsFraction: 1,
            reduceMotion: true,
            in: scene
        )

        #expect(emitter(in: scene)?.xAcceleration == base, "only the parallax term should go")
    }

    @Test("Reduce Motion clamps density so a dense field can't read as optical flow")
    func reduceMotionClampsIntensity() {
        let plain = scene()
        let reduced = scene()
        let config = ParticleConfig(kind: .bubbles, intensity: 1.0, speed: 1.0)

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
    /// reading back the live value — otherwise a journey with `speed != 1.0`
    /// would compound toward zero (or blow up) one frame at a time.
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
}
#endif
