import Models
import SwiftUI

/// The disturbed surface a falling band hammers into — a `Canvas` field of small
/// specular glints just under the top edge, brightening and dimming out of step
/// with each other.
///
/// It exists because `river-storm`'s rain was the only thing in that scene that
/// moved. The drops fall through the top third and the froth hangs in the strip
/// with them, but the *surface* they were falling into sat as still and as
/// smooth as every other journey's — so the storm read as an effect placed over
/// water rather than as weather happening to it. This is the water's half of
/// the event, and at a glance it does more work than the rain does: a viewer
/// reads "storm" off an agitated surface before they resolve individual drops.
///
/// **It is not authorable, and is derived from the band instead.** A hammered
/// surface is what a `.fallingBand` *is*; there is no journey that wants one
/// without rain or rain without one, so `TankBackgroundView` reads it off the
/// keyframe's own motion rather than taking a new `Keyframe` field. That follows
/// the electric aura's precedent: derive the second thing from the first while
/// there is one caller, and promote it to an authorable field the day a scene
/// wants one without the other.
///
/// Pure SwiftUI, so it renders on device **and** through the offscreen snapshot
/// path — which is what lets the share cards draw it too, and what earns it real
/// baseline coverage rather than the "absent from snapshots" treatment the Metal
/// particle layer gets. Deliberately not `#if os(iOS)`-guarded, for the reason
/// `LightRaysView` records: there is no iOS-only API here, and an unguarded view
/// in a watch-linked target may not reference a guarded one.
public struct SurfaceShimmerView: View {

    /// How deep the disturbance reaches, as a fraction of the scene's height.
    let depthFraction: Double

    /// Elapsed seconds. **An input rather than a clock read inside**, so the
    /// caller decides whether this frame is animated or fixed: the live backdrop
    /// drives it from a `TimelineView`, while a share card and a snapshot both
    /// pass a constant and get a deterministic image. A view that read the clock
    /// itself would render a different baseline on every run.
    let time: Double

    public init(depthFraction: Double, time: Double = 0) {
        self.depthFraction = depthFraction
        self.time = time
    }

    /// How far the disturbance reaches, as a share of the band the weather falls
    /// through.
    ///
    /// **It fills the band, and the first cut at 0.42 was invisible on device
    /// for a reason no amount of amplitude would have fixed.** The tank's water
    /// is full-bleed under the chrome, so the top of the scene is not the top of
    /// the *visible* water: measured off a 6.9" capture, the status bar, the
    /// creature's name, the pill row and the day line together cover the first
    /// ~122 pt. A 134 pt shimmer put 91% of itself behind them and left an 11 pt
    /// sliver at the dimmest end of its own depth falloff.
    ///
    /// Filling the band instead puts about half the field on open water. The
    /// rationale it replaces — *stay shallower than the froth or the two read as
    /// one layer* — turned out not to bind: the froth is small round bubbles and
    /// this is wide flat dashes, so they read as different substances at the same
    /// depth, exactly as the wakes and the froth already do.
    public static let bandShare = 1.0

    /// The depth this scene's shimmer wants, or `nil` where the scene has no
    /// weather falling into it.
    ///
    /// Lives here rather than on either caller because there are two — the live
    /// backdrop and the share card — and they sit in different targets. A rule
    /// restated in both is a rule free to drift, and the drift would be silent:
    /// a card whose surface is calm over water whose surface is not.
    public static func depthFraction(for particle: ParticleConfig?) -> Double? {
        guard let particle,
              case let .fallingBand(travelFraction, _) = particle.motion,
              travelFraction > 0
        else { return nil }
        return travelFraction * bandShare
    }

    /// Glints in the field.
    ///
    /// Small: they are individually near-invisible and read collectively, and
    /// every one is a `Canvas` fill on a layer that may be redrawn 30 times a
    /// second behind a SpriteKit scene that is already drawing a rain curtain.
    static let glintCount = 44

    /// Base oscillations per second, before each glint's own rate multiplier.
    ///
    /// **Deliberately slow, and the reason is photosensitivity rather than
    /// taste.** Guidance puts the risk band above 3 Hz, and this whole layer is
    /// a low-contrast luminance change over a small strip — but a shimmer is the
    /// one effect in the app with any flicker in it at all, so it is held an
    /// order of magnitude under the threshold rather than merely below it.
    static let baseRate = 0.8

    /// Peak opacity of a single glint.
    static let peakOpacity = 0.5

    /// How much brighter the very top edge gets. Drawn as one gradient band
    /// rather than more glints: the entry line is continuous — the surface is
    /// being hit everywhere at once — where the glints are the discrete
    /// reflections scattered under it.
    static let bandOpacity = 0.22

    /// How sharply the field dies with depth.
    ///
    /// Linear. It was 1.6 — a curve steep enough that a glint halfway down kept
    /// only a third of its brightness — which stacked with the old shallow band
    /// to put everything that was lit behind the chrome. The surface emphasis
    /// now comes from `positionWeight` alone, which is the honest place for it:
    /// one knob decides where the glints are, another how bright, and two curves
    /// multiplying each other is how the first cut got so dark so fast.
    static let depthFalloff = 1.0

    /// How the glints distribute through the band, as an exponent on a uniform
    /// draw. Above 1 pushes them toward the surface.
    ///
    /// Gentle, and it used to be 2.0. Squaring put half the field in the top
    /// quarter of the band, which is precisely the quarter the chrome sits over.
    static let positionWeight = 1.3

    /// Cool near-white — the colour of light broken on water, one step off the
    /// pure white that would read as paint.
    static let tint = Color(red: 0.90, green: 0.96, blue: 1.0)

    public var body: some View {
        Canvas { context, size in
            let depth = size.height * depthFraction
            guard depth > 0, size.width > 0 else { return }

            // The entry line: brightest exactly at the surface, gone by the
            // bottom of the disturbance. It breathes as a whole and slowly,
            // under the glints' own rates, so the field never pulses in unison.
            let bandBreath = 0.75 + 0.25 * Self.wave(time * Self.baseRate * 0.6)
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: depth)),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Self.tint.opacity(Self.bandOpacity * bandBreath), location: 0),
                        .init(color: Self.tint.opacity(Self.bandOpacity * bandBreath * 0.3),
                              location: 0.35),
                        .init(color: .clear, location: 1),
                    ]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: depth)
                )
            )

            for index in 0..<Self.glintCount {
                let glint = Self.glint(index, width: size.width, depth: depth)
                let opacity = Self.peakOpacity
                    * glint.depthFade
                    * Self.wave(time * Self.baseRate * glint.rate + glint.phase)
                guard opacity > 0.004 else { continue }
                context.opacity = opacity
                context.fill(
                    Path(ellipseIn: CGRect(
                        x: glint.x - glint.width / 2,
                        y: glint.y - glint.height / 2,
                        width: glint.width,
                        height: glint.height
                    )),
                    with: .color(Self.tint)
                )
            }
        }
        // **Additive against the water, and it has to be applied out here.**
        // Setting `blendMode` on the `GraphicsContext` instead — which is what
        // the first cut did — blends each glint against the `Canvas`'s own
        // backing, which is transparent, so `.plusLighter` reduced to "draw the
        // source" and the layer composited onto the gradient as a plain
        // source-over wash. On bright Light-mode water that is close to nothing.
        // As a view modifier it blends against the siblings under it in the
        // ZStack, which is the gradient, which is what was wanted.
        .blendMode(.plusLighter)
        .accessibilityHidden(true)
    }

    // MARK: - Field

    /// One glint's fixed geometry and its own place in the oscillation.
    struct Glint {
        var x: Double
        var y: Double
        var width: Double
        var height: Double
        /// How much of `peakOpacity` this glint's depth leaves it.
        var depthFade: Double
        /// Multiplier on the base oscillation rate.
        var rate: Double
        /// Where in its own cycle it starts.
        var phase: Double
    }

    /// Where glint `index` sits, and how it breathes.
    ///
    /// **Positions are fixed and only brightness moves**, which is the whole
    /// reason this layer is safe to keep under Reduce Motion when the caller
    /// chooses to run it: a field that travelled would be optical flow, while an
    /// incoherent twinkle is the "small, ambient, non-translational" motion the
    /// setting is not aimed at. Glints that teleported frame to frame would also
    /// just read as noise.
    ///
    /// Placement comes from **golden-ratio sequences rather than a seeded RNG**,
    /// and that is a better fit than it looks like a shortcut. A low-discrepancy
    /// sequence spreads more evenly than random draws do — no clumps and no bald
    /// patches, which is what a surface wants — and it needs no seed, so the live
    /// backdrop, the share card and a snapshot land on the identical field by
    /// construction rather than by remembering to thread the same number through
    /// all three.
    static func glint(_ index: Int, width: Double, depth: Double) -> Glint {
        let i = Double(index)
        let x = Self.golden(i, 0.618_033_988_75, offset: 0.13) * width
        // Weighted toward the surface, because the disturbance is *entering*
        // there — but only gently. A steeper weight piles the field into the top
        // quarter of the band, which on the tank is the quarter the chrome
        // covers, so the emphasis has to stay mild enough to leave glints on
        // water the user can actually see.
        let t = Self.golden(i, 0.754_877_666_25, offset: 0.41)
        let y = pow(t, Self.positionWeight) * depth
        let long = Self.golden(i, 0.569_840_290_99, offset: 0.77)

        return Glint(
            x: x,
            y: y,
            // Wide and flat: a specular highlight on water is a stretched
            // reflection, and a round one is the plain dot every procedural
            // texture in this app is written to avoid.
            // Large enough to out-read the froth they sit among: those are
            // small round bubbles, and a dash that is not clearly longer and
            // brighter just joins them.
            width: 16 + long * 22,
            height: 2.4 + long * 2.6,
            depthFade: pow(max(0, 1 - pow(t, Self.positionWeight)), Self.depthFalloff),
            rate: 0.6 + long * 1.0,
            phase: Self.golden(i, 0.381_966_011_25, offset: 0.29)
        )
    }

    /// The fractional part of `i × irrational + offset` — a Kronecker sequence,
    /// which fills `0..<1` far more evenly than random sampling at these counts.
    /// Each caller passes a different irrational so the axes do not correlate
    /// and the field is not a diagonal line of glints.
    static func golden(_ i: Double, _ irrational: Double, offset: Double) -> Double {
        let raw = i * irrational + offset
        return raw - raw.rounded(.down)
    }

    /// A 0…1 oscillation over one cycle per unit of `t`.
    static func wave(_ t: Double) -> Double {
        0.5 + 0.5 * sin(t * 2 * .pi)
    }
}
