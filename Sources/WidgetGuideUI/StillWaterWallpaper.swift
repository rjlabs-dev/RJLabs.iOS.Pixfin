import SharedUI
import SwiftUI

/// The wallpaper behind the how-to's pictures of the Home Screen and the Lock Screen: Pixfin's
/// Still Water, the teal-to-blue palette of the app's "nothing chosen yet" water, in the blues
/// and teals iOS's own wallpapers use rather than a copy of any of them.
///
/// **One wallpaper for both screens**, as a wallpaper pair is on a real phone, so the Lock
/// Screen's steps and the Home Screen's look like the same phone.
///
/// **A mesh**: its deepest blues across the top, where the Home Screen's buttons and the Lock
/// Screen's clock need a dark ground, and its lightest teal rising from the bottom-left, bent
/// through the middle the way a wallpaper's wave is.
///
/// **It follows the appearance** as a wallpaper does: the dark stops are the dimmer ones.
struct StillWaterWallpaper: View {

    var body: some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: Self.points,
            colors: [
                stillWater(3), stillWater(4), stillWater(4),
                stillWater(2), stillWater(3), stillWater(4),
                stillWater(1), stillWater(2), stillWater(3),
            ]
        )
    }

    private func stillWater(_ stop: Int) -> Color {
        Color("Scene.StillWater.Stop\(stop)", bundle: .sharedUI)
    }

    /// The mesh's points, its middle row bent into a wave.
    private static let points: [SIMD2<Float>] = [
        [0, 0], [0.5, 0], [1, 0],
        [0, 0.42], [0.62, 0.5], [1, 0.34],
        [0, 1], [0.5, 1], [1, 1],
    ]
}
