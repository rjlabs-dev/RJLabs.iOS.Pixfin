import SharedUI
import SwiftUI

public extension View {
    /// Disables the reusable water background's Metal particle layer for snapshot
    /// rendering. A live `SpriteView` doesn't render through the offscreen
    /// `UIHostingController` capture, so `TankBackgroundView` falls back to
    /// gradient-only. Apply to the view passed to `assertSnapshot` on any suite
    /// whose views contain a `TankBackgroundView` (e.g. onboarding). The particle
    /// analogue of `snapshotGlassDisabled()`.
    func snapshotTankParticlesDisabled() -> some View {
        environment(\.pixfinTankParticlesEnabled, false)
    }
}
