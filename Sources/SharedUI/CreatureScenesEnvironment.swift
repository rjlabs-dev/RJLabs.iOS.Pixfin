import SwiftUI

// MARK: - Creature scene enablement (the snapshot-test seam)

private struct PixfinCreatureScenesEnabledKey: EnvironmentKey {
    static let defaultValue = true
}

public extension EnvironmentValues {
    /// Whether a creature showcase renders its live SpriteKit scene (`true` in the
    /// app).
    ///
    /// Snapshot tests set this `false`: a `SpriteView` renders nothing through the
    /// offscreen `UIHostingController` capture (Metal), so a baseline would record
    /// empty water where the creatures are. Off, the showcase lays the same sprites
    /// out at rest in plain SwiftUI instead, which is what the baselines capture. The
    /// creature analogue of `pixfinTankParticlesEnabled`.
    var pixfinCreatureScenesEnabled: Bool {
        get { self[PixfinCreatureScenesEnabledKey.self] }
        set { self[PixfinCreatureScenesEnabledKey.self] = newValue }
    }
}
