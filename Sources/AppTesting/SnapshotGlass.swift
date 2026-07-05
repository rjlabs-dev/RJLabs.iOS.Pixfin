import SharedUI
import SwiftUI

public extension View {
    /// Disables Liquid Glass for snapshot rendering. Glass (`.glassProminent` /
    /// `.glassEffect`) doesn't render in the offscreen `UIHostingController`
    /// capture — it blanks the whole image — so the SharedUI glass helpers
    /// (`glassProminentButtonStyle()` / `glassSurface(in:)`) fall back to an
    /// opaque material when this is set. Apply to the view passed to
    /// `assertSnapshot` on any suite whose views contain glass.
    func snapshotGlassDisabled() -> some View {
        environment(\.pixfinGlassEnabled, false)
    }
}
