import SwiftUI

/// The gradient backdrop of the reusable water background — a vertical
/// `LinearGradient` of the resolved journey/theme stops with an optional hue
/// rotation on top.
///
/// A **faithful copy** of the creature scene's SwiftUI backdrop: the gradient
/// lives in SwiftUI (not SpriteKit) because `LinearGradient` renders vertical
/// gradients deterministically across orientations and refresh cycles, whereas
/// the equivalent `CGContext` + `SKTexture` route produced orientation/aspect
/// artifacts. Pure SwiftUI, so it renders in both the running app and the
/// offscreen snapshot path.
///
/// Colors are passed in already resolved (asset-catalog `Color`s with Light +
/// Dark variants), so this view does no bundle lookup and adapts to system
/// Appearance automatically. An empty palette falls back to a flat teal tint —
/// the same brief-window fallback the creature backdrop uses when no keyframe
/// is loaded yet.
///
/// Lives in `SharedUI` rather than beside `TankBackgroundView` because the share
/// cards draw it too, and `TankBackground` depends on `SharedUI` — a view both
/// need has to sit at the lower level. Same reason `LightRaysView` is here.
public struct TankWaterGradient: View {

    let palette: [Color]
    let hueShiftDegrees: Double

    public init(palette: [Color], hueShiftDegrees: Double = 0) {
        self.palette = palette
        self.hueShiftDegrees = hueShiftDegrees
    }

    public var body: some View {
        LinearGradient(
            colors: renderColors,
            startPoint: .top,
            endPoint: .bottom
        )
        .hueRotation(.degrees(hueShiftDegrees))
    }

    /// The palette, or a flat teal fallback when the caller passes no stops
    /// (a malformed/placeholder keyframe). Matches the creature backdrop's
    /// no-keyframe fallback exactly.
    private var renderColors: [Color] {
        palette.isEmpty
            ? [Color.teal.opacity(0.4), Color.teal.opacity(0.2)]
            : palette
    }
}
