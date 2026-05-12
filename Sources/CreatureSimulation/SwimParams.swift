import CoreGraphics
import Foundation

/// Per-frame motion parameters the SKScene reads each render tick to
/// position + rotate the creature node.
///
/// These are *targets* — the reducer computes them from `stepsFraction +
/// motionArchetype + reduceMotion` whenever inputs change, and the SKScene
/// applies them to the node via sine/cos math driven by the scene's own
/// frame clock. Per [STACK.md §3.1](STACK.md), per-frame motion math lives
/// in the scene; the reducer owns only the targets.
///
/// All fields are derived from the simulation's normalized `stepsFraction`
/// (`[0, 1]`), interpolated linearly between an "ambient" start and a
/// "vigorous" end whose endpoints differ per archetype. With Reduce Motion
/// on, the result is clamped to the ambient baseline regardless of fraction
/// — the creature stops translating, swim arcs shrink, the journey-progress
/// motion cue is suppressed.
public struct SwimParams: Hashable, Sendable {

    /// Persistent x-offset — where the creature has "swum to" along its
    /// journey. Drives the visual "fish has moved further from start"
    /// effect as the steps bar fills. Held at 0 when reduce-motion is on
    /// (no journey translation).
    public var baseX: CGFloat

    /// Half-width of the horizontal swim arc oscillation around `baseX`.
    public var amplitudeX: CGFloat

    /// Half-height of the vertical wiggle.
    public var amplitudeY: CGFloat

    /// Seconds per full swim cycle. Lower = faster, more energetic.
    public var period: Double

    /// Body-tilt amplitude in degrees, peak-to-peak halved.
    public var rotationDeg: Double

    /// Optional uniform scale-pulse amplitude (jellyfish bell-pulse,
    /// coral subtle breath). Zero for archetypes that don't pulse.
    public var scalePulseAmplitude: CGFloat

    /// Period of the scale-pulse cycle. Independent of `period` so the
    /// pulse can run on its own rhythm (e.g. jellyfish pulses every ~1s
    /// regardless of swim speed).
    public var scalePulsePeriod: Double

    public init(
        baseX: CGFloat,
        amplitudeX: CGFloat,
        amplitudeY: CGFloat,
        period: Double,
        rotationDeg: Double,
        scalePulseAmplitude: CGFloat = 0,
        scalePulsePeriod: Double = 1.0
    ) {
        self.baseX = baseX
        self.amplitudeX = amplitudeX
        self.amplitudeY = amplitudeY
        self.period = period
        self.rotationDeg = rotationDeg
        self.scalePulseAmplitude = scalePulseAmplitude
        self.scalePulsePeriod = scalePulsePeriod
    }

    /// The "do nothing visible" baseline. Subtle drift only, used as the
    /// reduce-motion clamp value and as the fraction-0 endpoint for fish.
    public static let ambient = SwimParams(
        baseX: 0,
        amplitudeX: 4,
        amplitudeY: 1.5,
        period: 2.5,
        rotationDeg: 1.5
    )

    /// Computes swim parameters for the given progress fraction + archetype.
    /// Reduce-motion clamps to the archetype's ambient endpoint with no
    /// journey translation regardless of fraction.
    public static func interpolated(
        fraction: Double,
        archetype: MotionArchetype,
        reduceMotion: Bool
    ) -> SwimParams {
        let endpoints = endpoints(for: archetype)
        if reduceMotion {
            // Clamp to archetype-appropriate ambient drift, baseX zeroed
            // so the creature stays centered.
            var clamped = endpoints.start
            clamped.baseX = 0
            return clamped
        }
        let f = max(0, min(1, fraction))
        return lerp(start: endpoints.start, end: endpoints.end, fraction: f)
    }

    /// Per-archetype start (fraction 0, ambient drift) and end (fraction 1,
    /// vigorous motion) endpoints. Linear interpolation between them
    /// smoothly maps the steps progress to motion intensity. Fish are the
    /// reference profile; non-fish archetypes adjust amplitude / period /
    /// pulse to convey their distinct character.
    private static func endpoints(
        for archetype: MotionArchetype
    ) -> (start: SwimParams, end: SwimParams) {
        switch archetype {
        case .fish:
            // Start centered (creature just arrived in the tank) and
            // drift rightward as the steps bar fills — by the time the
            // bar is full the fish has swum to the right side of the
            // tank, conveying the "journey" mechanic visually.
            return (
                start: SwimParams(baseX:  0, amplitudeX:  6, amplitudeY:  2.5, period: 2.5, rotationDeg:  2),
                end:   SwimParams(baseX: 70, amplitudeX: 40, amplitudeY: 10.0, period: 0.8, rotationDeg: 15)
            )

        case .octopus:
            // Slower lateral motion, more vertical undulation, longer
            // period — octopus pulse-jets through the water rather than
            // continuous swim. Starts centered.
            return (
                start: SwimParams(baseX:  0, amplitudeX:  4, amplitudeY:  5, period: 3.0, rotationDeg:  1),
                end:   SwimParams(baseX: 60, amplitudeX: 20, amplitudeY: 24, period: 1.4, rotationDeg:  6)
            )

        case .jellyfish:
            // Minimal lateral motion, signature scale-pulse via the
            // dedicated channel — bell contracts and expands rhythmically
            // independent of the swim cycle.
            return (
                start: SwimParams(
                    baseX: 0, amplitudeX: 2, amplitudeY: 6, period: 2.5, rotationDeg: 0,
                    scalePulseAmplitude: 0.05, scalePulsePeriod: 1.4
                ),
                end: SwimParams(
                    baseX: 30, amplitudeX: 10, amplitudeY: 22, period: 1.4, rotationDeg: 0,
                    scalePulseAmplitude: 0.10, scalePulsePeriod: 0.9
                )
            )

        case .seahorse:
            // Upright drift with a gentle vertical sway from the dorsal-fin
            // flutter. Seahorses are famously slow swimmers — minimal
            // lateral motion, almost no body tilt (they hold upright),
            // small but visible Y-axis bob.
            return (
                start: SwimParams(baseX:   0, amplitudeX: 1, amplitudeY: 2, period: 4.0, rotationDeg: 1),
                end:   SwimParams(baseX:  25, amplitudeX: 4, amplitudeY: 6, period: 2.5, rotationDeg: 4)
            )

        case .squid:
            // Long-period, high-amplitude lateral strokes — squid jet
            // through open water in deliberate bursts rather than
            // continuous motion. Starts centered.
            return (
                start: SwimParams(baseX:  0, amplitudeX:  8, amplitudeY:  3, period: 3.5, rotationDeg:  3),
                end:   SwimParams(baseX: 70, amplitudeX: 50, amplitudeY: 12, period: 1.2, rotationDeg: 18)
            )

        case .coral:
            // Stationary — only a subtle scale-pulse to suggest "alive but
            // anchored." Drift to zero on every channel; the size growth
            // across stages is the primary visual progression.
            return (
                start: SwimParams(
                    baseX: 0, amplitudeX: 0, amplitudeY: 0, period: 6.0, rotationDeg: 0,
                    scalePulseAmplitude: 0.02, scalePulsePeriod: 3.0
                ),
                end: SwimParams(
                    baseX: 0, amplitudeX: 0, amplitudeY: 0, period: 4.0, rotationDeg: 0,
                    scalePulseAmplitude: 0.04, scalePulsePeriod: 2.0
                )
            )
        }
    }

    private static func lerp(
        start: SwimParams,
        end: SwimParams,
        fraction f: Double
    ) -> SwimParams {
        SwimParams(
            baseX:               start.baseX               + CGFloat(f) * (end.baseX - start.baseX),
            amplitudeX:          start.amplitudeX          + CGFloat(f) * (end.amplitudeX - start.amplitudeX),
            amplitudeY:          start.amplitudeY          + CGFloat(f) * (end.amplitudeY - start.amplitudeY),
            period:              start.period              + f * (end.period - start.period),
            rotationDeg:         start.rotationDeg         + f * (end.rotationDeg - start.rotationDeg),
            scalePulseAmplitude: start.scalePulseAmplitude + CGFloat(f) * (end.scalePulseAmplitude - start.scalePulseAmplitude),
            scalePulsePeriod:    start.scalePulsePeriod    + f * (end.scalePulsePeriod - start.scalePulsePeriod)
        )
    }
}
