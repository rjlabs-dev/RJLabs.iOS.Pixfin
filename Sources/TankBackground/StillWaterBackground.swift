import Models
import SharedUI
import SwiftUI

/// The **Still Water** scene - the app's "nothing has been chosen yet" water.
///
/// A saturated, theme-neutral aquarium teal deepening to blue, painted with
/// `.driftingCreatures`: fish, jellyfish and octopus silhouettes crossing the
/// frame laterally rather than matter obeying gravity. It belongs to no journey
/// and no theme on purpose, because every screen that paints it is a screen
/// where the user has not picked a biome yet - so there is no water that would
/// be honest to show, and a journey's would be showing a scene they have not
/// chosen.
///
/// It is the one ambient scene whose subject is *variety* rather than a species,
/// which is why it draws three silhouettes where every journey layer draws one.
///
/// **It is a view rather than four loose arguments because four surfaces paint
/// it**, and the whole point is that they cannot drift into different "no choice
/// yet" scenes: the onboarding tour until the reader has a companion, the theme
/// step of the new-tank flow before a theme is picked, and the App Store deck's
/// glance-showcase frame.
/// (The empty tank was the original and is gone - the Tank tab with no tank is
/// the theme step now.) Each passes its own `progress`, and nothing else.
public struct StillWaterBackground: View {

    let progress: Double
    let reduceMotion: Bool
    let showsDepthLayer: Bool

    /// - Parameters:
    ///   - progress: Where on the shared density ramp this scene sits. Defaults
    ///     to `StillWaterScene.progress`; the glance-showcase frame passes its
    ///     own so the water behind a widget and a watch reads at the density
    ///     that frame was composed at.
    ///   - reduceMotion: Clamps the field to its calm ceiling and drops the
    ///     step-driven flow current.
    ///   - showsDepthLayer: Adds the procedural far-plane depth blob. Off by
    ///     default - only onboarding opts in, and it draws the blob over a
    ///     companion's journey too, so the tour's water keeps one depth throughout.
    public init(
        progress: Double = StillWaterScene.progress,
        reduceMotion: Bool,
        showsDepthLayer: Bool = false
    ) {
        self.progress = progress
        self.reduceMotion = reduceMotion
        self.showsDepthLayer = showsDepthLayer
    }

    public var body: some View {
        TankBackgroundView(
            palette: SceneGradients.stillWater,
            // Marine life in silhouette rather than bubbles - these are the
            // screens with no creature in them, and a field of anonymous
            // bubbles said nothing about what the app is for. Shapes you can
            // name do.
            //
            // Density rides the unified ramp at this scene's fixed progress;
            // only speed is trimmed, because this is not a tank and a full
            // tank's pace behind static content reads as restless.
            particle: ParticleConfig(kind: .driftingCreatures, speed: StillWaterScene.speed),
            progress: progress,
            reduceMotion: reduceMotion,
            showsDepthLayer: showsDepthLayer
        )
    }
}

/// The constants behind `StillWaterBackground`, exposed so a caller can declare
/// the scene's chrome brightness without rendering it (the theme step picks its
/// `sceneOverlayBackdrop` from whichever water it is about to draw).
public enum StillWaterScene {

    /// A calm mid-fill. Not a tank, so it tracks nothing - it is simply where on
    /// the density ramp this water was composed to sit.
    public static let progress: Double = 0.45

    /// The trim on the unified speed ramp, matching the other non-tank ambient
    /// scenes (Open Water, Kelp Garden).
    public static let speed: Double = 0.2

    /// **False**, and stated rather than assumed.
    ///
    /// Still Water is deep and saturated in *both* appearances, so the
    /// over-water chrome stays white throughout. It used to be bright-in-Light -
    /// true of the old palette, a near-white wash at 7–27% saturation, and the
    /// reason text flipped to dark there. Any surface painting this scene passes
    /// this to `sceneOverlayBackdrop(brightInLightMode:)` rather than reaching
    /// for a journey id it does not have.
    public static let isBrightInLightMode = false
}
