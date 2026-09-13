import SharedUI
import SwiftUI

public extension View {
    /// Swaps every creature showcase's live SpriteKit scene for its resting pose in
    /// plain SwiftUI, for snapshot rendering. A live `SpriteView` doesn't render
    /// through the offscreen `UIHostingController` capture, so without this a
    /// baseline records empty water where the creatures should be. Apply to the view
    /// passed to `assertSnapshot` on any suite whose views contain a
    /// `CreatureShowcaseView` (e.g. onboarding). The creature analogue of
    /// `snapshotTankParticlesDisabled()`.
    func snapshotCreatureScenesDisabled() -> some View {
        environment(\.pixfinCreatureScenesEnabled, false)
    }
}
