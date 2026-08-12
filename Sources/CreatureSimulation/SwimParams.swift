import CoreGraphics
import Foundation

/// Per-frame motion parameters the SKScene reads each render tick to
/// position + rotate the creature node.
///
/// These are *targets* — the reducer computes them from `stepsFraction +
/// motionArchetype + reduceMotion` whenever inputs change, and the SKScene
/// applies them to the node via sine/cos math driven by the scene's own
/// frame clock. Per-frame motion math lives in the scene because SpriteKit
/// owns the 60fps render loop — running it through the reducer would mean
/// re-reducing every frame; the reducer owns only the targets, recomputed
/// when inputs change.
///
/// The creature holds a **constant calm in-place idle** for the tank's
/// whole life — it does NOT translate across the tank or speed up as steps
/// accumulate. Journey progress is conveyed by scene parallax (particle
/// flow streaming past + a subtle far-plane drift), so the creature stays a
/// stable, easy tap target and tap reactions never fight a moving body.
/// Profiles differ per archetype in character only (octopus undulates
/// more, seahorse barely sways, jellyfish keeps its bell-pulse).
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

    /// Optional uniform scale-pulse amplitude (jellyfish bell-pulse).
    /// Zero for archetypes that don't pulse.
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

    /// Peak-to-peak travel along whichever axis the profile leans on, in scene
    /// points.
    ///
    /// The dominant axis is the one that matters, because the profiles lean
    /// different ways on purpose - a jellyfish is almost entirely vertical, a
    /// squid almost entirely horizontal - and the eye reads whichever is larger.
    /// Averaging the two would call a creature lively when only one axis moves.
    public var dominantExcursion: CGFloat {
        max(amplitudeX, amplitudeY) * 2
    }

    /// Smallest dominant excursion that still reads as a creature floating in
    /// water rather than a sprite pinned to the glass.
    ///
    /// Calibrated against the seahorse, which is where this went wrong: it used
    /// to travel 2 points peak-to-peak sideways and 4 vertically, which on a
    /// 3x screen is 6 and 12 device pixels spread over a cycle several seconds
    /// long. That is under the threshold at which slow movement registers at
    /// all, so the creature read as frozen - not calm, broken. Ten points is
    /// roughly where a drift starts being noticeable without being watched for.
    public static let minimumVisibleExcursion: CGFloat = 10

    /// Slowest full cycle that still reads as continuous motion. Amplitude
    /// alone is not enough: a generous excursion spread over a long enough
    /// period is just as invisible, since nothing perceptibly moves between one
    /// glance and the next.
    public static let maximumIdlePeriod: Double = 3.5

    /// The creature's constant in-place idle for the given archetype.
    ///
    /// `fraction` and `reduceMotion` are kept for call-site / signature
    /// stability but no longer affect the result: the creature deliberately
    /// does not translate or accelerate with steps. Progress is shown by
    /// scene parallax instead (see the type doc), which keeps the creature a
    /// stable tap target and stops tap reactions from fighting a moving
    /// body. Reduce-motion needs no special case — the idle is already calm
    /// and centered.
    public static func interpolated(
        fraction: Double,
        archetype: MotionArchetype,
        reduceMotion: Bool
    ) -> SwimParams {
        idle(for: archetype)
    }

    /// The per-archetype calm in-place idle. Each profile keeps the creature
    /// centered (`baseX: 0`) with gentle, fixed-rate motion that reads as
    /// "alive" without crossing the tank — the journey is conveyed by scene
    /// parallax, not by translating or accelerating the creature. Profiles
    /// differ only in character. These reuse what were previously the
    /// fraction-0 "ambient" endpoints, so the resting pose is unchanged;
    /// only the step-driven escalation toward a "vigorous" end is removed.
    private static func idle(for archetype: MotionArchetype) -> SwimParams {
        switch archetype {
        case .fish:
            // Side-to-side arc with a little buoyancy under it.
            return SwimParams(baseX: 0, amplitudeX: 8, amplitudeY: 4, period: 2.4, rotationDeg: 2.5)

        case .octopus:
            // More vertical undulation, longer period - octopus pulse-jet
            // rather than swim continuously.
            return SwimParams(baseX: 0, amplitudeX: 5, amplitudeY: 8, period: 2.8, rotationDeg: 1.5)

        case .jellyfish:
            // Lateral motion stays small; the vertical drift and the signature
            // bell-pulse on the dedicated scale channel carry it.
            return SwimParams(
                baseX: 0, amplitudeX: 3, amplitudeY: 8, period: 2.5, rotationDeg: 0,
                scalePulseAmplitude: 0.05, scalePulsePeriod: 1.4
            )

        case .seahorse:
            // Character here is SLOW and UPRIGHT, not small. The old profile
            // tried to say "calm" with amplitude - 2 points sideways over a four
            // second cycle - and that is 6 device pixels, which reads as a
            // sprite stuck to the glass rather than a creature hovering.
            //
            // So it now bobs as far as the rest of the roster and stays
            // distinct the way a seahorse actually is: the least lateral travel
            // of anything that swims, a pronounced vertical hover instead, and a
            // longer cycle than the fish it should never dart about like.
            return SwimParams(baseX: 0, amplitudeX: 4, amplitudeY: 8, period: 3.0, rotationDeg: 2)

        case .squid:
            // Deliberate long-period strokes, the boldest lateral travel here.
            return SwimParams(baseX: 0, amplitudeX: 9, amplitudeY: 5, period: 3.2, rotationDeg: 3)
        }
    }

    /// A livelier "the creature is thriving" profile used while the tank is
    /// completed (and Reduce Motion is off). Same in-place, centered idle —
    /// it still does NOT translate across the tank or change size — but with
    /// a shorter period and larger sway / tilt / a gentle buoyancy breath so
    /// the creature visibly reads as energetic and happy rather than calmly
    /// idling. Tuned per archetype to stay anatomically natural (no
    /// mascot-style bouncing): a seahorse stays comparatively reserved even
    /// when celebrating; a fish/squid gets noticeably more animated.
    public static func celebration(for archetype: MotionArchetype) -> SwimParams {
        switch archetype {
        case .fish:
            return SwimParams(
                baseX: 0, amplitudeX: 14, amplitudeY: 7, period: 1.5, rotationDeg: 7,
                scalePulseAmplitude: 0.035, scalePulsePeriod: 1.1
            )

        case .octopus:
            return SwimParams(
                baseX: 0, amplitudeX: 8, amplitudeY: 12, period: 1.9, rotationDeg: 3,
                scalePulseAmplitude: 0.05, scalePulsePeriod: 1.2
            )

        case .jellyfish:
            // Excited bell-pulse - bigger, quicker than the calm idle pulse.
            return SwimParams(
                baseX: 0, amplitudeX: 4, amplitudeY: 11, period: 1.8, rotationDeg: 0,
                scalePulseAmplitude: 0.10, scalePulsePeriod: 0.9
            )

        case .seahorse:
            // Reserved even when thriving, but it has to clear its own idle by
            // a visible margin - a celebrating creature that moves less than a
            // resting one would read as the tank having gone quiet at exactly
            // the moment it should feel best.
            return SwimParams(
                baseX: 0, amplitudeX: 6, amplitudeY: 11, period: 2.4, rotationDeg: 4,
                scalePulseAmplitude: 0.03, scalePulsePeriod: 1.3
            )

        case .squid:
            return SwimParams(
                baseX: 0, amplitudeX: 16, amplitudeY: 8, period: 2.2, rotationDeg: 6,
                scalePulseAmplitude: 0.03, scalePulsePeriod: 1.2
            )
        }
    }

}
