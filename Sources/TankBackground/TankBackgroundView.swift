import AppDependencies
import Foundation
import Models
import SharedUI
import SwiftUI

/// The reusable water background for every tank-adjacent screen: a themed
/// gradient with an optional ambient particle field layered on top.
///
/// This is the **background** layer only — it renders *behind* content (a
/// creature on the tank, glass cards on a picker). Celebration is expressed by
/// **composition**, not a mode flag: layer `TankAuraView` as a foreground
/// overlay over the creature to get the completed-tank look. So the three
/// layers that sandwich a creature are:
///
///     ZStack {
///         TankBackgroundView(...)   // gradient + ambient particles (behind)
///         creature                  // the tank's store-driven scene
///         if celebrating { TankAuraView(...) }   // foreground overlay
///     }
///
/// The ambient particles are the same SpriteKit emitters the live tank uses
/// (never a SwiftUI look-alike) and ramp denser/faster as `progress` rises —
/// screens that don't track progress pass a constant. Store-less and
/// SwiftUI-hostable so any feature can drop it in. Decorative, so the whole
/// view is `.accessibilityHidden`.
public struct TankBackgroundView: View {

    let palette: [Color]
    let hueShiftDegrees: Double
    let particle: ParticleConfig?
    let lightRays: LightRays?
    let progress: Double
    let reduceMotion: Bool
    let showsDepthLayer: Bool

    /// The primitive initializer — everything resolved by the caller.
    ///
    /// - Parameters:
    ///   - palette: Gradient stops, top → bottom (already resolved asset-catalog
    ///     `Color`s). Empty falls back to a flat teal tint.
    ///   - hueShiftDegrees: Hue rotation applied on top of the gradient.
    ///   - particle: The ambient particle layer; `nil` renders gradient only.
    ///   - lightRays: Optional crepuscular light-shaft overlay (moonlight /
    ///     twilight); `nil` renders no rays.
    ///   - progress: Steps fraction (0…1) driving the particle density/flow ramp.
    ///     Screens with no live progress pass a constant.
    ///   - reduceMotion: When `true`, the particle layer clamps to a low
    ///     intensity ceiling and drops the step-driven flow current.
    ///   - showsDepthLayer: When `true`, renders the procedural far-plane depth
    ///     blobs (the large soft "bubble" the live tank draws behind its
    ///     creature). Off by default — the active/completed tank already gets
    ///     this from its creature scene, so only creature-less screens that want
    ///     the depth cue (onboarding) opt in, and no screen doubles it.
    public init(
        palette: [Color],
        hueShiftDegrees: Double = 0,
        particle: ParticleConfig? = nil,
        lightRays: LightRays? = nil,
        progress: Double = 0,
        reduceMotion: Bool = false,
        showsDepthLayer: Bool = false
    ) {
        self.palette = palette
        self.hueShiftDegrees = hueShiftDegrees
        self.particle = particle
        self.lightRays = lightRays
        self.progress = progress
        self.reduceMotion = reduceMotion
        self.showsDepthLayer = showsDepthLayer
    }

    /// Snapshot seam — `false` (set via `snapshotTankParticlesDisabled()`) drops
    /// the Metal particle layer so offscreen captures render gradient (+ light
    /// rays) only. `true` everywhere in the app.
    @Environment(\.pixfinTankParticlesEnabled) private var particlesEnabled

    /// Whether to draw the far-plane depth blobs. The caller opts in via
    /// `showsDepthLayer`, but they're suppressed whenever the scene has light
    /// rays: rays and the blobs both convey depth/atmosphere, and stacking both
    /// reads busy (the crepuscular shafts are that scene's signature). So a
    /// ray scene shows rays, a ray-less scene that opts in shows the blobs.
    private var rendersDepthLayer: Bool {
        showsDepthLayer && lightRays == nil
    }

    public var body: some View {
        ZStack {
            TankWaterGradient(palette: palette, hueShiftDegrees: hueShiftDegrees)
            // Crepuscular light shafts filtering through the water — moonlight
            // on the moonlit reef, cool downwelling twilight on the deep-sea
            // descent. Layered over the gradient but under the particle field.
            // Pure SwiftUI (Canvas), so it renders on device AND through the
            // offscreen snapshot path.
            if let lightRays {
                LightRaysView(style: lightRays)
            }
            #if canImport(SpriteKit)
            // Mount the SpriteKit layer when there's a particle field OR the
            // far-plane depth blobs are wanted (or both). Both live behind the
            // `particlesEnabled` snapshot seam, so offscreen captures render
            // gradient (+ light rays) only — same as before.
            if particlesEnabled, particle != nil || rendersDepthLayer {
                TankParticleLayer(
                    config: particle,
                    progress: progress,
                    reduceMotion: reduceMotion,
                    showsDepthLayer: rendersDepthLayer
                )
            }
            #endif
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Light rays

/// Soft crepuscular light shafts (a `Canvas` overlay) that give a scene the
/// sense of light filtering down through the water. Three styles:
///   - `.moonlight` — silver light slanting in from the upper-left (moonlit reef).
///   - `.twilight` — cool blue light welling straight down from the surface
///     (deep-sea descent's twilight zone), broader and more symmetric.
///   - `.canopy` — warm gold broken by leaf shadow (the flooded forest). The one
///     style whose shafts are cut into segments rather than drawn as clean
///     wedges; see `Params.breaks`.
///
/// Pure SwiftUI, so it renders both on device and through the offscreen snapshot
/// path (unlike the SpriteKit particle layer). Static — the shafts don't move —
/// so there's no vection to suppress under Reduce Motion (ambient motion is
/// carried by the particle field, which already honors it via `TankParticleDriver`).
struct LightRaysView: View {

    let style: LightRays

    var body: some View {
        let p = Params(style: style)
        Canvas { context, size in
            let w = size.width
            let h = size.height
            // The light source sits just above the top edge; every shaft fans
            // out from this single point.
            let source = CGPoint(x: w * p.sourceX, y: h * p.sourceY)

            // Faint glow where the light enters at the top.
            context.fill(
                Path(ellipseIn: CGRect(
                    x: source.x - w * 0.45, y: source.y - h * 0.18,
                    width: w * 0.9, height: h * 0.55
                )),
                with: .radialGradient(
                    Gradient(colors: [p.tint.opacity(p.glow), .clear]),
                    center: source, startRadius: 0, endRadius: h * 0.42
                )
            )

            // Shared vertical fade so all shafts dim with depth.
            let reach = h * 2.4
            let fade = GraphicsContext.Shading.linearGradient(
                Gradient(stops: [
                    .init(color: p.tint, location: 0.0),
                    .init(color: p.tint.opacity(0.45), location: 0.4),
                    .init(color: .clear, location: 0.9),
                ]),
                startPoint: CGPoint(x: source.x, y: 0),
                endPoint: CGPoint(x: source.x, y: h)
            )
            for (index, shaft) in p.shafts.enumerated() {
                let center = shaft.tilt * .pi / 180
                let half = shaft.half * .pi / 180
                func point(_ angle: Double, _ distance: Double) -> CGPoint {
                    CGPoint(x: source.x + distance * sin(angle),
                            y: source.y + distance * cos(angle))
                }
                context.opacity = shaft.peak

                guard !p.breaks.isEmpty else {
                    // Unbroken: one wedge from the source to the far edge. The
                    // two marine styles take this path and render exactly as
                    // they always have.
                    var path = Path()
                    path.move(to: source)
                    path.addLine(to: point(center - half, reach))
                    path.addLine(to: point(center + half, reach))
                    path.closeSubpath()
                    context.fill(path, with: fade)
                    continue
                }

                // Broken: the shaft becomes a run of trapezoids with leaf
                // shadow in the gaps. Each shaft's pattern is offset so the
                // gaps don't line up across the fan into horizontal bands,
                // which would read as a venetian blind rather than as foliage.
                let offset = Double(index) * p.breakStagger
                for span in p.breaks {
                    let start = (span.start + offset).truncatingRemainder(dividingBy: 1)
                    let end = min(1, start + (span.end - span.start))
                    guard end > start else { continue }
                    var path = Path()
                    path.move(to: point(center - half, reach * start))
                    path.addLine(to: point(center - half, reach * end))
                    path.addLine(to: point(center + half, reach * end))
                    path.addLine(to: point(center + half, reach * start))
                    path.closeSubpath()
                    context.fill(path, with: fade)
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// Per-style geometry + tint. Colors are mode-invariant (light through
    /// water is the same silver / cool-blue in light and dark), matching the
    /// particle tints they sit beside. Shafts: (tilt from vertical°, angular
    /// half-width°, peak opacity).
    private struct Params {
        let tint: Color
        let sourceX: Double
        let sourceY: Double
        let glow: Double
        let shafts: [(tilt: Double, half: Double, peak: Double)]

        /// Fractions of each shaft's reach where light actually gets through.
        /// **Empty means an unbroken shaft** and takes the original single-wedge
        /// path — the two marine styles rely on that, so their rendering is
        /// untouched. Several spans give canopy dapple.
        let breaks: [(start: Double, end: Double)]

        /// How far each successive shaft's break pattern is slid along its own
        /// length. Without it every shaft's gaps sit at the same depth and the
        /// fan reads as a venetian blind.
        let breakStagger: Double

        init(style: LightRays) {
            breaks = Self.leafBreaks(for: style)
            breakStagger = style == .canopy ? 0.17 : 0
            switch style {
            case .moonlight:
                // Silver moonlight from the upper-left — an asymmetric fan.
                tint = Color(red: 0.82, green: 0.88, blue: 1.0)
                sourceX = 0.32
                sourceY = -0.10
                glow = 0.18
                shafts = [
                    (-19, 2.0, 0.11),
                    (-8,  3.0, 0.17),
                    (3,   2.2, 0.12),
                    (13,  3.4, 0.16),
                    (24,  2.4, 0.10),
                ]
            case .twilight:
                // Cool blue light welling down from a centred surface source —
                // broader and more symmetric than the moonlight fan.
                tint = Color(red: 0.55, green: 0.76, blue: 0.98)
                sourceX = 0.50
                sourceY = -0.14
                glow = 0.16
                shafts = [
                    (-27, 2.8, 0.09),
                    (-15, 3.4, 0.13),
                    (-5,  2.6, 0.11),
                    (5,   2.6, 0.12),
                    (15,  3.4, 0.14),
                    (27,  2.8, 0.10),
                ]
            case .canopy:
                // Warm gold through a gap in the flooded forest's canopy.
                // **Not green**: a green ray over the jungle-green theme stops
                // is invisible, and light that has broken through leaves really
                // is golden. It also agrees with the ochre seedfall drifting
                // through it.
                tint = Color(red: 0.96, green: 0.88, blue: 0.55)
                sourceX = 0.42       // Off-centre; a canopy gap is not centred.
                sourceY = -0.12
                glow = 0.13          // Dimmer than either marine style — a canopy holds light out.
                // More shafts, narrower and unevener than the marine fans:
                // canopy light arrives through many small gaps rather than one
                // clean opening.
                shafts = [
                    (-31, 1.6, 0.10),
                    (-21, 2.6, 0.14),
                    (-11, 1.4, 0.09),
                    (-2,  3.0, 0.15),
                    (9,   1.8, 0.11),
                    (18,  2.4, 0.13),
                    (29,  1.5, 0.08),
                ]
            }
        }

        /// Leaf shadow, as spans of each shaft that survive it. Only `.canopy`
        /// is broken; the marine styles return an empty list and keep the
        /// original unbroken wedge.
        private static func leafBreaks(for style: LightRays) -> [(start: Double, end: Double)] {
            switch style {
            case .moonlight, .twilight:
                return []
            case .canopy:
                return [(0.0, 0.30), (0.40, 0.62), (0.72, 0.95)]
            }
        }
    }
}

// MARK: - Journey / theme convenience initializers

public extension TankBackgroundView {

    /// Resolves the background from a `Journey` at a given progress fraction —
    /// picking that journey's keyframe (gradient stops, hue shift, particle
    /// config) via `Journey.keyframe(atProgress:)`. The faithful way to render
    /// a specific journey's backdrop, because 3 journeys override the theme
    /// palette (`tropical-reef-swim`, `moonlit-reef`, `marine-snow`), so the
    /// keyframe's own `gradientColorIDs` — not the theme stops — are correct.
    init(
        journey: Journey,
        progress: Double = 0,
        reduceMotion: Bool = false,
        showsDepthLayer: Bool = false
    ) {
        let keyframe = journey.keyframe(atProgress: progress)
        self.init(
            palette: TankBackgroundView.resolvePalette(keyframe.gradientColorIDs),
            hueShiftDegrees: keyframe.hueShiftDegrees,
            particle: keyframe.particleConfig,
            lightRays: keyframe.lightRays,
            progress: progress,
            reduceMotion: reduceMotion,
            showsDepthLayer: showsDepthLayer
        )
    }

    /// Resolves the background from a specific `Keyframe` — the exact source the
    /// creature scene reads (gradient stops, hue shift, particle config straight
    /// off the keyframe). `nil` renders the flat teal fallback with no particles,
    /// matching the scene's no-keyframe state. This is the faithful entry point
    /// for the active/completed tank, which already holds the derived
    /// `activeKeyframe`, so the background renders pixel-identically to the old
    /// in-scene backdrop + ambient particle layer.
    init(
        keyframe: Keyframe?,
        progress: Double = 0,
        reduceMotion: Bool = false,
        showsDepthLayer: Bool = false
    ) {
        self.init(
            palette: TankBackgroundView.resolvePalette(keyframe?.gradientColorIDs ?? []),
            hueShiftDegrees: keyframe?.hueShiftDegrees ?? 0,
            particle: keyframe?.particleConfig,
            lightRays: keyframe?.lightRays,
            progress: progress,
            reduceMotion: reduceMotion,
            showsDepthLayer: showsDepthLayer
        )
    }

    /// Resolves the background from a theme's **default journey** at progress 0
    /// — the calm starting scene for that biome. Uses the bundled catalog so
    /// the palette/particle exactly match the default journey the tank flow
    /// would seed for the theme (no duplicated catalog data).
    init(theme: SpeciesTheme, reduceMotion: Bool = false, showsDepthLayer: Bool = false) {
        self.init(
            journey: BundledJourneyRepository().defaultJourney(for: theme),
            progress: 0,
            reduceMotion: reduceMotion,
            showsDepthLayer: showsDepthLayer
        )
    }

    /// Optional-theme convenience for screens where the theme isn't chosen yet
    /// (e.g. a theme picker before the first tap): `nil` renders a defined
    /// default palette (the Freshwater theme stops, gradient only).
    init(theme: SpeciesTheme?, reduceMotion: Bool = false, showsDepthLayer: Bool = false) {
        if let theme {
            self.init(theme: theme, reduceMotion: reduceMotion, showsDepthLayer: showsDepthLayer)
        } else {
            self.init(
                palette: SpeciesTheme.freshwater.galleryGradientColors,
                hueShiftDegrees: 0,
                particle: nil,
                progress: 0,
                reduceMotion: reduceMotion,
                showsDepthLayer: showsDepthLayer
            )
        }
    }
}

extension TankBackgroundView {

    /// Resolves keyframe gradient-color asset ids against `SharedUI`'s bundle
    /// (each id is an asset-catalog color with Light + Dark variants). An empty
    /// id list yields an empty palette, which `TankWaterGradient` renders as its
    /// flat teal fallback — the same behavior as the creature backdrop.
    static func resolvePalette(_ ids: [String]) -> [Color] {
        ids.map { Color($0, bundle: .sharedUI) }
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Freshwater · light") {
    TankBackgroundView(
        journey: BundledJourneyRepository().journey(id: BundledJourneyRepository.JourneyID.freshwaterDrift)!,
        progress: 0.3
    )
    .preferredColorScheme(.light)
    .ignoresSafeArea()
}

#Preview("Freshwater full · dark") {
    TankBackgroundView(
        journey: BundledJourneyRepository().journey(id: BundledJourneyRepository.JourneyID.freshwaterDrift)!,
        progress: 0.9
    )
    .preferredColorScheme(.dark)
    .ignoresSafeArea()
}

#Preview("Tropical Reef swim · light") {
    TankBackgroundView(theme: .tropicalReef)
        .preferredColorScheme(.light)
        .ignoresSafeArea()
}

#Preview("Deep Sea descent · dark") {
    TankBackgroundView(theme: .deepSea)
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
}

#Preview("Bioluminescent drift · dark") {
    TankBackgroundView(
        journey: BundledJourneyRepository().journey(id: BundledJourneyRepository.JourneyID.bioluminescentDrift)!,
        progress: 0.8
    )
    .preferredColorScheme(.dark)
    .ignoresSafeArea()
}

#Preview("Moonlit reef · light") {
    TankBackgroundView(
        journey: BundledJourneyRepository().journey(id: BundledJourneyRepository.JourneyID.moonlitReef)!,
        progress: 0.5
    )
    .preferredColorScheme(.light)
    .ignoresSafeArea()
}

#Preview("Moonlit reef · dark") {
    TankBackgroundView(
        journey: BundledJourneyRepository().journey(id: BundledJourneyRepository.JourneyID.moonlitReef)!,
        progress: 0.5
    )
    .preferredColorScheme(.dark)
    .ignoresSafeArea()
}

#Preview("Deep sea descent · light") {
    TankBackgroundView(
        journey: BundledJourneyRepository().journey(id: BundledJourneyRepository.JourneyID.deepSeaDescent)!,
        progress: 0.5
    )
    .preferredColorScheme(.light)
    .ignoresSafeArea()
}

#Preview("Marine snow · light") {
    TankBackgroundView(
        journey: BundledJourneyRepository().journey(id: BundledJourneyRepository.JourneyID.marineSnow)!,
        progress: 0.7
    )
    .preferredColorScheme(.light)
    .ignoresSafeArea()
}

#Preview("Marine snow · dark") {
    TankBackgroundView(
        journey: BundledJourneyRepository().journey(id: BundledJourneyRepository.JourneyID.marineSnow)!,
        progress: 0.7
    )
    .preferredColorScheme(.dark)
    .ignoresSafeArea()
}

#Preview("Theme picker (no selection)") {
    // The optional-theme path — a defined default palette, gradient only.
    TankBackgroundView(theme: SpeciesTheme?.none)
        .ignoresSafeArea()
}

#Preview("Celebration composite (background + aura)") {
    // The three-layer sandwich without a creature: background behind, aura in
    // front. reduceMotion true so the preview shows the settled static frame.
    ZStack {
        TankBackgroundView(theme: .tropicalReef, reduceMotion: true)
        TankAuraView(
            palette: SpeciesTheme.tropicalReef.galleryGradientColors,
            reduceMotion: true
        )
    }
    .ignoresSafeArea()
}

#Preview("Aura · deep sea (animated)") {
    ZStack {
        TankBackgroundView(theme: .deepSea)
        TankAuraView(palette: SpeciesTheme.deepSea.galleryGradientColors)
    }
    .preferredColorScheme(.dark)
    .ignoresSafeArea()
}
#endif
