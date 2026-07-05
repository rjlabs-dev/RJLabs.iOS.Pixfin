import AppDependencies
import Models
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
}
