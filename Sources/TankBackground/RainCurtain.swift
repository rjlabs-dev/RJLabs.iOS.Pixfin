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
/// is still computed by the renderer's coverage rule rather than picked here,
/// priced off the rain's own coverage, so this layer is budgeted the way every
/// other one is.
///
/// **The drops fall slanted, and that is what makes the band a squall rather
/// than a shower.** Dead-vertical rain is the one thing no weather does, and it
/// was what this layer drew until the wind was added. The slant arrives as
/// `Settings.shear` — solved by the renderer alongside the pace and the count,
/// and blown out to vertical under Reduce Motion — and
/// costs the column nothing, because the wake is deposited wherever the drop
/// was when it shed each bubble.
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
        /// How far the wind carries a drop sideways over that whole fall, in
        /// points, signed — negative is leftward. Solved by the renderer from
        /// `distance`, so the slant angle is the same on a phone and an iPad.
        var shear: CGFloat
        /// How long that fall takes.
        var duration: TimeInterval
        var sceneSize: CGSize
    }

    /// Bubbles shed over one fall. Sets the emitter's birth rate against the
    /// fall's duration, so the column's *spacing* stays the same whether the
    /// rain is falling fast or slowly.
    static let bubblesPerFall = 34

    /// How much each drop's slant is allowed to differ from the tick's, as a
    /// fraction of it.
    ///
    /// Wind is not a ruler. Every column on the identical angle reads as a
    /// printed hatch — the same failure the ragged `.marineSnow` floc and the
    /// random-start rotations exist to avoid — and the fix is the same one: a
    /// small per-particle spread, applied once at build rather than animated.
    /// Kept small on purpose; past about a quarter the columns visibly cross
    /// each other, which is turbulence rather than wind.
    static let shearVariation: CGFloat = 0.15

    /// Steps per bubble when reconstructing a drop's column at build time, in
    /// `preRollTrail`. One would do; two gives the placement headroom.
    ///
    /// The cost is real but bounded and rare: summed over the drops it is **420
    /// `advanceSimulationTime` calls at the usual dozen columns, 840 at the
    /// 24-column cap**, and a rebuild only happens when the layout settles at a
    /// new size (`shouldRebuild`) rather than on every frame of a drag. In
    /// simulated emitter-seconds it roughly doubles what the rebuild already
    /// spent on the aeration field.
    static let preRollStepsPerBubble = 2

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
    /// against the rain's own pace of 150 pt/s, so 3.4 punches in near 530 pt/s —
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

    /// The angle to draw a drop at, given its slant and its fall.
    ///
    /// The bulb points up at zero rotation and the point trails, so the tip has
    /// to end up opposite the direction of travel — `(shear, -distance)` — which
    /// puts it along `(-shear, distance)` and lands on this. Zero shear returns
    /// zero, so an unsheared curtain draws exactly as it always did.
    static func slant(shear: CGFloat, distance: CGFloat) -> CGFloat {
        guard distance > 0 else { return 0 }
        return atan2(shear, distance)
    }

    /// Where a drop with this slant may start, so the wind has somewhere to blow
    /// it in *from*.
    ///
    /// A drop starting at `x` ends at `x + shear`, so covering the visible width
    /// at **every** depth means starting somewhere in the union of the windows
    /// each depth needs — which is the screen widened by the shear, entirely on
    /// the upwind side. Without it the upwind edge opens into a widening wedge
    /// of clear water as the band deepens, and the downwind edge doubles up.
    ///
    /// The overspill is off-screen at both ends and costs nothing to draw; what
    /// it costs is *density*, since only `width` of the widened band is ever
    /// visible. The renderer buys the extra columns back — see the visible-share
    /// correction in `applyFallingBand`.
    static func originRange(halfWidth: CGFloat, shear: CGFloat) -> ClosedRange<CGFloat> {
        (-halfWidth - max(0, shear))...(halfWidth - min(0, shear))
    }

    /// Name carried by every drop node, so the layer is identifiable from the
    /// outside without reaching into this type — the scene graph is the honest
    /// thing for a test to assert against.
    static let dropNodeName = "rain-drop"

    /// The aeration emitter's name, for the same reason.
    static let aerationNodeName = "rain-aeration"

    /// The name of the child that carries a drop's wind offset.
    ///
    /// The offset lives on its own node rather than being folded into the drop's
    /// x, because the two are owned by different clocks: the *base* x is picked
    /// once per cycle by `respawn`, while the *offset* is recomputed every frame
    /// by `step`. Splitting them lets each write the coordinate it owns and
    /// nothing else — the alternative is a base shared mutably between two
    /// escaping closures, which is the same value in a more fragile place.
    ///
    /// It carries no rotation, so the wake it holds still emits its bubbles
    /// straight up: a bubble rises out of water that is not itself moving
    /// sideways, whatever the weather is doing to the drop that shed it.
    static let dropBodyName = "rain-drop-body"

    private var drops: [SKNode] = []
    private var aeration: SKEmitterNode?
    /// The scene size seen on the previous tick, for the resize debounce in
    /// `shouldRebuild`.
    private var lastSeenSize: CGSize = .zero
    /// The layout currently on screen. Readable so tests can assert what the
    /// renderer resolved without re-deriving the arithmetic.
    private(set) var settings: Settings?

    /// Lays the curtain out, or does nothing if it already matches.
    ///
    /// A *resize* waits for the bounds to settle first — see `shouldRebuild`.
    func update(_ new: Settings, in scene: SKScene) {
        defer { lastSeenSize = new.sceneSize }
        guard new != settings else { return }
        guard Self.shouldRebuild(new, current: settings, lastSeen: lastSeenSize) else { return }
        settings = new
        rebuild(new, in: scene)
    }

    /// Whether this tick should lay the curtain out again — the resize debounce,
    /// extracted so it can be tested without a live scene.
    ///
    /// A rebuild is expensive and *visually destructive*: it reallocates a node
    /// and an emitter per drop, walks every drop's column back into existence,
    /// and restarts the `SKAction`s that drive the fall — so doing it every frame
    /// freezes the rain in place. `sceneSize` is part of `Settings` and the layer
    /// re-syncs it from the view's bounds every tick, so a Split View drag or a
    /// rotation animation would otherwise rebuild on every frame of the gesture.
    ///
    /// So a size change waits until the bounds have **settled**: equal to last
    /// tick's. A drag never presents the same bounds on two consecutive frames,
    /// which bounds the whole gesture to one rebuild, when the user lets go. The
    /// same debounce `TankParticleDriver.shouldPreRoll` uses on the ambient field,
    /// for the same reason.
    ///
    /// Everything else applies immediately: a change to the drop count or the
    /// fall is the renderer responding to something real (Reduce Motion, a
    /// different pace trim), and holding that back would make the rain lag it.
    ///
    /// The cost is that a widening drag leaves the new margins unrained until
    /// release — a beat of latency, against frozen rain and a dropped frame on
    /// every frame of the gesture.
    static func shouldRebuild(_ new: Settings, current: Settings?, lastSeen: CGSize) -> Bool {
        guard let current else { return true }
        if new.sceneSize == current.sceneSize { return true }
        return new.sceneSize == lastSeen
    }

    /// Drops every node. Called when the journey stops being a falling band, so
    /// an ambient layer never renders over a stale curtain.
    func tearDown() {
        drops.forEach { $0.removeFromParent() }
        drops = []
        aeration?.removeFromParent()
        aeration = nil
        settings = nil
        lastSeenSize = .zero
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

            // This drop's own slant, jittered off the tick's so the curtain is
            // not a set of parallel rules.
            let shear = s.shear * CGFloat.random(
                in: (1 - Self.shearVariation)...(1 + Self.shearVariation)
            )

            // The wind offset lives here; the base x lives on `node`. See
            // `dropBodyName` for why they are two nodes rather than one.
            let body = SKNode()
            body.name = Self.dropBodyName
            node.addChild(body)

            let bulb = SKSpriteNode(texture: ParticleEmitterFactory.raindropBulbTexture)
            bulb.color = tint
            bulb.colorBlendFactor = 1
            bulb.alpha = Self.dropAlpha
            // Lean the drop into its path. The bulb is a teardrop drawn point-up,
            // and the point is the *trailing* end — blunt end forward is what a
            // decelerating drop presents — so the tip has to swing away from the
            // direction of travel rather than toward it.
            //
            // Set once, not per frame: because the shear is applied in proportion
            // to the distance fallen, the path is a straight line and the angle
            // never changes over the fall.
            bulb.zRotation = Self.slant(shear: shear, distance: s.distance)
            body.addChild(bulb)

            let trail = ParticleEmitterFactory.make(kind: .rainstrike)
            trail.targetNode = scene            // the whole mechanism
            // Birth rate is not set here: the per-frame step below drives it from
            // the drop's own opacity, so a dissipating drop sheds less.
            trail.particleLifetime = CGFloat(s.duration) * Self.bubblePersistence
            trail.particleLifetimeRange = trail.particleLifetime * 0.15
            #if DEBUG
            // A take recorded in slow motion (`TimeScale`), where the scene's speed slows the
            // fall: the wake slows with it. Its birth rate is set below, every frame.
            trail.dilate(by: CGFloat(TimeScale.factor))
            #endif
            body.addChild(trail)

            // Spread the drops evenly through the *cycle* rather than randomly,
            // so a dozen of them never bunch into one shower and leave the rest
            // of the band empty. Only the horizontal position and the slant's
            // jitter are random; the phase is not.
            let phase = (CGFloat(index) + 0.5) / CGFloat(s.dropCount)
            let origin = Self.originRange(halfWidth: halfWidth, shear: shear)
            node.position = CGPoint(x: .random(in: origin), y: top)

            // One custom action drives position, opacity and shedding together
            // from a single normalized clock, rather than three parallel actions
            // that could drift apart. `moveBy` cannot do this at all: its timing
            // is linear, and a drop entering water is braked rather than falling
            // at a constant rate.
            #if DEBUG
            // Per second of slowed time in a slow-motion take, which the dilated wake runs on.
            let baseRate = CGFloat(Self.bubblesPerFall) / CGFloat(s.duration) / CGFloat(TimeScale.factor)
            #else
            let baseRate = CGFloat(Self.bubblesPerFall) / CGFloat(s.duration)
            #endif
            let distance = s.distance
            let step: (SKNode, CGFloat) -> Void = { [weak body, weak bulb, weak trail] node, t in
                // One `descent` drives both axes, which is what makes the path a
                // straight line rather than a hook: the drop is braked *along*
                // its slant rather than in y alone. It is also the physically
                // right answer — drag scales a velocity without turning it — and
                // it is why the wake slants for free, since `targetNode` deposits
                // each bubble wherever the emitter was when it was born.
                let fallen = Self.descent(t)
                node.position.y = top - distance * fallen
                body?.position.x = shear * fallen
                let alpha = Self.opacity(t)
                bulb?.alpha = Self.dropAlpha * alpha
                // A drop that is dissipating sheds less. Ties the column's own
                // fade-out to the drop's rather than letting bubbles keep
                // appearing out of nothing.
                trail?.particleBirthRate = baseRate * alpha
            }
            // The node has to be in the scene BEFORE the pre-roll below: the
            // trail's `targetNode` hands each bubble to scene space at birth, and
            // that conversion needs a real parent chain to convert through.
            scene.addChild(node)
            preRollTrail(node: node, trail: trail, to: phase, step: step, duration: s.duration)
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
                node?.position.x = .random(in: origin)
            }
            node.run(.sequence([
                first, respawn, .repeatForever(.sequence([cycle, respawn])),
            ]))

            drops.append(node)
        }
    }

    /// Gives a drop the bubble column it *would* have shed getting to where it
    /// starts.
    ///
    /// The drops are staggered through the fall by phase, so on the first frame
    /// the last of them is almost at the bottom — and its emitter was created a
    /// moment ago, so it is empty. Without this the band opens as a dozen drops
    /// hanging in clear water with no wake above them, which is the same
    /// empty-emitter artifact the ambient field and the aeration both pre-roll
    /// away, and it is the one thing this layer exists to depict.
    ///
    /// It cannot be a single `advanceSimulationTime(phase × duration)` the way
    /// those two are. `targetNode` deposits a bubble at the emitter's position
    /// *at the moment of birth*, so advancing in one call with the drop already
    /// parked at its start would pile the whole column onto that one point — a
    /// clump at the drop rather than a track behind it, which is precisely the
    /// failure the node-per-drop design was built to avoid. So this walks the
    /// drop through its partial fall instead, re-running the same `step` closure
    /// the live action does and advancing the emitter between positions. The
    /// column comes out bunched near the drop and sparser toward the surface for
    /// free — and *slanted*, since `step` is also what carries the wind — because
    /// `descent` and `opacity` are doing the same work they do live.
    ///
    /// No bubble expires during the walk: a wake bubble lives
    /// `bubblePersistence` × the fall, which is longer than the whole fall, let
    /// alone the part of it being reconstructed.
    private func preRollTrail(
        node: SKNode,
        trail: SKEmitterNode,
        to phase: CGFloat,
        step: (SKNode, CGFloat) -> Void,
        duration: TimeInterval
    ) {
        guard phase > 0, duration > 0 else { return }
        // The ordering this depends on, made a precondition rather than a
        // comment: the trail's `targetNode` converts each bubble into scene
        // space through the node's parent chain, so an unparented drop sheds its
        // whole column into nowhere and the walk is a silent no-op. Anything
        // that moves `addChild` back below this trips here instead of shipping.
        guard node.parent != nil else {
            assertionFailure("a drop must be in the scene before its wake is walked")
            return
        }
        let steps = Self.preRollSteps(phase: phase)
        #if DEBUG
        // The wake is dilated in a slow-motion take (`TimeScale`), so it is walked through the
        // fall's slowed length.
        let dt = duration * Double(phase) / Double(steps) * TimeScale.factor
        #else
        let dt = duration * Double(phase) / Double(steps)
        #endif
        for i in 0..<steps {
            // Position and shed rate at the start of this slice; the bubbles born
            // during it are deposited there. A left-hand sum, which is the same
            // approximation the 60 Hz action makes, at a comparable resolution.
            step(node, phase * CGFloat(i) / CGFloat(steps))
            trail.advanceSimulationTime(dt)
        }
    }

    /// How many slices to walk a drop's partial fall in.
    ///
    /// **One step per bubble is the floor.** Below that, two bubbles are born at
    /// the same simulated position and the column beads into pairs instead of
    /// tracking the drop — which is the same "dotted line" failure the entry
    /// brake is capped to avoid, arriving from the other direction. So the count
    /// scales with the bubbles the drop would actually have shed getting here,
    /// not with the fall's duration.
    static func preRollSteps(phase: CGFloat) -> Int {
        let clamped = max(0, min(1, phase))
        let bubbles = (CGFloat(bubblesPerFall) * clamped).rounded(.up)
        return max(1, Int(bubbles) * preRollStepsPerBubble)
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
    /// put through the renderer's pace - churned water hangs, and a buoyant
    /// creep is what the wake bubbles already do, so pacing this one like the
    /// rain would have the froth flying past the tracks embedded in it. And it
    /// is **one emitter for the whole strip**, not one per column, because
    /// unlike a drop it has no trail to leave and so no reason to be a node.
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
        #if DEBUG
        // A take recorded in slow motion (`TimeScale`). Before the pre-roll below, which reads
        // the dilated lifetime off the emitter.
        field.dilate(by: CGFloat(TimeScale.factor))
        #endif
        scene.addChild(field)
        // Run it forward before the first frame. An emitter starts empty and
        // fills over one lifetime, which here would read as the storm switching
        // on six seconds after you opened the tank.
        //
        // By the **maximum** lifetime, not the mean: the range spreads lifetimes
        // ±15% around it, so stopping at the mean leaves the long tail of the
        // distribution short. Read off the emitter rather than recomputed, so it
        // cannot drift from the two lines above. Same rule the ambient field's
        // pre-roll follows.
        field.advanceSimulationTime(
            TimeInterval(field.particleLifetime + field.particleLifetimeRange / 2)
        )
        aeration = field
    }
}
#endif
