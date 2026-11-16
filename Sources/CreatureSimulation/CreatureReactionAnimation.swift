#if canImport(SpriteKit)
import SharedUI
import SpriteKit
import UIKit

/// The SpriteKit side of a `Reaction`: the action a creature node runs for it, and the
/// plume the double-tap reaction releases.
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

    enum Plume: Equatable {
        case bubbles(TankScene.FartVent)
        case ink

        init(speciesID: String?, vent: TankScene.FartVent) {
            self = speciesID == "giant-squid" ? .ink : .bubbles(vent)
        }
    }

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
        case .wiggle, .welcome:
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
            // The position-only recoil composes with the per-frame swim reassignment.
            let recoil = fartRecoil(vent: vent)
            return .sequence([
                .moveBy(x: recoil.dx * movementScale, y: recoil.dy * movementScale, duration: 0.10),
                .moveBy(x: -recoil.dx * movementScale, y: -recoil.dy * movementScale, duration: 0.60),
            ])
        }
    }

    /// Releases reaction particles into the surrounding water.
    static func releasePlume(
        for reaction: Reaction,
        from creature: SKSpriteNode,
        vent: TankScene.FartVent,
        speciesID: String?,
        in parent: SKNode,
        scale: CGFloat = 1
    ) {
        switch reaction {
        case .fart:
            releaseBurst(Plume(speciesID: speciesID, vent: vent), from: creature, in: parent, scale: scale)
        case .welcome:
            let bubbles = ParticleEmitterFactory.make(kind: .bubbles)
            bubbles.position = CGPoint(
                x: creature.position.x + creature.size.width * 0.28,
                y: creature.position.y + creature.size.height * 0.24
            )
            bubbles.zPosition = creature.zPosition + 1
            bubbles.particlePositionRange = CGVector(dx: 18, dy: 8)
            bubbles.numParticlesToEmit = 6
            bubbles.particleBirthRate = 20
            bubbles.particleLifetime = 1.3
            bubbles.particleLifetimeRange = 0.25
            bubbles.particleScale = 1.4
            parent.addChild(bubbles)
            retireEmitter(bubbles)
        default:
            break
        }
    }

    @discardableResult
    static func releaseBurst(
        _ plume: Plume,
        from creature: SKSpriteNode,
        in parent: SKNode,
        scale: CGFloat = 1
    ) -> SKEmitterNode {
        let burst = switch plume {
        case .ink: makeInkBurst()
        case .bubbles(let vent): makeFartBurst(vent: vent)
        }
        positionEmitter(burst, beside: creature, in: parent, plume: plume)
        scalePlume(burst, by: scale)
        parent.addChild(burst)
        retireEmitter(burst)
        return burst
    }

    static func makePlumeStream(for plume: Plume) -> SKEmitterNode {
        switch plume {
        case .ink:
            return makeInkStream()
        case .bubbles(let vent):
            let stream = makeFartBurst(vent: vent)
            stream.numParticlesToEmit = 0
            stream.particleBirthRate = 20
            return stream
        }
    }

    static func positionEmitter(
        _ emitter: SKEmitterNode,
        beside creature: SKSpriteNode,
        in parent: SKNode,
        plume: Plume
    ) {
        switch plume {
        case .ink:
            let siphon = CGPoint(x: creature.size.width * 0.05, y: creature.size.height * 0.03)
            emitter.position = creature.convert(siphon, to: parent)
            emitter.emissionAngle = .pi * 1.18 + creature.zRotation
            emitter.zPosition = creature.zPosition - 1
        case .bubbles(let vent):
            positionBubbleEmitter(emitter, beside: creature, vent: vent)
        }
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

    /// Lets the particles in the water finish drifting before removing the emitter.
    static func retireEmitter(_ emitter: SKEmitterNode) {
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
    private static func makeFartBurst(vent: TankScene.FartVent) -> SKEmitterNode {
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
        return e
    }

    private static func makeInkBurst() -> SKEmitterNode {
        let burst = makeInkStream()
        // Pack the denser cloud into the original 0.24-second release.
        burst.numParticlesToEmit = 48
        burst.particleBirthRate = 200
        return burst
    }

    private static func makeInkStream() -> SKEmitterNode {
        let stream = SKEmitterNode()
        stream.particleTexture = inkTexture
        stream.particleColorBlendFactor = 0
        stream.particleBlendMode = .alpha
        stream.numParticlesToEmit = 0
        stream.particleBirthRate = 58
        stream.particleLifetime = 1.6
        stream.particleLifetimeRange = 0.5
        stream.particlePositionRange = CGVector(dx: 6, dy: 6)
        // Triple the travel speed and its range to lengthen the cloud within the same fade.
        stream.particleSpeed = 135
        stream.particleSpeedRange = 126
        stream.emissionAngleRange = .pi / 3
        stream.particleRotationRange = 2 * .pi
        stream.particleScale = 0.48
        stream.particleScaleRange = 0.25
        stream.particleScaleSpeed = 0.56
        stream.particleAlphaSequence = SKKeyframeSequence(
            keyframeValues: [0.75, 0.9, 0.48, 0.0],
            times: [0, 0.12, 0.55, 1]
        )
        return stream
    }

    /// Soft, off-centre pigment lets the expanding particles overlap into one cloud.
    private static let inkTexture: SKTexture = {
        let size = CGSize(width: 56, height: 56)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let colors = [
                UIColor(red: 0.06, green: 0.025, blue: 0.10, alpha: 1).cgColor,
                UIColor(red: 0.13, green: 0.07, blue: 0.20, alpha: 0.82).cgColor,
                UIColor(red: 0.13, green: 0.07, blue: 0.20, alpha: 0).cgColor,
            ] as CFArray
            guard let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0, 0.48, 1]
            ) else { return }
            context.cgContext.drawRadialGradient(
                gradient,
                startCenter: CGPoint(x: center.x - 5, y: center.y + 3), startRadius: 0,
                endCenter: center, endRadius: size.width / 2,
                options: []
            )
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    /// Fits the plume to compact surfaces while preserving its timing and direction.
    private static func scalePlume(_ emitter: SKEmitterNode, by scale: CGFloat) {
        emitter.particlePositionRange = CGVector(
            dx: emitter.particlePositionRange.dx * scale,
            dy: emitter.particlePositionRange.dy * scale
        )
        emitter.particleScale *= scale
        emitter.particleScaleRange *= scale
        emitter.particleScaleSpeed *= scale
        emitter.particleSpeed *= scale
        emitter.particleSpeedRange *= scale
        emitter.xAcceleration *= scale
        emitter.yAcceleration *= scale
    }
}
#endif
