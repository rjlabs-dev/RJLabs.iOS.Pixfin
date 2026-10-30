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
/// (never a SwiftUI look-alike), drawn at the one standard density and pace
/// whatever the `progress` - a full tank's water is a fresh tank's. Store-less
/// and SwiftUI-hostable so any feature can drop it in. Decorative, so the whole
/// view is `.accessibilityHidden`.
public struct TankBackgroundView: View {

    let palette: [Color]
    let hueShiftDegrees: Double
    let particle: ParticleConfig?
    let lightRays: LightRays?
    let progress: Double
    let reduceMotion: Bool
    let showsDepthLayer: Bool
    let clip: SceneClip?
    let particleScale: CGFloat
    let minimumMarks: Int
    let particleOpacity: Double

    /// The primitive initializer — everything resolved by the caller.
    ///
    /// - Parameters:
    ///   - palette: Gradient stops, top → bottom (already resolved asset-catalog
    ///     `Color`s). Empty falls back to a flat teal tint.
    ///   - hueShiftDegrees: Hue rotation applied on top of the gradient.
    ///   - particle: The ambient particle layer; `nil` renders gradient only.
    ///   - lightRays: Optional crepuscular light-shaft overlay (moonlight /
    ///     twilight); `nil` renders no rays.
    ///   - progress: Steps fraction (0…1). The particles do not read it; it only
    ///     slides the far-plane depth layer, where one is shown.
    ///   - reduceMotion: When `true`, the particle layer thins to half the
    ///     standard density and the far-plane depth layer holds still.
    ///   - showsDepthLayer: When `true`, renders the procedural far-plane depth
    ///     blobs (the large soft "bubble" the live tank draws behind its
    ///     creature). Off by default — the active/completed tank already gets
    ///     this from its creature scene, so only creature-less screens that want
    ///     the depth cue (onboarding) opt in, and no screen doubles it.
    ///   - clip: Where the water is cut off (`SceneClip`), for a tank drawn
    ///     part-full: the tour's commit page, whose water rises every frame.
    ///     `nil`, as every other surface draws it, cuts nothing off. **Hand it
    ///     here rather than putting a `clipShape` round this view**: SwiftUI clips
    ///     the gradient by a moving path exactly and the particle layer not at
    ///     all correctly, so the particles take it as a mask on their own view.
    ///   - particleScale: How large the particles are drawn against this view.
    ///     1, as every surface but a small tank draws them, puts each on screen at
    ///     the size and pace the standard sets. Less draws the field of a tank
    ///     `1 / particleScale` times this view's size, seen at this one's: each
    ///     particle that much smaller and slower, and as many as the larger tank
    ///     carries. For a tank drawn smaller than the one it pictures - the
    ///     paywall's walk page draws the companion's carousel tank on its card -
    ///     whose particles would otherwise keep the bigger tank's size, and so
    ///     price to less than one in a tank that small.
    ///   - minimumMarks: The fewest particles the ambient field shows lit,
    ///     however few the standard prices (`TankParticleDriver.onScreenCount`).
    ///     0, as every full-size surface draws it, is the standard alone. A
    ///     falling band ignores it.
    ///   - particleOpacity: Ambient field visibility; nighttime tanks soften the
    ///     particles while keeping the creature at full brightness.
    public init(
        palette: [Color],
        hueShiftDegrees: Double = 0,
        particle: ParticleConfig? = nil,
        lightRays: LightRays? = nil,
        progress: Double = 0,
        reduceMotion: Bool = false,
        showsDepthLayer: Bool = false,
        clip: SceneClip? = nil,
        particleScale: CGFloat = 1,
        minimumMarks: Int = 0,
        particleOpacity: Double = 1
    ) {
        self.palette = palette
        self.hueShiftDegrees = hueShiftDegrees
        self.particle = particle
        self.lightRays = lightRays
        self.progress = progress
        self.reduceMotion = reduceMotion
        self.showsDepthLayer = showsDepthLayer
        self.clip = clip
        self.particleScale = particleScale
        self.minimumMarks = minimumMarks
        self.particleOpacity = particleOpacity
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

    /// How often the shimmer is redrawn.
    ///
    /// A slow luminance breathe does not need the display's refresh rate, and
    /// this is a decorative `Canvas` that may be sitting behind a picker as well
    /// as behind a tank. 30 Hz is smooth for a fade and a fraction of the work
    /// `.animation` would ask for on a 120 Hz screen.
    ///
    /// **The lightning runs its own, faster clock** (`StormFlashView.tickInterval`)
    /// because its rise is short enough to step at this rate. The two are
    /// deliberately not shared: the shimmer would pay double for frames it has
    /// no use for.
    static let surfaceShimmerTick = 1.0 / 30.0

    /// When the shimmer's clock started.
    ///
    /// Lifted out to `SharedUI.WeatherClock` once the thunder cue needed the
    /// same instant: the shimmer, the lightning and the sound scheduled against
    /// it are three renderings of one storm, so they read one clock rather than
    /// three that happen to agree. See that type for why the *picture* owns the
    /// clock and the audio is scheduled against it, and not the other way round.
    private static var surfaceShimmerEpoch: Date { WeatherClock.epoch }

    /// The disturbance a falling band hammers into the surface, if this scene
    /// has one — derived from the band rather than authored on the keyframe, for
    /// the reason `SurfaceShimmerView` records. The derivation lives there
    /// because the share cards need the identical answer from another target.
    private var surfaceShimmerDepth: Double? {
        SurfaceShimmerView.depthFraction(for: particle)
    }

    /// Whether the weather layers run, as opposed to being drawn at a fixed
    /// frame. Gates the surface shimmer and the lightning together, because both
    /// take their clock from the same schedule and neither should move while the
    /// other is held.
    ///
    ///
    /// **Reduce Motion freezes it rather than removing it**, on the attention
    /// pulse's precedent: the still form is a brighter, broken band at the
    /// surface, which still says the water is disturbed. Dropping the layer
    /// would take that information away, which is the failure §6.8 exists to
    /// prevent — a suppressed cue has to leave an equivalent non-motion one, and
    /// here the cue *is* mostly non-motion already.
    ///
    /// They are frozen under the snapshot seam too, which is that flag doing a
    /// second job: these layers are pure SwiftUI and so, unlike the particles
    /// they sit beside, they genuinely do render offscreen. Freezing rather than
    /// dropping them is what earns the shimmer a real baseline instead of an
    /// absence, and a fixed frame is what makes that baseline reproducible.
    ///
    /// **The lightning gets its behaviour from the same freeze, at no extra
    /// cost.** Its first strike lands several seconds in, so a fixed clock sits
    /// between strikes and the layer renders nothing — the right answer for a
    /// card, for a baseline, and for the one effect in the app anybody could be
    /// sensitive to, without a second seam to say so.
    private var animatesWeather: Bool {
        particlesEnabled && !reduceMotion
    }

    public var body: some View {
        ZStack {
            // What SwiftUI draws under the particles, cut off at `clip` by
            // SwiftUI itself, which clips its own drawing exactly.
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
                // The surface the weather is falling into. Above the rays and below
                // the particles: light arrives through the surface, and a drop that
                // has entered the water is in front of the top edge it came through.
                if let depth = surfaceShimmerDepth {
                    if animatesWeather {
                        // Anchored to a fixed date rather than `.now`, so the
                        // schedule survives a body re-evaluation instead of
                        // restarting the breathe on every state change upstream.
                        TimelineView(
                            .periodic(from: Self.surfaceShimmerEpoch, by: Self.surfaceShimmerTick)
                        ) { context in
                            SurfaceShimmerView(
                                depthFraction: depth,
                                time: WeatherClock.elapsed(at: context.date)
                            )
                        }
                    } else {
                        SurfaceShimmerView(depthFraction: depth)
                    }
                }
            }
            .clipped(to: clip)
            #if canImport(SpriteKit)
            // Mount the SpriteKit layer when there's a particle field OR the
            // far-plane depth blobs are wanted (or both). Both live behind the
            // `particlesEnabled` snapshot seam, so offscreen captures render
            // gradient (+ light rays) only — same as before.
            //
            // Outside the SwiftUI clip above, with the clip handed to it instead:
            // SwiftUI does not clip a `SpriteView` by a path that moves, so the
            // layer masks its own view (`SceneClip`). Its place among its siblings
            // never changes with the clip, so a tank that fills keeps its scene.
            if particlesEnabled, particle != nil || rendersDepthLayer {
                TankParticleLayer(
                    config: particle,
                    progress: progress,
                    reduceMotion: reduceMotion,
                    showsDepthLayer: rendersDepthLayer,
                    clip: clip,
                    particleScale: particleScale,
                    minimumMarks: minimumMarks
                )
                .opacity(particleOpacity)
            }
            #endif
            // Lightning, and it belongs ON TOP of the rain rather than under it:
            // a strike lights the drops as well as the water they are falling
            // into, and a wash beneath them would brighten the water alone and
            // leave the rain looking momentarily dimmer than its surroundings.
            //
            // Still inside this view, so it stays under the creature and under
            // the chrome. Neither should flash — the creature is a lit sprite,
            // and a day counter blinking with the weather would be absurd.
            if surfaceShimmerDepth != nil, animatesWeather {
                TimelineView(
                    .periodic(from: Self.surfaceShimmerEpoch, by: StormFlashView.tickInterval)
                ) { context in
                    StormFlashView(
                        time: WeatherClock.elapsed(at: context.date)
                    )
                }
                .clipped(to: clip)
            }
        }
        .accessibilityHidden(true)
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
    ///
    /// `showsLightRays: false` drops the journey's light shafts and keeps everything else - for
    /// a small card such as the tank's resubscribe banner, where shafts read as streaks.
    init(
        journey: Journey,
        progress: Double = 0,
        reduceMotion: Bool = false,
        showsDepthLayer: Bool = false,
        showsLightRays: Bool = true
    ) {
        let keyframe = journey.keyframe(atProgress: progress)
        self.init(
            palette: TankBackgroundView.resolvePalette(keyframe.gradientColorIDs),
            hueShiftDegrees: keyframe.hueShiftDegrees,
            particle: keyframe.particleConfig,
            lightRays: showsLightRays ? keyframe.lightRays : nil,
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
        showsDepthLayer: Bool = false,
        showsLightRays: Bool = true,
        particleOpacity: Double = 1
    ) {
        self.init(
            palette: TankBackgroundView.resolvePalette(keyframe?.gradientColorIDs ?? []),
            hueShiftDegrees: keyframe?.hueShiftDegrees ?? 0,
            particle: keyframe?.particleConfig,
            lightRays: showsLightRays ? keyframe?.lightRays : nil,
            progress: progress,
            reduceMotion: reduceMotion,
            showsDepthLayer: showsDepthLayer,
            particleOpacity: particleOpacity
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
