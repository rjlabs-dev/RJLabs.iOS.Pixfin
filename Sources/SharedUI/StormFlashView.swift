import SwiftUI

/// Lightning, seen from under the water — an occasional slow swell of cool light
/// entering through the surface and dying away with depth.
///
/// The cheapest storm cue there is, and the only one in this scene that is not
/// weather you can point at: the rain says *it is raining*, the broken surface
/// says *the rain is hitting the water*, and this says *the storm is bigger than
/// the frame*. It costs one gradient fill per frame and adds no motion at all —
/// nothing translates, nothing travels, the whole column simply brightens and
/// fades.
///
/// **It is a swell, not a strike, and that is a safety decision before it is a
/// taste one.** A real strike snaps on in under 50 ms and can double- or
/// triple-flicker; this is the only effect in the app with any flash in it, so
/// it rises over 0.30 s, decays over 1.25 s, and never repeats within a strike.
/// See `strikeInterval` for the rate arithmetic and `riseSeconds` for why the
/// obvious "make it snappier" edit is the wrong one. Underwater this is also the
/// *truer* rendering: a strike above a churning surface reaches a diver as a
/// diffused swell through the water column, not as a snap.
///
/// Pure SwiftUI on the same terms as `SurfaceShimmerView` — its clock is an
/// input rather than a read, so a share card and a snapshot pass nothing, land
/// between strikes, and render an empty layer. That is also what gives Reduce
/// Motion its behaviour for free: frozen time means no lightning, which is the
/// right answer for the one thing here anybody could be sensitive to, without
/// needing a second seam to express it.
public struct StormFlashView: View {

    /// Elapsed seconds. See `SurfaceShimmerView.time` — same contract, same
    /// reason, and in practice the same value, since the backdrop drives both
    /// from one `TimelineView`.
    let time: Double

    public init(time: Double = 0) {
        self.time = time
    }

    /// How long one strike's slot is. A strike happens once per slot, somewhere
    /// in the middle of it, so this is the *mean* interval rather than the
    /// actual one.
    static let strikeInterval = 14.0

    /// Where in its slot a strike may fall, as a fraction of the slot.
    ///
    /// Bounded away from both edges so two strikes can never crowd each other
    /// across a slot boundary: measured over 400 slots the gaps run 8.6 s to
    /// 20.0 s around the 14 s mean. The upper bound also guarantees a strike
    /// finishes inside its own slot (worst case ends at 9.9 s of 14), which is
    /// what lets `intensity(at:)` look at two slots and be certain that is
    /// enough.
    static let offsetFloor = 0.15
    static let offsetSpan = 0.45

    /// How long the light takes to arrive, and how long it takes to die.
    ///
    /// **Do not shorten the rise to make it snappier.** Two things break. The
    /// backdrop ticks this at 30 Hz, so 0.30 s is nine frames of ramp and much
    /// less starts to step visibly — a shorter rise needs a faster tick, which
    /// the shimmer beside it does not want. And the whole reason this is
    /// comfortable to ship is that it is a swell: at roughly 0.07 Hz it sits
    /// **42× under the 3 Hz general flash threshold**, and that margin is worth
    /// far more than a crisper edge.
    static let riseSeconds = 0.30
    static let decaySeconds = 1.25

    /// How bright the water gets at the surface, at the peak of a strike.
    static let peakOpacity = 0.18

    /// How far down the light reaches, as a fraction of the scene.
    ///
    /// Not the whole column: light entering through a surface falls off, and a
    /// flat full-height wash reads as the *screen* brightening rather than as
    /// the water being lit. Deeper than the rain band on purpose, though — the
    /// storm is above the surface, so its light goes further than its water does.
    static let reach = 0.75

    /// Cool white. Matches `SurfaceShimmerView.tint`, restated rather than
    /// shared because the two are the same colour by coincidence of subject
    /// (both are light on water) and neither should move because the other did.
    static let tint = Color(red: 0.90, green: 0.96, blue: 1.0)

    public var body: some View {
        Canvas { context, size in
            let level = Self.intensity(at: time)
            guard level > 0.002, size.width > 0, size.height > 0 else { return }
            let depth = size.height * Self.reach
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: depth)),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Self.tint.opacity(Self.peakOpacity * level), location: 0),
                        .init(
                            color: Self.tint.opacity(Self.peakOpacity * level * 0.45),
                            location: 0.4
                        ),
                        .init(color: .clear, location: 1),
                    ]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: depth)
                )
            )
        }
        // Additive against everything beneath it, and applied out here for the
        // reason `SurfaceShimmerView` records: a `GraphicsContext` blend mode
        // composites within the canvas, never against what the canvas sits on.
        .blendMode(.plusLighter)
        .accessibilityHidden(true)
    }

    // MARK: - The strike

    /// How lit the water is at `time`, from 0 (between strikes) to 1 (peak).
    ///
    /// Two slots are checked rather than one. A strike cannot currently spill
    /// past its own slot — `offsetSpan` guarantees it — but that is a property
    /// of four constants agreeing, and looking back one slot costs a branch and
    /// removes the whole class of "someone widened the span" bug.
    static func intensity(at time: Double) -> Double {
        guard time >= 0 else { return 0 }
        let slot = (time / strikeInterval).rounded(.down)
        for n in [slot - 1, slot] where n >= 0 {
            let elapsed = time - (n * strikeInterval + strikeOffset(inSlot: n))
            if elapsed >= 0, elapsed < riseSeconds + decaySeconds {
                return envelope(elapsed)
            }
        }
        return 0
    }

    /// The strike's shape: a smoothstep in, then a decay that falls fast and
    /// trails, which is what a strike's afterglow does.
    static func envelope(_ elapsed: Double) -> Double {
        guard elapsed >= 0, elapsed < riseSeconds + decaySeconds else { return 0 }
        if elapsed < riseSeconds {
            let u = elapsed / riseSeconds
            return u * u * (3 - 2 * u)
        }
        let u = (elapsed - riseSeconds) / decaySeconds
        return pow(1 - u, 2.2)
    }

    /// Where in slot `n` its strike falls, in seconds from the slot's start.
    ///
    /// **A hash, deliberately not the golden-ratio sequence `SurfaceShimmerView`
    /// places its glints with — and the difference is worth keeping.** A
    /// Kronecker sequence is equidistributed but its *consecutive* terms are
    /// correlated by construction: each one steps by the same irrational, so the
    /// gaps between successive strikes collapse into a short repeating cycle.
    /// Measured, the golden version alternated 11.6 s and 17.9 s forever — a
    /// metronome, which is the one thing weather is not. Low discrepancy is
    /// right for scattering points across a *space* and wrong for scheduling
    /// events along a *line*.
    ///
    /// This is SplitMix64's finalizer, which decorrelates neighbours. It is a
    /// pure function of the slot index, so the schedule is identical in the app,
    /// on a card and in a test without a seed to thread anywhere.
    static func strikeOffset(inSlot n: Double) -> Double {
        (offsetFloor + offsetSpan * hash(UInt64(max(0, n)) &+ 1)) * strikeInterval
    }

    /// SplitMix64's finalizer, mapped to `0..<1`.
    static func hash(_ value: UInt64) -> Double {
        var z = value &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z = z ^ (z >> 31)
        // 53 bits is every bit a Double can hold without rounding, so this is
        // uniform on the unit interval rather than uniform-then-quantised.
        return Double(z >> 11) / Double(1 << 53)
    }
}
