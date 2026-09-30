#if os(iOS)
import SwiftUI

// The finger the how-to pictures touch the screen with: the widget how-to's Home Screen, Lock
// Screen and Watch app, and the Health access guide's Settings screens. It lived with the widget
// how-to until the Health guide drew the same finger.

/// A finger on a point: a ring where it touches, and a pointing hand whose fingertip is at the
/// ring's centre. The same mark stands for a tap and for touching and holding; the step's own
/// words say which.
///
/// Place it with `.position` at the point being touched.
public struct TouchMark: View {

    public init() {}

    /// The ring's width across, where the finger touches.
    public static let ringDiameter: CGFloat = 48

    public var body: some View {
        ZStack {
            Circle()
                .fill(.white.opacity(0.3))
                .overlay { Circle().strokeBorder(.white.opacity(0.8), lineWidth: 2) }
                .frame(width: Self.ringDiameter, height: Self.ringDiameter)

            PointingHand()
                .offset(
                    x: PointingHand.size.width * (0.5 - PointingHand.fingertip.x),
                    y: PointingHand.size.height * (0.5 - PointingHand.fingertip.y)
                )
        }
    }
}

/// A white pointing hand with a dark edge all round it, so it stands out on light and dark
/// alike.
///
/// **The edge is four hard shadows, not the outline symbol.** Drawing `hand.point.up.left`
/// under `hand.point.up.left.fill` is the obvious way to outline it, and it comes out lopsided:
/// the two symbols have different frames (100 x 111 against 103 x 117 at 100 pt), so the outline
/// sits thick on one side and vanishes on the other.
public struct PointingHand: View {

    public init() {}

    /// The hand's frame, in the symbol's own proportions.
    public static let size = CGSize(width: 62, height: 62 * 111 / 100)

    /// Where the fingertip is, as a share of the frame's width and height, measured off
    /// `hand.point.up.left.fill`.
    public static let fingertip = CGPoint(x: 0.2, y: 0.09)

    public var body: some View {
        Image(systemName: "hand.point.up.left.fill")
            .resizable()
            .scaledToFit()
            .foregroundStyle(.white)
            .frame(width: Self.size.width, height: Self.size.height)
            .shadow(color: .black.opacity(0.85), radius: 0, x: 1.5, y: 0)
            .shadow(color: .black.opacity(0.85), radius: 0, x: -1.5, y: 0)
            .shadow(color: .black.opacity(0.85), radius: 0, x: 0, y: 1.5)
            .shadow(color: .black.opacity(0.85), radius: 0, x: 0, y: -1.5)
            .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
    }
}
#endif
