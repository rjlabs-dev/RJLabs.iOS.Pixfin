import Models
import SharedUI
import SwiftUI

/// The **Still Water** scene - the app's "nothing has been chosen yet" water.
///
/// A saturated, theme-neutral aquarium teal deepening to blue, painted with
/// `.driftingCreatures`: fish, jellyfish and octopus silhouettes crossing the
/// frame laterally rather than matter obeying gravity. Every screen that paints
/// it is a screen where the user has not picked a biome yet - so there is no
/// water that would be honest to show, and a journey's would be showing a scene
/// they have not chosen. Freshwater's `still-water` journey draws the same stops
/// and layer as a tank of its own, but this view stays the scene, not that
/// journey: these screens have no tank and no progress to draw.
///
/// It is the one ambient scene whose subject is *variety* rather than a species,
/// which is why it draws three silhouettes where every journey layer draws one.
///
/// **It is a view rather than four loose arguments because more than one surface
/// paints it**, and the whole point is that they cannot drift into different "no
/// choice yet" scenes: the onboarding tour until the reader has a companion, and the
/// theme step of the new-tank flow before a theme is picked.
/// (The empty tank was the original and is gone - the Tank tab with no tank is
/// the theme step now - and the App Store frame of the widget and the watch drew it
/// until that frame's background became a capture of `AmbientScene.stillWater`
/// alone.)
public struct StillWaterBackground: View {

    let reduceMotion: Bool
    let showsDepthLayer: Bool

    /// - Parameters:
    ///   - reduceMotion: Thins the field to half the standard density.
    ///   - showsDepthLayer: Adds the procedural far-plane depth blob. Off by
    ///     default - only onboarding opts in, and it draws the blob over a
    ///     companion's journey too, so the tour's water keeps one depth throughout.
    public init(
        reduceMotion: Bool,
        showsDepthLayer: Bool = false
    ) {
        self.reduceMotion = reduceMotion
        self.showsDepthLayer = showsDepthLayer
    }

    public var body: some View {
        // The scene's stops and particle layer live on `AmbientScene`, which the App
        // Store backgrounds read too. Its particles are marine life in silhouette rather
        // than bubbles - these are the screens with no creature in them, and a field of
        // anonymous bubbles said nothing about what the app is for. Shapes you can name
        // do.
        //
        // At the standard density and pace, like every journey. It used to trim its pace
        // to a fifth of a ramp that quickened as a tank filled, so a full tank's pace
        // would not read as restless behind static content; with no ramp there is no full
        // tank's pace to escape.
        let scene = AmbientScene.stillWater
        return TankBackgroundView(
            palette: scene.palette,
            particle: scene.particle,
            lightRays: scene.lightRays,
            reduceMotion: reduceMotion,
            showsDepthLayer: showsDepthLayer
        )
    }
}

/// The constants behind `StillWaterBackground`, exposed so a caller can declare
/// the scene's chrome brightness without rendering it (the theme step picks its
/// `sceneOverlayBackdrop` from whichever water it is about to draw).
public enum StillWaterScene {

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
