import AppDependencies
import Models
import SharedUI
import SwiftUI
import TankBackground

/// The over-water backdrop shared by every step of the new-tank flow
/// (theme → scene → creature → naming): the step's journey rendered through
/// `TankBackgroundView`, full-bleed behind the cards.
///
/// No legibility scrim: the screens keep their adaptive `.primary` / `.secondary`
/// text and tinted-glass CTA, and the themed gradient is appearance-matched
/// (bright in Light mode, dark in Dark mode), so semantic text always contrasts
/// against it — dark text over the bright Light-mode water, light text over the
/// dark Dark-mode water. A scrim would darken the Light-mode water and *hurt* the
/// dark text, so there deliberately isn't one. Decorative: `TankBackgroundView`
/// is already `.accessibilityHidden`.
///
/// The whole flow renders at one fixed calm progress so, as the user advances
/// the steps (all showing the theme's chosen scene), the water reads as a single
/// continuous journey.
struct NewTankFlowBackground: View {

    /// The journey whose scene this step swims in.
    let journey: Journey
    let reduceMotion: Bool

    var body: some View {
        TankBackgroundView(
            journey: journey,
            progress: NewTankFlowScene.progress,
            reduceMotion: reduceMotion
        )
        .ignoresSafeArea()
    }
}

/// Shared constants + journey resolution for the new-tank flow's water backdrop.
enum NewTankFlowScene {

    /// A calm mid-fill (steps bar ~3/5) — the same progress the onboarding water
    /// renders at, so the two setup surfaces read consistently.
    static let progress: Double = 0.6

    /// The default journey for a theme — which is also the theme→scene mapping
    /// the flow's backdrop uses on the theme step (Freshwater → freshwater-drift,
    /// Tropical Reef → tropical-reef-swim, Deep Sea → deep-sea-descent — each
    /// theme's canonical default). `nil` (no theme chosen yet) falls back to
    /// Freshwater so there's never a blank backdrop. Reads the bundled catalog
    /// directly (pure data, no side effects), matching the onboarding precedent.
    static func journey(forTheme theme: SpeciesTheme?) -> Journey {
        BundledJourneyRepository().defaultJourney(for: theme ?? .freshwater)
    }

    /// Which of a keyframe's four gradient stops a picker row's swatch tile
    /// draws: **the middle two**, stops 2 and 3.
    ///
    /// Both ends are dropped, and each for its own reason. Stop1 is the pale
    /// surface of the water column and Stop4 is its dark floor, so a tile
    /// showing either is showing the palette where it has least chroma - and
    /// more to the point, each end is what breaks the glyph on some scene.
    /// Measured across all seventeen journeys in both appearances, against the
    /// best achromatic glyph available:
    ///
    /// - keeping Stop1 fails `moonlit-reef` (2.70:1) and `firefly-dusk`
    ///   (2.84:1) - night scenes whose Light palette opens bright, so a 56pt
    ///   tile of the top of the column is mid-tone and takes neither a white
    ///   glyph nor a dark one.
    /// - keeping Stop4 fails `maple-fall` (2.39:1), `flooded-forest` and
    ///   `river-storm` (2.99:1) and `tropical-reef-swim` (3.00:1).
    ///
    /// The middle two clear it everywhere with **4.02:1** to spare at worst, and
    /// they are the most saturated part of most palettes, which is the same
    /// answer arrived at from the other direction.
    static let swatchStopRange = 1..<3

    /// The palette a picker row's swatch tile draws - the middle of that
    /// journey's own water, resolved against `SharedUI`'s catalog (the stops are
    /// named colorsets carrying Light + Dark variants, so the tile follows the
    /// appearance the way the water it previews does).
    ///
    /// A keyframe with fewer stops than the range asks for degrades to whatever
    /// it has rather than trapping; `TankWaterGradient` renders an empty palette
    /// as its flat teal fallback, the same as every other water surface.
    static func swatchPalette(_ keyframe: Keyframe) -> [Color] {
        let ids = keyframe.gradientColorIDs
        guard ids.count > swatchStopRange.lowerBound else { return [] }
        let upper = min(ids.count, swatchStopRange.upperBound)
        return ids[swatchStopRange.lowerBound..<upper].map { Color($0, bundle: .sharedUI) }
    }
}
