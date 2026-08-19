#if canImport(SpriteKit)
import CoreGraphics
import Foundation
import SharedUI
import SpriteKit

/// A curtain of raindrops falling into water, each leaving a wake of bubbles
/// that **stays where it was shed**.
///
/// This is the only particle layer in the app that is not an `SKEmitterNode`
/// field, and the reason is physical rather than decorative. A drop and its wake
/// move differently — the drop travels, the bubbles do not — and one sprite can
/// only have one motion. Every earlier cut of this rain drew both into a single
/// texture, so the whole column slid down with the drop and read as an object
/// being carried rather than as a track being left behind.
///
/// So each drop is a real node: a bulb sprite plus a bubble emitter whose
/// `targetNode` is the scene. **`targetNode` is what does the work** — particles
/// are handed to scene space at the moment of birth, so they stay put while the
/// node that emitted them travels on. That is the one SpriteKit facility that
/// expresses "leaves a trail", and it is only available to a node.
///
/// The price is a node and an emitter per visible drop, which is affordable only
/// because the count is small — coverage settles on roughly a dozen. The count
/// is still computed by the renderer's shared coverage rule rather than picked
/// here, so this layer sits under the same budget as every other one.
@MainActor
final class RainCurtain {

    /// Everything the curtain needs to lay itself out. Compared as a whole so a
    /// tick that changes nothing costs one equality check rather than a rebuild:
    /// the drops are driven by `SKAction`s, and rebuilding every frame would
    /// restart them every frame and freeze the rain in place.
    struct Settings: Equatable {
        var dropCount: Int
        /// How far a drop falls, in points.
        var distance: CGFloat
        /// How long that fall takes.
        var duration: TimeInterval
        var sceneSize: CGSize
    }

    /// Bubbles shed over one fall. Sets the emitter's birth rate against the
    /// fall's duration, so the column's *spacing* stays the same whether the
    /// rain is falling fast or slowly.
    static let bubblesPerFall = 34

    /// How much longer than the fall a bubble lives. **Greater than 1 on
    /// purpose**: the first bubble shed has to still be there when the drop
    /// reaches the bottom, or the column detaches from the surface — the exact
    /// artifact this whole layer exists to avoid. The surplus is what leaves a
    /// column briefly hanging after its drop has gone, which is also what real
    /// bubbles do.
    static let bubblePersistence: CGFloat = 1.6

    /// Mean alpha a bubble carries over its life, from the emitter's alpha
    /// sequence. Only used to price the column for the coverage budget.
    static let meanBubbleAlpha: CGFloat = 0.6

    /// How hard the water brakes a drop, as the exponent of an exponential decay.
    ///
    /// A drop entering water is drag-limited, not ballistic — it arrives fast and
    /// is stopped, rather than falling at a constant rate. Higher values brake
    /// harder and make the entry proportionally quicker; this lands the entry at
    /// roughly twice the mean pace and leaves the drop nearly stationary as it
    /// dies, which is the shape of the thing.
    static let entryDrag: CGFloat = 1.8

    /// Fraction of the fall after which the drop starts fading out, and the
    /// fraction over which it fades *in* at the surface.
    ///
    /// The fade-out deliberately covers more than half the fall: a drop does not
    /// stop and then vanish, it dissipates the whole way down. The fade-in is
    /// short — just enough that a drop is not simply switched on at the water
    /// line — and it is also what hides the reset, since a drop is already at
    /// zero alpha by the time it returns to the top.
    static let fadeStart: CGFloat = 0.45
    static let fadeIn: CGFloat = 0.06

    /// Opacity the drop peaks at.
    static let dropAlpha: CGFloat = 0.9

    /// How far down the fall the drop has travelled at normalized time `t`.
    ///
    /// `(1 - e^-kt)` normalized to reach exactly 1 at `t = 1`, so the fall always
    /// covers precisely `distance` however hard the braking is.
    static func descent(_ t: CGFloat) -> CGFloat {
        let k = entryDrag
        return (1 - exp(-k * max(0, min(1, t)))) / (1 - exp(-k))
    }

    /// The drop's opacity at normalized time `t`: a quick fade in at the surface,
    /// full through the first half, then a smoothstep down to nothing.
    static func opacity(_ t: CGFloat) -> CGFloat {
        let t = max(0, min(1, t))
        if t < fadeIn { return t / fadeIn }
        guard t > fadeStart else { return 1 }
        let u = (t - fadeStart) / (1 - fadeStart)
        return 1 - u * u * (3 - 2 * u)
    }

    /// Name carried by every drop node, so the layer is identifiable from the
    /// outside without reaching into this type — the scene graph is the honest
    /// thing for a test to assert against.
    static let dropNodeName = "rain-drop"

    private var drops: [SKNode] = []
    /// The layout currently on screen. Readable so tests can assert what the
    /// shared ramps resolved to without re-deriving the arithmetic.
    private(set) var settings: Settings?

    /// Lays the curtain out, or does nothing if it already matches.
    func update(_ new: Settings, in scene: SKScene) {
        guard new != settings else { return }
        settings = new
        rebuild(new, in: scene)
    }

    /// Drops every node. Called when the journey stops being a falling band, so
    /// an ambient layer never renders over a stale curtain.
    func tearDown() {
        drops.forEach { $0.removeFromParent() }
        drops = []
        settings = nil
    }

    private func rebuild(_ s: Settings, in scene: SKScene) {
        drops.forEach { $0.removeFromParent() }
        drops = []
        guard s.dropCount > 0, s.distance > 0, s.duration > 0 else { return }

        let top = s.sceneSize.height / 2
        let halfWidth = max(1, s.sceneSize.width / 2)
        // One source of truth for the colour: the drop is tinted to match the
        // bubbles it sheds, so the two never drift apart.
        let tint = ParticleEmitterFactory.make(kind: .rainstrike).particleColor

        for index in 0..<s.dropCount {
            let node = SKNode()
            node.name = Self.dropNodeName
            node.zPosition = -1

            let bulb = SKSpriteNode(texture: ParticleEmitterFactory.raindropBulbTexture)
            bulb.color = tint
            bulb.colorBlendFactor = 1
            bulb.alpha = Self.dropAlpha
            node.addChild(bulb)

            let trail = ParticleEmitterFactory.make(kind: .rainstrike)
            trail.targetNode = scene            // the whole mechanism
            // Birth rate is not set here: the per-frame step below drives it from
            // the drop's own opacity, so a dissipating drop sheds less.
            trail.particleLifetime = CGFloat(s.duration) * Self.bubblePersistence
            trail.particleLifetimeRange = trail.particleLifetime * 0.15
            node.addChild(trail)

            // Spread the drops evenly through the *cycle* rather than randomly,
            // so a dozen of them never bunch into one shower and leave the rest
            // of the band empty. Only the horizontal position is random.
            let phase = (CGFloat(index) + 0.5) / CGFloat(s.dropCount)
            node.position = CGPoint(x: .random(in: -halfWidth...halfWidth), y: top)

            // One custom action drives position, opacity and shedding together
            // from a single normalized clock, rather than three parallel actions
            // that could drift apart. `moveBy` cannot do this at all: its timing
            // is linear, and a drop entering water is braked rather than falling
            // at a constant rate.
            let baseRate = CGFloat(Self.bubblesPerFall) / CGFloat(s.duration)
            let distance = s.distance
            let step: (SKNode, CGFloat) -> Void = { [weak bulb, weak trail] node, t in
                node.position.y = top - distance * Self.descent(t)
                let alpha = Self.opacity(t)
                bulb?.alpha = Self.dropAlpha * alpha
                // A drop that is dissipating sheds less. Ties the column's own
                // fade-out to the drop's rather than letting bubbles keep
                // appearing out of nothing.
                trail?.particleBirthRate = baseRate * alpha
            }
            step(node, phase)

            // The first cycle is a *partial* one so the drops start staggered
            // through the fall. It has to be a distinct action rather than a
            // shortened copy: the descent is eased, so a fraction of the fall is
            // not a scaled version of the whole one, and reusing the full curve
            // would have every drop decelerating from the moment it appeared.
            let cycle = SKAction.customAction(withDuration: s.duration) { node, elapsed in
                step(node, CGFloat(elapsed) / CGFloat(s.duration))
            }
            let first = SKAction.customAction(
                withDuration: s.duration * Double(1 - phase)
            ) { node, elapsed in
                step(node, phase + CGFloat(elapsed) / CGFloat(s.duration))
            }
            // Only x is reset — the cycle sets y from its own clock, and the drop
            // is already invisible by the time this runs.
            let respawn = SKAction.run { [weak node] in
                node?.position.x = .random(in: -halfWidth...halfWidth)
            }
            node.run(.sequence([
                first, respawn, .repeatForever(.sequence([cycle, respawn])),
            ]))

            scene.addChild(node)
            drops.append(node)
        }
    }
}
#endif
