#if DEBUG
import Models
import SharedUI
import SwiftUI

/// The water behind an App Store screenshot: one scene, full screen, with nothing over
/// it - no chrome, no creature, no status bar - captured once per device so the studio
/// can draw the screenshot over the app's own water rather than a gradient of its own.
///
/// **A still frame, built from the share cards' pieces**: the keyframe's gradient and hue
/// shift, its light rays, a storm's broken surface, and `StaticParticleField`, which reads
/// every particle's look back off the real emitter and draws the field still. A background
/// is a still, so it carries what every still frame carries - twice the live coverage,
/// because a parked particle registers far less than a drifting one
/// (`StaticParticleMetrics.stillFrameDensityScale`). It is also the same picture on every
/// run, where a frame of the live SpriteKit field would be whichever instant the capture
/// happened to land on.
///
/// It follows the ambient appearance, as the screens it sits behind do: the screenshot
/// run sets the simulators' own, so the water and the captures in front of it always agree.
///
/// Marketing-only: `RootView` swaps the whole app for this when
/// `UITestLaunchValue.screenshotWater` names a background.
public struct WaterShowcaseView: View {

    /// What the background draws.
    public enum Water: Sendable {
        /// A journey at one keyframe: a tank's water, at the keyframe the tank draws. The
        /// theme gives the stops for a keyframe that names none, which no shipped journey
        /// does. `addingRays` lays one of the app's light-ray styles over a keyframe that has
        /// none of its own; a keyframe with rays keeps them.
        case journey(JourneyScene, theme: SpeciesTheme, addingRays: LightRays? = nil)
        /// One of the scenes that belong to no journey: the Gallery's Open Water, the
        /// Encyclopedia's Kelp Garden, Still Water.
        case ambient(AmbientScene)
    }

    private let water: Water

    public init(water: Water) {
        self.water = water
    }

    public var body: some View {
        ZStack {
            TankWaterGradient(palette: palette, hueShiftDegrees: hueShiftDegrees)
            if let lightRays {
                LightRaysView(style: lightRays)
            }
            // A still frame of a storm's broken surface, for the one journey that has one.
            if let depth = SurfaceShimmerView.depthFraction(for: particle) {
                SurfaceShimmerView(depthFraction: depth)
            }
            if let particle {
                StaticParticleField(
                    config: particle,
                    seed: StaticParticleField.seed(for: seedKey),
                    densityScale: StaticParticleMetrics.stillFrameDensityScale
                )
            }
        }
        .ignoresSafeArea()
        // The capture is the water alone: no clock or battery over its top edge.
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        // One element for the whole screen, as the two other showcases collapse: there
        // is nothing here to navigate, and no descendant for the id to leak onto.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: seedKey))
        .accessibilityIdentifier(AccessibilityID.WaterShowcase.root)
    }

    // MARK: - Scene

    private var palette: [Color] {
        switch water {
        case let .journey(scene, theme, _):
            let ids = scene.keyframe.gradientColorIDs
            return ids.isEmpty
                ? theme.galleryGradientColors
                : ids.map { Color($0, bundle: .sharedUI) }
        case let .ambient(scene):
            return scene.palette
        }
    }

    private var hueShiftDegrees: Double {
        guard case let .journey(scene, _, _) = water else { return 0 }
        return scene.keyframe.hueShiftDegrees
    }

    private var lightRays: LightRays? {
        switch water {
        case let .journey(scene, _, addingRays): return scene.keyframe.lightRays ?? addingRays
        case let .ambient(scene): return scene.lightRays
        }
    }

    private var particle: ParticleConfig? {
        switch water {
        case let .journey(scene, _, _): return scene.keyframe.particleConfig
        case let .ambient(scene): return scene.particle
        }
    }

    /// Fixes the particle scatter, as a journey's id fixes a share card's: the same water
    /// lands the same way on every run.
    private var seedKey: String {
        switch water {
        case let .journey(scene, _, _): return scene.journeyID
        case let .ambient(scene): return scene.rawValue
        }
    }
}
#endif
