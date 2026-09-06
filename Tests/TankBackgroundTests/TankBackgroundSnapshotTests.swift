#if os(iOS)
import AppDependencies
import AppTesting
import Models
import SharedUI
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import TankBackground

/// Snapshot coverage for the reusable water background's **pure-SwiftUI** pieces:
/// the themed gradient (`TankWaterGradient`) and the celebration aura
/// (`TankAuraView`).
///
/// The ambient particle layer (`TankParticleLayer`) is a Metal-backed
/// `SpriteView` and does NOT render through the offscreen snapshot path, so it's
/// deliberately absent from these baselines — the same reason the tank's own
/// snapshot tests substitute a static scene placeholder. Bubbles are verified in
/// previews / on device; here we lock the gradient + aura, which are the pieces a
/// screen actually composes and the ones a layout regression would break.
@MainActor
@Suite(.serialized, .snapshots(record: .missing))
struct TankBackgroundSnapshotTests {

    // MARK: Gradient

    /// The themed gradient resolved from each journey's keyframe — including
    /// every journey that overrides its theme palette (tropical-reef-swim,
    /// moonlit-reef, marine-snow, all five Satoyama scenes and Amazon's two
    /// night ones) and the per-segment hue ramp at low vs high progress.
    @Test(arguments: GradientVariant.allCases, Theme.allCases)
    func gradient(variant: GradientVariant, theme: Theme) {
        for device in DeviceConfig.allCases {
            let (palette, hue) = variant.paletteAndHue
            let view = TankWaterGradient(palette: palette, hueShiftDegrees: hue)
                .frame(width: device.width, height: 600)
                .background(.background)
                .preferredColorScheme(theme.colorScheme)
                .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    layout: .fixed(width: device.width, height: 600),
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "gradient-\(variant.label)-\(theme.label)-\(device.label)"
            )
        }
    }

    // MARK: Light rays

    /// The crepuscular ray overlay, composited over the gradient it actually
    /// ships against.
    ///
    /// **This had no baseline at all until `.canopy` arrived**, which made it
    /// the one pure-SwiftUI piece of the backdrop with no coverage — and unlike
    /// the particle field it *does* render through the offscreen path, so there
    /// was no reason for the gap beyond nobody having closed it. `.canopy` is
    /// also the first style that is not a clean fan: its shafts are cut into
    /// staggered segments, and a regression there (gaps aligning into
    /// horizontal bands, or the segmentation silently applying to the marine
    /// styles) is exactly the sort of thing an image diff catches and a unit
    /// test cannot.
    @Test(arguments: LightRays.allCases, Theme.allCases)
    func lightRays(style: LightRays, theme: Theme) {
        for device in DeviceConfig.allCases {
            let (palette, hue) = GradientVariant.backdrop(for: style).paletteAndHue
            let view = ZStack {
                TankWaterGradient(palette: palette, hueShiftDegrees: hue)
                LightRaysView(style: style)
            }
            .frame(width: device.width, height: 600)
            .background(.background)
            .preferredColorScheme(theme.colorScheme)
            .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    layout: .fixed(width: device.width, height: 600),
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "rays-\(style.rawValue)-\(theme.label)-\(device.label)"
            )
        }
    }

    // MARK: Surface shimmer

    /// The disturbed surface `river-storm` hammers into, over the water it
    /// actually ships against.
    ///
    /// Worth a baseline for the same reason the rays are: it is pure SwiftUI, so
    /// unlike the particle field beside it it *does* render through the
    /// offscreen path, and the alternative to a baseline is no coverage at all.
    /// Captured at the frozen frame — the one a share card and Reduce Motion
    /// both draw — which is also the only frame that is reproducible, since the
    /// live layer takes its clock from the caller.
    ///
    /// The depth comes from the shipped journey rather than a literal, so a
    /// catalog edit that flattened the storm would fail here rather than
    /// quietly rendering calm water.
    @Test(arguments: Theme.allCases)
    func surfaceShimmer(theme: Theme) throws {
        let journey = try #require(
            BundledJourneyRepository().journey(id: BundledJourneyRepository.JourneyID.riverStorm)
        )
        let keyframe = journey.keyframe(atProgress: 1.0)
        let depth = try #require(SurfaceShimmerView.depthFraction(for: keyframe.particleConfig))

        for device in DeviceConfig.allCases {
            let view = ZStack {
                TankWaterGradient(
                    palette: TankBackgroundView.resolvePalette(keyframe.gradientColorIDs),
                    hueShiftDegrees: keyframe.hueShiftDegrees
                )
                SurfaceShimmerView(depthFraction: depth)
            }
            .frame(width: device.width, height: 600)
            .background(.background)
            .preferredColorScheme(theme.colorScheme)
            .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    layout: .fixed(width: device.width, height: 600),
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "shimmer-\(theme.label)-\(device.label)"
            )
        }
    }

    // MARK: Aura

    /// The celebration aura composited over its theme gradient — the realistic
    /// foreground-over-background composition, minus the creature. `reduceMotion`
    /// is `true` so the aura renders its settled static frame (no `.onAppear`
    /// animation, no one-shot burst) and the snapshot is deterministic.
    @Test(arguments: SpeciesTheme.allCases, Theme.allCases)
    func aura(speciesTheme: SpeciesTheme, theme: Theme) {
        for device in DeviceConfig.allCases {
            let palette = speciesTheme.galleryGradientColors
            let view = ZStack {
                TankWaterGradient(palette: palette)
                TankAuraView(palette: palette, reduceMotion: true)
            }
            .frame(width: device.width, height: 600)
            .background(.background)
            .preferredColorScheme(theme.colorScheme)
            .environment(\.colorScheme, theme.colorScheme)

            assertSnapshot(
                of: view,
                as: .image(
                    layout: .fixed(width: device.width, height: 600),
                    traits: UITraitCollection(userInterfaceStyle: theme.uiStyle)
                ),
                named: "aura-\(speciesTheme.analyticsName)-\(theme.label)-\(device.label)"
            )
        }
    }

    // MARK: Variants

    /// Journey-derived gradient variants. Each resolves the journey's keyframe at
    /// the given progress so the palette + hue exactly match what a running tank
    /// on that journey would show.
    enum GradientVariant: String, CaseIterable, Sendable {
        case freshwaterStart
        case freshwaterFull
        case tropicalReefSwim
        case sunsetReef
        case moonlitReef
        case deepSeaDescent
        case marineSnow
        // Satoyama. All five ship dedicated palettes, so each is a distinct
        // gradient rather than a hue variant of a shared one; `dragonGateCrest`
        // is sampled at full progress because that journey's -58 ramp only
        // reaches its gold payoff on the final keyframe.
        case dragonGateStart
        case dragonGateCrest
        case fireflyDusk
        case petalRaft
        case mapleFall
        case snowViewing
        // Amazon. Only the two night journeys ship dedicated palettes; the two
        // daylight ones render over the theme stops and are separated by their
        // hue ramps alone, which is why `river-storm` is sampled at *both* ends
        // — it starts warm and crosses zero as the squall lands, and that
        // travel is the whole of what distinguishes it from `flooded-forest`.
        case floodedForest
        case riverStormWarm
        case riverStormCool
        case blackwaterNight
        case nightLilies

        private var journeyID: String {
            switch self {
            case .freshwaterStart, .freshwaterFull:
                return BundledJourneyRepository.JourneyID.freshwaterDrift
            case .tropicalReefSwim: return BundledJourneyRepository.JourneyID.tropicalReefSwim
            case .sunsetReef:       return BundledJourneyRepository.JourneyID.sunsetReef
            case .moonlitReef:      return BundledJourneyRepository.JourneyID.moonlitReef
            case .deepSeaDescent:   return BundledJourneyRepository.JourneyID.deepSeaDescent
            case .marineSnow:       return BundledJourneyRepository.JourneyID.marineSnow
            case .dragonGateStart, .dragonGateCrest:
                return BundledJourneyRepository.JourneyID.dragonGate
            case .fireflyDusk:      return BundledJourneyRepository.JourneyID.fireflyDusk
            case .petalRaft:        return BundledJourneyRepository.JourneyID.petalRaft
            case .mapleFall:        return BundledJourneyRepository.JourneyID.mapleFall
            case .snowViewing:      return BundledJourneyRepository.JourneyID.snowViewing
            case .floodedForest:    return BundledJourneyRepository.JourneyID.floodedForest
            case .riverStormWarm, .riverStormCool:
                return BundledJourneyRepository.JourneyID.riverStorm
            case .blackwaterNight:  return BundledJourneyRepository.JourneyID.blackwaterNight
            case .nightLilies:      return BundledJourneyRepository.JourneyID.nightLilies
            }
        }

        private var progress: Double {
            switch self {
            case .freshwaterStart:  return 0.0
            case .dragonGateStart:  return 0.0
            case .riverStormWarm:   return 0.0
            case .freshwaterFull:   return 1.0
            case .dragonGateCrest:  return 1.0
            case .riverStormCool:   return 1.0
            default:                return 0.5
            }
        }

        @MainActor
        var paletteAndHue: (palette: [Color], hue: Double) {
            let journey = BundledJourneyRepository().journey(id: journeyID)!
            let keyframe = journey.keyframe(atProgress: progress)
            let palette = keyframe.gradientColorIDs.map { Color($0, bundle: .sharedUI) }
            return (palette, keyframe.hueShiftDegrees)
        }

        var label: String { rawValue }

        /// The gradient each ray style ships over, so the rays baseline shows
        /// the real composition rather than shafts on an arbitrary colour —
        /// `.canopy` in particular is warm gold chosen specifically to read
        /// against the jungle green, which a neutral backdrop would not show.
        static func backdrop(for style: LightRays) -> GradientVariant {
            switch style {
            case .moonlight: return .moonlitReef
            // `.twilight` moved here when `deep-sea-descent` dropped its rays.
            // `maple-fall` is now the plainest journey that ships them, and the
            // persimmon gradient is a fairer test of a cool shaft than the navy
            // it used to be drawn over.
            case .twilight:  return .mapleFall
            case .canopy:    return .floodedForest
            }
        }
    }
}
#endif
