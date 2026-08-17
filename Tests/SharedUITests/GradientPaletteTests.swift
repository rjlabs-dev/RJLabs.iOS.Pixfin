#if canImport(UIKit)
import AppDependencies
import Models
import Testing
import UIKit

@testable import SharedUI

/// Regression guard for the gradient colorset names.
///
/// Every water backdrop in the app is four named asset-catalog entries looked up
/// by string — `SpeciesTheme.galleryGradientColorIDs` for the gallery/picker
/// identity, and each `Keyframe.gradientColorIDs` for the journey scenes, which
/// `TankBackgroundView.resolvePalette` feeds straight into `Color(_:bundle:)`.
///
/// A named-color lookup that misses does not fail: it returns a blank `Color`
/// and the gradient renders as nothing. That is the same silently-nil failure
/// the creature sprite atlas shipped twice (the octopus and gulper-eel terminal
/// imagesets, misnamed `*-mature` against an `adult` stage id) before it was
/// guarded, and until now the gradients had no equivalent test at all — a typo
/// in either the folder name or the catalog string would have shipped a
/// transparent backdrop with nothing to catch it.
///
/// **Not covered:** the standalone `Scene.StillWater` / `Scene.OpenWater` /
/// `Scene.KelpGarden` palettes. Those names are written literally at their call
/// sites in the Tank, Gallery and Encyclopedia targets rather than published
/// anywhere `SharedUI` can enumerate, so listing them here would just duplicate
/// the strings it is trying to protect.
@MainActor
struct GradientPaletteTests {

    private let journeys = BundledJourneyRepository()

    private func resolve(_ id: String) -> UIColor? {
        UIColor(named: id, in: .sharedUI, compatibleWith: nil)
    }

    @Test("every theme's four gradient stops resolve to a real colorset")
    func themeStopsResolve() {
        for theme in SpeciesTheme.allCases {
            let ids = theme.galleryGradientColorIDs
            #expect(ids.count == 4, "\(theme) should declare four stops, got \(ids.count)")
            for id in ids {
                #expect(resolve(id) != nil, "\(theme): \(id) is not in SharedUI's asset catalog")
            }
        }
    }

    /// The string-addressed half, and the one that actually carries the risk:
    /// these ids live in the bundled journey catalog, several targets away from
    /// the asset folders they name.
    @Test("every journey keyframe's gradient stops resolve to a real colorset")
    func journeyKeyframeStopsResolve() {
        for journey in journeys.allJourneys() {
            for (index, keyframe) in journey.keyframes.enumerated() {
                #expect(
                    keyframe.gradientColorIDs.count == 4,
                    "\(journey.id) keyframe \(index): expected four stops"
                )
                for id in keyframe.gradientColorIDs {
                    #expect(
                        resolve(id) != nil,
                        "\(journey.id) keyframe \(index) renders over \(id), which does not exist"
                    )
                }
            }
        }
    }

    /// Stack's pre-launch asset audit requires both appearances on every
    /// colorset, and a gradient stop is where a missing Dark variant is least
    /// visible in review: the light colour is simply reused, so the scene looks
    /// merely washed-out in Dark mode rather than obviously broken. Resolving the
    /// same name against both traits and comparing is the cheapest way to say so.
    @Test("every gradient stop carries a distinct Light and Dark variant")
    func everyStopIsAppearanceAware() {
        let themeIDs = SpeciesTheme.allCases.flatMap(\.galleryGradientColorIDs)
        let journeyIDs = journeys.allJourneys().flatMap { $0.keyframes.flatMap(\.gradientColorIDs) }

        for id in Set(themeIDs + journeyIDs) {
            guard let color = resolve(id) else { continue }  // reported by the tests above
            let light = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
            let dark = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
            #expect(light != dark, "\(id) resolves identically in Light and Dark")
        }
    }
}
#endif
