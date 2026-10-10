#if DEBUG && os(iOS)
import Models
import SharedUI
import SwiftUI
import TankBackground

/// A journey's water alone, live, for the App Store search asset's open water beside the phone:
/// the studio's take recorder films it, and the studio plays it behind the phone and the creatures
/// that swim out of it.
///
/// **Live, where a screenshot's water is a still** (`WaterShowcaseView`): the asset is a video, and
/// its water has to move. So it is the tank's own `TankBackgroundView`, the gradient, the hue shift
/// and the SpriteKit particle field, slowed with the rest of the take (`TimeScale`), and nothing
/// else: no light rays, which belong to a tank seen through a phone rather than to the open water
/// around it, no chrome, no status bar.
///
/// **Laid out landscape on a portrait screen.** The asset is 3:2 landscape, and the take recorder
/// films a simulator in its portrait orientation, so the water is laid out at the screen's height by
/// its width and turned a quarter clockwise to fill it; the studio turns the recording back. The
/// particle field is priced and paced on the landscape scene it is drawn in, so it lands as dense
/// as it would on a landscape screen.
///
/// **Or upright** (`portrait`, `UITestLaunchValue.videoWaterPortrait`), for the studio's 9:16
/// social reel: drawn as the screen is, so the recording needs no turning back.
///
/// Marketing-only: `RootView` swaps the whole app for this when `UITestLaunchValue.videoWater`
/// names a journey. It writes `TakeMark.water` once the clap is down, which is what its take runs
/// until.
public struct WaterTakeView: View {

    private let scene: JourneyScene
    private let theme: SpeciesTheme
    private let portrait: Bool

    public init(scene: JourneyScene, theme: SpeciesTheme, portrait: Bool = false) {
        self.scene = scene
        self.theme = theme
        self.portrait = portrait
    }

    public var body: some View {
        GeometryReader { proxy in
            let screen = proxy.size
            let water = TankBackgroundView(
                palette: palette,
                hueShiftDegrees: scene.keyframe.hueShiftDegrees,
                particle: scene.keyframe.particleConfig,
                lightRays: nil,
                progress: scene.progress
            )
            if portrait {
                water.frame(width: screen.width, height: screen.height)
            } else {
                water
                    .frame(width: screen.height, height: screen.width)
                    .rotationEffect(.degrees(90))
                    .position(x: screen.width / 2, y: screen.height / 2)
            }
        }
        .ignoresSafeArea()
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: scene.journeyID))
        .task {
            while TakeMarks.isRecording && TakeMarks.launchedAt == nil {
                try? await Task.sleep(for: .milliseconds(16))
            }
            TakeMarks.record(.water, detail: scene.journeyID)
        }
    }

    private var palette: [Color] {
        let ids = scene.keyframe.gradientColorIDs
        return ids.isEmpty ? theme.galleryGradientColors : ids.map { Color($0, bundle: .sharedUI) }
    }
}
#endif
