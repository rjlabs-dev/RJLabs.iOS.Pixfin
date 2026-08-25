#if canImport(SpriteKit)
import CoreGraphics
import Foundation
import SharedUI
import SpriteKit

/// A curtain of raindrops falling into water, each leaving a wake of bubbles
/// that **stays where it was shed**, over a field of froth in the strip they
/// fall through.
///
/// Two halves, and they are built differently because they are different things.
/// The **columns** are the tracks — one real node per drop, for the reason
/// below. The **aeration** is the water those tracks are cut through: a single
/// ordinary emitter spread across the strip, since froth has nowhere to be and
/// nothing to trail. Both are priced out of one coverage budget by the renderer
/// and both are torn down together, so the band is one weather event rather than
/// two layers that happen to overlap.
///
/// The columns are the only particle layer in the app that is not an
/// `SKEmitterNode` field, and the reason is physical rather than decorative.
/// A drop and its wake move differently — the drop travels, the bubbles do not —
/// and one sprite can only have one motion. Every earlier cut of this rain drew both into a single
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
        /// How many aeration bubbles hang in the strip at once, on top of the
        /// wakes the drops shed. Priced by the renderer out of the same coverage
        /// budget the columns come from, so it arrives already decided.
        var aerationCount: Int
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
    /// sequence. Used to price both the column and the aeration field below for
    /// the coverage budget.
    static let meanBubbleAlpha: CGFloat = 0.6

    /// How long an aeration bubble lasts.
    ///
    /// Deliberately **not** tied to the fall, unlike a wake bubble's lifetime.
    /// A wake bubble belongs to one drop and has to outlast that drop's descent;
    /// an aeration bubble belongs to no drop at all — it is water that has
    /// already been churned — so it lives on its own clock. Long, because the
    /// field should sit in the strip rather than flicker through it: at the
    /// authored buoyant creep a bubble rises about 54pt over this, well inside
    /// the band, so it drifts without escaping the weather that made it.
    static let aerationLifetime: TimeInterval = 6

    /// How hard the water brakes a drop, as the exponent of an exponential decay.
    ///
    /// A drop entering water is drag-limited, not ballistic — it arrives fast and
    /// is stopped, rather than falling at a constant rate. This constant is what
    /// decides how *visible* that is, and the honest way to read it is as the two
    /// paces it sets, as multiples of the fall's mean: entry is `k / (1 - e^-k)`
    /// and the terminal crawl is `k·e^-k / (1 - e^-k)`, so the drop is `e^k` times
    /// quicker entering than leaving. At 3.4 that is **~3.5× the mean on entry,
    /// ~0.12× as it dies — a 30× spread.** It ran at 1.8, which is a 6× spread:
    /// a brake you have to be told about rather than one you can see.
    ///
    /// **The ceiling on it is the frame, not taste.** Entry pace is that multiple
    /// against the ramp's top speed of 150 pt/s, so 3.4 punches in near 530 pt/s —
    /// about 8.8 pt per frame at 60 fps, still inside the 14 pt bulb, so
    /// successive frames overlap. Push far past this and the drop stops reading as
    /// a fast object and starts reading as a dotted line.
    static let entryDrag: CGFloat = 3.4

    /// Fraction of the fall after which the drop starts fading out, and the
    /// fraction over which it fades *in* at the surface.
    ///
    /// **Both are fractions of the fall's *time*, and `entryDrag` is what maps
    /// time onto depth — so a change to the brake has to carry these with it.**
    /// The two ends want opposite things from that mapping.
    ///
    /// The fade-*out* should stay late on the clock. It covers the last 55% of
    /// the time but only the last ~19% of the distance, because that is where
    /// all the slow part of the fall lives, so the drop holds full brightness
    /// while it is visibly braking and then dissolves over the crawl. That is the
    /// right way round: the deceleration only reads while the drop is still
    /// bright, so don't pull this earlier to restore "dissipates the whole way
    /// down" — that was written for a gentler curve and it would hide the brake.
    ///
    /// The fade-*in* is the opposite, because it is a pop-suppressor rather than
    /// a phenomenon: the drop should be at full brightness a body-length or two
    /// under the surface whatever pace it entered at. It gates the shed rate too,
    /// so leaving it long under a hard brake pushes the top of the bubble column
    /// down with it and leaves the drop punching through bare water above its own
    /// wake. At 0.035 the drop is lit by ~12% of the way down, which is where it
    /// sat before the brake was raised; at the old 0.06 it took ~19%.
    static let fadeStart: CGFloat = 0.45
    static let fadeIn: CGFloat = 0.035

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

    /// The aeration emitter's name, for the same reason.
    static let aerationNodeName = "rain-aeration"

    private var drops: [SKNode] = []
    private var aeration: SKEmitterNode?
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
        aeration?.removeFromParent()
        aeration = nil
        settings = nil
    }

    private func rebuild(_ s: Settings, in scene: SKScene) {
        drops.forEach { $0.removeFromParent() }
        drops = []
        aeration?.removeFromParent()
        aeration = nil
        guard s.distance > 0 else { return }

        // The froth first: it is the medium the columns fall through, and it is
        // there whether or not the budget bought any columns to fall through it.
        buildAeration(s, in: scene)

        guard s.dropCount > 0, s.duration > 0 else { return }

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

    /// The **surface aeration**: the same bubble the drops shed, scattered
    /// through the whole strip instead of strung down a column.
    ///
    /// Rain does not fall into still water — it churns the layer it lands in.
    /// Without this the band is a handful of discrete tracks hanging in clear
    /// water, which draws the drops correctly and the *water* not at all; with
    /// it the strip reads as aerated, and the columns read as tracks through
    /// something rather than lines on nothing.
    ///
    /// Three things are deliberate here. It is **the same `.rainstrike` bubble**
    /// as the wakes, at the same size and tint, so the froth and the tracks are
    /// visibly one substance rather than two effects that happen to overlap.
    /// It keeps the kind's **authored near-stationary motion** rather than being
    /// put through the renderer's speed ramp — churned water hangs, and a
    /// buoyant creep is what the wake bubbles already do, so ramping this one to
    /// the shared 150 pt/s ceiling would have the froth flying past the tracks
    /// embedded in it. And it is **one emitter for the whole strip**, not one per
    /// column, because unlike a drop it has no trail to leave and so no reason to
    /// be a node.
    private func buildAeration(_ s: Settings, in scene: SKScene) {
        guard s.aerationCount > 0 else { return }
        let field = ParticleEmitterFactory.make(kind: .rainstrike)
        field.name = Self.aerationNodeName
        // Behind the drops and their wakes: the froth is the medium, and the
        // tracks are the thing happening in it.
        field.zPosition = -2
        // The scene is centre-anchored, so the strip runs from the top edge down
        // by `distance` and its middle sits half a fall below the surface.
        field.position = CGPoint(x: 0, y: s.sceneSize.height / 2 - s.distance / 2)
        field.particlePositionRange = CGVector(dx: s.sceneSize.width, dy: s.distance)
        field.particleLifetime = CGFloat(Self.aerationLifetime)
        field.particleLifetimeRange = field.particleLifetime * 0.3
        // Steady state is birth rate × mean lifetime, so the rate is the count
        // the coverage budget bought spread over how long one bubble lasts. The
        // renderer solves the count; this only has to not contradict it.
        field.particleBirthRate = CGFloat(s.aerationCount) / CGFloat(Self.aerationLifetime)
        scene.addChild(field)
        // Run it forward a full lifetime before the first frame. An emitter
        // starts empty and fills over one lifetime, which here would read as the
        // storm switching on six seconds after you opened the tank. The drops
        // don't need this — they stagger themselves by phase — so this is the
        // one place in the layer that has to be pre-rolled.
        field.advanceSimulationTime(Self.aerationLifetime)
        aeration = field
    }
}
#endif
