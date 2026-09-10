import Models
import SwiftUI

/// Per-theme gradient palette for the gallery cell backdrop.
///
/// Four stops per theme, sourced from named asset-catalog entries (so each
/// stop carries its own Light + Dark variant — gradients adapt to system
/// Appearance automatically). No hex literals in code; all color values
/// live in `SharedUI/Resources/Assets.xcassets`.
extension SpeciesTheme {

    /// Asset-catalog names of this theme's four gradient stops, in order.
    ///
    /// Exposed separately from `galleryGradientColors` because a named-color
    /// lookup that misses returns a *blank* `Color` rather than failing, so the
    /// only way to guard these strings is to hand them to a test that can ask
    /// the catalog whether they resolve. Same reasoning as the creature sprite
    /// atlas, which shipped two silently-nil imagesets before it was guarded.
    /// Spelled out literally rather than generated from a prefix so a name is
    /// still greppable from the asset folder it points at.
    public var galleryGradientColorIDs: [String] {
        switch self {
        case .freshwater:
            return [
                "Theme.Freshwater.Stop1",
                "Theme.Freshwater.Stop2",
                "Theme.Freshwater.Stop3",
                "Theme.Freshwater.Stop4",
            ]
        case .tropicalReef:
            return [
                "Theme.TropicalReef.Stop1",
                "Theme.TropicalReef.Stop2",
                "Theme.TropicalReef.Stop3",
                "Theme.TropicalReef.Stop4",
            ]
        case .deepSea:
            return [
                "Theme.DeepSea.Stop1",
                "Theme.DeepSea.Stop2",
                "Theme.DeepSea.Stop3",
                "Theme.DeepSea.Stop4",
            ]
        case .satoyama:
            // Moss green — the theme's gallery / picker identity, and
            // deliberately far from Freshwater's cool green-blue (77° against
            // 197°) so the app's two green-adjacent themes never blur into
            // each other in the gallery grid. Note this is *only* the identity
            // tint: unlike the other three themes, none of Satoyama's five
            // journeys render over these stops — each ships its own palette.
            return [
                "Theme.Satoyama.Stop1",
                "Theme.Satoyama.Stop2",
                "Theme.Satoyama.Stop3",
                "Theme.Satoyama.Stop4",
            ]
        case .amazon:
            // Jungle green — a deeper, more saturated green than Satoyama's
            // moss (124° against 77°, and 18° clear of the Kelp Garden scene's
            // 142°). Unlike Satoyama, these stops do double duty: they are the
            // gallery / picker identity *and* the water two of the four Amazon
            // journeys actually render over, which is why the flooded-forest
            // and river-storm hue ramps are only a few degrees wide — the green
            // window is narrow and a big rotation would walk this gradient into
            // a neighbour at one end or the other.
            return [
                "Theme.Amazon.Stop1",
                "Theme.Amazon.Stop2",
                "Theme.Amazon.Stop3",
                "Theme.Amazon.Stop4",
            ]
        }
    }

    public var galleryGradientColors: [Color] {
        galleryGradientColorIDs.map { Color($0, bundle: .module) }
    }

    /// The strength at which a theme's water may be painted **underneath text**
    /// - a wash that identifies the biome, never a fill that colours it.
    ///
    /// The theme picker's cards are the only surface that needs this. Every
    /// other surface painting a theme either pins it dark and draws white on top
    /// (`ThemeBackdrop`) or keeps its caption off the gradient entirely
    /// (`GalleryCell`, the paywall's band tile), and both are free to use full
    /// strength. A picker card can do neither: it carries its label on the tint,
    /// and the tint is a different colour on every row.
    ///
    /// **Full strength is not available, and the numbers are not close.** The
    /// card's text is `sceneOverlayForegroundStyle`, which picks dark-vs-white
    /// from the *scene* rather than from the card, and the scene is the selected
    /// theme's journey - so one tap re-colours the text on all five cards at once
    /// while each card keeps its own tint. Against the default journeys' water
    /// that leaves both directions broken: white text lands on Dragon Gate's
    /// near-white Stop1 at **1.16:1**, dark text on Deep Sea Descent's Stop3 at
    /// **1.79:1**. So the water goes at full strength where no text sits - the
    /// row's 56pt tile - and the card itself takes this wash.
    ///
    /// **Why this value.** Measured over the extreme bases the worst case here is
    /// **5.50:1** (white text over a dark scene, on a Dragon Gate wash), and the
    /// wash only reaches the 4.5:1 floor at 0.50. 0.40 is the ceiling
    /// `ThemeCellSwatchTests` holds: past it the tint rather than the scene
    /// decides the card's brightness, so the label has to stop being
    /// scene-adaptive to follow - a different change from turning this up.
    ///
    /// It is still a ceiling rather than a measured floor. The wash sits under
    /// clear Liquid Glass over moving water, and `.glassEffect(.clear)` does its
    /// own blur and lightening that is not a documented formula, so unlike
    /// `ThemeBackdrop`'s the composited card colour cannot be computed - only
    /// the perturbation the wash adds to it.
    public static let underTextTintOpacity: Double = 0.35
}

/// A theme's biome gradient, drawn as the backdrop for white chrome.
///
/// Always resolves the theme's **dark** stops, whatever appearance the
/// surrounding UI is in — which is the whole point of the type, so don't
/// "restore" the ambient appearance here.
///
/// The stops follow system luminance, and the Light halves are pale by design
/// (Freshwater opens on RGB 200/230/240, Satoyama on 237/242/220). Every
/// surface below draws white text straight onto them, so following the
/// appearance meant white-on-pale: measured against white, the Light stops run
/// **1.15:1 to 4.86:1**, and only Deep Sea — the darkest palette in the
/// catalog — cleared the 4.5:1 floor at all. Freshwater is the one that matters
/// most, since it is the free tier's only theme and therefore the widget most
/// new users place. Pinned to the dark stops the same text measures
/// **4.89:1 to 20.93:1**, and `ThemeBackdropContrastTests` holds that floor.
///
/// This is the same fix, for the same failure, that `CreatureRosterCard` makes
/// for the Open Water stops it draws its own white labels over.
///
/// Deliberately **not** used by two surfaces that also paint these stops:
/// - `GalleryCell`, which draws them at 0.5 opacity over clear glass so the
///   Gallery water scene reads through, and puts its caption *below* the tile
///   rather than on it. Nothing white sits on that gradient.
/// - the paywall's theme-band tile, where the bands are swatches with their
///   label underneath.
///
/// Both want the ambient appearance, and neither has the contrast problem.
public struct ThemeBackdrop: View {

    private let theme: SpeciesTheme

    public init(_ theme: SpeciesTheme) {
        self.theme = theme
    }

    public var body: some View {
        LinearGradient(
            colors: theme.galleryGradientColors,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        // Resolves the four named colorsets against the dark trait. Applied to
        // the gradient alone, so a sibling sprite or caption in the same
        // container keeps the ambient appearance.
        .environment(\.colorScheme, .dark)
    }
}

/// Named gradient palettes for the ambient scenes that belong to no journey and
/// no theme — the screens that render water without a tank behind it.
public enum SceneGradients {

    /// Asset-catalog names of the Still Water stops, in order.
    ///
    /// Exposed separately from `stillWater` for the same reason
    /// `galleryGradientColorIDs` is — a named-color lookup that misses returns a
    /// *blank* `Color` rather than failing, so the only guard is a test that can
    /// ask the catalog whether these resolve. Spelled out literally rather than
    /// generated from a prefix so a name is still greppable from the asset
    /// folder it points at.
    public static let stillWaterColorIDs = [
        "Scene.StillWater.Stop1",
        "Scene.StillWater.Stop2",
        "Scene.StillWater.Stop3",
        "Scene.StillWater.Stop4",
    ]

    /// The Still Water gradient stops (top → bottom) — a saturated,
    /// theme-neutral aquarium teal deepening to blue, vivid in **both**
    /// appearances.
    ///
    /// It was a pale wash before (7-27% saturation in Light, against 74-82% in
    /// Dark), which made the one screen with nothing on it also the one screen
    /// with no colour in it. Being vivid in both is what lets a single pale
    /// creature silhouette read on either, without `particleColor` having to
    /// become appearance-aware.
    ///
    /// Lives here rather than on its one screen because a second surface now
    /// paints it: `EmptyStateView` is the empty tank, and the App Store
    /// screenshot deck's glance-showcase frame reuses the same water so the two
    /// can't drift into different "empty tank" scenes.
    public static var stillWater: [Color] {
        stillWaterColorIDs.map { Color($0, bundle: .module) }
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
