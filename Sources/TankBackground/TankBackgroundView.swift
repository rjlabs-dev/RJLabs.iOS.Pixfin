import AppDependencies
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
    let progress: Double
    let reduceMotion: Bool

    /// The primitive initializer — everything resolved by the caller.
    ///
    /// - Parameters:
    ///   - palette: Gradient stops, top → bottom (already resolved asset-catalog
    ///     `Color`s). Empty falls back to a flat teal tint.
    ///   - hueShiftDegrees: Hue rotation applied on top of the gradient.
    ///   - particle: The ambient particle layer; `nil` renders gradient only.
    ///   - progress: Steps fraction (0…1) driving the particle density/flow ramp.
    ///     Screens with no live progress pass a constant.
    ///   - reduceMotion: When `true`, the particle layer clamps to a low
    ///     intensity ceiling and drops the step-driven flow current.
    public init(
        palette: [Color],
        hueShiftDegrees: Double = 0,
        particle: ParticleConfig? = nil,
        progress: Double = 0,
        reduceMotion: Bool = false
    ) {
        self.palette = palette
        self.hueShiftDegrees = hueShiftDegrees
        self.particle = particle
        self.progress = progress
        self.reduceMotion = reduceMotion
    }

    public var body: some View {
        ZStack {
            TankWaterGradient(palette: palette, hueShiftDegrees: hueShiftDegrees)
            #if canImport(SpriteKit)
            if let particle {
                TankParticleLayer(
                    config: particle,
                    progress: progress,
                    reduceMotion: reduceMotion
                )
            }
            #endif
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
    init(journey: Journey, progress: Double = 0, reduceMotion: Bool = false) {
        let keyframe = journey.keyframe(atProgress: progress)
        self.init(
            palette: TankBackgroundView.resolvePalette(keyframe.gradientColorIDs),
            hueShiftDegrees: keyframe.hueShiftDegrees,
            particle: keyframe.particleConfig,
            progress: progress,
            reduceMotion: reduceMotion
        )
    }

    /// Resolves the background from a specific `Keyframe` — the exact source the
    /// creature scene reads (gradient stops, hue shift, particle config straight
    /// off the keyframe). `nil` renders the flat teal fallback with no particles,
    /// matching the scene's no-keyframe state. This is the faithful entry point
    /// for the active/completed tank, which already holds the derived
    /// `activeKeyframe`, so the background renders pixel-identically to the old
    /// in-scene backdrop + ambient particle layer.
    init(keyframe: Keyframe?, progress: Double = 0, reduceMotion: Bool = false) {
        self.init(
            palette: TankBackgroundView.resolvePalette(keyframe?.gradientColorIDs ?? []),
            hueShiftDegrees: keyframe?.hueShiftDegrees ?? 0,
            particle: keyframe?.particleConfig,
            progress: progress,
            reduceMotion: reduceMotion
        )
    }

    /// Resolves the background from a theme's **default journey** at progress 0
    /// — the calm starting scene for that biome. Uses the bundled catalog so
    /// the palette/particle exactly match the default journey the tank flow
    /// would seed for the theme (no duplicated catalog data).
    init(theme: SpeciesTheme, reduceMotion: Bool = false) {
        self.init(
            journey: BundledJourneyRepository().defaultJourney(for: theme),
            progress: 0,
            reduceMotion: reduceMotion
        )
    }

    /// Optional-theme convenience for screens where the theme isn't chosen yet
    /// (e.g. a theme picker before the first tap): `nil` renders a defined
    /// default palette (the Freshwater theme stops, gradient only).
    init(theme: SpeciesTheme?, reduceMotion: Bool = false) {
        if let theme {
            self.init(theme: theme, reduceMotion: reduceMotion)
        } else {
            self.init(
                palette: SpeciesTheme.freshwater.galleryGradientColors,
                hueShiftDegrees: 0,
                particle: nil,
                progress: 0,
                reduceMotion: reduceMotion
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
