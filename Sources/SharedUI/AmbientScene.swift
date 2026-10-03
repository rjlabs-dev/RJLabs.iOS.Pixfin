import Models
import SwiftUI

/// The water of the scenes that belong to no journey and no theme: the app's "nothing
/// chosen yet" Still Water, the Gallery's Open Water and the Encyclopedia's Kelp Garden.
///
/// One definition each - the stops, the particle layer and the light rays - read by the
/// screens that paint them and by the App Store backgrounds, which are captured from the
/// app rather than redrawn. Two places that each spelled a scene out could drift apart,
/// and a screenshot would then sit on water the screen in its phone no longer draws.
///
/// The raw value names the scene where a name is needed: the seed that fixes a still
/// frame's particle scatter (`StaticParticleField.seed(for:)`), and the file a captured
/// background is saved under.
public enum AmbientScene: String, CaseIterable, Sendable {

    /// A saturated aquarium teal deepening to blue, drifting with marine life in
    /// silhouette: the water of every screen where no biome has been chosen yet - the
    /// first onboarding page, the new-tank flow's theme step before a theme is picked -
    /// composed through `TankBackground.StillWaterBackground`, and behind the App Store
    /// screenshot of the widget and the watch, whose three surfaces each draw a tank's own.
    ///
    /// Vivid in **both** appearances. It was a pale wash before (7-27% saturation in
    /// Light, against 74-82% in Dark), which made the one screen with nothing on it also
    /// the one screen with no colour in it. Being vivid in both is what lets a single
    /// pale creature silhouette read on either, without `particleColor` having to become
    /// appearance-aware.
    case stillWater = "still-water"

    /// The Gallery's water: a clean, theme-neutral ocean blue, since the gallery holds
    /// creatures from every biome and each of its cells already carries its own tint.
    case openWater = "open-water"

    /// The Encyclopedia's water: a sunlit green column, a hue no marine scene has, so
    /// the reference shelf reads as a place of its own.
    case kelpGarden = "kelp-garden"

    /// Asset-catalog names of the scene's stops, top to bottom. Spelled out rather than
    /// built from a prefix, as `SceneGradients.stillWaterColorIDs` is, so each name can
    /// still be found from the asset folder it points at.
    public var colorIDs: [String] {
        switch self {
        case .stillWater:
            return SceneGradients.stillWaterColorIDs
        case .openWater:
            return [
                "Scene.OpenWater.Stop1",
                "Scene.OpenWater.Stop2",
                "Scene.OpenWater.Stop3",
                "Scene.OpenWater.Stop4",
            ]
        case .kelpGarden:
            return [
                "Scene.KelpGarden.Stop1",
                "Scene.KelpGarden.Stop2",
                "Scene.KelpGarden.Stop3",
                "Scene.KelpGarden.Stop4",
            ]
        }
    }

    /// The stops as colours, resolved against the ambient appearance.
    public var palette: [Color] {
        colorIDs.map { Color($0, bundle: .module) }
    }

    /// The particle layer, at the standard density and pace every scene draws.
    public var particle: ParticleConfig {
        switch self {
        case .stillWater:
            // Marine life in silhouette rather than bubbles: these are the screens with
            // no creature on them, and anonymous bubbles say nothing about what the app
            // is for.
            return ParticleConfig(kind: .driftingCreatures)
        case .openWater, .kelpGarden:
            return ParticleConfig(kind: .bubbles)
        }
    }

    /// The light falling through the water, if any. A soft downwelling shaft on the two
    /// browse screens; none on Still Water, whose drifting silhouettes are its texture.
    public var lightRays: LightRays? {
        switch self {
        case .stillWater:
            return nil
        case .openWater, .kelpGarden:
            return .twilight
        }
    }
}
