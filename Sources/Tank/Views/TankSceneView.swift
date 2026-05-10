import Models
import Progression
import SharedUI
import SwiftUI

/// Static placeholder for the live aquarium scene.
///
/// The real implementation embeds a `SpriteView` rendering the SpriteKit
/// `TankScene` (creature animation, water shader, decor sprites, parallax
/// environment scroll) — that work is deferred to a later iteration. This
/// placeholder gives a feel for the two visual mechanics each metric drives:
///  - **Water → creature size.** Each water-bar segment crossing grows the
///    creature symbol to the next growth stage's size. The number of
///    growth stages comes from `tank.companionSpecies.growthStages.count`
///    — a 5-stage goldfish steps through 5 sizes, a 6-stage future
///    jellyfish steps through 6.
///  - **Steps → creature motion + environment shift.** The creature swims
///    with progressively richer motion (amplitude, speed, journey-translation)
///    as the steps bar fills, and the environment shifts in parallel from
///    the active `Journey`'s keyframes. At fraction 0 the fish does a
///    subtle ambient drift in place; at fraction 1 it sweeps actively across
///    the tank with a visible body tilt and quick swim cycle.
///
/// **Per-tank segment counts.** Every visual quantity here is a function of
/// the tank's normalized progress fractions:
///  - `waterFraction = waterSegment / waterSegmentsPerBar` drives creature
///    size via linear interpolation across the species's stage range.
///  - `stepsFraction = stepsSegment / stepsSegmentsPerBar` drives swim
///    params (interpolated) and which keyframe paints the backdrop.
///
/// Both fractions land in `[0, 1]` regardless of how many segments each
/// tank has, so a 5-segment quiet pond and a 10-segment Titanic descent
/// render through identical rendering math.
///
/// Reduce-motion accessibility (`@Environment(\.accessibilityReduceMotion)`):
/// when the user has enabled Reduce Motion, the journey translation is
/// disabled (creature stays centered) and the swim amplitude is clamped to
/// the fraction-0 ambient baseline regardless of step progress. The
/// keyframe's `hueShiftDegrees` is also clamped to 0 so the environment
/// doesn't appear to shift around the user. The fish still drifts subtly
/// so the scene isn't dead-still, but no large arcs and no horizontal
/// travel.
///
/// TODO: replace with `SpriteView(scene: TankScene(state: ...))` once the
/// SpriteKit pipeline lands. The real version uses a parallax-scrolling
/// backdrop tied to `stepsFraction` for the environment-shift mechanic and
/// per-species swim cycles (sine-wave fish, tentacle octopus, bell-pulse
/// jellyfish, radial sea star) instead of the SF Symbol oscillation here.
/// The real renderer will also paint `Keyframe.sceneryAssetIDs` /
/// `parallaxLayerIDs` and respect `lightingHint` — fields that this
/// placeholder ignores entirely.
struct TankSceneView: View {

    let tank: Tank
    let journey: Journey
    let waterSegment: Int          // 0...tank.waterSegmentsPerBar — drives creature size
    let stepsSegment: Int          // 0...tank.stepsSegmentsPerBar — drives swim + keyframe

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            backdrop
            particles
            animatedCreature
            todoMarker
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 240, idealHeight: 280)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    // MARK: - Normalized progress fractions

    /// Steps progress on `[0, 1]`, fed to keyframe interpolation and swim
    /// params. Computed against the *tank's* per-tank segment count so
    /// 5-segment and 10-segment journeys both end at fraction 1.0.
    private var stepsFraction: Double {
        let total = max(1, tank.stepsSegmentsPerBar)
        return max(0, min(1, Double(stepsSegment) / Double(total)))
    }

    /// Water progress on `[0, 1]`. Drives creature size interpolation across
    /// the species's growth stage range.
    private var waterFraction: Double {
        let total = max(1, tank.waterSegmentsPerBar)
        return max(0, min(1, Double(waterSegment) / Double(total)))
    }

    // MARK: - Backdrop

    /// The journey keyframe at the current steps progress. Uses the
    /// fraction-based lookup so a journey can ship more (or fewer)
    /// keyframes than the bar's segment count without breaking the
    /// renderer — the keyframes get distributed evenly across the bar's
    /// progress range.
    private var activeKeyframe: Keyframe {
        journey.keyframe(atProgress: stepsFraction)
    }

    private var backdrop: some View {
        LinearGradient(
            colors: backdropColors,
            startPoint: .top,
            endPoint: .bottom
        )
        // Per-segment hue rotation comes from the journey keyframe.
        // v1 default journeys ramp 0/8/16/24/32/40 degrees so the
        // environment visibly shifts as the user walks. Held at 0° when
        // reduce-motion is on so the environment doesn't appear to shift.
        .hueRotation(.degrees(reduceMotion ? 0 : activeKeyframe.hueShiftDegrees))
    }

    /// Resolves the keyframe's gradient color asset ids to actual `Color`
    /// values via the **SharedUI** bundle (not Tank's). Theme stop colors
    /// like `Theme.TropicalReef.Stop1` live in
    /// `SharedUI/Resources/Assets.xcassets`; using `.module` here would
    /// resolve against Tank's own bundle and miss the asset.
    ///
    /// Falls back to the theme's existing 4-stop gallery gradient if the
    /// keyframe didn't ship gradient ids (defensive — every bundled
    /// journey keyframe declares them, but a future custom-content path
    /// could legitimately ship an empty list to rely on a static parallax
    /// layer instead).
    private var backdropColors: [Color] {
        guard !activeKeyframe.gradientColorIDs.isEmpty else {
            return tank.companionSpecies.theme.galleryGradientColors
        }
        return activeKeyframe.gradientColorIDs.map {
            Color($0, bundle: .sharedUI)
        }
    }

    /// Renders the keyframe's particle layer as a simple opacity overlay.
    /// The placeholder doesn't actually emit particles; it just dims a
    /// subtle white wash whose opacity scales with `intensity`, so the
    /// segment-progress visual cue still reads at a glance. The real
    /// SpriteKit pipeline will replace this with an `SKEmitterNode` per
    /// `ParticleKind`. v1 only authors `.bubbles` configs.
    @ViewBuilder
    private var particles: some View {
        if let config = activeKeyframe.particleConfig {
            // Intensity 0...1 maps to opacity 0...0.18 — visible enough to
            // show "more bubbles at later segments" but not so much that it
            // overwhelms the creature.
            let opacity = max(0, min(1, config.intensity)) * 0.18
            Color.white.opacity(opacity)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Creature

    /// Throttled to ~30fps via `minimumInterval` so the placeholder doesn't
    /// burn battery at the display refresh rate. SwiftUI naturally pauses
    /// the timeline when the view is offscreen (e.g., user switches tabs).
    private var animatedCreature: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { context in
            let params = swimParams(forFraction: stepsFraction, reduceMotion: reduceMotion)
            let t = context.date.timeIntervalSinceReferenceDate
            let phase = t * (2.0 * .pi / params.period)
            let dx = sin(phase) * params.amplitudeX
            let dy = cos(phase * 0.7) * params.amplitudeY
            let tilt = sin(phase) * params.rotationDeg

            Image(systemName: tank.companionSpecies.symbolPlaceholder)
                .font(.system(size: creatureSize, weight: .regular))
                .foregroundStyle(.white)
                .symbolRenderingMode(.hierarchical)
                .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
                .offset(x: params.baseX + dx, y: dy)
                .rotationEffect(.degrees(tilt))
                .accessibilityLabel(Text(tank.companionName))
        }
    }

    /// Creature size scales linearly with water progress across the
    /// species's stage count. Same visual contract as the previous
    /// hardcoded `[56, 72, 92, 116, 140]` table for a 5-stage species —
    /// stage 0 lands at the smallest, the final stage lands at the
    /// largest, intermediate stages spread evenly. A 6-stage species
    /// gets 6 size points across the same range; a 4-stage species gets
    /// 4. The SF-Symbol size jumps still feel discrete because the water
    /// segment is integer.
    private var creatureSize: CGFloat {
        let minSize: CGFloat = 56
        let maxSize: CGFloat = 140
        return minSize + CGFloat(waterFraction) * (maxSize - minSize)
    }

    // MARK: - Swim parameters (fraction-interpolated)

    private struct SwimParams {
        /// Persistent x-offset — where the fish has "swum to" along its
        /// journey. ±60pt across the full bar range. Held at 0 when
        /// reduce-motion is on (no journey translation).
        let baseX: CGFloat
        /// Half-width of the horizontal swim arc oscillation around `baseX`.
        let amplitudeX: CGFloat
        /// Half-height of the vertical wiggle.
        let amplitudeY: CGFloat
        /// Seconds per full swim cycle. Lower = faster, more energetic.
        let period: Double
        /// Body-tilt amplitude in degrees, peak-to-peak halved.
        let rotationDeg: Double
    }

    /// Fraction-interpolated swim characteristics. Same endpoint values as
    /// the previous segment-keyed table (0 → ambient drift, 1 → vigorous
    /// swim across the tank); intermediate fractions linearly interpolate
    /// between the two. Decoupling from the segment count means a tank
    /// with 5, 7, or 12 steps-bar segments all render through identical
    /// motion math. Reduce-motion overrides clamp to the fraction-0
    /// ambient baseline regardless of step progress, and zero out the
    /// journey translation.
    private func swimParams(
        forFraction fraction: Double,
        reduceMotion: Bool
    ) -> SwimParams {
        if reduceMotion {
            // Subtle ambient drift only — no journey, no big arcs.
            return SwimParams(
                baseX: 0,
                amplitudeX: 4,
                amplitudeY: 1.5,
                period: 2.5,
                rotationDeg: 1.5
            )
        }
        let f = max(0, min(1, fraction))
        // Fraction 0 endpoint — subtle ambient drift, fish on the left.
        let start = SwimParams(baseX: -60, amplitudeX: 4,  amplitudeY: 1.5, period: 2.5, rotationDeg: 2)
        // Fraction 1 endpoint — vigorous swim, fish swept to the right.
        let end   = SwimParams(baseX:  60, amplitudeX: 40, amplitudeY: 10,  period: 0.8, rotationDeg: 15)
        return SwimParams(
            baseX:       start.baseX       + CGFloat(f) * (end.baseX - start.baseX),
            amplitudeX:  start.amplitudeX  + CGFloat(f) * (end.amplitudeX - start.amplitudeX),
            amplitudeY:  start.amplitudeY  + CGFloat(f) * (end.amplitudeY - start.amplitudeY),
            period:      start.period      + f * (end.period - start.period),
            rotationDeg: start.rotationDeg + f * (end.rotationDeg - start.rotationDeg)
        )
    }

    private var todoMarker: some View {
        VStack {
            Spacer()
            HStack {
                Text("Tank.Scene.Placeholder.Marker", bundle: .module)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background {
                        Capsule().fill(.black.opacity(0.25))
                    }
                Spacer()
            }
            .padding(12)
        }
    }
}
