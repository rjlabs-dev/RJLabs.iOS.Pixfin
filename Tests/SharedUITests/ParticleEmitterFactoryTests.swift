#if os(iOS)
import Models
import SpriteKit
import Testing

@testable import SharedUI

/// Guards on the emitter factory.
///
/// Particles are excluded from snapshots (the `pixfinTankParticlesEnabled`
/// seam), so nothing else in the suite looks at them at all — a kind can be
/// mistuned, mis-textured, or silently identical to another and no test
/// notices. These pin the properties that carry *meaning* rather than taste:
/// direction, blend, and whether a kind holds its depth.
@MainActor
struct ParticleEmitterFactoryTests {

    /// **Never compare an emitter property to an irrational constant exactly.**
    /// `SKEmitterNode` stores these as 32-bit floats, so a value assigned as
    /// `Double.pi` (3.141592653589793) reads back as 3.1415927410125732 — off by
    /// ~9e-8, which is enough for `==` to fail. Whole and half values (0, ±3,
    /// 0.5) survive the round trip exactly; almost nothing else does.
    private func isClose(_ value: CGFloat, _ expected: CGFloat, tolerance: CGFloat = 1e-5) -> Bool {
        abs(value - expected) < tolerance
    }

    /// Every declared kind must produce a configured emitter. The `switch` in
    /// `make(kind:)` is exhaustive so a new case can't be forgotten, but it
    /// could still be wired to a no-op branch.
    @Test("every ParticleKind produces an emitter with a texture and a lifetime")
    func everyKindIsConfigured() {
        for kind in ParticleKind.allCases {
            let emitter = ParticleEmitterFactory.make(kind: kind)
            #expect(emitter.particleTexture != nil, "\(kind) has no texture")
            #expect(emitter.particleLifetime > 0, "\(kind) has zero lifetime")
            #expect(emitter.particleScale > 0, "\(kind) has zero scale")
        }
    }

    // MARK: - Baitfish

    /// The tail-beat. `particleAction` is what separates this kind from every
    /// other one — without it the school is a drift of static silhouettes,
    /// which is the whole thing it exists not to be.
    @Test("baitfish carry a looping tail-beat action")
    func baitfishAnimate() {
        let emitter = ParticleEmitterFactory.make(kind: .baitfish)
        #expect(emitter.particleAction != nil, "baitfish should run a per-particle action")
        // No other kind animates; if one starts, it should be a deliberate choice.
        for kind in ParticleKind.allCases where kind != .baitfish {
            #expect(
                ParticleEmitterFactory.make(kind: kind).particleAction == nil,
                "\(kind) unexpectedly animates"
            )
        }
    }

    /// **Heading is baked into the texture**, because `SKEmitterNode` never
    /// orients a particle to its velocity. The silhouette faces left, so both
    /// the emission angle and the kind's own drift must also be leftward — and
    /// the driver's steps-parallax current is negative, so it reinforces rather
    /// than reverses them. Flip any one of the three and the school swims
    /// backwards.
    @Test("baitfish swim leftward, matching the texture's facing and the parallax current")
    func baitfishFaceTheirDirectionOfTravel() {
        let emitter = ParticleEmitterFactory.make(kind: .baitfish)
        #expect(isClose(emitter.emissionAngle, .pi), "emission should be leftward")
        #expect(emitter.xAcceleration < 0, "their own drift should be leftward too")
        #expect(emitter.emissionAngleRange < .pi / 6, "a school holds a heading")
    }

    /// Fish hold their depth. Any vertical acceleration makes the school read as
    /// sinking litter rather than as swimming animals, which is the single
    /// easiest way to ruin this kind.
    @Test("baitfish neither rise nor sink")
    func baitfishHoldDepth() {
        #expect(ParticleEmitterFactory.make(kind: .baitfish).yAcceleration == 0)
    }

    /// Faint and small on purpose: the layer sits *behind* the tank's own
    /// creature. A bright or large school competes with the thing the screen is
    /// actually about.
    @Test("baitfish stay faint and small enough to read as distance")
    func baitfishRecede() {
        let emitter = ParticleEmitterFactory.make(kind: .baitfish)
        #expect(emitter.particleAlpha <= 0.6, "too opaque to read as distant")
        #expect(emitter.particleScale <= 0.35, "too large to sit behind the creature")
        #expect(emitter.particleBlendMode == .alpha, "fish are opaque, not glows")
    }

    // MARK: - Direction invariants across the catalog

    /// The kinds that carry their own sideways drift. This is the list the
    /// driver has to *compose* the parallax current onto rather than overwrite —
    /// it assigned outright for a long time, which silently zeroed all of them
    /// on day one. If a kind is added here, check `TankParticleDriver`.
    @Test("kinds with intrinsic horizontal drift actually declare it")
    func intrinsicDriftIsDeclared() {
        for kind in [ParticleKind.petals, .leaves, .snow, .rust, .baitfish] {
            #expect(
                ParticleEmitterFactory.make(kind: kind).xAcceleration != 0,
                "\(kind) should declare its own horizontal drift"
            )
        }
    }

    /// `.whitewater` falls and `.fireflies` rise — the two kinds whose vertical
    /// direction is load-bearing rather than decorative. Whitewater falling is
    /// what makes dragon-gate's carp read as climbing against it; fireflies
    /// rising is the only upward layer in the app.
    @Test("whitewater falls and fireflies rise")
    func verticalDirectionsThatCarryMeaning() {
        #expect(ParticleEmitterFactory.make(kind: .whitewater).yAcceleration < 0)
        #expect(ParticleEmitterFactory.make(kind: .fireflies).yAcceleration > 0)
    }

    /// The crest inverts the climb. `dragon-gate` spends four keyframes dropping
    /// whitewater past a carp swimming up against it, then switches to cloud
    /// bands that **rise** — the medium stops resisting and starts carrying,
    /// which is the transformation stated in motion rather than in copy. Make
    /// `.clouds` fall and the myth reads backwards.
    @Test("cloud bands rise where the whitewater below them falls")
    func cloudsInvertTheClimb() {
        let clouds = ParticleEmitterFactory.make(kind: .clouds)
        let water = ParticleEmitterFactory.make(kind: .whitewater)
        #expect(clouds.yAcceleration > 0, "the crest lifts")
        #expect(water.yAcceleration < 0, "the climb falls past you")
        #expect(clouds.particleScale > water.particleScale, "cloud bands are the largest kind")
    }

    /// `.snow` is not a retint of `.marineSnow`: it is wind-driven weather, so
    /// it spreads wider and is carried sideways, where marine snow is a
    /// near-vertical column of detritus sinking through still deep water.
    @Test("snow is wind-driven where marine snow is a still column")
    func snowIsNotMarineSnow() {
        let snow = ParticleEmitterFactory.make(kind: .snow)
        let marine = ParticleEmitterFactory.make(kind: .marineSnow)
        #expect(snow.emissionAngleRange > marine.emissionAngleRange, "snow spreads wider")
        #expect(snow.xAcceleration != 0, "snow is blown sideways")
        #expect(marine.xAcceleration == 0, "marine snow sinks straight")
    }

    // MARK: - Shaped kinds must not fall back to the shared dot

    /// The theme's whole complaint was "everything is a dot". Each of these
    /// kinds exists because a disc could not carry what the scene needed, so a
    /// kind quietly reverting to the default circle texture is the specific
    /// regression worth catching — and it is invisible, because the emitter
    /// still works perfectly with the wrong sprite.
    @Test("every shaped kind overrides the default dot texture")
    func shapedKindsCarryTheirOwnTexture() {
        let dot = ParticleEmitterFactory.make(kind: .bubbles).particleTexture
        for kind in [ParticleKind.petals, .leaves, .snow, .whitewater, .baitfish, .clouds] {
            let texture = ParticleEmitterFactory.make(kind: kind).particleTexture
            #expect(texture !== dot, "\(kind) fell back to the shared dot")
        }
    }

    // MARK: - Petal rafts

    /// 花筏 is a raft **on** the water, not 花吹雪, the blizzard falling through
    /// the air — a different word for a different phenomenon. The journey is
    /// named for the raft, so the particle has to drift rather than fall. The
    /// first cut dropped single petals and quietly depicted the wrong thing.
    @Test("petals raft sideways rather than falling")
    func petalsRaftRatherThanFall() {
        let petals = ParticleEmitterFactory.make(kind: .petals)
        #expect(isClose(petals.emissionAngle, .pi), "rafts drift sideways, with the current")
        #expect(petals.yAcceleration > -2, "a raft floats; it barely sinks")
        // Contrast: leaves are the falling kind and should stay that way.
        #expect(ParticleEmitterFactory.make(kind: .leaves).yAcceleration < -4)
    }

    // MARK: - Tomoe

    /// A tomoe reads at any rotation — unlike a streak, which has to point the
    /// way it travels — so it is free to spin, and the spin is what makes the
    /// layer read as churn rather than as rain. It still has to *fall*, which
    /// is what keeps dragon-gate's carp reading as climbing against it.
    @Test("whitewater swirls spin freely while still falling")
    func whitewaterChurns() {
        let water = ParticleEmitterFactory.make(kind: .whitewater)
        #expect(water.particleRotationSpeed > 0, "a swirl must spin or it is a blob")
        #expect(water.particleRotationRange > .pi, "and start at any angle")
        #expect(water.yAcceleration < 0, "but still fall past the climbing carp")
    }
}
#endif
