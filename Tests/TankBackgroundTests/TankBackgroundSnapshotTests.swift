#if os(iOS)
import AppDependencies
import AppTesting
import Models
import SharedUI
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

import TankBackground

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

    /// The themed gradient resolved from each journey's keyframe — including the
    /// three journeys that override the theme palette (tropical-reef-swim,
    /// moonlit-reef, marine-snow) and the per-segment hue ramp at low vs high
    /// progress.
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
            }
        }

        private var progress: Double {
            switch self {
            case .freshwaterStart:  return 0.0
            case .dragonGateStart:  return 0.0
            case .freshwaterFull:   return 1.0
            case .dragonGateCrest:  return 1.0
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
    }
}
#endif
