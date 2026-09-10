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
    nonisolated public static let bandShare = 1.0

    /// The depth this scene's shimmer wants, or `nil` where the scene has no
    /// weather falling into it.
    ///
    /// Lives here rather than on either caller because there are two — the live
    /// backdrop and the share card — and they sit in different targets. A rule
    /// restated in both is a rule free to drift, and the drift would be silent:
    /// a card whose surface is calm over water whose surface is not.
    nonisolated public static func depthFraction(for particle: ParticleConfig?) -> Double? {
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
    static let peakOpacity = 0.6

    /// How much brighter the very top edge gets. Drawn as one gradient band
    /// rather than more glints: the entry line is continuous — the surface is
    /// being hit everywhere at once — where the glints are the discrete
    /// reflections scattered under it.
    static let bandOpacity = 0.22

    /// How sharply the field dies with depth.
    ///
    /// It was 1.6 when the band was a shallow skin, which stacked with that
    /// depth to put everything lit behind the chrome; it went linear to rescue
    /// it, and linear turned out to be too flat once the band filled the fall —
    /// a glint at 80% depth kept a fifth of its brightness, which is enough to
    /// read as a bright fleck sitting in open water three hundred points below
    /// any surface. **Debris, not disturbance.** 1.4 halves those without
    /// touching the band's visible middle, where the fade is still about a half
    /// at the chrome line.
    static let depthFalloff = 1.4

    /// How the glints distribute through the band, as an exponent on a uniform
    /// draw. Above 1 pushes them toward the surface.
    ///
    /// Gentle, and it used to be 2.0. Squaring put half the field in the top
    /// quarter of the band, which is precisely the quarter the chrome sits over.
    static let positionWeight = 1.3

    /// Cool near-white — the colour of light broken on water, one step off the
    /// pure white that would read as paint.
    static let tint = Color(red: 0.90, green: 0.96, blue: 1.0)

    /// The soft bloom each glint is filled with.
    ///
    /// **A solid fill was the thing that made the first visible cut read wrong.**
    /// Hard-edged ellipses of uniform shape land as small pale lozenges floating
    /// in the tank — objects, drawn on — where light broken on water has no
    /// boundary at all. Same reason `ParticleEmitterFactory` builds its
    /// bioluminescence and firefly particles off a `CGGradient` glow rather than
    /// a filled disc: an edge is what separates a thing from a light.
    ///
    /// It holds a **bright core out to a third of the radius** before falling
    /// away, rather than ramping from the exact centre. A linear ramp carries
    /// only a third of a solid fill's ink and reads as a smudge; the core keeps
    /// the glint's centre legible while the rim still dissolves. Even so it is
    /// 0.42 of the solid fill it replaced, which is why the sizes below grew by
    /// 1.4 and `peakOpacity` came up with them — soft and *fainter* would have
    /// walked straight back into the invisibility this whole layer just climbed
    /// out of.
    /// Computed rather than a `static let`, because a stored one would read
    /// `tint` from inside its own lazily-run initializer — the same isolation
    /// trap `ParticleEmitterFactory` records for `ShapeMetrics`. It is three
    /// stops, and the draw hoists it out of the glint loop, so it is built once
    /// per frame either way.
    static var glintGradient: Gradient {
        Gradient(stops: [
            .init(color: tint, location: 0),
            .init(color: tint.opacity(0.85), location: 0.35),
            .init(color: .clear, location: 1),
        ])
    }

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

            let bloom = Self.glintGradient
            for index in 0..<Self.glintCount {
                let glint = Self.glint(index, width: size.width, depth: depth)
                let opacity = Self.peakOpacity
                    * glint.depthFade
                    * Self.wave(time * Self.baseRate * glint.rate + glint.phase)
                guard opacity > 0.004 else { continue }
                // Drawn as a unit circle under a scale transform rather than as
                // an ellipse path, because a radial gradient is always circular:
                // clipping one to a 10:1 ellipse would fade it out long before
                // the ends and leave the glint hard-cut at both tips. Scaling
                // stretches the gradient with the shape, which is the only way
                // to get a soft *elongated* bloom out of `radialGradient`.
                var g = context
                g.opacity = opacity
                g.translateBy(x: glint.x, y: glint.y)
                g.scaleBy(x: glint.width / 2, y: glint.height / 2)
                g.fill(
                    Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
                    with: .radialGradient(
                        bloom,
                        center: .zero,
                        startRadius: 0,
                        endRadius: 1
                    )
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
            // Large enough to out-read the froth they sit among — those are
            // small round bubbles, and a dash that is not clearly longer and
            // brighter just joins them — and grown a further 1.4 when the fill
            // went soft, because a bloom spends 0.42 of the ink a solid shape of
            // the same bounds does.
            width: 22 + long * 30,
            height: 3.6 + long * 3.8,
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
