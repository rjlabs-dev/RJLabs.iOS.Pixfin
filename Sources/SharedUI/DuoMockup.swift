#if os(iOS)
import SwiftUI

/// The way an iPhone Duo is being held: shut, on its outer screen, or opened out on its inner one.
public enum DuoPosture: String, CaseIterable, Hashable, Sendable {
    /// Shut, the hinge on the left, the app on the outer screen.
    case folded
    /// Opened out, the hinge across the middle, the app on the inner screen.
    case open
}

/// An iPhone Duo drawn in code, holding a screen laid out at the Duo's own size: the Pixfin screens
/// onboarding's first page turns through, on a Duo.
///
/// **The iPhone's drawing, redrawn for a Duo** (`PhoneMockup`): black glass inside a band that
/// catches the light, the screen laid out at full size and the whole drawing scaled to the width
/// it is offered, which only ever shrinks it, and held at the default text size. What differs is
/// the Duo's own shape in each posture, measured off the Simulator's iPhone Duo
/// (`DuoMockupGeometry`).
///
/// **Width is the caller's**, as the phone's and the iPad's are, and it crops to a window the same
/// way (`MockupWindow`), though only onboarding's first page draws a Duo, and it draws it whole.
public struct DuoMockup<Screen: View>: View {

    private let posture: DuoPosture
    private let visibleRange: ClosedRange<CGFloat>
    private let screen: Screen

    /// - Parameters:
    ///   - posture: Shut or opened out, which decides the screen and the body around it.
    ///   - visibleRange: The stretch of the Duo's height to show, as shares of it from the top.
    ///     `0...1` is the whole Duo, with no fade.
    ///   - screen: The display's content, laid out at `DuoMockupGeometry.screen(posture)`.
    public init(
        _ posture: DuoPosture,
        visibleRange: ClosedRange<CGFloat> = 0...1,
        @ViewBuilder screen: () -> Screen
    ) {
        self.posture = posture
        self.visibleRange = MockupWindowRange.clamped(visibleRange)
        self.screen = screen()
    }

    public var body: some View {
        MockupWindow(
            size: DuoMockupGeometry.size(posture),
            visibleRange: visibleRange,
            topFadeFraction: DuoMockupGeometry.topFadeFraction,
            bottomFadeFraction: DuoMockupGeometry.bottomFadeFraction,
            drawing: DuoMockupDrawing(posture: posture, screen: screen)
        )
    }
}

/// The Duo's measurements, in points at full size.
///
/// **Taken from the Simulator's iPhone Duo (Xcode 27.1).** Its device profile gives the screens:
/// the outer one 1398 x 2034 px at 3x, 466 x 678 pt, its corners 8 pt on the hinge side and 59 pt
/// on the other, and the inner one 2007 x 2853 px, 669 x 951 pt, with 55 pt corners. The body and
/// the buttons are measured off the Simulator's own bezel for each posture, at 1.40 px a point:
///
/// - **Folded**, 15 pt of body round the screen, 8 pt of black glass and a 7 pt band, and down the
///   hinge side the spine of the half folded behind, 12 pt past the body and a little shorter than
///   it. Two buttons stand out of the top edge and one out of the right side.
/// - **Open**, 20.5 pt of body all round, a wide black border and a thin band, the hinge a seam
///   across the band halfway down each side. Two buttons stand out of the right side near the foot
///   and one out of the bottom edge.
///
/// **The screen is centred in the drawing in both postures**, as the phone's and the iPad's are
/// (`MockupDevice.screenOrigin`): folded, the drawing keeps the spine's width on the right too, as
/// empty room, so the screen is in the middle of what the drawing covers.
public enum DuoMockupGeometry {

    /// The display.
    public static func screen(_ posture: DuoPosture) -> CGSize {
        switch posture {
        case .folded: CGSize(width: 466, height: 678)
        case .open:   CGSize(width: 669, height: 951)
        }
    }

    /// The display's corners, on its hinge side (the left, folded) and on the other.
    static func screenCorners(_ posture: DuoPosture) -> (hinge: CGFloat, outer: CGFloat) {
        switch posture {
        case .folded: (8, 59)
        case .open:   (55, 55)
        }
    }

    /// The black glass around the display, and the band outside it as seen from the front.
    static func bezel(_ posture: DuoPosture) -> CGFloat {
        switch posture {
        case .folded: 8
        case .open:   17
        }
    }

    static func band(_ posture: DuoPosture) -> CGFloat {
        switch posture {
        case .folded: 7
        case .open:   3.5
        }
    }

    /// The body: display, bezel and band, with the band's corners concentric with the display's.
    static func body(_ posture: DuoPosture) -> CGSize {
        let edge = bezel(posture) + band(posture)
        let screen = screen(posture)
        return CGSize(width: screen.width + 2 * edge, height: screen.height + 2 * edge)
    }

    /// The folded Duo's spine, the edge of the half behind: how far past the body's left side it
    /// reaches, and how far in from the body's top and foot it stops.
    static let spineWidth: CGFloat = 12
    static let spineTopInset: CGFloat = 11
    static let spineBottomInset: CGFloat = 14
    static let spineCornerRadius: CGFloat = 6

    /// How far the buttons stand out of the band, and how much of each tucks under it so its
    /// inner end never shows.
    static let buttonDepth: CGFloat = 3.5
    static let buttonWidth: CGFloat = buttonDepth + 4

    /// How far past the body the drawing reaches on each side: the spine's width, folded, on both
    /// sides so the screen stays in the middle, and the buttons' depth otherwise.
    static func sideRoom(_ posture: DuoPosture) -> CGFloat {
        switch posture {
        case .folded: spineWidth
        case .open:   buttonDepth
        }
    }

    /// Everything the drawing covers.
    public static func size(_ posture: DuoPosture) -> CGSize {
        let body = body(posture)
        return CGSize(width: body.width + 2 * sideRoom(posture), height: body.height + 2 * buttonDepth)
    }

    /// A button on the band: how far along its edge its centre is, measured from the body's
    /// top-left corner, and how long it is.
    struct EdgeButton {
        let centre: CGFloat
        let length: CGFloat
    }

    /// The buttons standing out of the top edge: folded, two left of the middle, 65 and 64 pt
    /// long, centred 258 and 338 pt in from the body's left side.
    static func topButtons(_ posture: DuoPosture) -> [EdgeButton] {
        switch posture {
        case .folded: [EdgeButton(centre: 257.6, length: 65), EdgeButton(centre: 337.8, length: 64)]
        case .open:   []
        }
    }

    /// The buttons standing out of the right side: folded, one 111 pt long a third of the way down;
    /// open, two 65 pt long near the foot.
    static func rightButtons(_ posture: DuoPosture) -> [EdgeButton] {
        switch posture {
        case .folded: [EdgeButton(centre: 257.3, length: 111)]
        case .open:   [EdgeButton(centre: 754.5, length: 65), EdgeButton(centre: 835, length: 65)]
        }
    }

    /// The buttons standing out of the bottom edge: open, one 110 pt long right of the middle.
    static func bottomButtons(_ posture: DuoPosture) -> [EdgeButton] {
        switch posture {
        case .folded: []
        case .open:   [EdgeButton(centre: 451.3, length: 110)]
        }
    }

    /// The front camera, folded: a lens in the outer screen's top-right corner, 36 pt across,
    /// centred 418 pt in and 50 pt down the screen. Open, the inner screen shows none.
    static let foldedCamera = CGRect(x: 418.3 - 18, y: 49.9 - 18, width: 36, height: 36)

    /// The share of a cropped picture's height that fades out where it cuts through the Duo: the
    /// phone's, for the phone's reasons (`PhoneMockupGeometry.bottomFadeFraction`).
    static let bottomFadeFraction: CGFloat = 0.2
    static let topFadeFraction: CGFloat = 0.1
}

/// The Duo itself, at full size: buttons, spine, body, and the display inside it.
private struct DuoMockupDrawing<Screen: View>: View {

    let posture: DuoPosture
    let screen: Screen

    private typealias Geometry = DuoMockupGeometry

    var body: some View {
        let size = Geometry.size(posture)
        let body = Geometry.body(posture)
        let origin = CGPoint(x: (size.width - body.width) / 2, y: (size.height - body.height) / 2)
        let screenSize = Geometry.screen(posture)
        ZStack(alignment: .topLeading) {
            ForEach(Geometry.topButtons(posture), id: \.centre) { button in
                edgeButton(width: button.length, height: Geometry.buttonWidth)
                    .position(x: origin.x + button.centre, y: origin.y - Geometry.buttonDepth + Geometry.buttonWidth / 2)
            }
            ForEach(Geometry.rightButtons(posture), id: \.centre) { button in
                edgeButton(width: Geometry.buttonWidth, height: button.length)
                    .position(
                        x: origin.x + body.width + Geometry.buttonDepth - Geometry.buttonWidth / 2,
                        y: origin.y + button.centre
                    )
            }
            ForEach(Geometry.bottomButtons(posture), id: \.centre) { button in
                edgeButton(width: button.length, height: Geometry.buttonWidth)
                    .position(
                        x: origin.x + button.centre,
                        y: origin.y + body.height + Geometry.buttonDepth - Geometry.buttonWidth / 2
                    )
            }

            if posture == .folded {
                spine
                    .offset(x: origin.x - Geometry.spineWidth, y: origin.y + Geometry.spineTopInset)
            }

            duoBody
                .offset(x: origin.x, y: origin.y)

            screen
                .frame(width: screenSize.width, height: screenSize.height)
                .clipShape(screenShape)
                .overlay(alignment: .topLeading) {
                    if posture == .folded {
                        camera
                    }
                }
                .offset(
                    x: (size.width - screenSize.width) / 2,
                    y: (size.height - screenSize.height) / 2
                )
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// The display's outline: its hinge side's corners tighter than the other side's, folded.
    private var screenShape: UnevenRoundedRectangle {
        let corners = Geometry.screenCorners(posture)
        return UnevenRoundedRectangle(
            topLeadingRadius: corners.hinge,
            bottomLeadingRadius: corners.hinge,
            bottomTrailingRadius: corners.outer,
            topTrailingRadius: corners.outer,
            style: .continuous
        )
    }

    /// The body's outline, concentric with the display's.
    private var bodyShape: UnevenRoundedRectangle {
        let corners = Geometry.screenCorners(posture)
        let edge = Geometry.bezel(posture) + Geometry.band(posture)
        return UnevenRoundedRectangle(
            topLeadingRadius: corners.hinge + edge,
            bottomLeadingRadius: corners.hinge + edge,
            bottomTrailingRadius: corners.outer + edge,
            topTrailingRadius: corners.outer + edge,
            style: .continuous
        )
    }

    /// Black glass inside a band that catches the light, as the phone's is: brighter at its
    /// top-left, darker across the middle, with a hairline along its outer edge. Open, a seam
    /// crosses the band halfway down each side, where the hinge is.
    private var duoBody: some View {
        let shape = bodyShape
        let body = Geometry.body(posture)
        let band = Geometry.band(posture)
        return shape
            .fill(.black)
            // Stroked twice as wide and cut by the shape, which is a border inside its edge: the
            // phone's and the iPad's `strokeBorder`, for an outline with corners of two sizes.
            .overlay {
                shape
                    .stroke(
                        LinearGradient(
                            colors: [.white.opacity(0.34), .white.opacity(0.12), .white.opacity(0.26)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2 * band
                    )
                    .clipShape(shape)
            }
            .overlay {
                shape
                    .stroke(.white.opacity(0.4), lineWidth: 2)
                    .clipShape(shape)
            }
            .overlay {
                if posture == .open {
                    HStack {
                        hingeSeam
                        Spacer(minLength: 0)
                        hingeSeam
                    }
                }
            }
            .frame(width: body.width, height: body.height)
    }

    /// Where the hinge crosses the open Duo's band: a dark line across it.
    private var hingeSeam: some View {
        Rectangle()
            .fill(.black)
            .frame(width: Geometry.band(posture) + 1, height: 1.5)
    }

    /// The edge of the half folded behind, down the hinge side: the band's grey, a little darker,
    /// tucked under the body.
    private var spine: some View {
        let body = Geometry.body(posture)
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: Geometry.spineCornerRadius,
            bottomLeadingRadius: Geometry.spineCornerRadius,
            bottomTrailingRadius: 0,
            topTrailingRadius: 0,
            style: .continuous
        )
        return shape
            .fill(.black)
            .overlay { shape.fill(.white.opacity(0.22)) }
            .overlay { shape.stroke(.white.opacity(0.3), lineWidth: 2).clipShape(shape) }
            .frame(
                width: Geometry.spineWidth + 24,
                height: body.height - Geometry.spineTopInset - Geometry.spineBottomInset
            )
    }

    /// The folded Duo's front camera, a lens barely lighter than the black around it.
    private var camera: some View {
        let lens = Geometry.foldedCamera
        return Circle()
            .fill(.black)
            .overlay {
                Circle()
                    .fill(.white.opacity(0.06))
                    .frame(width: lens.width * 0.3, height: lens.height * 0.3)
            }
            .frame(width: lens.width, height: lens.height)
            .offset(x: lens.minX, y: lens.minY)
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
