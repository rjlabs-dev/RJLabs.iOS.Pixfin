// Built for the watch as well as the phone, and the trap on the way is worth
// knowing. SpriteKit *is* available on watchOS, but `UIGraphicsImageRenderer`
// is not, even though UIKit imports there, so a `#if canImport(SpriteKit)`
// guard compiles this file into the watch and fails on every procedural
// texture below. It was `#if os(iOS)` for that reason, compiled out of the
// watch entirely, until the watch glance began drawing a still frame of the
// tank's particles (`GlanceWaterBackdrop`). The textures now draw through
// `ProceduralImage`, which is that same renderer on iOS and UIKit's bitmap
// context on watchOS.
#if os(iOS) || os(watchOS)
import Models
import SpriteKit
import UIKit

/// Tuning constants for the two procedural shape textures and the firefly's
/// alpha sequence.
///
/// Deliberately **outside** the `@MainActor` factory below. They are immutable
/// `Sendable` numbers with no isolation requirement of their own, and the
/// textures that consume them are `@MainActor` statics whose initializers run
/// lazily on first access — referencing actor-isolated statics from inside
/// another static's initializer is exactly the shape Swift 6 strict concurrency
/// objects to. Hoisting them here sidesteps that and keeps them greppable as
/// the knobs they are.
///
/// They are knobs on purpose: both shapes render far smaller than their 32 pt
/// canvas (~14.4 pt for a petal at scale 0.45, ~17.6 pt for a leaf at 0.55), so
/// they want tuning against the real on-screen size rather than against the
/// texture. A magic number buried in a `CGPath` builder is not tunable in
/// practice, which is the whole reason these are named.
/// Not `private`, so tests can assert the decisions these encode — the harmonic
/// frequencies that keep the marine-snow floc coarse, say, which are a design
/// choice rather than a tuning value and are invisible in a rendered diff.
/// `internal` keeps them inside `SharedUI`, which is as far as they should go.
enum ShapeMetrics {

    /// Canvas edge for the two shaped textures. 32 pt matches `glowTexture`,
    /// comfortably above the sizes these actually render at, so the silhouettes
    /// downsample smoothly rather than showing their own rasterisation.
    static let textureSize = CGSize(width: 32, height: 32)

    // MARK: Petal raft

    // 花筏 is petals **joined into a drifting mass on the water**, not petals
    // falling through the air — that is 花吹雪, a different word for a different
    // phenomenon. The texture is therefore a *clump*, and the emitter rafts it
    // sideways rather than dropping it.

    /// Length of one petal in the clump.
    static let petalLength: CGFloat = 13

    /// Half-width of one petal at its widest.
    static let petalHalfWidth: CGFloat = 4

    /// How far the notch at the petal's tip cuts back toward the base. **The
    /// one number that decides whether the shape reads as sakura**: a cherry
    /// petal is notched and a plum petal is round, and at this size the notch
    /// is close to the only distinguishing feature that survives.
    static let petalNotchDepth: CGFloat = 3

    /// Half-width of the notch's opening at the tip. Paired with
    /// `petalNotchDepth` — widening one without the other turns the V into
    /// either a slit or a shallow scoop.
    static let petalNotchHalfWidth: CGFloat = 1.8

    /// The clump: per-petal offset from the canvas centre, rotation and scale.
    /// Hand-placed rather than generated because a raft wants to look *settled* —
    /// petals lying across one another at rest, not radiating from a point.
    static let petalRaftLayout: [(dx: CGFloat, dy: CGFloat, angle: CGFloat, scale: CGFloat)] = [
        (-4.5, -1.5,  0.35, 1.00),
        ( 3.5, -4.0, -0.95, 0.90),
        (-1.5,  4.0,  2.40, 0.95),
        ( 5.5,  2.5,  1.70, 0.85),
    ]

    // MARK: Duckweed

    // The clump technique above, applied to a plant rather than a blossom.
    // Duckweed grows in small groups of two to four fronds lying flat on still
    // water, which is the same "settled, overlapping, one silhouette" problem
    // the raft solved. What separates the two is below the waterline: a raft of
    // petals has nothing hanging off it, and every duckweed frond trails a root.

    /// Length of one frond along its long axis.
    ///
    /// Sized against the *frond*, not the clump. A first pass used four
    /// smaller ones, which put each individual frond at roughly 4.5pt on
    /// screen — barely above the 3.6pt dot this kind exists to replace, so the
    /// mat read as a handful of dots sitting together. Three larger fronds say
    /// the same thing about duckweed and survive being looked at.
    static let duckweedFrondLength: CGFloat = 12

    /// Half-width at the frond's widest point.
    static let duckweedFrondHalfWidth: CGFloat = 4.6

    /// Control-point pull at the stem end and at the outer end, as multiples of
    /// the half-width. **The outer value has to stay the larger of the two**:
    /// that is what makes the frond obovate — fatter at the far end, the way a
    /// real *Lemna* frond is — instead of a plain ellipse. An ellipse at this
    /// size is a dot with extra steps, which is the shape this kind exists to
    /// get away from.
    static let duckweedStemPull: CGFloat = 0.85
    static let duckweedTipPull: CGFloat = 1.30

    /// The clump: per-frond offset from the canvas centre, rotation and scale.
    /// Placed above centre so the roots have canvas to hang into, and
    /// hand-authored for the raft's reason — a mat of duckweed looks *settled*,
    /// fronds resting against one another, not radiating from a point.
    static let duckweedLayout: [(dx: CGFloat, dy: CGFloat, angle: CGFloat, scale: CGFloat)] = [
        (-4.5, -4.0,  0.24, 1.00),
        ( 4.0, -5.2, -0.30, 0.88),
        ( 0.5,  1.5,  0.08, 0.94),
    ]

    /// How far a root hangs below its frond, measured from the frond's centre
    /// — so it has to clear the frond's own half-length before any of it shows.
    static let duckweedRootLength: CGFloat = 12

    /// Sideways spread between neighbouring roots, so the four do not hang as
    /// one bar.
    static let duckweedRootSplay: CGFloat = 1.6

    /// Root stroke width. **The number to watch**, and the lesson the snow
    /// crystal already taught: a frond without its trailing root is an oval
    /// blob, the roots are the whole reason this is not one, and a stroke that
    /// downsamples away takes the shape's identity with it.
    ///
    /// Reckon it in *screen* points, not canvas points. Every kind now renders at
    /// `particleScale` 0.9, so the 32pt canvas comes out near 29pt and the stroke
    /// survives almost intact — but pull that scale back down and this halves
    /// along with everything else, which is when it starts to vanish.
    static let duckweedRootWidth: CGFloat = 1.5

    // MARK: Salp chain

    // Salps link end to end into long drifting chains. Two earlier cuts missed,
    // and both misses are worth keeping.
    //
    // The first chained five fat barrels along a single arc with a taper toward
    // each end — and a tapered lobed form bowing along a curve is a **feather**.
    // The fix was slenderness and uniformity: no taper, and a tube many times
    // longer than it is wide.
    //
    // The second went too far the other way. A 3.2pt tube with nuclei nudged
    // ±0.7pt off its spine put both rows inside one line-width, so the stagger
    // collapsed into a single wavy file and the whole thing read as a worm. A
    // salp chain is a **double file** — zooids alternating either side of the
    // axis — and the rows have to be far enough apart to be seen as two.

    /// Canvas edge, and the one texture in the file that does not use the shared
    /// 32pt square.
    ///
    /// A chain is the only silhouette here whose subject is *length*: everything
    /// else is a compact object that fits a square comfortably, while this ran
    /// corner to corner and was still capped by the diagonal. A larger canvas
    /// buys real length without pushing `particleScale` past 1, which would
    /// upscale and soften every kind at once.
    ///
    /// 89pt is chosen against the 0.9 scale every kind runs at, to land the
    /// particle at ~80pt on screen. Change one and the other has to follow —
    /// this edge is a rendered-size target, not a canvas preference.
    ///
    /// Growing the canvas *without* the tube is the lever that buys slenderness
    /// back: the spine lengthens along the diagonal while the width stays put.
    static let salpTextureSize = CGSize(width: 89, height: 89)

    /// Inset of the chain's ends from the canvas corners, and the sideways pull
    /// on the two halves of the S. The spine runs corner to corner because the
    /// diagonal is the longest line a square has, and orientation is free —
    /// the emitter tumbles the particle anyway.
    ///
    /// The bow is what eats the margin: control points sit outside the canvas by
    /// design, and while the curve never reaches them it does swing toward them,
    /// so tightening the inset alone does not buy room. These leave ~1.3pt.
    static let salpChainInset: CGFloat = 11
    static let salpChainBow: CGFloat = 12

    /// Half-width of the tube. Sized so the two rows of nuclei sit *inside* it
    /// with their own separation visible — under about 2.5 the rows overlap and
    /// the double file turns back into the worm. It has been widened twice since
    /// then, each time with `salpRowSeparation` and `salpNucleusRadius` moved to
    /// match: the three are one proportion, and changing the tube alone either
    /// swallows the rows or leaves them rattling around inside it. Separation
    /// holds at ~0.63 of this and the nucleus radius at ~0.39.
    ///
    /// 8.33 lands a 15pt tube on screen at the 0.9 scale. Like the canvas edge,
    /// it is a rendered-size target rather than a canvas number.
    ///
    /// Slenderness fell from 12:1 to about 5:1 across successive widenings —
    /// the axis the *first* failed cut died on at 2.6:1 — and a later canvas
    /// increase at a fixed width recovered it to ~6:1. Widening the tube costs
    /// slenderness; growing the canvas returns it. If this is widened again,
    /// check it still says chain rather than feather.
    static let salpTubeHalfWidth: CGFloat = 8.33

    /// Alpha the tube body is drawn at, against the nuclei's full opacity.
    /// **The gap between the two is the effect.** A salp chain in open water is
    /// close to invisible and the nuclei are what the eye picks up; drawn at one
    /// flat opacity this becomes a plain slim tube.
    static let salpTubeAlpha: CGFloat = 0.4

    /// Zooid nuclei along the chain, and the radius of each.
    static let salpNucleusCount: Int = 18
    static let salpNucleusRadius: CGFloat = 3.27

    /// How far nuclei sit either side of the spine — **the number that makes it
    /// a double file.** Held at roughly 0.63 of the tube's half-width, which puts
    /// the dots clear of each other while their outer edges just bulge the tube
    /// wall, the way real zooids do. Drop it toward zero and the two rows merge
    /// into one line, which is the mistake the second cut made.
    static let salpRowSeparation: CGFloat = 5.25

    // MARK: Marine snow floc

    // Marine snow is not snow. It is amorphous organic detritus — dead plankton,
    // faecal pellets, mucus aggregates — drifting down out of the productive
    // surface water, and under a camera it is ragged and asymmetric. It drew the
    // shared 12pt circle, which is the one shape it definitively is not.
    //
    // **Every other silhouette in the catalog is clean geometry** — petal, leaf,
    // crystal, swirl, fish, samara, coronet, spindle. This is the one subject
    // that should be irregular, and it is the only irregular shape here.

    /// Canvas edge, and small on purpose where the recent kinds went large.
    ///
    /// Coverage trades particle area against particle count, and this journey's
    /// identity **is** the count — a continuous fall. Grown to the comb jelly's
    /// size it would become a handful of drifting objects, which is a different
    /// scene. Kept near the dot it replaces instead — a ragged floc fills far
    /// less of its canvas than a circle does, so it bought a denser fall at the
    /// same visual weight, and two size increases have since spent that back to
    /// roughly break-even.
    ///
    /// The canvas only has to contain `flocRadius` and its harmonics with a
    /// point or so to spare — it follows that radius rather than leading it.
    static let flocTextureSize = CGSize(width: 19, height: 19)

    /// Mean radius of the floc, before the harmonics deform it. **This is the
    /// density dial, not just a size** — coverage trades area against count, so
    /// growing it thins the fall.
    ///
    /// 6.0 is where the floc's ink matches the circle it replaced: the layer now
    /// puts about as many particles on screen as it always did, having been 38%
    /// denser at 5.0 and 10% at 5.6. **Everything past here is spent density**,
    /// and a continuous fall is this journey's whole identity — so treat further
    /// growth as a trade rather than as tuning.
    static let flocRadius: CGFloat = 6.0

    /// Harmonics deforming the outline: frequency, amplitude, phase. The radius
    /// at any angle is `flocRadius × (1 + Σ aᵢ·cos(nᵢθ + φᵢ))`, sampled the way
    /// the maple leaf samples its lobe function rather than hand-placing points.
    ///
    /// **Low frequencies only, and that is the whole design.** Irregularity here
    /// has to be *coarse* — three or four broad lobes. Fine noise is exactly what
    /// downsampling removes, so a high-frequency outline would arrive on screen
    /// as the circle this kind exists to escape. These three put the widest
    /// radius at 2.3x the narrowest, which no amount of smoothing rounds off.
    ///
    /// Phases are arbitrary but fixed: one texture serves every particle, so the
    /// shape has to be reproducible. Variety comes from rotating it per particle,
    /// which is why this kind gained a rotation range it never had.
    static let flocHarmonics: [(frequency: Double, amplitude: Double, phase: Double)] = [
        (2, 0.22, 0.7),
        (3, 0.15, 2.1),
        (5, 0.09, 4.3),
    ]

    /// Points sampled around the outline. Enough that three low harmonics render
    /// smoothly; more would be sampling detail that is not in the function.
    static let flocSampleCount: Int = 96

    // MARK: Comb jelly

    // A ctenophore: an ovoid gelatinous body carrying eight longitudinal rows of
    // beating cilia. Four or five of those rows face the viewer at any angle, and
    // they are the identity — an ovoid on its own is a blob, and the rows are
    // what make it an animal.
    //
    // They read as *meridians*, like lines of longitude on an egg: each row runs
    // pole to pole and bows out by however far around the body it sits, so the
    // centre one is straight and the outermost hug the silhouette.

    /// Body length pole to pole, and half-width at its widest.
    ///
    /// A **spindle**, not an egg: tapering to a point at both ends and widest
    /// across the middle, at roughly 2.6:1. The first cut was an ovoid at 1.6:1
    /// and read as a seed — the animal is far longer and finer than that, and the
    /// length is what gives the comb rows room to be legible as rows.
    ///
    /// Capped by rotation rather than by the canvas edge, which is why this kind
    /// has a canvas of its own. It tumbles, so what has to fit is the circle the
    /// body sweeps, and that circle's radius is half the *length* — a tumbling
    /// shape can only ever use the inscribed circle and wastes the corners
    /// entirely. On the shared 32pt square that capped the body near 28pt however
    /// much canvas sat unused in the corners.
    ///
    /// At 40 the blunt outline sweeps 20.8pt against the 23pt the 46pt canvas
    /// affords. Note the caps push the sweep *past* half the length — the corner
    /// of a blunt end sits further from centre than a point on the axis would —
    /// so blunting the shape costs canvas as surely as lengthening it does.
    static let combJellyLength: CGFloat = 40
    static let combJellyHalfWidth: CGFloat = 8.0

    /// Canvas edge. Larger than the shared 32pt square for the reason above, and
    /// the second kind to need its own after `.salpChain` — but for the opposite
    /// reason. A chain wants length along the diagonal; this wants room to spin.
    static let combJellyTextureSize = CGSize(width: 46, height: 46)

    /// Control-point pull either side of the waist, as multiples of the
    /// half-width, and where along the body each sits.
    ///
    /// **The waist positions are what stop it being a leaf.** Pulled in toward
    /// the middle they make a lens whose sides curve continuously from end to
    /// end, which is a leaf however the ends are drawn. Pushed out toward the
    /// poles — as here — the flanks run close to parallel through the middle
    /// third and only turn near the caps, which is the animal's actual profile.
    /// The upper being slightly fuller puts the widest point a shade above
    /// centre, which it has and a symmetric capsule does not.
    static let combJellyUpperPull: CGFloat = 1.22
    static let combJellyLowerPull: CGFloat = 1.18
    static let combJellyUpperWaist: CGFloat = 0.68
    static let combJellyLowerWaist: CGFloat = 0.70

    /// Half-width of the blunt cap at each end, as a fraction of the body's, and
    /// how far the cap bows past the pole.
    ///
    /// **The other half of not being a leaf.** Without caps the two flanks meet
    /// on the axis at a cusp, and a shape that comes to a point at both ends is
    /// a leaf no matter what runs down the middle of it. The animal is blunt at
    /// both ends — squarer at the mouth, a little narrower at the aboral end.
    ///
    /// **These went up twice, and the first attempt is the instructive one.**
    /// Caps at a third of the body's width are a *rounded point*, not an end: the
    /// silhouette still tapered all the way out and still read as a leaf. Over
    /// half is what finally reads as an animal that stops.
    static let combJellyTopCap: CGFloat = 0.58
    static let combJellyBottomCap: CGFloat = 0.46
    static let combJellyCapBulge: CGFloat = 1.5

    /// Comb rows drawn, and how far around the body the outermost sits as a
    /// fraction of the half-width. Five is what a viewer sees of the eight.
    static let combJellyRowCount: Int = 5
    static let combJellyRowSpread: CGFloat = 0.80

    /// How far the rows stop short of each pole, as a fraction of length. Kept
    /// small: in the animal they run very nearly the whole body, and pulling them
    /// in leaves a blank cap at each end that reads as a seed husk.
    static let combJellyRowInset: CGFloat = 0.07

    /// Row stroke width, and the alpha the body is drawn at against the rows'
    /// full opacity. **The gap between them is most of the effect** — the body is
    /// a dim wash and the rows are what carries the colour, which is exactly how
    /// the animal photographs.
    static let combJellyRowWidth: CGFloat = 1.4
    static let combJellyBodyAlpha: CGFloat = 0.30

    // MARK: Maple

    /// Number of lobes on the maple silhouette. Five is momiji (*Acer
    /// palmatum*); the polar function derives the whole outline from this, so
    /// changing it genuinely changes the species rather than nudging the art.
    static let mapleLobes: Double = 5

    /// Exponent on the lobe function. Below 1 it fattens each lobe while
    /// keeping the cuts between them narrow and full-depth — so **lower is a
    /// more deeply incised leaf**, higher tends toward a plain pentagon. Around
    /// 0.35 reads as maple at the size this renders.
    static let mapleSharpness: Double = 0.35

    /// Angular width of the fan the lobes are drawn across, in radians —
    /// roughly 215°, centred on straight up. A maple leaf fans upward from its
    /// stem rather than closing into a full rosette, so sweeping the whole
    /// circle here would produce a snowflake instead.
    static let mapleFanSweep: Double = 215 * .pi / 180

    /// Maximum lobe radius, in points on the 32 pt canvas.
    static let mapleMaxRadius: Double = 14

    // MARK: Tomoe (whitewater)

    // 巴 — the comma-swirl. Not a flourish: tomoe is the traditional Japanese
    // rendering of a **whirlpool**, which is what water at the foot of a
    // cataract actually does. It replaced a tapered falling streak that was
    // physically wrong (a waterfall churns, it does not rain) and read as a
    // smear rather than an object.
    //
    // Being a swirl also drops a constraint the streak had: a streak must be
    // drawn pointing the way it travels, because `SKEmitterNode` never orients
    // a particle to its velocity. A tomoe reads at any rotation, so it is free
    // to spin — and the spin is the churn.

    /// Distance from the motif's centre to the spine of the curling tail.
    static let tomoeSpineRadius: CGFloat = 8

    /// Half-thickness of the tail at the head, tapering to nothing at the tip.
    static let tomoeHeadRadius: CGFloat = 4.5

    /// How far the tail wraps around the centre, in radians (~240°). Much less
    /// reads as a bean; much more and the tail closes on its own head.
    static let tomoeSweep: CGFloat = 4.2

    /// Points sampled along the tail's spine — the boundary is walked out one
    /// side and back the other, so this is the resolution of both.
    static let tomoeSampleCount = 44

    // MARK: Snow crystal

    // A 6-fold dendrite, so `snow-viewing` stops drawing the shared dot — it
    // was the theme's last plain-circle journey. Japan has drawn these
    // deliberately since 雪華図説 (Doi Toshitsura, 1832), which sets the bar
    // when tuning: the motif is expected to be *recognisable*.

    /// Length of a primary arm from the centre.
    static let crystalArmLength: CGFloat = 13

    /// Where the side branches meet each arm, as a fraction along it.
    static let crystalBranchPositions: [CGFloat] = [0.34, 0.58, 0.78]

    /// Each branch's length as a fraction of the arm. Shorter toward the tip,
    /// which is what makes a dendrite read as growth rather than as an emoji.
    static let crystalBranchLengths: [CGFloat] = [0.36, 0.26, 0.16]

    /// Angle a branch leaves its arm at, in radians (~55°).
    static let crystalBranchAngle: CGFloat = 0.96

    /// Stroke width. A dendrite is linear, so it is drawn rather than filled;
    /// this has to survive being scaled to roughly 14 pt on screen.
    static let crystalLineWidth: CGFloat = 2.0

    // MARK: Baitfish

    // The silhouette faces **left**, which is not arbitrary: `SKEmitterNode`
    // never orients a particle to its velocity, so heading is baked into the
    // texture, and the school is emitted and drifts leftward. A right-facing
    // fish would swim backwards.

    /// Snout, in points from the left edge of the 32 pt canvas.
    static let baitfishNoseX: CGFloat = 3

    /// Where the body ends and the caudal fin begins.
    static let baitfishTailJointX: CGFloat = 21

    /// Tip of the tail fin. Body-to-tail proportion is the only thing that
    /// still reads at ~7 pt; anything finer is below a pixel.
    static let baitfishTailTipX: CGFloat = 29

    /// Half-height of the body at its widest.
    static let baitfishBodyHalfHeight: CGFloat = 5.5

    /// Half-spread of the tail fin's fork at the tip.
    static let baitfishTailHalfSpread: CGFloat = 6

    /// How far the fork cuts back into the tail. Without it the fin is a
    /// triangle and the fish reads as an arrowhead.
    static let baitfishTailNotchDepth: CGFloat = 3.5

    /// Peak yaw of the tail-beat, in radians. Small on purpose — a distant
    /// school weaving, not a fish thrashing.
    static let baitfishYawAmplitude: CGFloat = 0.16

    /// Duration of a half tail-beat, in seconds.
    static let baitfishYawHalfBeat: TimeInterval = 0.28

    // MARK: Firefly blink

    /// Peak brightness of a firefly's blink. Named because it appears twice in
    /// the keyframe sequence and the two must match — a mismatched pair reads
    /// as a fade rather than a blink.
    static let fireflyPeakAlpha = 0.75

    /// Trough of the mid-life dip. Deliberately non-zero: a genji firefly's
    /// flash softens rather than cutting out, and a true zero makes the mote
    /// vanish and reappear, which reads as two particles.
    static let fireflyDipAlpha = 0.30

    // MARK: Samara (seedfall)
    //
    // A maple-key paddle: a seed lobe **fused into** a broad asymmetric blade.
    // The fusion is the whole design. Four earlier cuts drew a round seed on the
    // end of a tapering blade, and every one of them read as an exclamation
    // mark — that topology is punctuation whichever way up it sits, and a blade
    // that is widest where it attaches is the whitewater tomoe besides. So the
    // seed is part of the outline rather than a bead stuck to it, and the blade
    // is widest in its **outer** half.

    /// Half-width of the seed lobe.
    static let samaraSeedRadius: CGFloat = 3.6

    /// How far the lobe sits from the **canvas centre**. Load-bearing rather
    /// than cosmetic: `SKEmitterNode` rotates a particle about the texture's
    /// centre, so off-centre mass turns spin into an orbit — which is what a
    /// falling samara's autorotation actually looks like. Centre the lobe and
    /// the seed spins on the spot like a propeller boss.
    static let samaraSeedOffset: CGFloat = 7.5

    /// Lobe elongation along the blade axis. A circle here reads as a bead
    /// welded to a stick; an ovoid merges into the blade's root.
    static let samaraSeedElongation: CGFloat = 1.25

    /// Blade length from the lobe's centre.
    static let samaraWingLength: CGFloat = 18

    /// Peak half-width of the blade's bulging outer edge.
    static let samaraWingHalfWidth: CGFloat = 4.4

    /// Sideways lean of the blade tip. A **monotonic** lean, not a
    /// there-and-back bow: a `sin(πt)` camber returns to zero at the tip, which
    /// hooks the blade back over the seed and turns the silhouette into a comma.
    static let samaraWingCamber: CGFloat = 5.0

    /// Exponent that pushes the blade's widest point outward. Above 1 moves the
    /// bulge toward the tip (1.3 puts it near 60% of the way out); at 1 it sits
    /// at the middle and the blade starts reading as a leaf.
    static let samaraWingShoulder: CGFloat = 1.3

    /// Half-width of the blade's inner edge, which stays nearly straight. The
    /// asymmetry against `samaraWingHalfWidth` is what makes it a key rather
    /// than a symmetric lens.
    static let samaraLeadingEdge: CGFloat = 1.2

    // MARK: Raindrop (rainstrike)
    //
    // **The drop and its wake are two different objects now, and they have to
    // be**, because they move differently: the drop falls and the bubbles do
    // not. A bubble is shed at a depth and stays there (rising, very slowly);
    // only the drop travels.
    //
    // Every earlier cut drew both into one texture, which forces them to share
    // one motion — the whole column slid down with the drop, so the wake read as
    // an object being carried rather than as a track being left. No amount of
    // redrawing fixes that: a sprite translates as a unit. So `.rainstrike` is
    // now the **bubble** alone, emitted by a trail that rides each falling drop
    // and deposits its particles into the scene (`targetNode`), while the drop
    // itself is a plain sprite using `raindropBulbTexture`.
    //
    // Four earlier failures are still worth not repeating. As a single texture
    // this kind was a bulb over a tapering tail with beads below it — an
    // exclamation mark at every rotation, lean and bead placement tried — and
    // then a splash coronet, which drew the moment *after* the drop. The
    // silhouette lessons that survive the split: a wake must be visibly thinner
    // than the drop rather than tapered out of it; a wake correct on the canvas
    // can be invisible at the size it ships; and a wake of fixed length reads as
    // an object falling. The split answers the last one outright.

    /// The falling drop: tip-to-bottom height, width across the bulb, and where
    /// the flank reaches full width (0 at the tip, 1 at the bulb's equator).
    ///
    /// **A classic teardrop — point up, bulb down — and it replaced a plain
    /// circle.** The circle was the more honest physics: a drop suspended in
    /// water genuinely is a sphere. It was also unreadable, because at 10pt a
    /// circle is a dot and a dot says nothing about water. The iconic shape wins
    /// here; legibility beats accuracy for a silhouette this small.
    ///
    /// **It is safe to draw now in a way it was not before.** This kind failed
    /// four times as a bulb over a tapering tail, reading as an exclamation mark
    /// every time — but that was one composite texture, and the gap between bulb
    /// and tail is what made it punctuation. The drop is its own sprite now, with
    /// the wake as separate particles deposited in scene space, so there is no
    /// tail attached to it to form a glyph with.
    ///
    /// The tip points **up**, toward the wake, which is both what the reference
    /// photographs show and what makes drop and bubble column read as one thing.
    static let raindropBulbHeight: CGFloat = 14
    static let raindropBulbWidth: CGFloat = 10
    static let raindropBulbShoulder: CGFloat = 0.72

    /// Radius of one shed bubble. Floored by resolution rather than physics:
    /// below about 1pt on screen a feature stops resolving, which is the
    /// crystal's lesson, and these render near 2.5pt.
    static let raindropBubbleRadius: CGFloat = 5.0

    // MARK: Eye pair (eyeshine)
    //
    // Two narrow **vertical** almond lenses. Vertical is what reads reptile — a
    // caiman has a slit pupil, where a round one is a mammal and two circles are
    // the plain dot this whole rule exists to avoid.

    /// Half-height of one lens. Tall against its width: the slit is the point.
    static let eyeLensHalfHeight: CGFloat = 4.5

    /// Half-width of one lens at its widest.
    static let eyeLensHalfWidth: CGFloat = 1.6

    /// Centre-to-centre spacing of the pair. **The pairing is the recognition**,
    /// so this is the one number that decides whether the particle reads as an
    /// animal or as two unrelated specks.
    static let eyePairSpacing: CGFloat = 9

    /// Open-eye brightness. Named because it appears three times in the blink
    /// sequence and all three must match.
    static let eyeshinePeakAlpha = 0.85

    /// The blink's trough. Near-zero, unlike the firefly's softening dip: this
    /// is a lid closing, not a lamp dimming.
    static let eyeshineBlinkAlpha = 0.05

    // MARK: Lily petal (lilypetal)

    /// Length of the petal, claw to apex. Against `lilyPetalHalfWidth` this is
    /// an aspect of **2.0**, where the sakura petal's is 1.6.
    ///
    /// **An earlier cut ran this at 5.2 and that was simply the wrong plant.**
    /// *Victoria amazonica* carries dozens of broad **obovate** petals — narrow
    /// where they attach, widest past the middle, blunt at the tip. A 5.2:1
    /// strap is a sedge blade. The colour note was doing all the work of saying
    /// which flower this was, and the geometry was contradicting it.
    static let lilyPetalLength: CGFloat = 22

    /// Half-width at the widest point. Being *broad* is now the distinguisher
    /// from the sakura petal, along with the absence of a notch — the notch is
    /// the sakura signature, so its absence here is a statement rather than a
    /// missing detail.
    static let lilyPetalHalfWidth: CGFloat = 5.5

    /// Sideways bow along the length. Kept **well below** `lilyPetalHalfWidth`:
    /// on a broad blade the bow fights the asymmetric width profile and the left
    /// flank goes non-monotonic, which reads as a gourd rather than a petal. An
    /// early cut of the old strap used 3.5 against a 2.4 half-width and turned
    /// the whole thing into a crescent moon.
    static let lilyPetalCurl: CGFloat = 1.0

    /// Where the petal is widest, 0 at the claw and 1 at the apex. **Past the
    /// middle is what makes it obovate**; at 0.5 it is a symmetric lens and the
    /// shape stops belonging to this flower.
    static let lilyPetalWidestAt: CGFloat = 0.72

    /// Half-width at the claw and at the apex, as fractions of the widest point.
    ///
    /// **The apex fraction is the one that took iterating.** An obovate petal
    /// ends blunt, and blunt here means *barely narrowed*: at 0.55 the blade
    /// necks in and then rounds off, which reads as a gourd, and at 0.0 the tip
    /// is a point and the shape is a lance again — the exact thing this replaced.
    /// The claw is the opposite and genuinely tapers, so it stays small and takes
    /// no cap.
    static let lilyPetalBaseFraction: CGFloat = 0.10
    static let lilyPetalTipFraction: CGFloat = 0.90

    /// Peak rock of the petal, in radians.
    static let lilyPetalRockAmplitude: CGFloat = 0.22

    /// Duration of a half rock, in seconds.
    static let lilyPetalRockHalfBeat: TimeInterval = 1.1

    // MARK: Drifting creatures (driftingCreatures)
    //
    // Two silhouettes for the empty-tank layer — a jellyfish and an octopus. The
    // fish is **the existing `.baitfish`**, reused rather than redrawn, which is
    // also what fixes the style: these are built to match it, and it is about as
    // spare as a shape can be while still naming its animal — a lens body and a
    // forked triangle, two paths, no fins.
    //
    // So the rule for anything added here is *fewer marks, not more*. An earlier
    // cut of these carried a ruffled oral mass, four wobbling filaments and six
    // curling arms sampled at 21 points each; it was a different drawing language
    // sitting next to the fish, and detail at this size is mush regardless.
    //
    // They share the 32pt canvas with the baitfish so one `particleScale` renders
    // all three at the same size.
    //
    // **The octopus and the jellyfish are the pair at risk**: both are "a body
    // with things hanging off it", and simplifying makes that worse, not better.
    // Three things carry the difference and none is optional — the jelly's bell
    // is **wider than tall** while the octopus mantle is **taller than wide**;
    // the jelly's tentacles hang **inside** the bell's width while the octopus
    // arms splay to **twice** the mantle's; and the tentacles are parallel while
    // the arms radiate.

    /// Jellyfish bell: half-width, height, and where its rim sits on the canvas.
    /// Wider than tall — the first half of the octopus distinction.
    static let jellyBellHalfWidth: CGFloat = 10.5
    static let jellyBellHeight: CGFloat = 10
    static let jellyRimY: CGFloat = 14.5

    /// Tentacles: horizontal offset from centre and length. Three, parallel, and
    /// all within the bell's half-width — a tentacle reaching past the rim starts
    /// reading as an arm.
    static let jellyTentacles: [(offset: CGFloat, length: CGFloat)] = [
        (-5.4, 11), (0, 14), (5.4, 11),
    ]
    static let jellyTentacleHalfWidth: CGFloat = 2.4

    /// Octopus mantle: half-width, top and base on the canvas, and how far the
    /// underside bulges below the base. Taller than wide.
    static let octopusMantleHalfWidth: CGFloat = 5.8
    static let octopusMantleTopY: CGFloat = 3
    static let octopusMantleBaseY: CGFloat = 16.5
    static let octopusMantleBulge: CGFloat = 2.4

    /// The arms: angle from straight down, in radians, and length. Five rather
    /// than eight because at this size the far three are occluded anyway, and the
    /// outermost pair reaches about twice the mantle's half-width — that splay is
    /// the second half of the jellyfish distinction, so do not narrow it.
    static let octopusArms: [(angle: CGFloat, length: CGFloat)] = [
        (-1.257, 13), (-0.646, 14.5), (0, 14), (0.646, 14.5), (1.257, 13),
    ]
    static let octopusArmHalfWidth: CGFloat = 2.8

    // MARK: Electric spark
    //
    // The one texture here that belongs to a *creature* rather than to a
    // journey: the electric eel carries a permanent crackle wherever it is
    // raised, so this shape has to read against jungle green, indigo and violet
    // water alike rather than against one authored scene.
    //
    // **Stroked, on the snow crystal's precedent** — a discharge is a path
    // through water, and a filled bolt is the `bolt.fill` dingbat, which the
    // species already wears as its placeholder glyph and which reads as UI
    // chrome rather than as electricity.
    //
    // The fork is what keeps it out of the alphabet. A bare three-segment
    // zigzag is a `Z` or an `N` at the wrong rotation, and this kind spins
    // freely, so it would present as a letter some of the time; nothing in the
    // alphabet branches. Same class of problem as the raindrop's exclamation
    // mark, fixed the same way — change the topology, not the numbers.

    /// Tip-to-tip length of the main arc, along the canvas's y axis. Bounded so
    /// the whole silhouette — kinks, fork and stroke caps included — stays
    /// inside the 32 pt canvas's inscribed circle: particles take a full
    /// rotation range, and anything outside that circle clips at some angles
    /// and not others, which reads as flicker rather than as a crop.
    static let sparkSpan: CGFloat = 22

    /// Lateral swing of a kink, scaling `sparkKinkOffsets` below.
    static let sparkKick: CGFloat = 4.5

    /// The zigzag, as multiples of `sparkKick` at four evenly spaced points
    /// along the span. Deliberately **not** symmetric: a clean out-and-back is
    /// the letter this shape is trying not to be, and real discharge paths do
    /// not retrace themselves.
    static let sparkKinkOffsets: [CGFloat] = [-0.3, 1.0, -1.0, 0.45]

    /// Which vertex the fork leaves from (index into `sparkKinkOffsets`). The
    /// third, so the branch sits past the middle where there is room for it to
    /// clear the rest of the arc. It must be an *interior* vertex — the branch
    /// is aimed off the segment continuing from it, so the last one has no
    /// heading to turn from; the builder clamps rather than trusting this.
    static let sparkForkVertex = 2

    /// Fork length, as a fraction of `sparkSpan`. Short — a branch as long as
    /// the arc reads as two sparks crossing.
    static let sparkForkLength: CGFloat = 0.34

    /// How far the fork turns off the arc's own heading, in radians (~52°).
    /// Shallower and it looks like a wobble in the main path; steeper and it
    /// doubles back across it.
    static let sparkForkAngle: CGFloat = 0.9

    /// Stroke width. Same reasoning as `crystalLineWidth`, and tighter: the
    /// spark renders around 11 pt, so this is barely over a point on screen and
    /// thinning it loses the shape to the downsample entirely.
    static let sparkLineWidth: CGFloat = 2.0

    /// The eased 0...1 ramp the fish's body and the lily petal's width profile
    /// are both built from.
    ///
    /// **It lives here, outside the `@MainActor` factory, and that is not a
    /// stylistic choice.** A texture is a `static let` whose initializer runs
    /// lazily in a *nonisolated* context, so it cannot call a main-actor-isolated
    /// method — which is the same reason this whole type sits outside the factory.
    /// Hoisting a helper onto the factory instead is the mistake to avoid; it
    /// compiles everywhere except from inside a texture, which is the only place
    /// it is wanted.
    static func smoothstep(_ x: CGFloat) -> CGFloat {
        let x = max(0, min(1, x))
        return x * x * (3 - 2 * x)
    }
}

/// The single factory for every `SKEmitterNode` in the app: one configuration
/// per `ParticleKind` for the journeys' ambient layers, plus the handful of
/// assets that vocabulary does not cover — `raindropBulbTexture`, which the rain
/// curtain hangs on a sprite, and `makeElectricSpark`, which belongs to a
/// creature rather than to a scene.
///
/// **This used to be two files.** `CreatureSimulation/ParticleEmitters.swift`
/// and `TankBackground/AmbientEmitterConfig.swift` were verbatim copies of one
/// another, and the second one's header asked every future change to be
/// mirrored by hand. That held for the six original kinds and stopped being
/// reasonable the moment a theme arrived wanting four new ones: eight
/// configure functions plus two procedural textures, authored twice, with the
/// two copies free to drift in every value that isn't load-bearing enough for
/// someone to notice. Both call sites depend on `SharedUI`, which is the only
/// target below both of them that can hold view-layer code, so the factory
/// lives here and the duplicate pair is gone.
///
/// Lives in `SharedUI` rather than `Models` because an `SKEmitterNode` is
/// rendering, not domain data — `Models` is the bottom of the DAG and stays
/// free of UIKit and SpriteKit.
///
/// The watch and complication targets also link `SharedUI`, and the watch app
/// reads this through `StaticParticleField`: its glance draws a still frame of
/// the tank's particles, as the home-screen widget does. Nothing on the wrist
/// runs an emitter, though. An emitter is built there only to be read, for the
/// texture and the numbers a still frame needs, which is why every texture
/// draws through `ProceduralImage` rather than `UIGraphicsImageRenderer`: the
/// renderer does not exist on watchOS.
///
/// Every texture here is **procedural** — generated in code, never an image
/// asset — so a new particle shape costs no bundle weight and no art
/// pipeline. Most use `particleColorBlendFactor = 1.0` to tint a white mask.
/// The shrimp keep their painted ivory shell and dark details at blend 0;
/// both the live and still renderers preserve those colours.
///
/// The scene calls `make(kind:)` once when the active particle kind changes
/// (cached against the driver's `lastParticleKind` so successive same-kind
/// segments don't recreate the emitter), then sets `particleBirthRate` and the
/// motion profile per render tick to land the kind on the particle standard.
///
/// `@MainActor` because `SKEmitterNode.init()` and every property setter is
/// main-actor-isolated under Swift 6 strict concurrency. Both call sites
/// already run on main, so the isolation matches reality without changing
/// behavior.
@MainActor
public enum ParticleEmitterFactory {

    /// Returns a configured emitter for the given particle kind. Caller is
    /// responsible for adding it to the scene tree and updating birth rate
    /// + speed each tick from `ParticleConfig`.
    public static func make(kind: ParticleKind) -> SKEmitterNode {
        let emitter = SKEmitterNode()
        emitter.particleTexture = sharedDotTexture
        emitter.particlePositionRange = CGVector(dx: 320, dy: 320)
        emitter.zPosition = -1   // Sit behind the creature, in front of backdrop.

        switch kind {
        case .bubbles:
            configureBubbles(emitter)
        case .combJelly:
            configureCombJelly(emitter)
        case .salpChain:
            configureSalpChain(emitter)
        case .duckweed:
            configureDuckweed(emitter)
        case .marineSnow:
            configureMarineSnow(emitter)
        case .bioluminescence:
            configureBioluminescence(emitter)
        case .moonlight:
            configureMoonlight(emitter)
        case .fireflies:
            configureFireflies(emitter)
        case .petals:
            configurePetals(emitter)
        case .leaves:
            configureLeaves(emitter)
        case .snow:
            configureSnow(emitter)
        case .whitewater:
            configureWhitewater(emitter)
        case .baitfish:
            configureBaitfish(emitter)
        case .seedfall:
            configureSeedfall(emitter)
        case .rainstrike:
            configureRainstrike(emitter)
        case .shrimp:
            configureShrimp(emitter)
        case .eyeshine:
            configureEyeshine(emitter)
        case .lilypetal:
            configureLilyPetal(emitter)
        case .driftingCreatures:
            configureDriftingCreatures(emitter)
        }

        return emitter
    }

    /// A crackle of electric discharge, for the creature that carries one.
    ///
    /// **Deliberately not a `ParticleKind`.** Every case of that enum is a
    /// journey's ambient layer: authored on a keyframe, driven by
    /// `ParticleConfig`, and drawn at the renderer's one standard density and
    /// pace so no scene reads busier than another. This is none of those
    /// things - it belongs to the *electric eel* rather than to a scene, it
    /// follows the creature around the tank, and it crackles at its own rate
    /// around a body, which a standard priced for a field across the whole scene
    /// would flatten into a few slow motes. Adding a case would also have put it
    /// in the journey picker's icon table, where a creature effect has nothing
    /// to name. It follows `raindropBulbTexture` instead: a factory-owned asset
    /// that the kind vocabulary does not cover.
    ///
    /// The caller owns two things this cannot know: where the creature is (set
    /// `position` per frame) and how big it is (`particlePositionRange`, so the
    /// field frames the body at whatever the tank has scaled it to). Set
    /// `targetNode` to the scene as well — sparks should stay where they were
    /// shed while the creature swims on, the same mechanism the rain curtain's
    /// wake uses. Without it every live particle is dragged along by the
    /// emitter and the crackle looks glued to the fish.
    ///
    /// **The birth rates below are paired with that spawn box** — see
    /// `ElectricAura.reach`. A rate is particles per second and what is
    /// read is particles per *area*, so the two only mean anything together:
    /// widen the field alone and the same sparks spread thinner until the effect
    /// looks like it is failing, rather than looking bigger.
    ///
    /// - Parameter reduceMotion: when true, returns the calm variant. The
    ///   requirement here is stronger than the usual vection argument — a fast
    ///   crackle is a flashing light, and this one is permanent rather than a
    ///   one-shot flourish — but the cue is *kept* rather than suppressed,
    ///   because it is how this species is recognised. So what drops is the
    ///   flicker rate and not the field: roughly a third as many sparks are born
    ///   per second, each lives three times as long and drifts a quarter as
    ///   fast, and each fades in and out instead of snapping on. About as many
    ///   are on screen at any moment as before; far fewer of them are *changing*.
    public static func makeElectricSpark(reduceMotion: Bool) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = Self.electricSparkTexture
        // Pale cyan-white. The one colour that survives every water this eel can
        // be raised over — Amazon runs jungle green on two journeys, indigo on a
        // third and violet on the last — because additive blending pushes it to
        // white against all four rather than mixing with any of them.
        e.particleColor = UIColor(red: 0.65, green: 0.92, blue: 1.00, alpha: 1.0)
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .add
        e.particleScale = 0.5
        e.particleScaleRange = 0.18
        // No correct way up for a discharge, and one texture serves every
        // particle — without a random start the whole field faces one way and
        // reads as a printed motif, the same trap the marine-snow floc records.
        e.particleRotationRange = .pi * 2
        // Sparks arc off in every direction and barely travel: an arc is over
        // before it has gone anywhere, and it neither rises nor falls.
        e.emissionAngleRange = .pi * 2
        e.xAcceleration = 0
        e.yAcceleration = 0

        if reduceMotion {
            e.particleBirthRate = 27
            e.particleLifetime = 1.1
            e.particleLifetimeRange = 0.3
            e.particleSpeed = 3
            e.particleSpeedRange = 2
            // Eased both ways, with no snap: the fade *is* the accommodation, so
            // a mote grows and dims rather than appearing.
            e.particleAlphaSequence = SKKeyframeSequence(
                keyframeValues: [0.0, 0.55, 0.5, 0.0],
                times: [0.0, 0.30, 0.65, 1.0]
            )
        } else {
            e.particleBirthRate = 89
            e.particleLifetime = 0.34
            e.particleLifetimeRange = 0.16
            e.particleSpeed = 12
            e.particleSpeedRange = 9
            // A sequence rather than `particleAlphaSpeed`, on the firefly's
            // precedent, and for the opposite reason: the firefly needed to fade
            // *in*, this one needs to arrive already lit. Peak lands two frames
            // after birth and the rest is decay, which is the whole difference
            // between a discharge and a glow. Setting the sequence makes
            // SpriteKit ignore `particleAlpha` and `particleAlphaSpeed`
            // entirely, so the brightness lives in these values.
            e.particleAlphaSequence = SKKeyframeSequence(
                keyframeValues: [0.0, 1.0, 0.0],
                times: [0.0, 0.10, 1.0]
            )
        }
        return e
    }

    /// Extra tints a kind is drawn in, beyond the one its `configure` sets.
    ///
    /// **`particleColor` is a property of the emitter, not the particle**, so a
    /// single emitter cannot give its particles different colours. The per-channel
    /// `particleColorRedRange` family does vary colour per particle, but it varies
    /// it *continuously* around one base — which yields a smear through every
    /// intermediate mix, not a handful of distinct animals. A kind that wants
    /// discrete colours therefore has to be drawn as several emitters, and this is
    /// the list of them.
    ///
    /// Empty means "one emitter, coloured by `configure`", which is every kind but
    /// one. The renderer splits the birth rate across whatever it gets back, so
    /// adding a tint changes the mix on screen and not the density.
    /// The textures a kind is drawn as, when one kind is several *shapes*.
    ///
    /// The shape counterpart to `tintVariants`, and it works the same way: the
    /// renderer draws one emitter per entry and **splits the birth rate between
    /// them**, so adding a shape changes what is on screen without changing how
    /// much of it there is. Empty means the kind draws its single authored
    /// texture.
    ///
    /// Only `.driftingCreatures` uses it. A kind is normally one silhouette on
    /// purpose — that is what makes a journey's layer recognisable — and this
    /// exists for the one layer whose subject is *variety* rather than a species.
    public static func shapeVariants(for kind: ParticleKind) -> [SKTexture] {
        switch kind {
        case .driftingCreatures:
            // The fish is `.baitfish`'s own texture, reused rather than
            // redrawn. It is the style reference for the other two, so drawing a
            // second fish would have meant maintaining two answers to the same
            // question — and the reef never shows this layer, so nothing sees
            // them together.
            return [baitfishTexture, jellyfishTexture, octopusTexture]
        default:
            return []
        }
    }

    public static func tintVariants(for kind: ParticleKind) -> [UIColor] {
        switch kind {
        case .lilypetal:
            // *Victoria amazonica* opens **white on its first night** and is
            // **pink by its second** — one bloom does both, a night apart, so a
            // pond in flower carries both at once. This is not one colour in
            // variations; it is two states of the same flower, which is exactly
            // what a tint split is for.
            //
            // Both stay light against the journey's violet water (V24–68% in
            // Light, V9–26% in Dark). The rose sits near hue 338°, some 40–50°
            // off the water, so it separates on hue as well as on value — a
            // faithful second-night magenta would be the water's own colour.
            return [
                UIColor(red: 1.00, green: 0.98, blue: 0.96, alpha: 1.0),  // first night, white
                UIColor(red: 1.00, green: 0.66, blue: 0.80, alpha: 1.0),  // second night, rose
            ]
        case .combJelly:
            // Ctenophore comb rows refract light into colour, and which colour
            // depends only on the angle you catch one at — so a field of them is
            // genuinely several colours at once rather than one species in
            // variations. Two of these are complementary to the journey's
            // cyan-navy water and carry hardest; the violet is the quiet one that
            // keeps the set from reading as decoration.
            return [
                UIColor(red: 0.88, green: 0.36, blue: 0.76, alpha: 1.0),  // magenta
                UIColor(red: 0.97, green: 0.80, blue: 0.42, alpha: 1.0),  // amber
                UIColor(red: 0.72, green: 0.62, blue: 0.98, alpha: 1.0),  // violet
            ]
        default:
            return []
        }
    }

    // MARK: - Per-kind configurations

    /// Rising spherical bubbles. The default for the three original "default"
    /// journeys — small, fast-rising, additive blend so they read crisp
    /// against any backdrop color.
    private static func configureBubbles(_ e: SKEmitterNode) {
        e.particleColor = .white
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .add
        e.particleAlpha = 0.6
        e.particleAlphaRange = 0.3
        e.particleAlphaSpeed = -0.4
        e.particleScale = 0.9
        e.particleScaleRange = 0.3
        e.particleSpeed = 30
        e.particleSpeedRange = 15
        e.emissionAngle = .pi / 2     // Straight up.
        e.emissionAngleRange = .pi / 6
        e.particleLifetime = 4.0
        e.particleLifetimeRange = 1.5
        e.yAcceleration = 8           // Gentle rise above natural buoyancy.
    }



    /// Marine snow — falling organic detritus, the signature of the marine-snow
    /// journey. A cool-white, wide-size-range snowfall over the cold slate
    /// palette: bigger, denser, and a touch faster than a suspended drift so it
    /// reads as real snow rather than a few pale specks.
    ///
    /// Note this is **detritus sinking through still deep water**, not weather:
    /// the near-vertical `.pi / 8` spread and absent `xAcceleration` are what
    /// make it read that way, and are exactly why the Satoyama winter journey
    /// gets its own `.snow` rather than reusing this (see `configureSnow`).
    private static func configureMarineSnow(_ e: SKEmitterNode) {
        e.particleTexture = Self.flocTexture
        e.particleColor = UIColor(red: 0.88, green: 0.92, blue: 1.0, alpha: 1.0)  // cool white, matches the slate palette.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha
        e.particleAlpha = 0.55
        e.particleAlphaRange = 0.2
        e.particleAlphaSpeed = -0.04
        e.particleScale = 0.9         // Bigger flakes...
        e.particleScaleRange = 0.22   // ...with a wide size spread so it reads as real snowfall.
        e.particleSpeed = 11
        e.particleSpeedRange = 6
        e.emissionAngle = -.pi / 2    // Strictly downward.
        e.emissionAngleRange = .pi / 8   // A little lateral variance so flakes aren't a rigid column.
        e.particleLifetime = 11.0
        e.particleLifetimeRange = 4.0
        e.yAcceleration = -5          // A touch heavier sink than a suspended drift.
        // One texture serves every particle, so without this the same lumps face
        // the same way on every floc and the field reads as a printed motif
        // rather than as debris. The slow turn is what real aggregates do as they
        // sink; the random start is what makes the single shape look like many.
        e.particleRotationRange = 2 * .pi
        e.particleRotationSpeed = 0.06
    }

    /// Glowing motes — bioluminescent plankton. Cyan tint, additive blend
    /// over the soft `glowTexture` so each particle reads as a halo with
    /// falloff rather than a discrete bright dot. Used by the
    /// `bioluminescent-drift` journey.
    private static func configureBioluminescence(_ e: SKEmitterNode) {
        // Override the default `sharedDotTexture` with the radial-gradient
        // glow sprite. Under `.add` blend mode the falloff is what produces
        // the actual bloom.
        e.particleTexture = Self.glowTexture
        e.particleColor = UIColor(red: 0.3, green: 0.85, blue: 1.0, alpha: 1.0)
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .add    // Additive — reads as glow against dark backgrounds.
        e.particleAlpha = 0.8
        e.particleAlphaRange = 0.3
        e.particleAlphaSpeed = -0.2
        // Scale chosen so the bright core stays comparable to the prior
        // hard-dot particle (~4 pt across) while the halo extends a couple
        // of points beyond. The glow texture is 32 pt vs the dot's 12 pt,
        // so a smaller scale here keeps the visible centre tight.
        e.particleScale = 0.9
        e.particleScaleRange = 0.2
        e.particleScaleSpeed = 0.05   // Slight grow over lifetime.
        e.particleSpeed = 12
        e.particleSpeedRange = 6
        e.emissionAngle = 0
        e.emissionAngleRange = 2 * .pi   // All directions.
        e.particleLifetime = 5.0
        e.particleLifetimeRange = 2.0
    }

    /// Cool moonlight glints — pale silver-white motes catching the light on
    /// a reef after dark. Shares the soft `glowTexture` + additive blend of
    /// `.bioluminescence` so it reads as a gentle glow, but a silver-white
    /// (near-white with a faint blue cast) tint instead of cyan, dimmer,
    /// smaller, and slower — so the moonlit reef is clearly not the abyssal
    /// bioluminescent drift. Used by the `moonlit-reef` journey.
    private static func configureMoonlight(_ e: SKEmitterNode) {
        e.particleTexture = Self.glowTexture
        e.particleColor = UIColor(red: 0.82, green: 0.88, blue: 1.0, alpha: 1.0)  // silver-white, faint blue cast.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .add       // Additive glow, like moonlight catching motes.
        e.particleAlpha = 0.55           // Softer than biolum's 0.8 — glints, not bright plankton.
        e.particleAlphaRange = 0.25
        e.particleAlphaSpeed = -0.15
        e.particleScale = 0.9           // Smaller, tighter glints than the biolum halo.
        e.particleScaleRange = 0.15
        e.particleScaleSpeed = 0.02      // Barely grow over lifetime.
        e.particleSpeed = 7              // Slow, suspended shimmer.
        e.particleSpeedRange = 4
        e.emissionAngle = 0
        e.emissionAngleRange = 2 * .pi   // Drift in all directions.
        e.particleLifetime = 7.0         // Linger longer than biolum for a calm feel.
        e.particleLifetimeRange = 2.5
        e.yAcceleration = -1             // The faintest settling drift.
    }


    /// A mat of duckweed drifting across still water — the signature of a pond
    /// quiet enough for it to sit undisturbed.
    ///
    /// It replaced `.pollen` on `quiet-pond`, which rendered at 3.6pt on the
    /// shared dot: joint-smallest in the catalog and exactly the generic circle
    /// the shaped kinds exist to get away from. `.pollen` outlasted that change
    /// on `sunset-reef` alone, and was removed when `.salpChain` took that
    /// journey too.
    ///
    /// **It floats, so `yAcceleration` is zero.** Every other drifting kind
    /// sinks a little; this one is defined by not doing that, and a duckweed mat
    /// that settles downward is just a leaf.
    ///
    /// **Rotation is bounded rather than free.** Petals and leaves tumble
    /// because a petal has no correct way up, but a frond's roots hang beneath
    /// it — so this gets a small spread of initial tilt and a turn slow enough
    /// that a root never swings far from vertical over a whole lifetime.
    private static func configureDuckweed(_ e: SKEmitterNode) {
        e.particleTexture = Self.duckweedTexture
        // Bright yellow-green. Pushed well toward yellow on purpose: Freshwater
        // is cool green-blue water, and a botanically honest green would sink
        // into it — the same reason `.pollen` reads here at all.
        e.particleColor = UIColor(red: 0.71, green: 0.86, blue: 0.38, alpha: 1.0)
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha
        e.particleAlpha = 0.85           // Solid little leaves, not motes.
        e.particleAlphaRange = 0.12
        e.particleAlphaSpeed = -0.03
        e.particleScale = 0.9            // ~29pt.
        e.particleScaleRange = 0.16
        e.particleSpeed = 5              // Barely moving. The pond is the point.
        e.particleSpeedRange = 2.5
        e.emissionAngle = .pi            // Sideways, leftward.
        e.emissionAngleRange = .pi / 6   // Narrow: calm water fans very little.
        e.particleLifetime = 11.0        // Long — a floating mat crosses slowly.
        e.particleLifetimeRange = 3.0
        e.yAcceleration = 0              // It floats. See above.
        e.xAcceleration = -2             // Its own drift, and all of its sideways motion.
        e.particleRotationRange = 0.5    // ±14° of initial tilt...
        e.particleRotationSpeed = 0.05   // ...and a turn too slow to invert a root.
    }

    /// A chain of salps drifting through warm dusk water — the dusk member of the
    /// reef trio, between the daytime `.baitfish` school and the night's
    /// `.moonlight` glints.
    ///
    /// It replaced `.pollen`, which drew the shared dot and left the reef's one
    /// premium dusk scene looking like the generic layer. Salps are the honest
    /// answer to what actually drifts there: transparent, passive, and lit from a
    /// low sun rather than glowing on their own.
    ///
    /// **Pale and near-white rather than gold.** The water here runs a warm
    /// golden band, so a gold particle would vanish into it — the same trap
    /// duckweed's colour had to dodge on green water. Glassy zooplankton reads
    /// brighter than what it drifts through, which is both true and legible.
    private static func configureSalpChain(_ e: SKEmitterNode) {
        e.particleTexture = Self.salpChainTexture
        e.particleColor = UIColor(red: 0.98, green: 0.95, blue: 0.87, alpha: 1.0)  // glassy cream.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha     // Transparent, not luminous.
        // Multiplies the mask's own two opacities, so it sets both at once: the
        // tube lands near 0.2 and the nuclei near 0.5. Raise it and the whole
        // chain firms up; raise `salpTubeAlpha` instead to keep the nuclei where
        // they are and bring only the body forward.
        e.particleAlpha = 0.5            // Gelatinous — you see the water through it.
        e.particleAlphaRange = 0.15
        e.particleAlphaSpeed = -0.03
        e.particleScale = 0.9
        e.particleScaleRange = 0.2
        e.particleSpeed = 6              // Passive drift; salps do not chase anything.
        e.particleSpeedRange = 3
        e.emissionAngle = .pi            // Sideways, leftward.
        e.emissionAngleRange = .pi / 5
        e.particleLifetime = 11.0        // Long: a chain crosses the frame slowly.
        e.particleLifetimeRange = 3.0
        e.yAcceleration = -1             // Near-neutral buoyancy, sinking barely.
        e.xAcceleration = -2             // Its own drift, and all of its sideways motion.
        // Free tumble, unlike duckweed. A chain has no correct way up — nothing
        // hangs off it — so it is under none of the constraints the roots impose.
        e.particleRotationRange = 2 * .pi
        e.particleRotationSpeed = 0.12
    }

    /// A comb jelly rising through the twilight zone — the Deep Sea descent's
    /// layer, replacing the plain `.bubbles` dot it drew before.
    ///
    /// **It rises, and that is the mechanic rather than decoration.** The scene
    /// is a descent, and nothing on screen actually moves the creature: what
    /// sells the sinking is a layer travelling upward past it. Flip
    /// `yAcceleration` negative and the journey stops depicting the one thing it
    /// is named for.
    ///
    /// A ctenophore was picked over the alternatives partly because its comb rows
    /// refract light into colour, which is also why it is drawn in three tints —
    /// see `tintVariants(for:)`. That refraction originally paired with the
    /// journey's `.twilight` shafts; the shafts have since gone, and the colours
    /// now carry the idea on their own.
    private static func configureCombJelly(_ e: SKEmitterNode) {
        e.particleTexture = Self.combJellyTexture
        // The first of three tints. `tintVariants(for:)` lists all of them and the
        // renderer draws one emitter per entry, overwriting this — so what is set
        // here is the fallback for any caller that builds an emitter directly,
        // such as a one-shot burst, rather than the colour the journey shows.
        //
        // Magenta leads because it is complementary to this journey's cyan-navy
        // water and reads harder than anything else could. It also separates
        // cleanly from the two siblings sharing its picker: `.bioluminescence` is
        // cyan and `.marineSnow` a cool white, and all three drift over blue.
        //
        // One tint has to serve both opacities in the mask, so the body renders as
        // a dim wash of the same magenta and the rows as the full-strength line.
        // Over navy that dim wash reads violet, which is the photograph.
        e.particleColor = UIColor(red: 0.88, green: 0.36, blue: 0.76, alpha: 1.0)
        e.particleColorBlendFactor = 1.0
        // Not additive, though it glows in every photograph of one. `.bioluminescence`
        // owns the additive glow in this theme, and an additive comb jelly would be
        // indistinguishable from it at a glance. Saturated magenta at high alpha on
        // navy carries the same read without taking a sibling's signature.
        e.particleBlendMode = .alpha
        e.particleAlpha = 0.7
        e.particleAlphaRange = 0.15
        e.particleAlphaSpeed = -0.02
        e.particleScale = 0.9
        e.particleScaleRange = 0.2
        e.particleSpeed = 5              // Barely swimming; buoyancy carries it.
        e.particleSpeedRange = 2.5
        e.emissionAngle = .pi / 2        // Upward — see above.
        e.emissionAngleRange = .pi / 6
        e.particleLifetime = 9.0
        e.particleLifetimeRange = 3.0
        e.yAcceleration = 4              // Keeps rising, gently.
        e.xAcceleration = 0              // No drift of its own.
        // Free orientation but a lazy turn. The body is symmetric about its axis
        // and the rows run along it, so unlike duckweed there is nothing that has
        // to stay pointing anywhere.
        e.particleRotationRange = 2 * .pi
        e.particleRotationSpeed = 0.08
    }

    // MARK: Satoyama kinds

    /// Fireflies rising off a summer stream — the signature of `firefly-dusk`,
    /// and the **only kind in the catalog that rises rather than falls or
    /// hangs** (`yAcceleration` +2). Yellow-green over the soft `glowTexture`
    /// with additive blend, so a mote is a halo rather than a hard dot.
    ///
    /// This is also the first kind to use `particleAlphaSequence`. Every other
    /// kind fades linearly out via `particleAlphaSpeed`, which pops a particle
    /// in at full brightness — acceptable for a bubble and wrong for a firefly,
    /// which has to fade *in* as well. The sequence additionally dips and
    /// re-brightens once mid-life, so each mote reads as a slow blink rather
    /// than a lamp: genji fireflies flash on a famously regular rhythm (roughly
    /// every 4 seconds in eastern Japan, every 2 in the west), and one dip over
    /// a ~4s lifetime lands in that band. Setting the sequence makes SpriteKit
    /// ignore `particleAlpha` / `particleAlphaRange` / `particleAlphaSpeed`
    /// entirely, so the peak alpha lives in the sequence values, not above.
    private static func configureFireflies(_ e: SKEmitterNode) {
        e.particleTexture = Self.glowTexture
        e.particleColor = UIColor(red: 0.78, green: 0.95, blue: 0.35, alpha: 1.0)  // yellow-green firefly glow.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .add
        e.particleAlphaSequence = SKKeyframeSequence(
            keyframeValues: [
                0.0,
                ShapeMetrics.fireflyPeakAlpha,
                ShapeMetrics.fireflyDipAlpha,
                ShapeMetrics.fireflyPeakAlpha,
                0.0,
            ],
            times: [0.0, 0.20, 0.45, 0.70, 1.0]
        )
        e.particleScale = 0.9
        e.particleScaleRange = 0.10
        e.particleSpeed = 6              // Slow, wandering — they are not in a hurry.
        e.particleSpeedRange = 3
        e.emissionAngle = .pi / 2        // Biased upward, off the water.
        e.emissionAngleRange = .pi       // ...but wide enough to wander sideways.
        e.particleLifetime = 4.0
        e.particleLifetimeRange = 1.5
        e.yAcceleration = 2              // The one kind that rises.
    }

    /// 花筏 — clumps of sakura petals rafting on the water, the signature of
    /// `petal-raft`. Pale rose over the procedural `petalRaftTexture`.
    ///
    /// **This drifts sideways; it does not fall.** The journey's name is the
    /// specification: 花筏 is the raft petals form *once they are on the water*,
    /// while petals falling through the air are 花吹雪 — a different word for a
    /// different phenomenon. The first cut drew single petals dropping, which
    /// made the scene a blossom blizzard wearing the raft's name. Emission is
    /// therefore horizontal, `yAcceleration` is nearly nothing (a raft floats),
    /// and the rotation is a lazy turn rather than a tumble.
    ///
    /// Long-lived (10s ± 3) and slow, because a raft lingers and crosses the
    /// frame. Alpha blend, not additive: petals are opaque objects catching
    /// light, not glows.
    private static func configurePetals(_ e: SKEmitterNode) {
        e.particleTexture = Self.petalRaftTexture
        e.particleColor = UIColor(red: 0.97, green: 0.82, blue: 0.86, alpha: 1.0)  // pale sakura rose.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha
        e.particleAlpha = 0.78
        e.particleAlphaRange = 0.15
        e.particleAlphaSpeed = -0.03
        e.particleScale = 0.9
        e.particleScaleRange = 0.18
        e.particleSpeed = 6              // An unhurried drift, not a fall.
        e.particleSpeedRange = 3
        e.emissionAngle = .pi            // Sideways, leftward - rafting.
        e.emissionAngleRange = .pi / 5
        e.particleLifetime = 10.0        // Long: rafts linger and cross the frame.
        e.particleLifetimeRange = 3.0
        e.yAcceleration = -1             // Barely sinks. A raft floats.
        e.xAcceleration = -3             // Its own drift, and all of its sideways motion.
        e.particleRotationRange = 2 * .pi   // Random initial orientation...
        e.particleRotationSpeed = 0.18      // ...and a lazy turn, not a tumble.
    }

    /// Momiji leaves falling — the signature of `maple-fall` (紅葉). Burnt
    /// orange-red over the procedural `mapleTexture`.
    ///
    /// The heaviest, largest and fastest-tumbling of the three falling kinds:
    /// a maple leaf outweighs a petal and a snowflake both. `particleRotation*`
    /// matters more here than anywhere else — a five-lobed silhouette that
    /// doesn't rotate reads as a static sprite sliding down the screen, which
    /// is the exact failure the shaped texture exists to avoid.
    private static func configureLeaves(_ e: SKEmitterNode) {
        e.particleTexture = Self.mapleTexture
        e.particleColor = UIColor(red: 0.85, green: 0.35, blue: 0.18, alpha: 1.0)  // burnt momiji orange-red.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha
        e.particleAlpha = 0.75
        e.particleAlphaRange = 0.2
        e.particleAlphaSpeed = -0.05
        e.particleScale = 0.9
        e.particleScaleRange = 0.20
        e.particleSpeed = 10
        e.particleSpeedRange = 5
        e.emissionAngle = -.pi / 2
        e.emissionAngleRange = .pi / 3
        e.particleLifetime = 9.0
        e.particleLifetimeRange = 3.0
        e.yAcceleration = -6             // Heavier than a petal.
        e.xAcceleration = 3
        e.particleRotationRange = 2 * .pi
        e.particleRotationSpeed = 1.0    // The fastest tumble of the three.
    }

    /// Snowfall over a frozen pond — the signature of `snow-viewing` (雪見).
    /// Near-white 6-fold crystals on the procedural `snowCrystalTexture`.
    ///
    /// This was the theme's **last plain-dot journey**: it drew the shared
    /// circle while every other Satoyama scene had a silhouette of its own. A
    /// dendrite is a recognisable object where a disc is not, which is the
    /// whole difference between weather and confetti.
    ///
    /// **Deliberately not `.marineSnow`.** That kind's `.pi / 8` spread and
    /// absent `xAcceleration` describe detritus sinking through still deep
    /// water; weather needs the opposite. Here the spread is `±.pi / 2.5`, the
    /// fall is the fastest in the catalog (14 ± 9) and `xAcceleration` is 6 —
    /// wind-driven, not settling. Reusing the marine emitter would also have
    /// made Satoyama's winter scene and the Deep Sea abyss share a look
    /// outright, which is precisely what per-journey particle kinds exist to
    /// prevent.
    private static func configureSnow(_ e: SKEmitterNode) {
        e.particleTexture = Self.snowCrystalTexture
        e.particleColor = UIColor(red: 0.97, green: 0.98, blue: 1.0, alpha: 1.0)  // near-white, faintest cool cast.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha
        e.particleAlpha = 0.85           // The most opaque kind — snow reads solid.
        e.particleAlphaRange = 0.15
        e.particleAlphaSpeed = -0.05
        // Larger than the old dot had to be: a dendrite's branches are strokes,
        // and below roughly 12 pt on screen they stop resolving and the crystal
        // collapses back into the blob it replaced.
        e.particleScale = 0.9
        e.particleScaleRange = 0.20      // Wide spread: near flakes big, far ones small.
        e.particleSpeed = 14             // The fastest fall in the catalog.
        e.particleSpeedRange = 9
        e.emissionAngle = -.pi / 2
        e.emissionAngleRange = .pi / 2.5 // Wind-blown, not a column.
        e.particleLifetime = 8.0
        e.particleLifetimeRange = 3.0
        e.yAcceleration = -7
        e.xAcceleration = 6              // Driven sideways.
        e.particleRotationRange = 2 * .pi   // Every crystal lands at its own angle...
        e.particleRotationSpeed = 0.22      // ...and turns slowly as it falls.
    }

    /// Falling whitewater, drawn as 巴 tomoe swirls — the whole of
    /// `dragon-gate`. Near-white with a faint cyan cast, additively blended so
    /// overlapping swirls stack into bright froth against the green water
    /// rather than flattening into a grey wash.
    ///
    /// **The swirl replaced a tapered streak, and it is more correct rather
    /// than merely prettier.** A streak says *rain*; water at the foot of a
    /// cataract churns. Tomoe is also the motif Japan has used for whirlpools
    /// for centuries, so on a 登竜門 waterfall it is the native symbol, not a
    /// decoration. And because a swirl reads at any rotation — unlike a streak,
    /// which must point the way it travels — it is free to spin, which is what
    /// finally makes the layer read as churn.
    ///
    /// Two values keep it water rather than fast snow: the **narrow** emission
    /// spread (a cataract is directional; weather is not) and the strong
    /// negative `yAcceleration`, since real falling water accelerates. It is
    /// the fastest and shortest-lived layer in the catalog — each swirl only
    /// has to sweep past the climbing carp and be gone.
    private static func configureWhitewater(_ e: SKEmitterNode) {
        e.particleTexture = Self.tomoeTexture
        e.particleColor = UIColor(red: 0.90, green: 0.97, blue: 1.0, alpha: 1.0)  // aerated white, faint cyan.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .add
        e.particleAlpha = 0.42           // Lower than the streak's: swirls overlap more.
        e.particleAlphaRange = 0.22
        e.particleAlphaSpeed = -0.25     // Thin out as they fall away.
        e.particleScale = 0.9           // Bigger — a swirl has to show its curl.
        e.particleScaleRange = 0.28
        e.particleSpeed = 26
        e.particleSpeedRange = 14
        e.emissionAngle = -.pi / 2       // Straight down.
        e.emissionAngleRange = .pi / 8   // Narrow — a cataract, not a snowstorm.
        e.particleLifetime = 2.2         // The shortest in the catalog.
        e.particleLifetimeRange = 0.8
        e.yAcceleration = -28            // Gravity. Swirls visibly gather speed.
        // The churn. A tomoe reads at any rotation, so unlike a streak it is
        // free to spin — and a spinning swirl dragged downward is what water at
        // the foot of a falls actually does.
        e.particleRotationRange = 2 * .pi
        e.particleRotationSpeed = 1.4
    }

    /// A distant school of baitfish. The first kind to use **`particleAction`**,
    /// which runs an arbitrary `SKAction` on every particle — here a looping
    /// tail-beat, so each fish weaves instead of sliding.
    ///
    /// **The school desynchronises for free.** Every particle runs the same
    /// action, which would normally mean the whole shoal beats in lockstep and
    /// reads as a mechanism — but particles are born at staggered times and the
    /// action starts at birth, so the phase spread comes from the birth rate. No
    /// randomisation is needed, and none is available: `particleAction` takes
    /// one action for the emitter.
    ///
    /// Two things make it read as *distance* rather than as debris: it is faint
    /// and small, so it never competes with the tank's own creature, and
    /// `yAcceleration` is zero — fish hold their depth, and any sink at all
    /// makes them read as falling litter.
    ///
    /// Reduce Motion needs nothing here. The driver thins the field, and the
    /// tail-beat is small, per-particle and incoherent - the ambient motion
    /// Conventions §6.8 keeps, not the coherent optical flow it suppresses.
    private static func configureBaitfish(_ e: SKEmitterNode) {
        e.particleTexture = Self.baitfishTexture
        e.particleColor = UIColor(red: 0.82, green: 0.88, blue: 0.94, alpha: 1.0)  // silver, faint blue.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha     // Opaque fish, not a glow.
        // With the school this size, alpha is now carrying the distance read on
        // its own — a fish that is both large and opaque is simply a near fish.
        e.particleAlpha = 0.5            // Hazed by the water column — this sells distance.
        e.particleAlphaRange = 0.15
        e.particleAlphaSpeed = -0.05
        e.particleScale = 0.9            // ~29pt. Was 0.26 (~8pt), sized to recede.
        e.particleScaleRange = 0.10
        e.particleSpeed = 16
        e.particleSpeedRange = 7
        e.emissionAngle = .pi            // Leftward, matching the texture's facing.
        e.emissionAngleRange = .pi / 12  // Narrow: a school holds a heading.
        e.particleLifetime = 6.0         // Long enough to cross the frame.
        e.particleLifetimeRange = 2.0
        e.yAcceleration = 0              // Fish hold depth; any sink reads as litter.
        e.xAcceleration = -6             // Their own swimming, and all of their sideways motion.
        e.particleRotationRange = .pi / 10   // Slight heading variation across the school.

        // The tail-beat. Net rotation over one cycle is zero (+a, −2a, +a), so
        // fish weave around their heading instead of slowly spinning. Eased
        // rather than linear because a tail is slowest at the extremes.
        let amplitude = ShapeMetrics.baitfishYawAmplitude
        let beat = ShapeMetrics.baitfishYawHalfBeat
        func yaw(_ angle: CGFloat, _ duration: TimeInterval) -> SKAction {
            let action = SKAction.rotate(byAngle: angle, duration: duration)
            action.timingMode = .easeInEaseOut
            return action
        }
        e.particleAction = .repeatForever(.sequence([
            yaw(amplitude, beat),
            yaw(-amplitude * 2, beat * 2),
            yaw(amplitude, beat),
        ]))
    }

    // MARK: Amazon kinds

    /// Glassy shrimp with a paddling cycle, swimming right without tumbling.
    /// The texture keeps its own colours - an ivory shell over a dark halo, a
    /// coral body and dark eyes - because tinting the whole sprite would flatten
    /// the halo that lets it read on both the pale sand and the amber depths of
    /// Golden Shallows. Held near full opacity for the same reason: at 0.7 the
    /// first cut, drawn for green water, disappeared into the sand.
    private static func configureShrimp(_ e: SKEmitterNode) {
        e.particleTexture = ShrimpParticleTextures.frames.first
        e.particleColor = .white
        e.particleColorBlendFactor = 0
        e.particleBlendMode = .alpha
        e.particleAlphaSequence = SKKeyframeSequence(
            keyframeValues: [0.0, 0.95, 0.95, 0.0],
            times: [0.0, 0.16, 0.78, 1.0]
        )
        e.particleScale = 0.8
        e.particleScaleRange = 0.14
        e.particleSpeed = 12
        e.particleSpeedRange = 6
        e.emissionAngle = 0                 // Right, matching the artwork.
        e.emissionAngleRange = .pi / 14
        e.particleLifetime = 12
        e.particleLifetimeRange = 4
        e.xAcceleration = 0
        e.yAcceleration = 0
        e.particleRotation = 0
        e.particleRotationRange = 0
        e.particleRotationSpeed = 0
        // Only the legs and antennae change between frames. The body stays
        // level, and staggered births put each animal at a different phase.
        e.particleAction = .repeatForever(.animate(
            with: ShrimpParticleTextures.frames,
            timePerFrame: 0.12,
            resize: false,
            restore: false
        ))
    }

    /// Winged seeds turning down through the flooded forest — the signature of
    /// `flooded-forest`. Warm ochre over the procedural `samaraTexture`.
    ///
    /// **Ochre rather than green, and that is not a taste call.** This journey
    /// renders over the jungle-green theme stops, and a green particle on green
    /// water is invisible; the layer has to sit against its backdrop, which for
    /// a green scene means warm.
    ///
    /// `particleRotationSpeed` is the fastest of the falling kinds — above the
    /// maple's 1.0 and well above the snow's 0.22, which at this size reads as a
    /// dead leaf rather than a seed. (Only the whitewater tomoe spins faster,
    /// and that is a whirlpool, not a fall.) Paired with the texture's
    /// off-centre mass the spin comes out as an orbit: autorotation, which is
    /// the one thing everybody knows about these seeds.
    private static func configureSeedfall(_ e: SKEmitterNode) {
        e.particleTexture = Self.samaraTexture
        e.particleColor = UIColor(red: 0.78, green: 0.58, blue: 0.30, alpha: 1.0)  // warm ochre.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha
        e.particleAlpha = 0.72
        e.particleAlphaRange = 0.18
        e.particleAlphaSpeed = -0.04
        e.particleScale = 0.9
        e.particleScaleRange = 0.18
        e.particleSpeed = 11
        e.particleSpeedRange = 5
        e.emissionAngle = -.pi / 2
        e.emissionAngleRange = .pi / 4
        e.particleLifetime = 9.0
        e.particleLifetimeRange = 3.0
        e.yAcceleration = -8
        e.xAcceleration = 2              // A seed on the wing does not fall straight.
        e.particleRotationRange = 2 * .pi
        e.particleRotationSpeed = 1.2    // Faster than any other falling kind.
    }

    /// **One shed bubble of a raindrop's wake** — not the raindrop.
    ///
    /// This emitter is not mounted as an ambient field like every other kind. It
    /// rides a falling drop, one emitter per drop, with `targetNode` set to the
    /// scene so its particles are handed over to scene space the moment they are
    /// born. That is the whole point: the drop moves on and the bubbles stay
    /// where they were shed, which is what water actually does and what a single
    /// composite sprite could never express.
    ///
    /// So the motion here is a bubble's, not a drop's: essentially stationary,
    /// with the faint upward creep of something buoyant. The *drop's* speed is
    /// the renderer's business, not this emitter's.
    ///
    /// Lifetime is overwritten per-drop by the curtain, because a bubble has to
    /// outlive the fall — the first one shed must still be there when the drop
    /// reaches the bottom, or the column detaches from the surface.
    private static func configureRainstrike(_ e: SKEmitterNode) {
        e.particleTexture = Self.raindropBubbleTexture
        e.particleColor = UIColor(red: 0.87, green: 0.94, blue: 1.0, alpha: 1.0)  // cool near-white.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha
        e.particleAlphaSequence = SKKeyframeSequence(
            keyframeValues: [0.0, 0.85, 0.7, 0.0],
            times: [0.0, 0.05, 0.55, 1.0]
        )
        e.particleScale = 0.5
        e.particleScaleRange = 0.22
        e.particleScaleSpeed = -0.04       // A bubble shrinks a little as it goes.
        e.particleSpeed = 3                // Buoyant creep, not travel.
        e.particleSpeedRange = 2
        e.emissionAngle = .pi / 2          // Up: bubbles rise.
        e.emissionAngleRange = .pi / 3
        e.particleLifetime = 3             // Overwritten per drop; must outlast the fall.
        e.particleLifetimeRange = 0.6
        e.particlePositionRange = CGVector(dx: 3, dy: 1)   // A little scatter off the line.
        e.xAcceleration = 0
        e.yAcceleration = 2                // Rising, slowly.
        e.particleRotationRange = 0
        e.particleRotationSpeed = 0
    }

    /// Caiman eyeshine over blackwater — the signature of `blackwater-night`.
    /// Amber-orange over the procedural `eyePairTexture`, additive: a tapetum
    /// lucidum returns light rather than reflecting a surface, and amber is the
    /// indigo palette's complement so the pairs sit forward of the water.
    ///
    /// **Its first stage is the app's particle standard.** Every layer is drawn
    /// at the density and pace this one had on a fresh tank: a handful of pairs
    /// watching from the dark, which is unnerving, where a field of them is
    /// fairy lights. The emptiness around each pair is doing the work, and
    /// every other scene now inks as little as this one did.
    ///
    /// Near-stillness for the same reason. Eyes hold position the way the
    /// baitfish hold depth, so speed is a crawl and both accelerations are zero
    /// — anything that drifts reads as a floating light rather than an animal.
    private static func configureEyeshine(_ e: SKEmitterNode) {
        e.particleTexture = Self.eyePairTexture
        e.particleColor = UIColor(red: 1.0, green: 0.62, blue: 0.24, alpha: 1.0)  // tapetum amber.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .add
        // A **reptile** blink, not a firefly pulse: hard on, a long hold, one
        // fast flick shut and open. The dip spans 5% of the lifetime, and that
        // speed is the entire difference between a blink and a pulse — widen it
        // and this becomes `.fireflies` in another colour. Staggered births
        // desynchronise the layer for free, exactly as they do for the school.
        e.particleAlphaSequence = SKKeyframeSequence(
            keyframeValues: [
                0.0,
                ShapeMetrics.eyeshinePeakAlpha,
                ShapeMetrics.eyeshinePeakAlpha,
                ShapeMetrics.eyeshineBlinkAlpha,
                ShapeMetrics.eyeshinePeakAlpha,
                0.0,
            ],
            times: [0.0, 0.06, 0.42, 0.47, 0.55, 1.0]
        )
        e.particleScale = 0.9           // The motif fills little of its canvas.
        e.particleScaleRange = 0.2
        e.particleSpeed = 3              // A crawl. Eyes hold position.
        e.particleSpeedRange = 1.5
        e.emissionAngle = 0
        e.emissionAngleRange = 2 * .pi   // What drift there is goes anywhere.
        e.particleLifetime = 9.0
        e.particleLifetimeRange = 3.0
        e.yAcceleration = 0
        e.xAcceleration = 0
        e.particleRotationRange = .pi / 10  // ±π/20. Spinning eyes would be absurd.
        e.particleRotationSpeed = 0
    }

    /// Petals shed by night-blooming giant water lilies — the signature of
    /// `night-lilies`. Near-white with a rose cast over the procedural
    /// Marine life drifting past in silhouette — the empty tank's layer, and the
    /// only kind drawn as three different shapes (see `shapeVariants(for:)`).
    ///
    /// **They drift sideways rather than rising or falling**, which is the point:
    /// everything else in the catalog is matter obeying gravity, and these are
    /// animals crossing the frame. Leftward, because the fish silhouette faces
    /// left and `SKEmitterNode` never orients a particle to its velocity — the
    /// heading has to be baked into the texture, so the motion has to match it.
    ///
    /// Pale on deep water, like every other kind. A literal dark-on-light
    /// silhouette was considered and dropped: it would need `particleColor` to
    /// become appearance-aware, since the same colour cannot read against both a
    /// bright and a dark scene, and nothing else in the renderer works that way.
    ///
    /// The scale is larger than any other kind's because these are drawn on the
    /// shared 32pt canvas — sized to sit beside `.baitfish` rather than to fill a
    /// canvas of their own — and an empty screen wants creatures you can name.
    ///
    /// Rotation is pinned at zero. A creature has an up, and these are the one
    /// layer where a tumbling particle would read as a dead one.
    ///
    /// The alpha sequence matters more here than anywhere else because these live
    /// far longer than any other kind — a creature that popped in at full opacity
    /// at the frame edge would be the only thing on a deliberately quiet screen
    /// that jumps.
    private static func configureDriftingCreatures(_ e: SKEmitterNode) {
        e.particleTexture = Self.baitfishTexture  // Replaced per variant by the renderer.
        e.particleColor = UIColor(red: 0.86, green: 0.96, blue: 1.0, alpha: 1.0)
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha
        e.particleAlphaSequence = SKKeyframeSequence(
            keyframeValues: [0.0, 0.42, 0.42, 0.0],
            times: [0.0, 0.12, 0.82, 1.0]
        )
        e.particleScale = 1.15
        e.particleScaleRange = 0.32      // Real depth spread: some near, some far.
        e.particleSpeed = 8
        e.particleSpeedRange = 4
        e.emissionAngle = .pi            // Leftward, matching the fish's heading.
        e.emissionAngleRange = .pi / 7   // A little wander off horizontal.
        e.particleLifetime = 22          // The longest in the catalog: they cross.
        e.particleLifetimeRange = 7
        e.xAcceleration = 0
        e.yAcceleration = 0
        e.particleRotationRange = 0
        e.particleRotationSpeed = 0
    }

    /// `lilyPetalTexture`.
    ///
    /// The colour is the flower's own trick, and it is a **tint split** rather
    /// than one blended colour: *Victoria amazonica* opens white on its first
    /// night and is pink by its second, so a pond in flower carries both at once
    /// — see `tintVariants(for:)`. The colour set here is only the fallback for a
    /// standalone `make(kind:)`; the renderer paints one emitter per night.
    ///
    /// Alpha blend, not additive — petals are objects catching moonlight, not
    /// glows.
    ///
    /// **It rocks rather than tumbles**, which is why this is the second kind
    /// after `.baitfish` to use `particleAction`. Every other falling kind takes
    /// a constant `particleRotationSpeed`, and a broad flat blade given a
    /// constant spin planes like a thrown card.
    private static func configureLilyPetal(_ e: SKEmitterNode) {
        e.particleTexture = Self.lilyPetalTexture
        e.particleColor = UIColor(red: 0.98, green: 0.92, blue: 0.95, alpha: 1.0)  // white, rose cast.
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .alpha
        e.particleAlpha = 0.8
        e.particleAlphaRange = 0.15
        e.particleAlphaSpeed = -0.03
        // Smaller than the strap this replaced, and it still reads better: at
        // 13.6 x 6.8 pt a broad blade carries about the ink a 22 pt sliver did,
        // so the petal count barely moves while each one is far easier to read.
        e.particleScale = 0.62
        e.particleScaleRange = 0.12
        e.particleSpeed = 6              // A slow sink on still night water.
        e.particleSpeedRange = 3
        e.emissionAngle = -.pi / 2
        e.emissionAngleRange = .pi / 3
        // Joint-longest of the kinds a journey draws, with `.marineSnow`,
        // `.duckweed` and `.salpChain`. Only `.driftingCreatures` outlives it -
        // Still Water's, the one journey that wears the app's "nothing chosen
        // yet" scene.
        e.particleLifetime = 11.0
        e.particleLifetimeRange = 4.0
        e.yAcceleration = -3             // Barely heavier than the water.
        e.xAcceleration = 2
        e.particleRotationRange = 2 * .pi   // Random initial orientation...
        e.particleRotationSpeed = 0         // ...but no constant spin; the action rocks it.

        // Net rotation over one cycle is zero (+a, −2a, +a), so a petal rocks
        // around its heading instead of slowly winding up — the same constraint
        // the baitfish tail-beat is built on. Eased, because a rock is slowest
        // at the extremes.
        let amplitude = ShapeMetrics.lilyPetalRockAmplitude
        let beat = ShapeMetrics.lilyPetalRockHalfBeat
        func rock(_ angle: CGFloat, _ duration: TimeInterval) -> SKAction {
            let action = SKAction.rotate(byAngle: angle, duration: duration)
            action.timingMode = .easeInEaseOut
            return action
        }
        e.particleAction = .repeatForever(.sequence([
            rock(amplitude, beat),
            rock(-amplitude * 2, beat * 2),
            rock(amplitude, beat),
        ]))
    }

    // MARK: - Procedural textures

    /// A small white-circle texture that the non-additive kinds use as
    /// their base sprite. Cached as a static so we don't re-render the
    /// texture per emitter. Access is `@MainActor`-isolated via the
    /// enclosing enum.
    private static let sharedDotTexture: SKTexture = {
        let size = CGSize(width: 12, height: 12)
        let image = ProceduralImage.draw(size: size) { ctx in
            UIColor.white.setFill()
            ctx.fillEllipse(in: CGRect(origin: .zero, size: size))
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear   // Smooth circle, not pixelated.
        return texture
    }()

    /// Soft radial-gradient texture used by the additive glow particles
    /// (`.bioluminescence`, `.moonlight`, `.fireflies`). Bright opaque centre
    /// fading to a fully transparent edge — under `.add` blend mode the
    /// falloff lets overlapping halos stack into real bloom instead of a flat
    /// field of bright dots. Rendered larger than the shared dot so the
    /// gradient has room to fade smoothly; per-kind `particleScale` keeps the
    /// visible bright core close to the dot's footprint with halo extending
    /// outward.
    private static let glowTexture: SKTexture = {
        let size = CGSize(width: 32, height: 32)
        let image = ProceduralImage.draw(size: size) { cg in
            let mid = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = size.width / 2
            let colors = [
                UIColor.white.withAlphaComponent(1.0).cgColor,
                UIColor.white.withAlphaComponent(0.35).cgColor,
                UIColor.white.withAlphaComponent(0.0).cgColor,
            ] as CFArray
            let locations: [CGFloat] = [0.0, 0.45, 1.0]
            guard let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: locations
            ) else { return }
            cg.drawRadialGradient(
                gradient,
                startCenter: mid, startRadius: 0,
                endCenter: mid, endRadius: radius,
                options: []
            )
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    // MARK: Petal

    /// One sakura petal, centred on the origin and pointing up (−y), ready to
    /// be transformed into the clump below. An ovate blade: two bowed flanks
    /// meeting at a notched tip.
    private static func petalPath() -> UIBezierPath {
        let halfLength = ShapeMetrics.petalLength / 2
        let halfWidth = ShapeMetrics.petalHalfWidth
        let notchHalf = ShapeMetrics.petalNotchHalfWidth
        let notchDepth = ShapeMetrics.petalNotchDepth

        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: halfLength))                        // base
        path.addQuadCurve(                                                  // left flank
            to: CGPoint(x: -notchHalf, y: -halfLength),
            controlPoint: CGPoint(x: -halfWidth * 1.3, y: 0)
        )
        path.addQuadCurve(                                                  // the notch
            to: CGPoint(x: notchHalf, y: -halfLength),
            controlPoint: CGPoint(x: 0, y: -halfLength + notchDepth)
        )
        path.addQuadCurve(                                                  // right flank
            to: CGPoint(x: 0, y: halfLength),
            controlPoint: CGPoint(x: halfWidth * 1.3, y: 0)
        )
        path.close()
        return path
    }

    /// A white 花筏 — several petals lying across one another as one drifting
    /// clump.
    ///
    /// **This is the shape the journey is named for.** A single falling petal
    /// is 花吹雪, the blossom blizzard; 花筏 is the raft they form once they are
    /// on the water. Overlapping fills merge in a single `fill()`, so the clump
    /// comes out as one silhouette with an irregular outline rather than four
    /// separate petals — which is exactly what makes it read as an object.
    private static let petalRaftTexture: SKTexture = {
        let size = ShapeMetrics.textureSize
        let image = ProceduralImage.draw(size: size) { _ in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let clump = UIBezierPath()
            for petal in ShapeMetrics.petalRaftLayout {
                let path = petalPath()
                var transform = CGAffineTransform(
                    translationX: centre.x + petal.dx,
                    y: centre.y + petal.dy
                )
                transform = transform.rotated(by: petal.angle)
                transform = transform.scaledBy(x: petal.scale, y: petal.scale)
                path.apply(transform)
                clump.append(path)
            }
            UIColor.white.setFill()
            clump.fill()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    // MARK: Duckweed

    /// A small mat of floating fronds, each trailing a single root.
    ///
    /// Roots are stroked **before** the fronds are filled, so the fronds cover
    /// where each root joins and the two read as one plant rather than as a line
    /// touching a leaf. Everything else in the catalog gets away with a single
    /// fill; this is the one shape whose silhouette needs both operations.
    private static let duckweedTexture: SKTexture = {
        let size = ShapeMetrics.textureSize
        let image = ProceduralImage.draw(size: size) { _ in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)

            let roots = UIBezierPath()
            for (index, frond) in ShapeMetrics.duckweedLayout.enumerated() {
                let anchor = CGPoint(x: centre.x + frond.dx, y: centre.y + frond.dy)
                // Canvas y runs downward and `SKTexture(image:)` keeps that
                // orientation, so +y here is down on screen — which is where a
                // root has to hang. Same class of care as drawing the baitfish
                // facing the way it swims.
                let drop = ShapeMetrics.duckweedRootLength * frond.scale
                let middle = CGFloat(ShapeMetrics.duckweedLayout.count - 1) / 2
                let splay = ShapeMetrics.duckweedRootSplay * (CGFloat(index) - middle)
                roots.move(to: anchor)
                roots.addQuadCurve(
                    to: CGPoint(x: anchor.x + splay, y: anchor.y + drop),
                    controlPoint: CGPoint(x: anchor.x + splay * 0.35, y: anchor.y + drop * 0.55)
                )
            }
            roots.lineWidth = ShapeMetrics.duckweedRootWidth
            roots.lineCapStyle = .round
            UIColor.white.setStroke()
            roots.stroke()

            let clump = UIBezierPath()
            for frond in ShapeMetrics.duckweedLayout {
                let path = duckweedFrondPath()
                var transform = CGAffineTransform(
                    translationX: centre.x + frond.dx,
                    y: centre.y + frond.dy
                )
                transform = transform.rotated(by: frond.angle)
                transform = transform.scaledBy(x: frond.scale, y: frond.scale)
                path.apply(transform)
                clump.append(path)
            }
            UIColor.white.setFill()
            clump.fill()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    /// One frond, centred on the origin, long axis vertical. Obovate: the two
    /// flanks pull wider toward the outer end than the stem end, which is the
    /// only thing keeping it from being an ellipse.
    private static func duckweedFrondPath() -> UIBezierPath {
        let half = ShapeMetrics.duckweedFrondLength / 2
        let width = ShapeMetrics.duckweedFrondHalfWidth
        let stem = width * ShapeMetrics.duckweedStemPull
        let tip = width * ShapeMetrics.duckweedTipPull

        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: -half))
        path.addCurve(
            to: CGPoint(x: 0, y: half),
            controlPoint1: CGPoint(x: -stem, y: -half * 0.5),
            controlPoint2: CGPoint(x: -tip, y: half * 0.75)
        )
        path.addCurve(
            to: CGPoint(x: 0, y: -half),
            controlPoint1: CGPoint(x: tip, y: half * 0.75),
            controlPoint2: CGPoint(x: stem, y: -half * 0.5)
        )
        path.close()
        return path
    }

    // MARK: Salp chain

    /// A long chain of salps: a barely-there translucent tube laid along a
    /// diagonal S, carrying a staggered row of opaque zooid nuclei.
    ///
    /// **Two opacities in one mask.** The body is stroked at partial alpha and
    /// the nuclei filled at full, so the runtime tint renders the tube as a faint
    /// suggestion with the nuclei clearly on top — which is how the animal reads
    /// underwater. Every other texture in the file is a flat silhouette; this is
    /// the one that needs the gradient in alpha to say what it is.
    ///
    /// **The nuclei alternate either side of the spine**, which is what makes a
    /// double file rather than a dashed centre line — the arrangement the animal
    /// actually has, and the single most recognisable thing about it. They are
    /// offset along the curve's *normal*, so the two rows stay parallel to the
    /// chain as it bends instead of drifting across it.
    private static let salpChainTexture: SKTexture = {
        let size = ShapeMetrics.salpTextureSize
        let image = ProceduralImage.draw(size: size) { _ in
            let inset = ShapeMetrics.salpChainInset
            let bow = ShapeMetrics.salpChainBow
            let start = CGPoint(x: inset, y: size.height - inset)
            let end = CGPoint(x: size.width - inset, y: inset)
            let rise = start.y - end.y
            // Controls pulled to *opposite* sides, which is what makes an S
            // rather than an arc.
            let c1 = CGPoint(x: start.x - bow, y: start.y - rise * 0.35)
            let c2 = CGPoint(x: end.x + bow, y: end.y + rise * 0.35)

            let spine = UIBezierPath()
            spine.move(to: start)
            spine.addCurve(to: end, controlPoint1: c1, controlPoint2: c2)
            spine.lineWidth = ShapeMetrics.salpTubeHalfWidth * 2
            spine.lineCapStyle = .round
            UIColor.white.withAlphaComponent(ShapeMetrics.salpTubeAlpha).setStroke()
            spine.stroke()

            UIColor.white.setFill()
            let count = ShapeMetrics.salpNucleusCount
            let radius = ShapeMetrics.salpNucleusRadius
            for index in 0..<count {
                let t = (CGFloat(index) + 0.5) / CGFloat(count)
                let point = cubicPoint(t, start, c1, c2, end)
                let tangent = cubicTangent(t, start, c1, c2, end)
                let side: CGFloat = index.isMultiple(of: 2) ? 1 : -1
                let offset = ShapeMetrics.salpRowSeparation * side
                let centre = CGPoint(
                    x: point.x - tangent.y * offset,
                    y: point.y + tangent.x * offset
                )
                UIBezierPath(ovalIn: CGRect(
                    x: centre.x - radius, y: centre.y - radius,
                    width: radius * 2, height: radius * 2
                )).fill()
            }
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    /// Point on a cubic Bézier at `t`.
    private static func cubicPoint(
        _ t: CGFloat, _ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint
    ) -> CGPoint {
        let u = 1 - t
        let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
        return CGPoint(
            x: a * p0.x + b * p1.x + c * p2.x + d * p3.x,
            y: a * p0.y + b * p1.y + c * p2.y + d * p3.y
        )
    }

    /// Unit tangent to a cubic Bézier at `t`, used to offset each nucleus
    /// perpendicular to the chain rather than along an arbitrary axis.
    private static func cubicTangent(
        _ t: CGFloat, _ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint
    ) -> CGPoint {
        let u = 1 - t
        let a = 3 * u * u, b = 6 * u * t, c = 3 * t * t
        let dx = a * (p1.x - p0.x) + b * (p2.x - p1.x) + c * (p3.x - p2.x)
        let dy = a * (p1.y - p0.y) + b * (p2.y - p1.y) + c * (p3.y - p2.y)
        let length = max(sqrt(dx * dx + dy * dy), 0.0001)
        return CGPoint(x: dx / length, y: dy / length)
    }

    // MARK: Marine snow floc

    /// A ragged aggregate, sampled from a polar radius function.
    ///
    /// The same technique as the maple leaf — walk the angle, evaluate a radius,
    /// join the points — which keeps the shape in tunable numbers rather than in
    /// hand-placed control points nobody can adjust later.
    private static let flocTexture: SKTexture = {
        let size = ShapeMetrics.flocTextureSize
        let image = ProceduralImage.draw(size: size) { _ in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let count = ShapeMetrics.flocSampleCount
            let path = UIBezierPath()
            for index in 0..<count {
                let theta = 2 * Double.pi * Double(index) / Double(count)
                let deform = ShapeMetrics.flocHarmonics.reduce(0.0) { sum, h in
                    sum + h.amplitude * cos(h.frequency * theta + h.phase)
                }
                let radius = ShapeMetrics.flocRadius * CGFloat(1 + deform)
                let point = CGPoint(
                    x: centre.x + radius * CGFloat(cos(theta)),
                    y: centre.y + radius * CGFloat(sin(theta))
                )
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.close()
            UIColor.white.setFill()
            path.fill()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    // MARK: Comb jelly

    /// A ctenophore: a faint ovoid body with brighter comb rows running down it.
    ///
    /// Body first at partial alpha, rows stroked over it at full — the same
    /// two-opacity mask the salp chain uses, because the animal has the same
    /// problem. It is close to transparent, so a flat silhouette renders a
    /// featureless blob and the structure that names it disappears.
    private static let combJellyTexture: SKTexture = {
        let size = ShapeMetrics.combJellyTextureSize
        let image = ProceduralImage.draw(size: size) { _ in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let half = ShapeMetrics.combJellyLength / 2
            let halfWidth = ShapeMetrics.combJellyHalfWidth

            let body = combJellyBodyPath()
            body.apply(CGAffineTransform(translationX: centre.x, y: centre.y))
            UIColor.white.withAlphaComponent(ShapeMetrics.combJellyBodyAlpha).setFill()
            body.fill()

            // Meridians. Each row sits at some angle around the body's axis, and
            // what the viewer sees is that angle projected sideways — so the
            // row's bow is `sin(angle)`, straight down the middle at zero and
            // hugging the silhouette at the edges.
            let rows = UIBezierPath()
            let inset = ShapeMetrics.combJellyLength * ShapeMetrics.combJellyRowInset
            let count = ShapeMetrics.combJellyRowCount
            for index in 0..<count {
                let t = count == 1 ? 0.5 : CGFloat(index) / CGFloat(count - 1)
                let around = (t - 0.5) * .pi          // −90°…+90° around the axis
                let bow = sin(around) * halfWidth * ShapeMetrics.combJellyRowSpread
                rows.move(to: CGPoint(x: centre.x, y: centre.y - half + inset))
                rows.addQuadCurve(
                    to: CGPoint(x: centre.x, y: centre.y + half - inset),
                    controlPoint: CGPoint(x: centre.x + bow * 2, y: centre.y)
                )
            }
            rows.lineWidth = ShapeMetrics.combJellyRowWidth
            rows.lineCapStyle = .round
            UIColor.white.setStroke()
            rows.stroke()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    /// The body: centred on the origin, long axis vertical, blunt at both ends
    /// and widest a shade above the waist.
    ///
    /// No cleft at the mouth end, though the animal has one. At the size this
    /// renders it would be about 2pt, which reads as a nick in the outline rather
    /// than as anatomy — and the kind tumbles, so it would appear at a different
    /// angle on every particle. The comb rows carry the identity; the same call
    /// the maple leaf made on serration.
    private static func combJellyBodyPath() -> UIBezierPath {
        let half = ShapeMetrics.combJellyLength / 2
        let width = ShapeMetrics.combJellyHalfWidth
        let upper = width * ShapeMetrics.combJellyUpperPull
        let lower = width * ShapeMetrics.combJellyLowerPull

        let topCap = width * ShapeMetrics.combJellyTopCap
        let bottomCap = width * ShapeMetrics.combJellyBottomCap
        let bulge = ShapeMetrics.combJellyCapBulge
        let upperY = -half * ShapeMetrics.combJellyUpperWaist
        let lowerY = half * ShapeMetrics.combJellyLowerWaist

        // Four segments rather than two: a flank, a cap, the other flank, the
        // other cap. The caps are the point — two flanks alone meet on the axis
        // at a cusp, and a shape pointed at both ends is a leaf.
        let path = UIBezierPath()
        path.move(to: CGPoint(x: -topCap, y: -half))
        path.addCurve(
            to: CGPoint(x: -bottomCap, y: half),
            controlPoint1: CGPoint(x: -upper, y: upperY),
            controlPoint2: CGPoint(x: -lower, y: lowerY)
        )
        path.addQuadCurve(
            to: CGPoint(x: bottomCap, y: half),
            controlPoint: CGPoint(x: 0, y: half + bulge)
        )
        path.addCurve(
            to: CGPoint(x: topCap, y: -half),
            controlPoint1: CGPoint(x: lower, y: lowerY),
            controlPoint2: CGPoint(x: upper, y: upperY)
        )
        path.addQuadCurve(
            to: CGPoint(x: -topCap, y: -half),
            controlPoint: CGPoint(x: 0, y: -half - bulge)
        )
        path.close()
        return path
    }

    // MARK: Whitewater

    /// A white 巴 tomoe — the comma-swirl Japan has used for whirlpools and
    /// thunder for centuries, and what the `dragon-gate` cataract is drawn from.
    ///
    /// Built by walking a **tapering tail around a circular spine**: at each
    /// sample the half-thickness shrinks from `tomoeHeadRadius` to zero, so the
    /// outer boundary is swept one way and the inner boundary back, meeting at
    /// a natural point. Sampling a function rather than placing control points
    /// is the same choice the maple leaf makes, for the same reason — sweep,
    /// spine radius and head size stay tunable instead of frozen into a path.
    ///
    /// The head is capped with two quadratic curves rather than `addArc`:
    /// `UIBezierPath`'s arc direction flips with the context's handedness,
    /// which is a trap in a y-down UIKit canvas.
    private static let tomoeTexture: SKTexture = {
        let size = ShapeMetrics.textureSize
        let image = ProceduralImage.draw(size: size) { _ in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let spineR = ShapeMetrics.tomoeSpineRadius
            let headR = ShapeMetrics.tomoeHeadRadius
            let sweep = ShapeMetrics.tomoeSweep
            let samples = ShapeMetrics.tomoeSampleCount
            let start: CGFloat = -.pi / 2

            // Spine point offset outward by `offset`. y is subtracted because
            // the canvas grows downward.
            func point(_ t: CGFloat, offset: CGFloat) -> CGPoint {
                let theta = start + sweep * t
                let r = spineR + offset
                return CGPoint(x: centre.x + r * cos(theta), y: centre.y - r * sin(theta))
            }
            // Half-thickness tapers linearly to a point at the tail tip.
            func halfWidth(_ t: CGFloat) -> CGFloat { headR * (1 - t) }

            let path = UIBezierPath()
            path.move(to: point(0, offset: halfWidth(0)))
            for step in 1...samples {
                let t = CGFloat(step) / CGFloat(samples)
                path.addLine(to: point(t, offset: halfWidth(t)))
            }
            for step in stride(from: samples - 1, through: 0, by: -1) {
                let t = CGFloat(step) / CGFloat(samples)
                path.addLine(to: point(t, offset: -halfWidth(t)))
            }
            // Round the head, bulging away from the direction of sweep.
            let outer = point(0, offset: headR)
            let inner = point(0, offset: -headR)
            let cap = CGPoint(x: sin(start), y: cos(start))
            let apex = CGPoint(
                x: centre.x + spineR * cos(start) + headR * cap.x,
                y: centre.y - spineR * sin(start) + headR * cap.y
            )
            path.addQuadCurve(
                to: apex,
                controlPoint: CGPoint(x: inner.x + headR * cap.x, y: inner.y + headR * cap.y)
            )
            path.addQuadCurve(
                to: outer,
                controlPoint: CGPoint(x: outer.x + headR * cap.x, y: outer.y + headR * cap.y)
            )
            path.close()

            UIColor.white.setFill()
            path.fill()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    // MARK: Snow crystal

    /// A white 6-fold dendrite: six arms, each carrying three pairs of side
    /// branches that shorten toward the tip. Shared with the weather canvas.
    ///
    /// **Stroked, not filled** — a dendrite is linear, and a filled hexagram
    /// reads as a star rather than as ice. That makes `crystalLineWidth` the
    /// number to watch: the crystal renders at roughly 14 pt, so the strokes
    /// are close to a point wide and thinning them loses the branches entirely.
    package static let snowCrystalImage: UIImage = {
        let size = ShapeMetrics.textureSize
        return ProceduralImage.draw(size: size) { _ in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let arm = ShapeMetrics.crystalArmLength
            let path = UIBezierPath()

            for index in 0..<6 {
                let angle = CGFloat(index) * .pi / 3
                let direction = CGPoint(x: cos(angle), y: -sin(angle))
                path.move(to: centre)
                path.addLine(to: CGPoint(
                    x: centre.x + direction.x * arm,
                    y: centre.y + direction.y * arm
                ))

                for (position, length) in zip(
                    ShapeMetrics.crystalBranchPositions,
                    ShapeMetrics.crystalBranchLengths
                ) {
                    let root = CGPoint(
                        x: centre.x + direction.x * arm * position,
                        y: centre.y + direction.y * arm * position
                    )
                    for side in [ShapeMetrics.crystalBranchAngle, -ShapeMetrics.crystalBranchAngle] {
                        let theta = angle + side
                        path.move(to: root)
                        path.addLine(to: CGPoint(
                            x: root.x + cos(theta) * arm * length,
                            y: root.y - sin(theta) * arm * length
                        ))
                    }
                }
            }

            path.lineWidth = ShapeMetrics.crystalLineWidth
            path.lineCapStyle = .round
            UIColor.white.setStroke()
            path.stroke()
        }
    }()

    private static let snowCrystalTexture: SKTexture = {
        let texture = SKTexture(image: snowCrystalImage)
        texture.filteringMode = .linear
        return texture
    }()

    /// A white baitfish silhouette facing left: a spindle body closed by a
    /// forked caudal fin.
    ///
    /// Two quadratic curves make the body — a symmetric spindle is the right
    /// read for an anchovy or sardine, and at ~7 pt long a more accurate
    /// profile would be indistinguishable. The fork is the one detail worth
    /// spending geometry on: without it the fin collapses to a triangle and the
    /// whole thing reads as an arrowhead pointing the wrong way.
    private static let baitfishTexture: SKTexture = {
        let size = ShapeMetrics.textureSize
        let image = ProceduralImage.draw(size: size) { _ in
            let midY = size.height / 2
            let nose = ShapeMetrics.baitfishNoseX
            let joint = ShapeMetrics.baitfishTailJointX
            let tip = ShapeMetrics.baitfishTailTipX
            let halfH = ShapeMetrics.baitfishBodyHalfHeight
            let spread = ShapeMetrics.baitfishTailHalfSpread
            let notch = ShapeMetrics.baitfishTailNotchDepth
            // Widest point sits forward of centre, as a fish's does.
            let bellyX = nose + (joint - nose) * 0.45

            let path = UIBezierPath()
            path.move(to: CGPoint(x: nose, y: midY))
            path.addQuadCurve(
                to: CGPoint(x: joint, y: midY),
                controlPoint: CGPoint(x: bellyX, y: midY - halfH)
            )
            path.addQuadCurve(
                to: CGPoint(x: nose, y: midY),
                controlPoint: CGPoint(x: bellyX, y: midY + halfH)
            )
            path.close()

            // Forked caudal fin, appended so one fill covers both.
            let tail = UIBezierPath()
            tail.move(to: CGPoint(x: joint, y: midY))
            tail.addLine(to: CGPoint(x: tip, y: midY - spread))
            tail.addLine(to: CGPoint(x: tip - notch, y: midY))
            tail.addLine(to: CGPoint(x: tip, y: midY + spread))
            tail.close()
            path.append(tail)

            UIColor.white.setFill()
            path.fill()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    /// A white momiji-leaf silhouette, derived from a polar radius function
    /// rather than hand-placed control points:
    ///
    /// ```
    /// r(θ) = maxR · |cos(lobes · (θ − π/2) / 2)| ^ sharpness
    /// ```
    ///
    /// The absolute cosine hits zero every `2π / lobes`, which is what cuts
    /// the outline into five lobes; the fractional exponent fattens each lobe
    /// while leaving those cuts narrow and full-depth. Sampling a function
    /// instead of placing points means `ShapeMetrics.mapleLobes` and `mapleSharpness` stay
    /// genuinely tunable — the alternative is a frozen path nobody can adjust
    /// without redrawing it.
    ///
    /// Serration along the lobe edges is deliberately skipped: at ~17.6 pt
    /// rendered it is sub-pixel, so it would cost fidelity in the texture and
    /// buy nothing on screen.
    private static let mapleTexture: SKTexture = {
        let size = ShapeMetrics.textureSize
        let image = ProceduralImage.draw(size: size) { _ in
            // Centre sits above the canvas midpoint so the stem has room below.
            let centre = CGPoint(x: size.width / 2, y: size.height * 0.60)
            let maxR = ShapeMetrics.mapleMaxRadius
            let sampleCount = 160

            let start = Double.pi / 2 - ShapeMetrics.mapleFanSweep / 2
            let path = UIBezierPath()
            path.move(to: centre)

            for step in 0...sampleCount {
                let theta = start + ShapeMetrics.mapleFanSweep * Double(step) / Double(sampleCount)
                let lobe = abs(cos(ShapeMetrics.mapleLobes * (theta - Double.pi / 2) / 2))
                let r = maxR * pow(lobe, ShapeMetrics.mapleSharpness)
                // UIKit y grows downward, so subtract to put θ = π/2 at the top.
                let point = CGPoint(
                    x: centre.x + CGFloat(r * cos(theta)),
                    y: centre.y - CGFloat(r * sin(theta))
                )
                path.addLine(to: point)
            }
            path.close()

            UIColor.white.setFill()
            path.fill()

            // Short stem down from the centre. Stroked rather than filled —
            // at this size a filled taper is indistinguishable from a line.
            let stem = UIBezierPath()
            stem.move(to: centre)
            stem.addLine(to: CGPoint(x: centre.x, y: size.height - 2))
            stem.lineWidth = 1.5
            stem.lineCapStyle = .round
            UIColor.white.setStroke()
            stem.stroke()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    // MARK: Amazon textures

    /// A white winged seed: a lobe fused into a broad, leaning, asymmetric blade.
    ///
    /// Built from three sampled functions rather than placed control points, the
    /// same choice the maple leaf and the tomoe make: `root` is the seed's own
    /// bulk decaying fast up the blade, `leading` the nearly-straight inner
    /// edge, `trailing` the bulging outer one. Sampling keeps camber, shoulder
    /// and the two edge widths tunable against the ~14 pt this renders at.
    ///
    /// The lobe sits **below the canvas centre** on purpose — see
    /// `ShapeMetrics.samaraSeedOffset`; that offset is what turns the emitter's
    /// spin into an orbit.
    private static let samaraTexture: SKTexture = {
        let size = ShapeMetrics.textureSize
        let image = ProceduralImage.draw(size: size) { _ in
            let seedR = ShapeMetrics.samaraSeedRadius
            let seed = CGPoint(x: size.width / 2,
                               y: size.height / 2 + ShapeMetrics.samaraSeedOffset)
            let length = ShapeMetrics.samaraWingLength
            let samples = 70

            // Blade axis. y is subtracted because the canvas grows downward.
            func axis(_ t: CGFloat) -> CGPoint {
                CGPoint(x: seed.x + ShapeMetrics.samaraWingCamber * pow(t, 1.25),
                        y: seed.y - length * t)
            }
            func root(_ t: CGFloat) -> CGFloat { seedR * pow(1 - t, 3) }
            func leading(_ t: CGFloat) -> CGFloat {
                root(t) + ShapeMetrics.samaraLeadingEdge * pow(sin(.pi * t), 0.5)
            }
            func trailing(_ t: CGFloat) -> CGFloat {
                let bulge = pow(sin(.pi * pow(t, ShapeMetrics.samaraWingShoulder)), 0.7)
                return root(t) + ShapeMetrics.samaraWingHalfWidth * bulge
            }

            let path = UIBezierPath()
            path.move(to: CGPoint(x: axis(0).x - leading(0), y: axis(0).y))
            for step in 1...samples {
                let t = CGFloat(step) / CGFloat(samples)
                path.addLine(to: CGPoint(x: axis(t).x - leading(t), y: axis(t).y))
            }
            for step in stride(from: samples, through: 0, by: -1) {
                let t = CGFloat(step) / CGFloat(samples)
                path.addLine(to: CGPoint(x: axis(t).x + trailing(t), y: axis(t).y))
            }
            path.close()

            // The lobe, appended so one fill unions it with the blade's root.
            let lobeHeight = seedR * ShapeMetrics.samaraSeedElongation
            path.append(UIBezierPath(ovalIn: CGRect(
                x: seed.x - seedR, y: seed.y - lobeHeight,
                width: seedR * 2, height: lobeHeight * 2
            )))

            UIColor.white.setFill()
            path.fill()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    /// A white splash coronet: a low mound throwing three uneven jets, the outer
    /// two shedding a droplet.
    ///
    /// Every piece is appended to one path and filled once, so the mound and the
    /// jet roots merge into a single silhouette instead of reading as a mound
    /// with three sticks balanced on it — the same union the petal raft relies
    /// on.
    /// The falling drop: a teardrop, point up, drawn once and used as a sprite
    /// rather than as a particle, because it is one object per raindrop rather
    /// than a field of them. See `raindropBulbHeight` for why it is not the
    /// circle it used to be, and why the shape is safe here.
    ///
    /// The bulb is closed with cornered quad curves rather than `addArc`, whose
    /// winding flips with the context's handedness in this y-down canvas — the
    /// trap the tomoe's head hit.
    public static let raindropBulbTexture: SKTexture = {
        silhouette(size: ShapeMetrics.textureSize) { cx, cy in
            let half = ShapeMetrics.raindropBulbHeight / 2
            let radius = ShapeMetrics.raindropBulbWidth / 2
            let tipY = cy - half
            let bulbY = cy + half - radius          // centre of the bulb
            let shoulderY = tipY + (bulbY - tipY) * ShapeMetrics.raindropBulbShoulder

            let path = UIBezierPath()
            path.move(to: CGPoint(x: cx, y: tipY))
            path.addQuadCurve(
                to: CGPoint(x: cx + radius, y: bulbY),
                controlPoint: CGPoint(x: cx + radius * 0.92, y: shoulderY)
            )
            path.addQuadCurve(
                to: CGPoint(x: cx, y: bulbY + radius),
                controlPoint: CGPoint(x: cx + radius, y: bulbY + radius)
            )
            path.addQuadCurve(
                to: CGPoint(x: cx - radius, y: bulbY),
                controlPoint: CGPoint(x: cx - radius, y: bulbY + radius)
            )
            path.addQuadCurve(
                to: CGPoint(x: cx, y: tipY),
                controlPoint: CGPoint(x: cx - radius * 0.92, y: shoulderY)
            )
            path.close()
            return path
        }
    }()

    /// One shed bubble. Deliberately a soft-edged bead rather than a ring: at
    /// the ~2.5pt these render at, an outline is a smear.
    private static let raindropBubbleTexture: SKTexture = {
        let size = ShapeMetrics.textureSize
        let image = ProceduralImage.draw(size: size) { _ in
            let r = ShapeMetrics.raindropBubbleRadius
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(
                x: size.width / 2 - r, y: size.height / 2 - r, width: r * 2, height: r * 2
            )).fill()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    /// A white pair of narrow vertical almond lenses — caiman eyeshine.
    ///
    /// Two lenses, two quadratic curves each, one fill. The control points sit
    /// at twice the half-width because a quadratic deviates half its control
    /// offset — the same correction `petalPath` makes.
    private static let eyePairTexture: SKTexture = {
        let size = ShapeMetrics.textureSize
        let image = ProceduralImage.draw(size: size) { _ in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let halfHeight = ShapeMetrics.eyeLensHalfHeight
            let halfWidth = ShapeMetrics.eyeLensHalfWidth
            let pair = UIBezierPath()

            for side in [CGFloat(-1), CGFloat(1)] {
                let x = centre.x + side * ShapeMetrics.eyePairSpacing / 2
                let top = CGPoint(x: x, y: centre.y - halfHeight)
                let bottom = CGPoint(x: x, y: centre.y + halfHeight)
                let lens = UIBezierPath()
                lens.move(to: top)
                lens.addQuadCurve(to: bottom,
                                  controlPoint: CGPoint(x: x - halfWidth * 2, y: centre.y))
                lens.addQuadCurve(to: top,
                                  controlPoint: CGPoint(x: x + halfWidth * 2, y: centre.y))
                lens.close()
                pair.append(lens)
            }

            UIColor.white.setFill()
            pair.fill()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    /// A white lily petal: a long lance-shaped strap, bowed along its length and
    /// pointed at both ends.
    ///
    /// The bow is applied as a lateral offset on the spine rather than a true
    /// perpendicular sweep. The spine never tilts more than ~15°, and the width
    /// has already closed to nothing where it tilts most, so the difference is
    /// below a pixel at the size this renders.
    // MARK: - Drifting creatures

    /// A jellyfish in silhouette: a rounded bell wider than tall, and three
    /// parallel tentacles hanging inside its width.
    ///
    /// **The bell is two quad curves with corner control points, not one across
    /// the whole span.** A single quad is a parabola, which comes to a soft peak
    /// — cornered controls approximate a circle and give a dome that reads as a
    /// bell rather than as a tent.
    private static let jellyfishTexture: SKTexture = {
        silhouette(size: ShapeMetrics.textureSize) { cx, _ in
            let halfWidth = ShapeMetrics.jellyBellHalfWidth
            let height = ShapeMetrics.jellyBellHeight
            let rim = ShapeMetrics.jellyRimY

            let path = UIBezierPath()
            path.move(to: CGPoint(x: cx - halfWidth, y: rim))
            path.addQuadCurve(
                to: CGPoint(x: cx, y: rim - height),
                controlPoint: CGPoint(x: cx - halfWidth, y: rim - height)
            )
            path.addQuadCurve(
                to: CGPoint(x: cx + halfWidth, y: rim),
                controlPoint: CGPoint(x: cx + halfWidth, y: rim - height)
            )
            path.addLine(to: CGPoint(x: cx + halfWidth, y: rim + 1))
            path.addLine(to: CGPoint(x: cx - halfWidth, y: rim + 1))
            path.close()

            // Straight tapered straps, appended so one fill covers all of them —
            // the same trick the baitfish uses to join its tail to its body.
            let width = ShapeMetrics.jellyTentacleHalfWidth
            for tentacle in ShapeMetrics.jellyTentacles {
                let x = cx + tentacle.offset
                let foot = rim + tentacle.length
                let strand = UIBezierPath()
                strand.move(to: CGPoint(x: x - width, y: rim))
                strand.addLine(to: CGPoint(x: x + width, y: rim))
                strand.addLine(to: CGPoint(x: x + width * 0.30, y: foot))
                strand.addLine(to: CGPoint(x: x - width * 0.30, y: foot))
                strand.close()
                path.append(strand)
            }
            return path
        }
    }()

    /// An octopus in silhouette: a rounded egg mantle taller than wide, and five
    /// arms splaying to about twice its half-width.
    ///
    /// The arms are plain triangles. At this size a tapered, curling arm sampled
    /// along a spine renders as a smudge, and the fish next to it is a lens and a
    /// triangle — anything fussier belongs to a different drawing.
    private static let octopusTexture: SKTexture = {
        silhouette(size: ShapeMetrics.textureSize) { cx, _ in
            let halfWidth = ShapeMetrics.octopusMantleHalfWidth
            let top = ShapeMetrics.octopusMantleTopY
            let base = ShapeMetrics.octopusMantleBaseY

            let path = UIBezierPath()
            path.move(to: CGPoint(x: cx - halfWidth, y: base))
            path.addQuadCurve(
                to: CGPoint(x: cx, y: top),
                controlPoint: CGPoint(x: cx - halfWidth, y: top)
            )
            path.addQuadCurve(
                to: CGPoint(x: cx + halfWidth, y: base),
                controlPoint: CGPoint(x: cx + halfWidth, y: top)
            )
            path.addQuadCurve(
                to: CGPoint(x: cx - halfWidth, y: base),
                controlPoint: CGPoint(x: cx, y: base + ShapeMetrics.octopusMantleBulge)
            )
            path.close()

            let armWidth = ShapeMetrics.octopusArmHalfWidth
            for arm in ShapeMetrics.octopusArms {
                // Rooted just inside the mantle so the join disappears under it.
                let rootX = cx + sin(arm.angle) * 1.8
                let rootY = base - 2.6
                let tip = CGPoint(x: cx + sin(arm.angle) * arm.length,
                                  y: rootY + cos(arm.angle) * arm.length)
                let normal = CGPoint(x: cos(arm.angle), y: -sin(arm.angle))
                let limb = UIBezierPath()
                limb.move(to: CGPoint(x: rootX - normal.x * armWidth,
                                      y: rootY - normal.y * armWidth))
                limb.addLine(to: CGPoint(x: rootX + normal.x * armWidth,
                                         y: rootY + normal.y * armWidth))
                limb.addLine(to: tip)
                limb.close()
                path.append(limb)
            }
            return path
        }
    }()

    /// Renders one white silhouette on a transparent canvas. Both creature
    /// textures share it because they differ only in their path.
    ///
    /// **`nonisolated` for the same reason `ShapeMetrics.smoothstep` lives outside
    /// this type**: it is called from `static let` initializers, which run lazily
    /// in a nonisolated context and cannot reach a main-actor-isolated method.
    /// Nothing here needs the main actor — it is a renderer and a path.
    private nonisolated static func silhouette(
        size: CGSize,
        path build: (CGFloat, CGFloat) -> UIBezierPath
    ) -> SKTexture {
        let image = ProceduralImage.draw(size: size) { _ in
            UIColor.white.setFill()
            build(size.width / 2, size.height / 2).fill()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }

    /// An **obovate** petal: narrow where it attaches, widest past the middle,
    /// blunt at the apex — the shape *Victoria amazonica* actually carries.
    ///
    /// The width profile is two smoothsteps meeting at `lilyPetalWidestAt`,
    /// rather than the symmetric `sin(πt)` an earlier cut used. A symmetric
    /// profile is a lens: it cannot put the widest point past the middle, which
    /// is the one thing that makes a petal obovate rather than lanceolate.
    ///
    /// The apex is capped with a **sampled** half-circle rather than `addArc`,
    /// whose winding flips with the context's handedness in this y-down canvas —
    /// the trap the tomoe's head hit.
    private static let lilyPetalTexture: SKTexture = {
        let size = ShapeMetrics.textureSize
        let image = ProceduralImage.draw(size: size) { _ in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let length = ShapeMetrics.lilyPetalLength
            let maxHalf = ShapeMetrics.lilyPetalHalfWidth
            let baseHalf = maxHalf * ShapeMetrics.lilyPetalBaseFraction
            let tipHalf = maxHalf * ShapeMetrics.lilyPetalTipFraction
            let widest = ShapeMetrics.lilyPetalWidestAt
            let samples = 48
            let capSamples = 16

            // t = 0 at the claw, 1 at the apex.
            func spine(_ t: CGFloat) -> CGPoint {
                CGPoint(x: centre.x + ShapeMetrics.lilyPetalCurl * sin(.pi * t),
                        y: centre.y - length / 2 + length * t)
            }
            func halfWidth(_ t: CGFloat) -> CGFloat {
                t <= widest
                    ? baseHalf + (maxHalf - baseHalf) * ShapeMetrics.smoothstep(t / widest)
                    : tipHalf + (maxHalf - tipHalf)
                        * ShapeMetrics.smoothstep((1 - t) / (1 - widest))
            }

            let path = UIBezierPath()
            // Right flank, claw to apex.
            for step in 0...samples {
                let t = CGFloat(step) / CGFloat(samples)
                let point = CGPoint(x: spine(t).x + halfWidth(t), y: spine(t).y)
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            // Blunt apex.
            let apex = spine(1)
            for step in 1..<capSamples {
                let angle = CGFloat(step) / CGFloat(capSamples) * .pi
                path.addLine(to: CGPoint(x: apex.x + tipHalf * cos(angle),
                                         y: apex.y + tipHalf * sin(angle)))
            }
            // Left flank, apex back to claw.
            for step in stride(from: samples, through: 0, by: -1) {
                let t = CGFloat(step) / CGFloat(samples)
                path.addLine(to: CGPoint(x: spine(t).x - halfWidth(t), y: spine(t).y))
            }
            path.close()

            UIColor.white.setFill()
            path.fill()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()

    // MARK: Electric spark

    /// A white forked discharge: a three-segment zigzag with one branch leaving
    /// it past the middle.
    ///
    /// **Stroked rather than filled**, on the snow crystal's precedent — a
    /// discharge is a path, and a filled bolt is the `bolt.fill` dingbat the
    /// species already uses as its placeholder glyph. The branch is not
    /// decoration either: without it a zigzag is a letter at some rotations, and
    /// this kind spins freely.
    ///
    /// Built along the y axis, which carries no meaning — every particle takes a
    /// random rotation, because a discharge has no correct way up.
    private static let electricSparkTexture: SKTexture = {
        let size = ShapeMetrics.textureSize
        let image = ProceduralImage.draw(size: size) { _ in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let span = ShapeMetrics.sparkSpan
            let offsets = ShapeMetrics.sparkKinkOffsets

            // Four vertices evenly spaced along the span, each kicked sideways
            // by its offset — three segments of main arc.
            let steps = CGFloat(max(1, offsets.count - 1))
            let vertices: [CGPoint] = offsets.indices.map { index in
                CGPoint(
                    x: centre.x + offsets[index] * ShapeMetrics.sparkKick,
                    y: centre.y - span / 2 + span * (CGFloat(index) / steps)
                )
            }

            let path = UIBezierPath()
            path.move(to: vertices[0])
            for vertex in vertices.dropFirst() { path.addLine(to: vertex) }

            // The fork leaves its vertex on the heading of the segment that
            // *continues* from there, turned by `sparkForkAngle` — so the two
            // branches open away from each other into a Y. Taking the heading of
            // the arriving segment instead puts the branch off to one side,
            // which reads as a spur rather than as a split. Deriving it from the
            // arc either way keeps the branch attached-looking when the zigzag
            // is retuned.
            let index = min(max(1, ShapeMetrics.sparkForkVertex), vertices.count - 2)
            let root = vertices[index]
            let onward = vertices[index + 1]
            let heading = atan2(onward.y - root.y, onward.x - root.x)
                + ShapeMetrics.sparkForkAngle
            let reach = span * ShapeMetrics.sparkForkLength
            path.move(to: root)
            path.addLine(to: CGPoint(
                x: root.x + cos(heading) * reach,
                y: root.y + sin(heading) * reach
            ))

            path.lineWidth = ShapeMetrics.sparkLineWidth
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            UIColor.white.setStroke()
            path.stroke()
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }()
    // MARK: - Ink area

    /// Cache keyed by texture identity: measuring costs a readback, and the
    /// answer is a property of the (procedural, immutable) texture.
    private static var inkAreaCache: [ObjectIdentifier: CGFloat] = [:]

    /// How much of the screen one particle drawn with `texture` covers at
    /// `particleScale` **1**, in points². The caller applies the live scale.
    ///
    /// Measured unscaled because a falling band restretches its texture every
    /// tick to match the fall — folding a scale into the cached figure would pin
    /// the density to whatever size the first frame happened to use.
    ///
    /// Measured as the texture's mean alpha times its footprint, because these
    /// textures are silhouettes on a mostly-shared canvas and the fraction they
    /// fill is not something you can eyeball from the shape: a tomoe swirl and a
    /// pair of caiman eyes occupy the same box and nothing like the same ink.
    /// Falls back to the full footprint if the readback fails, which errs toward
    /// fewer particles rather than a flood.
    ///
    /// Lives here rather than in `TankParticleDriver` because a second renderer
    /// prices particles off it — `StaticParticleField`, which draws the same
    /// coverage budget as a still image for the share cards. One measurement
    /// keeps the live field and the card at the same density by construction.
    public static func inkAreaUnitScale(of texture: SKTexture) -> CGFloat {
        let key = ObjectIdentifier(texture)
        if let cached = inkAreaCache[key] { return cached }
        let measured = measureInkArea(of: texture)
        inkAreaCache[key] = measured
        return measured
    }

    private static func measureInkArea(of texture: SKTexture) -> CGFloat {
        let size = texture.size()
        let footprint = size.width * size.height
        let cgImage = texture.cgImage()   // non-optional on SKTexture

        let w = cgImage.width, h = cgImage.height
        guard w > 0, h > 0 else { return footprint }

        // The buffer has to outlive the draw, not just the initializer, so the
        // context is built and used inside `withUnsafeMutableBytes` rather than
        // handed a `&array` pointer whose lifetime ends when the init returns.
        // A negative result signals "could not measure" without a second guard.
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let meanAlpha: CGFloat = pixels.withUnsafeMutableBytes { buffer in
            guard let base = buffer.baseAddress,
                  let context = CGContext(
                    data: base,
                    width: w, height: h,
                    bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  )
            else { return -1 }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
            var total = 0
            for i in stride(from: 3, to: buffer.count, by: 4) { total += Int(buffer[i]) }
            return CGFloat(total) / CGFloat(w * h * 255)
        }
        guard meanAlpha >= 0 else { return footprint }
        return footprint * meanAlpha
    }
}
#endif
