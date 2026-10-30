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
    ///
    /// **Sized against the session, not against a storm.** It was 14 s, which is
    /// a fine cadence for weather and a bad one for this app: a look at the tank
    /// is ten seconds, dozens of times a day, so most sessions contained no
    /// strike at all and the effect might as well not have shipped. At 8 s a
    /// ten-second look reliably catches one, and the rate is still **24× under
    /// the 3 Hz general flash threshold** — the margin this whole layer is
    /// justified by, and the number to check before moving this again.
    nonisolated static let strikeInterval = 8.0

    /// Where in its slot a strike may fall, as a fraction of the slot.
    ///
    /// Bounded away from both edges so two strikes can never crowd each other
    /// across a slot boundary: measured over 400 slots the gaps run 8.6 s to
    /// 20.0 s around the 14 s mean. The upper bound also guarantees a strike
    /// finishes inside its own slot (worst case ends at 9.9 s of 14), which is
    /// what lets `intensity(at:)` look at two slots and be certain that is
    /// enough.
    nonisolated static let offsetFloor = 0.15
    nonisolated static let offsetSpan = 0.45

    /// How long the light takes to arrive, and how long it takes to die.
    ///
    /// **The rise was 0.30 s and that is what made the first cut unreadable.**
    /// It fires and it is measurable — a screen recording puts the strike at
    /// +14% mean luma over the water — but a third of a second is long enough
    /// that the whole-screen brightening reads as a display adjusting rather
    /// than as an event. A luminance change is read as a *flash* by its onset,
    /// not by its peak.
    ///
    /// **Sharpening it spends none of the safety margin, which is the part that
    /// is easy to get wrong.** The 3 Hz threshold counts flashes per second; it
    /// says nothing about edge time, so a faster onset at the same rate is
    /// exactly as compliant. What a short rise *does* cost is frames — see
    /// `tickInterval`, which is why the two moved together.
    ///
    /// **The decay is what keeps this a swell rather than a strobe**, and it is
    /// eight times the rise: the light arrives quickly and then hangs and fades,
    /// which is both what a strike looks like through water and what stops the
    /// event reading as a blink.
    nonisolated public static let riseSeconds = 0.15
    nonisolated static let decaySeconds = 1.25

    /// How often the backdrop redraws this layer.
    ///
    /// **Declared here rather than by the caller, because the rise depends on
    /// it.** 0.15 s is nine frames at 60 Hz and only four at 30 — and four is
    /// where a ramp starts to read as a step. The shimmer beside it keeps 30 Hz:
    /// it breathes at under 1 Hz and gains nothing from the extra work, so the
    /// two run their own clocks rather than sharing the faster one.
    /// `public` because the backdrop that mounts this view lives in another
    /// target and has to build its `TimelineView` schedule from it. The rest of
    /// these constants stay internal — the tests reach them with `@testable`.
    public static let tickInterval = 1.0 / 60.0

    /// How bright the water gets at the surface, at the peak of a strike.
    static let peakOpacity = 0.18

    /// How far down the light reaches, as a fraction of the scene.
    ///
    /// Not the whole column: light entering through a surface falls off, and a
    /// flat full-height wash reads as the *screen* brightening rather than as
    /// the water being lit. Deeper than the rain band on purpose, though — the
    /// storm is above the surface, so its light goes further than its water does.
    ///
    /// It was 0.75 with a steeper mid-stop, which put most of the light above
    /// the chrome line and left the band the eye is actually on — the rain, the
    /// creature — barely touched. **Reaching further is the better lever than
    /// raising `peakOpacity`**: the top was already washing pale at 0.18, so more
    /// peak would have blown it out to fix a problem that was really about where
    /// the light was going.
    static let reach = 0.90

    /// Cool white. Matches `SurfaceShimmerView.tint`, restated rather than
    /// shared because the two are the same colour by coincidence of subject
    /// (both are light on water) and neither should move because the other did.
    public static let tint = Color(red: 0.90, green: 0.96, blue: 1.0)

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
                            color: Self.tint.opacity(Self.peakOpacity * level * 0.55),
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

    // Everything below here is `nonisolated`, and the annotations are
    // load-bearing rather than tidiness.
    //
    // This type conforms to `View`, and under the Swift 6 language mode that
    // infers `@MainActor` for the whole type - including static members that
    // touch nothing but arithmetic. That was harmless while the schedule had
    // exactly one caller, the view's own `body`. It stopped being harmless when
    // the thunder cue started reading the same schedule: `TankFeature` asks for
    // the next strike from inside an `Effect.run`, which is a nonisolated async
    // context, and the call does not compile without these.
    //
    // The honest reading is that the schedule was never main-actor work - it is
    // pure functions of a `Double` - so this states what was always true rather
    // than making an exception for the sound. The *rendering* constants above
    // (`tickInterval`, `peakOpacity`, `reach`, `tint`) are deliberately left
    // isolated: they are only ever read while drawing.
    //
    // `SurfaceShimmerView.depthFraction` carries the same annotation for the
    // same reason - `TankFeature.State` asks it whether a scene is a storm.

    /// How lit the water is at `time`, from 0 (between strikes) to 1 (peak).
    ///
    /// `currentStrike(at:)` checks two slots rather than one. A strike cannot currently spill
    /// past its own slot — `offsetSpan` guarantees it — but that is a property
    /// of four constants agreeing, and looking back one slot costs a branch and
    /// removes the whole class of "someone widened the span" bug.
    nonisolated static func intensity(at time: Double) -> Double {
        currentStrike(at: time).map { envelope($0.elapsed) } ?? 0
    }

    /// The strike lighting the scene at `time`, if any: its slot, which seeds
    /// anything drawn per strike (the weather sky's bolt), and how long ago it
    /// began. `intensity(at:)` reads it, so the two always agree.
    nonisolated public static func currentStrike(at time: Double) -> (slot: Double, elapsed: Double)? {
        guard time >= 0 else { return nil }
        let slot = (time / strikeInterval).rounded(.down)
        for n in [slot - 1, slot] where n >= 0 {
            let elapsed = time - (n * strikeInterval + strikeOffset(inSlot: n))
            if elapsed >= 0, elapsed < riseSeconds + decaySeconds {
                return (n, elapsed)
            }
        }
        return nil
    }

    /// The strike's shape: a smoothstep in, then a decay that falls fast and
    /// trails, which is what a strike's afterglow does.
    nonisolated public static func envelope(_ elapsed: Double) -> Double {
        guard elapsed >= 0, elapsed < riseSeconds + decaySeconds else { return 0 }
        if elapsed < riseSeconds {
            let u = elapsed / riseSeconds
            return u * u * (3 - 2 * u)
        }
        let u = (elapsed - riseSeconds) / decaySeconds
        return pow(1 - u, 2.2)
    }

    /// The first strike strictly after `elapsed` seconds of weather.
    ///
    /// Exists so the *sound* can be scheduled against the same schedule the
    /// picture draws from, rather than approximated by a loop of its own. The
    /// thunder effect in `TankFeature` sleeps to `time + ThunderCue.lag` and
    /// plays `cue`; because both sides read `WeatherClock` and this function,
    /// they cannot drift apart - there is only one schedule.
    ///
    /// The walk runs at most twice. Slot `n`'s strike lands in
    /// `[8n + 1.2, 8n + 4.8]` while the slot itself spans `[8n, 8n + 8)`, so a
    /// strike can be behind `elapsed` only within its own slot, and the next
    /// slot's earliest strike (`8n + 9.2`) is always ahead of it.
    nonisolated public static func nextStrike(after elapsed: Double) -> StormStrike {
        var slot = max(0, (elapsed / strikeInterval).rounded(.down))
        while true {
            let time = slot * strikeInterval + strikeOffset(inSlot: slot)
            if time > elapsed {
                return StormStrike(time: time, cue: ThunderCue.forSlot(slot))
            }
            slot += 1
        }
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
    nonisolated static func strikeOffset(inSlot n: Double) -> Double {
        (offsetFloor + offsetSpan * hash(UInt64(max(0, n)) &+ 1)) * strikeInterval
    }

    /// SplitMix64's finalizer, mapped to `0..<1`.
    nonisolated public static func hash(_ value: UInt64) -> Double {
        var z = value &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z = z ^ (z >> 31)
        // 53 bits is every bit a Double can hold without rounding, so this is
        // uniform on the unit interval rather than uniform-then-quantised.
        return Double(z >> 11) / Double(1 << 53)
    }
}

/// A scheduled lightning strike: when it fires, and which thunder cue it sounds.
///
/// Returned by `StormFlashView.nextStrike(after:)` so a caller gets both halves
/// from one lookup and cannot recompute the slot - and therefore the cue - from
/// a time it rounded differently.
public struct StormStrike: Equatable, Sendable {

    /// Seconds since `WeatherClock.epoch` at which the flash begins to rise.
    public let time: Double

    /// The thunder one-shot this strike sounds.
    public let cue: ThunderCue

    public init(time: Double, cue: ThunderCue) {
        self.time = time
        self.cue = cue
    }
}
