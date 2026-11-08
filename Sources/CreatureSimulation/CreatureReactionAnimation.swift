#if canImport(SpriteKit)
import SharedUI
import SpriteKit

/// The SpriteKit side of a `Reaction`: the action a creature node runs for it, and the
/// bubble plume the double-tap `fart` releases.
///
/// Lifted out of `TankScene` so the tank, showcases and button creatures play the same
/// animations from one definition. A creature that reacted one way in the tank and
/// another on a showcase would be two creatures, and the two copies would drift the
/// first time either was tuned.
///
/// Every action is net-zero: it returns the creature to the transform it started from,
/// which is what lets the caller hand control back to the swim once `reaction.duration`
/// has elapsed. That duration is each action's length plus a margin, and
/// `CreatureReactionAnimationTests` holds the margin.
@MainActor
enum CreatureReactionAnimation {

    /// The key a reaction's action runs under on the creature node, so a new reaction
    /// or an elapsed one can remove it by name.
    static let actionKey = "reaction"

    /// The action the creature node runs for `reaction`.
    ///
    /// `vent` is read only by `.fart`, whose recoil shoves the creature away from
    /// wherever its plume leaves.
    /// `movementScale` changes travel only; timing, rotation and squash keep their character.
    /// The tank and showcases keep the default, while a button uses a smaller travel distance.
    static func action(
        for reaction: Reaction,
        vent: TankScene.FartVent,
        movementScale: CGFloat = 1
    ) -> SKAction {
        switch reaction {
        case .leap:
            // Modest vertical breach in a 0.6s window (up quick, ease
            // back). Renders at full amplitude now that reactions freeze
            // swim, so 40pt reads cleanly without clipping the card.
            return .sequence([
                .moveBy(x: 0, y: 40 * movementScale, duration: 0.18),
                .moveBy(x: 0, y: -40 * movementScale, duration: 0.42),
            ])
        case .dart:
            return .sequence([
                .moveBy(x: 80 * movementScale, y: 0, duration: 0.12),
                .moveBy(x: -80 * movementScale, y: 0, duration: 0.28),
            ])
        case .flip:
            // 360° in-place barrel roll + a small hop - a somersault.
            // Universal (every creature). The spin is centered on the node
            // anchor so it doesn't translate; the ±22pt hop is the only
            // displacement. (Corner sweep can clip the card for larger
            // sprites near an edge - accepted tradeoff.)
            return .group([
                .rotate(byAngle: 2 * .pi, duration: 0.5),
                .sequence([
                    .moveBy(x: 0, y: 22 * movementScale, duration: 0.2),
                    .moveBy(x: 0, y: -22 * movementScale, duration: 0.3),
                ]),
            ])
        case .wiggle:
            // Rapid damped left-right rotation shimmy (net zero).
            return .sequence([
                .rotate(byAngle: 0.22, duration: 0.07),
                .rotate(byAngle: -0.44, duration: 0.12),
                .rotate(byAngle: 0.44, duration: 0.12),
                .rotate(byAngle: -0.22, duration: 0.07),
            ])
        case .boop:
            // Anisotropic squash then rebound to the resting size.
            return .sequence([
                .scaleX(by: 1.18, y: 0.84, duration: 0.10),
                .scaleX(by: 1.0 / 1.18, y: 1.0 / 0.84, duration: 0.30),
            ])
        case .startleRecoil:
            // Dash away from the touch, a beat, then drift back.
            return .sequence([
                .moveBy(x: -70 * movementScale, y: 16 * movementScale, duration: 0.10),
                .wait(forDuration: 0.06),
                .moveBy(x: 70 * movementScale, y: -16 * movementScale, duration: 0.50),
            ])
        case .curiousTilt:
            // Tilt over, hold a curious beat, then right itself.
            return .sequence([
                .rotate(byAngle: -0.32, duration: 0.18),
                .wait(forDuration: 0.50),
                .rotate(byAngle: 0.32, duration: 0.22),
            ])
        case .bob:
            // Two gentle up-down bobs with a slight tilt (net zero).
            return .repeat(
                .sequence([
                    .group([
                        .moveBy(x: 0, y: 12 * movementScale, duration: 0.22),
                        .rotate(byAngle: 0.05, duration: 0.22),
                    ]),
                    .group([
                        .moveBy(x: 0, y: -12 * movementScale, duration: 0.22),
                        .rotate(byAngle: -0.05, duration: 0.22),
                    ]),
                ]),
                count: 2
            )
        case .loop:
            // A small circular loop returning to the start. The path is a
            // circle whose start/end point is the node's position (so
            // `asOffset` doesn't jump): centered at (0, r), swept a full
            // 2π from the bottom point.
            let r: CGFloat = 30 * movementScale
            let loopPath = CGMutablePath()
            loopPath.addArc(
                center: CGPoint(x: 0, y: r),
                radius: r,
                startAngle: -.pi / 2,
                endAngle: 1.5 * .pi,
                clockwise: false
            )
            return .follow(
                loopPath,
                asOffset: true,
                orientToPath: false,
                duration: 0.6
            )
        case .fart:
            // The recoil is position-only (like leap/dart) so it composes with
            // the per-frame swim reassignment the same proven way. The plume
            // itself is not a creature action - see `releaseFartBurst`.
            let recoil = fartRecoil(vent: vent)
            return .sequence([
                .moveBy(x: recoil.dx * movementScale, y: recoil.dy * movementScale, duration: 0.10),
                .moveBy(x: -recoil.dx * movementScale, y: -recoil.dy * movementScale, duration: 0.60),
            ])
        }
    }

    /// Releases the double-tap plume beside `creature`, as a child of `parent`, and
    /// schedules its removal once its last bubble has faded.
    ///
    /// A one-shot bubble puff from the creature's rear, added imperatively as a scene
    /// child (like the stage-transition burst - not a creature action), so it stays
    /// where it was released while the creature recoils away from it. Callers release
    /// it exactly once per double tap.
    ///
    /// Origin is pushed just past the sprite's edge on whichever side the rear is (see
    /// `FartVent`) so the puff clears the body and reads as a distinct trail rather
    /// than bubbles rising through the artwork.
    ///
    /// No SFX here: the tank plays the fart cue from its reducer's
    /// `simulation.activeReaction` onChange hook via SoundEffectService, keeping the
    /// scene free of audio / AppDependencies.
    static func releaseFartBurst(
        from creature: SKSpriteNode,
        vent: TankScene.FartVent,
        in parent: SKNode,
        scale: CGFloat = 1
    ) {
        let burst = makeFartBurst(vent: vent, scale: scale)
        positionBubbleEmitter(burst, beside: creature, vent: vent)
        parent.addChild(burst)
        retireBubbleEmitter(burst)
    }

    static func makeBubbleStream(vent: TankScene.FartVent) -> SKEmitterNode {
        let stream = makeFartBurst(vent: vent, scale: 1)
        stream.numParticlesToEmit = 0
        stream.particleBirthRate = 20
        return stream
    }

    static func positionBubbleEmitter(_ emitter: SKEmitterNode, beside creature: SKSpriteNode, vent: TankScene.FartVent) {
        let extent = creature.size
        let origin: CGPoint
        switch vent {
        case .rear:
            origin = CGPoint(x: -extent.width * 0.60, y: -extent.height * 0.15)
        case .above:
            origin = CGPoint(x: 0, y: extent.height * 0.60)
        case .below:
            origin = CGPoint(x: 0, y: -extent.height * 0.60)
        }
        emitter.position = CGPoint(
            x: creature.position.x + origin.x,
            y: creature.position.y + origin.y
        )
        emitter.zPosition = creature.zPosition - 1
    }

    /// Lets the bubbles already in the water finish drifting before removing the emitter.
    static func retireBubbleEmitter(_ emitter: SKEmitterNode) {
        let life = Double(emitter.particleLifetime + emitter.particleLifetimeRange) + 0.3
        emitter.run(.sequence([.wait(forDuration: life), .removeFromParent()]))
    }

    /// The shove the creature takes as the gas expels: opposite to where the plume
    /// leaves.
    private static func fartRecoil(vent: TankScene.FartVent) -> CGVector {
        switch vent {
        case .rear:  return CGVector(dx: 16, dy: 0)
        case .above: return CGVector(dx: 0, dy: -16)
        case .below: return CGVector(dx: 0, dy: 16)
        }
    }

    /// One-shot bubble plume for the double-tap "fart", travelling away from
    /// whichever side of the sprite the creature's rear is on (`vent`). All
    /// overrides are scoped here only - the journey ambient stream and the
    /// stage-transition burst keep the shared `configureBubbles` defaults.
    /// Bubbles are deliberately **big and chunky** with a wide size range for
    /// comedic variety. The 16 particles release over ~0.5s from a wide spawn
    /// box (not an instantaneous pop) and fan out as they travel, so the plume
    /// disperses instead of clumping into one blob.
    private static func makeFartBurst(vent: TankScene.FartVent, scale: CGFloat) -> SKEmitterNode {
        let e = ParticleEmitterFactory.make(kind: .bubbles)
        // Wide spawn box + low birth rate so the 16 particles emit over
        // ~0.5s and scatter along the rise rather than overlapping into a
        // single clump (numParticlesToEmit / particleBirthRate ≈ 0.5s).
        e.particlePositionRange = CGVector(dx: 56, dy: 46)
        e.numParticlesToEmit = 16
        e.particleBirthRate = 30
        e.particleScale = 2.2        // ~4.4x the default 0.5 bubble.
        e.particleScaleRange = 0.9   // big → very big.
        // Faster + a wider emission cone than the shared bubble defaults
        // so the plume spreads out instead of travelling as one mass.
        e.particleSpeed = 46
        e.particleSpeedRange = 26
        e.emissionAngleRange = .pi / 4
        switch vent {
        case .rear:
            // Bias up-and-left: π/2 is straight up, π is straight left;
            // ~2.25 rad (~129°) leans the puff leftward while still rising,
            // and the negative xAcceleration keeps it drifting left over the
            // particle lifetime (yAcceleration from configureBubbles still
            // floats them up).
            e.emissionAngle = 2.25
            e.xAcceleration = -22
        case .above:
            // Straight up, out of the top of the frame. No lateral bias: a
            // creature drawn from above has no near flank for the plume to
            // trail away toward, so a sideways drift would only read as wind.
            e.emissionAngle = .pi / 2
        case .below:
            // Straight down, out of the bottom of the frame. `configureBubbles`'
            // gentle +8 `yAcceleration` is deliberately left in place: the puff
            // sinks clear of the body and then slows as buoyancy catches it,
            // which is what expelled gas actually does. It is far too small to
            // reverse the plume inside a particle's life - the descent is ~120pt
            // over the 4s lifetime - so the puff still plainly goes down.
            e.emissionAngle = -.pi / 2
        }
        // Scale the plume's space for compact surfaces, preserving its timing and direction.
        e.particlePositionRange = CGVector(
            dx: e.particlePositionRange.dx * scale,
            dy: e.particlePositionRange.dy * scale
        )
        e.particleScale *= scale
        e.particleScaleRange *= scale
        e.particleScaleSpeed *= scale
        e.particleSpeed *= scale
        e.particleSpeedRange *= scale
        e.xAcceleration *= scale
        e.yAcceleration *= scale
        return e
    }
}
#endif
