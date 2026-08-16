import Models
import SwiftUI

/// Per-theme gradient palette for the gallery cell backdrop.
///
/// Four stops per theme, sourced from named asset-catalog entries (so each
/// stop carries its own Light + Dark variant — gradients adapt to system
/// Appearance automatically). No hex literals in code; all color values
/// live in `SharedUI/Resources/Assets.xcassets`.
extension SpeciesTheme {

    public var galleryGradientColors: [Color] {
        switch self {
        case .freshwater:
            return [
                Color("Theme.Freshwater.Stop1", bundle: .module),
                Color("Theme.Freshwater.Stop2", bundle: .module),
                Color("Theme.Freshwater.Stop3", bundle: .module),
                Color("Theme.Freshwater.Stop4", bundle: .module),
            ]
        case .tropicalReef:
            return [
                Color("Theme.TropicalReef.Stop1", bundle: .module),
                Color("Theme.TropicalReef.Stop2", bundle: .module),
                Color("Theme.TropicalReef.Stop3", bundle: .module),
                Color("Theme.TropicalReef.Stop4", bundle: .module),
            ]
        case .deepSea:
            return [
                Color("Theme.DeepSea.Stop1", bundle: .module),
                Color("Theme.DeepSea.Stop2", bundle: .module),
                Color("Theme.DeepSea.Stop3", bundle: .module),
                Color("Theme.DeepSea.Stop4", bundle: .module),
            ]
        case .satoyama:
            // Moss green — the theme's gallery / picker identity, and
            // deliberately far from Freshwater's cool green-blue (77° against
            // 197°) so the app's two green-adjacent themes never blur into
            // each other in the gallery grid. Note this is *only* the identity
            // tint: unlike the other three themes, none of Satoyama's five
            // journeys render over these stops — each ships its own palette.
            return [
                Color("Theme.Satoyama.Stop1", bundle: .module),
                Color("Theme.Satoyama.Stop2", bundle: .module),
                Color("Theme.Satoyama.Stop3", bundle: .module),
                Color("Theme.Satoyama.Stop4", bundle: .module),
            ]
        }
    }
}

/// Named gradient palettes not tied to a `SpeciesTheme` — for surfaces that want
/// a vivid, journey-specific swatch (e.g. the paywall scene preview).
public enum JourneyGradients {

    /// The flagship tropical-reef-swim daytime palette — a vivid turquoise,
    /// brighter than any theme's quiet gallery backdrop. Four stops, with Light
    /// + Dark variants per the asset catalog.
    public static var tropicalReefSwim: [Color] {
        [
            Color("Journey.TropicalReefSwim.Stop1", bundle: .module),
            Color("Journey.TropicalReefSwim.Stop2", bundle: .module),
            Color("Journey.TropicalReefSwim.Stop3", bundle: .module),
            Color("Journey.TropicalReefSwim.Stop4", bundle: .module),
        ]
    }
}
