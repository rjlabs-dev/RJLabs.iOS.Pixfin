import SwiftUI

// MARK: - Ambient particle enablement (the snapshot-test seam)

private struct PixfinTankParticlesEnabledKey: EnvironmentKey {
    static let defaultValue = true
}

public extension EnvironmentValues {
    /// Whether the reusable water background renders its Metal-backed ambient
    /// particle layer (`true` in the app).
    ///
    /// Snapshot tests set this `false` so `TankBackgroundView` renders only its
    /// pure-SwiftUI gradient: a live `SpriteView` doesn't render through the
    /// offscreen `UIHostingController` capture (Metal), the same reason the tank
    /// screen snapshots substitute a scene placeholder. This is the particle
    /// analogue of `pixfinGlassEnabled`.
    var pixfinTankParticlesEnabled: Bool {
        get { self[PixfinTankParticlesEnabledKey.self] }
        set { self[PixfinTankParticlesEnabledKey.self] = newValue }
    }
}
