#if canImport(SpriteKit)
import Models
import SharedUI
import SpriteKit
import UIKit

/// The SpriteKit side of a growth-stage advance: a theme-tinted glow ring and a
/// one-shot bubble burst around the creature, and the action that fades the old
/// stage's sprite out behind them, swaps in the next stage and fades it back in with
/// a small scale pop.
///
/// Lifted out of `TankScene`, as `CreatureReactionAnimation` was, so the tank and
/// `CreatureShowcaseScene` play one definition. Onboarding's meet page grows the
/// reader's companion on the showcase, and a stage-up that looked one way there and
/// another in the tank would teach the wrong reward: the point of showing it first is
/// that the reader recognises it days later, when their own creature grows.
///
/// **Two knobs, both for the showcase.** `timeScale` multiplies every beat, for a
/// surface that cannot wait the tank's second. Every caller plays it at 1 today:
/// onboarding's first page ran it at 0.45 while its betta's growth had about a second,
/// and played the tank's own pace once it had several. `ringEndScale` is how far the ring blooms: a tank's
/// scene is the whole screen, where the tank's 2.4 fits, and a showcase's is the room
/// around a picture, which `ringEndScale(radius:center:bounds:)` works out.
///
/// The creature's part animates alpha and scale only, never position, so a caller
/// is free to keep moving the creature while it plays - the tank glides it to a new
/// rest point at completion.
@MainActor
enum CreatureStageTransitionAnimation {

    /// The key the creature's part runs under, so a later advance replaces an earlier
    /// one rather than running beside it.
    static let actionKey = "stageTransition"

    /// How far the ring blooms in the tank, as a multiple of its starting radius.
    static let tankRingEndScale: CGFloat = 2.4

    static let ringLineWidth: CGFloat = 5
    static let ringGlowWidth: CGFloat = 14

    /// How far the ring's stroke and glow reach past its radius.
    static var ringOverhang: CGFloat { ringLineWidth / 2 + ringGlowWidth }

    /// The ring's starting radius around a creature drawn at `displaySize`: just clear
    /// of its longest edge.
    static func ringRadius(for displaySize: CGSize) -> CGFloat {
        max(displaySize.width, displaySize.height) * 0.55
    }

    /// Wall time of the creature's part at `timeScale`, which is what a caller holds
    /// the creature's swim for.
    static func duration(timeScale: Double) -> TimeInterval {
        StageTransition.Beat.total * timeScale
    }

    /// The furthest, up to `maximum`, a ring of `radius` centred at `center` can bloom
    /// and stay inside `bounds` with its glow.
    ///
    /// A `SpriteView` clips to its bounds, so a ring that met the edge would be cut off
    /// square while it is still bright. **Never below 1**: a ring too big to fit even
    /// before it blooms is clipped whatever this says, and shrinking it would read as
    /// the flourish collapsing rather than growing.
    static func ringEndScale(
        radius: CGFloat,
        center: CGPoint,
        bounds: CGRect,
        maximum: CGFloat = tankRingEndScale
    ) -> CGFloat {
        guard radius > 0, !bounds.isNull, !bounds.isEmpty else { return 1 }
        let room = min(
            center.x - bounds.minX,
            bounds.maxX - center.x,
            center.y - bounds.minY,
            bounds.maxY - center.y
        ) - ringOverhang
        return max(1, min(maximum, room / radius))
    }

    /// Plays the flourish on `node`, a child of `scene`, and returns the ring and the
    /// burst so a caller whose creature keeps moving can keep them on it.
    ///
    /// `swap` runs at the trough of the fade, where the old sprite is nearly gone: it
    /// is where the caller puts the next stage's texture and resting size. The pop
    /// that follows settles back to scale 1 - a flourish, never a stage size change.
    @discardableResult
    static func play(
        on node: SKSpriteNode,
        in scene: SKScene,
        ringRadius: CGFloat,
        tint: UIColor,
        timeScale: Double = 1,
        ringEndScale: CGFloat = tankRingEndScale,
        swap: SKAction
    ) -> (glow: SKShapeNode, burst: SKEmitterNode) {
        let center = node.position
        let beats = StageTransition.Beat.self

        // Beat 1 - soft glow ring (expands + fades) behind the creature.
        let glow = SKShapeNode(circleOfRadius: ringRadius)
        glow.position = center
        glow.zPosition = node.zPosition - 1
        glow.strokeColor = tint
        glow.lineWidth = ringLineWidth
        glow.glowWidth = ringGlowWidth
        glow.fillColor = .clear
        glow.blendMode = .add
        glow.alpha = 0
        scene.addChild(glow)
        glow.run(.sequence([
            .group([
                .sequence([
                    .fadeAlpha(to: 0.9, duration: 0.20 * timeScale),
                    .fadeOut(withDuration: 1.05 * timeScale),
                ]),
                .scale(to: ringEndScale, duration: 1.25 * timeScale),
            ]),
            .removeFromParent(),
        ]))

        // Beat 1 (cont.) - one-shot bubble burst rising past the creature. The
        // bubbles rise at their own pace whatever the time scale: they are water, not
        // part of the beat.
        let burst = bubbleBurst()
        burst.position = center
        burst.zPosition = node.zPosition - 1
        // Each bubble is handed to scene space as it is born, so the ones already
        // released keep rising through the water instead of being dragged along as
        // the emitter follows the creature.
        burst.targetNode = scene
        scene.addChild(burst)
        let burstLife = Double(burst.particleLifetime + burst.particleLifetimeRange) + 0.3
        burst.run(.sequence([.wait(forDuration: burstLife), .removeFromParent()]))

        // Beats 2 to 3 - the old sprite fades behind the glow; at the trough the next
        // stage swaps in and fades back with a brief pop that settles to the resting
        // scale. The lengths are `StageTransition.Beat`'s, because the tank's reducer
        // sizes its freeze window from the same numbers: held apart, the window was
        // half a second longer than the animation and every morph ended on a frozen
        // creature.
        node.removeAction(forKey: actionKey)
        node.run(.sequence([
            .fadeAlpha(to: 0.15, duration: beats.fadeOut * timeScale),
            swap,
            .group([
                .fadeAlpha(to: 1.0, duration: beats.fadeIn * timeScale),
                .sequence([
                    .scale(to: 1.10, duration: beats.popOut * timeScale),
                    .scale(to: 1.00, duration: beats.popBack * timeScale),
                ]),
            ]),
        ]), withKey: actionKey)

        return (glow, burst)
    }

    /// One-shot bubble emitter for the burst - the shared `.bubbles` configuration,
    /// with its spawn area tightened around the creature and a finite count emitted
    /// fast, rather than the continuous ambient stream the journey layer uses.
    static func bubbleBurst() -> SKEmitterNode {
        let emitter = ParticleEmitterFactory.make(kind: .bubbles)
        emitter.particlePositionRange = CGVector(dx: 70, dy: 70)
        emitter.numParticlesToEmit = 28
        emitter.particleBirthRate = 240
        return emitter
    }

    /// Theme-tinted glow colour for the ring: soft cyan (Freshwater), warm gold
    /// (Tropical Reef), cool indigo (Deep Sea), warm green-gold (Satoyama). Inline
    /// `UIColor` literals match the scene and particle layer's existing convention
    /// (see `SharedUI.ParticleEmitterFactory`) - the cartoon scene tints are
    /// mode-invariant and live outside the asset-catalog chrome layer.
    ///
    /// Satoyama's tint is a warm green-gold rather than the moss of its gradient:
    /// this ring is drawn *over* the scene, and a moss ring on moss-to-rose water
    /// would read as a smudge on four of its five journeys. Warm gold is the one hue
    /// that stays legible across all five, and it doubles as the colour the
    /// `dragon-gate` hue ramp lands on at the crest - so the completion flourish and
    /// the myth's payoff agree.
    static func tint(for theme: SpeciesTheme) -> UIColor {
        switch theme {
        case .freshwater:   return UIColor(red: 0.45, green: 0.85, blue: 0.95, alpha: 1)
        case .tropicalReef: return UIColor(red: 1.00, green: 0.82, blue: 0.35, alpha: 1)
        case .deepSea:      return UIColor(red: 0.58, green: 0.56, blue: 0.96, alpha: 1)
        case .satoyama:     return UIColor(red: 0.85, green: 0.90, blue: 0.45, alpha: 1)
        // Amber, for the same reason Satoyama's ring is gold: the ring is drawn
        // *over* the scene, and Amazon's water runs jungle green on two journeys,
        // indigo on one and violet on the last, so a ring in any of those hues
        // would smudge into at least one of them. Amber sits at least 90° from
        // all three. It is also the exact tint of the `.eyeshine` particle, so
        // the completion flourish and the theme's most distinctive layer agree -
        // Satoyama's ring makes the same bargain with dragon-gate's crest.
        case .amazon:       return UIColor(red: 1.00, green: 0.62, blue: 0.24, alpha: 1)
        }
    }
}
#endif
