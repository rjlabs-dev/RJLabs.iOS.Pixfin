#if os(iOS)
import SharedUI
import SwiftUI

/// The camera button on the running tank's water, top right: a round accent-tinted glass
/// button that starts a memory for the creature's current stage.
///
/// Drawn as the completed screen's Share circle is: the shared glass capsule at a width that
/// matches its height, so it reads as a circle. The width follows Dynamic Type with the
/// label's text style (and never drops under 44 pt), so the circle grows with the glyph rather
/// than stretching into a pill. Accent-tinted, as every control that starts something is.
public struct TankMemoryButton: View {

    let action: () -> Void

    /// The style's height at the default size: its 16 pt of padding above and below a headline
    /// line.
    @ScaledMetric(relativeTo: .headline) private var diameter: CGFloat = 54

    public init(action: @escaping () -> Void) {
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: "camera")
                .accessibilityHidden(true)
        }
        .glassButtonStyle(tint: .accentColor)
        .frame(width: max(44, diameter))
        // The glass draws no hit region of its own: the whole circle takes the touch.
        .contentShape(Circle())
        .accessibilityLabel(Text("TankMemory.Button.Add", bundle: .module))
        .accessibilityIdentifier(AccessibilityID.Tank.addMemory)
    }
}
#endif
