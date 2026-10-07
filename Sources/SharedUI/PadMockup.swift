#if os(iOS)
import SwiftUI

/// An iPad drawn in code, holding a screen laid out at a real iPad's size: the Pixfin screens
/// onboarding's first page turns through, and the widget how-to's pictures of iPadOS's own
/// screens, on an iPad.
///
/// **The iPhone's drawing, redrawn for an iPad** (`PhoneMockup`): black glass inside a band that
/// catches the light, the screen laid out at full size and the whole drawing scaled to the width
/// it is offered, which only ever shrinks it, and held at the default text size. What differs is
/// the iPad's own shape, measured off the Simulator's iPad Pro 13-inch (M5): the same bezel on
/// every side and no Dynamic Island, the top button on the top edge near the right, and the
/// volume buttons on the right edge near the top.
///
/// **Cropped to a window, as the phone's is** (`MockupWindow`): `visibleRange` keeps that stretch
/// of the iPad's height and fades each edge it cuts through, which is what the widget how-to's
/// steps show, the part of the screen where something happens. Onboarding's first page draws the
/// whole iPad, with no mask.
///
/// **Width is the caller's.** The picture takes the width it is offered and the height that width
/// implies, so a caller sizes it with a frame and nothing else, and keeps it at or under
/// `PadMockupGeometry.size`.
public struct PadMockup<Screen: View>: View {

    private let visibleRange: ClosedRange<CGFloat>
    private let screen: Screen

    /// - Parameters:
    ///   - visibleRange: The stretch of the iPad's height to show, as shares of it from the top.
    ///     `0...1` is the whole iPad, with no fade.
    ///   - screen: The display's content, laid out at `PadMockupGeometry.screen`.
    public init(visibleRange: ClosedRange<CGFloat> = 0...1, @ViewBuilder screen: () -> Screen) {
        self.visibleRange = MockupWindowRange.clamped(visibleRange)
        self.screen = screen()
    }

    public var body: some View {
        MockupWindow(
            size: PadMockupGeometry.size,
            visibleRange: visibleRange,
            topFadeFraction: PadMockupGeometry.topFadeFraction,
            bottomFadeFraction: PadMockupGeometry.bottomFadeFraction,
            drawing: PadMockupDrawing(screen: screen)
        )
    }
}

/// The iPad's measurements, in points at full size.
///
/// **Taken from an iPad Pro 13-inch (M5)**: its screen is 1032 x 1376 pt with 30 pt corners, and
/// the Simulator's own bezel for it is 44 pt all round - 38 pt of black glass and a 6 pt band -
/// which is also the real iPad's 8.4 mm border at that screen's scale. The band's corners are
/// concentric with the screen's. The buttons are where the Simulator's bezel puts them, standing
/// 4 pt out of the band.
public enum PadMockupGeometry {

    /// The display.
    public static let screen = CGSize(width: 1032, height: 1376)
    public static let screenCornerRadius: CGFloat = 30

    /// The black glass around the display, and the band outside it as seen from the front.
    static let bezel: CGFloat = 38
    static let band: CGFloat = 6

    /// The body: display, bezel and band, with the band's corners concentric with the display's.
    static let body = CGSize(
        width: screen.width + 2 * (bezel + band),
        height: screen.height + 2 * (bezel + band)
    )
    static let bodyCornerRadius: CGFloat = screenCornerRadius + bezel + band

    /// How far the buttons stand out of the band, and how much of each tucks under it so its
    /// inner end never shows.
    static let buttonDepth: CGFloat = 4
    static let buttonWidth: CGFloat = buttonDepth + 4

    /// Everything the drawing covers: the body, and the buttons' depth on every side, so the body
    /// stays centred in the drawing as the phone's does between its buttons.
    public static let size = CGSize(
        width: body.width + 2 * buttonDepth,
        height: body.height + 2 * buttonDepth
    )

    /// A button on the band: how far along its edge its centre is, measured from the body's
    /// top-left corner, and how long it is.
    struct EdgeButton {
        let centre: CGFloat
        let length: CGFloat
    }

    /// The top button, its far end 75 pt in from the body's right side, clear of the corner's
    /// curve. The Simulator's bezel sets the button's picture 74 pt in from that side, and the
    /// picture keeps a 1 pt shadow around the button, so the button itself ends a point further
    /// in: the point the volume buttons below gain too, their pictures set 100 and 163 pt down.
    static let topButtons = [
        EdgeButton(centre: body.width - 75 - 61 / 2, length: 61),
    ]

    /// The volume buttons, on the right side near the top.
    static let rightButtons = [
        EdgeButton(centre: 126, length: 50),
        EdgeButton(centre: 189, length: 50),
    ]

    /// The share of a cropped picture's height that fades out where it cuts through the iPad: the
    /// phone's, a fifth at the foot and half that at the top, for the phone's reasons
    /// (`PhoneMockupGeometry.bottomFadeFraction`).
    static let bottomFadeFraction: CGFloat = 0.2
    static let topFadeFraction: CGFloat = 0.1
}

/// The iPad itself, at full size: buttons, body, and the display inside it.
private struct PadMockupDrawing<Screen: View>: View {

    let screen: Screen

    private typealias Geometry = PadMockupGeometry

    var body: some View {
        ZStack {
            ForEach(Geometry.topButtons, id: \.centre) { button in
                edgeButton(width: button.length, height: Geometry.buttonWidth)
                    .position(x: Geometry.buttonDepth + button.centre, y: Geometry.buttonWidth / 2)
            }
            ForEach(Geometry.rightButtons, id: \.centre) { button in
                edgeButton(width: Geometry.buttonWidth, height: button.length)
                    .position(
                        x: Geometry.size.width - Geometry.buttonWidth / 2,
                        y: Geometry.buttonDepth + button.centre
                    )
            }

            padBody

            screen
                .frame(width: Geometry.screen.width, height: Geometry.screen.height)
                .clipShape(RoundedRectangle(cornerRadius: Geometry.screenCornerRadius, style: .continuous))
        }
        .frame(width: Geometry.size.width, height: Geometry.size.height)
    }

    /// Black glass inside a band that catches the light: brighter at its top-left, darker across
    /// the middle, with a hairline along its outer edge, as the phone's is.
    private var padBody: some View {
        let shape = RoundedRectangle(cornerRadius: Geometry.bodyCornerRadius, style: .continuous)
        return shape
            .fill(.black)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.34), .white.opacity(0.12), .white.opacity(0.26)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: Geometry.band
                )
            }
            .overlay {
                shape.strokeBorder(.white.opacity(0.4), lineWidth: 1)
            }
            .frame(width: Geometry.body.width, height: Geometry.body.height)
    }

    /// A button in the band's own grey, standing just proud of it.
    private func edgeButton(width: CGFloat, height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 2, style: .continuous)
        return shape
            .fill(.black)
            .overlay { shape.fill(.white.opacity(0.26)) }
            .frame(width: width, height: height)
    }
}
#endif
