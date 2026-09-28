#if os(iOS)
import SwiftUI

/// An iPhone drawn in code, holding a screen laid out at a real iPhone's size: the pictures of
/// the system's own screens in the widget how-to, and the Pixfin screens onboarding's first
/// page turns through.
///
/// **Drawn rather than an image.** From the front an iPhone is a few continuous-corner rounded
/// rectangles, a capsule for the Dynamic Island and four side buttons, so at the size a picture
/// draws it there is nothing a picture of one would add. What drawing it buys is the screen
/// inside: a screen built from views follows the reader's language and appearance, and shows
/// the real widget with the reader's own creature in it, where a screenshot is one language,
/// one appearance and one iOS version.
///
/// **Laid out at full size, then scaled down.** The screen is built on `PhoneMockupGeometry.screen`,
/// the 430 x 932 pt of the 6.7-inch iPhone the reference recordings of iOS 27 were taken on, so
/// icons, grid and dock keep the proportions they have on a real phone. The whole phone is then
/// scaled to the width it is offered, which only ever shrinks it: scaling down stays sharp,
/// where `WatchGlanceMockup` records that scaling up goes soft. A caller keeps it at or under
/// `PhoneMockupGeometry.size`.
///
/// **Cropped to a window.** `visibleRange` keeps that stretch of the phone's height, as shares
/// of it from the top, and fades each edge it cuts through into whatever is behind, since a step
/// is about the part of the screen where something happens: the top of the phone for the Home
/// Screen's steps, the bottom for a button at the foot of a sheet. A whole phone is drawn with no
/// mask at all, which is the one a picture that moves wants: a mask is an offscreen pass, and
/// the first page turns three phones at once.
///
/// **Held at the default text size.** The screen's own text is sized in points, but a real
/// widget drawn inside it follows Dynamic Type, and a picture of a phone at a large size would
/// no longer look like one, or fit its widget's canvas.
///
/// **Width is the caller's.** The picture takes the width it is offered and the height that
/// width implies, so a caller sizes it with a frame and nothing else.
public struct PhoneMockup<Screen: View>: View {

    private let visibleRange: ClosedRange<CGFloat>
    private let screen: Screen

    /// - Parameters:
    ///   - visibleRange: The stretch of the phone's height to show, as shares of it from the
    ///     top. `0...1` is the whole phone, with no fade.
    ///   - screen: The display's content, laid out at `PhoneMockupGeometry.screen`.
    public init(visibleRange: ClosedRange<CGFloat> = 0...1, @ViewBuilder screen: () -> Screen) {
        let lower = min(max(visibleRange.lowerBound, 0), 0.9)
        let upper = min(max(visibleRange.upperBound, lower + 0.1), 1)
        self.visibleRange = lower...upper
        self.screen = screen()
    }

    public var body: some View {
        let size = PhoneMockupGeometry.size
        let share = visibleRange.upperBound - visibleRange.lowerBound
        let picture = Color.clear
            .aspectRatio(size.width / (size.height * share), contentMode: .fit)
            .overlay(alignment: .topLeading) {
                GeometryReader { proxy in
                    let scale = proxy.size.width / size.width
                    PhoneMockupDrawing(screen: screen)
                        .dynamicTypeSize(.large)
                        .scaleEffect(scale, anchor: .topLeading)
                        .offset(y: -visibleRange.lowerBound * size.height * scale)
                }
            }
            .clipped()
        Group {
            if isCropped {
                picture.mask { fade }
            } else {
                picture
            }
        }
        // A picture of a phone: the words beside it say what it shows.
        .accessibilityHidden(true)
    }

    /// Whether the window cuts through the phone at either end. Fixed for the life of the
    /// picture, so the two branches in `body` never swap under it.
    private var isCropped: Bool {
        visibleRange.lowerBound > 0 || visibleRange.upperBound < 1
    }

    /// Fades each edge the window cuts through the phone into what is behind it. An edge of
    /// the phone itself is left alone.
    private var fade: LinearGradient {
        let cutsTop = visibleRange.lowerBound > 0
        let cutsBottom = visibleRange.upperBound < 1
        return LinearGradient(
            stops: [
                .init(color: cutsTop ? .clear : .black, location: 0),
                .init(color: .black, location: cutsTop ? PhoneMockupGeometry.topFadeFraction : 0),
                .init(color: .black, location: cutsBottom ? 1 - PhoneMockupGeometry.bottomFadeFraction : 1),
                .init(color: cutsBottom ? .clear : .black, location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// The phone's measurements, in points at full size.
///
/// **Taken from a 6.7-inch iPhone**: its screen is 430 x 932 pt with 55 pt corners, and its
/// body is about 2.7 mm wider than the display on each side, which at that screen's scale is
/// 16 pt, split here between the black glass around the display and the metal band outside it.
/// The side buttons sit where they do on a 6.7-inch Pro, to within the few points nobody can
/// see at the size a picture draws the phone.
public enum PhoneMockupGeometry {

    /// The display.
    public static let screen = CGSize(width: 430, height: 932)
    public static let screenCornerRadius: CGFloat = 55

    /// The black glass around the display, and the band outside it as seen from the front.
    static let bezel: CGFloat = 11
    static let band: CGFloat = 5

    /// The body: display, bezel and band, with the band's corners concentric with the display's.
    static let body = CGSize(
        width: screen.width + 2 * (bezel + band),
        height: screen.height + 2 * (bezel + band)
    )
    static let bodyCornerRadius: CGFloat = screenCornerRadius + bezel + band

    /// How far the side buttons stand out of the band, and how much of each tucks under it so
    /// its inner end never shows.
    static let buttonDepth: CGFloat = 2.5
    static let buttonWidth: CGFloat = buttonDepth + 4

    /// Everything the drawing covers: the body and the buttons either side of it.
    public static let size = CGSize(width: body.width + 2 * buttonDepth, height: body.height)

    /// The Dynamic Island, and how far below the top of the display it sits.
    static let island = CGSize(width: 126, height: 37)
    static let islandTop: CGFloat = 11

    /// A side button: how far down the body its centre is, and how long it is.
    struct SideButton {
        let centre: CGFloat
        let length: CGFloat
    }

    /// The Action button and the two volume buttons.
    static let leftButtons = [
        SideButton(centre: 190, length: 38),
        SideButton(centre: 283, length: 62),
        SideButton(centre: 362, length: 62),
    ]

    /// The side button.
    static let rightButtons = [
        SideButton(centre: 314, length: 100),
    ]

    /// The share of a cropped picture's height that fades out where it cuts through the phone:
    /// a fifth at the bottom, where a picture of the top of the screen trails off, and half that
    /// at the top, where a picture of the foot of a sheet starts just above the thing it is
    /// about, the widget on Pixfin's sheet, which a longer fade would wash out.
    static let bottomFadeFraction: CGFloat = 0.2
    static let topFadeFraction: CGFloat = 0.1
}

/// The phone itself, at full size: buttons, body, and the display with the Dynamic Island over
/// it.
private struct PhoneMockupDrawing<Screen: View>: View {

    let screen: Screen

    private typealias Geometry = PhoneMockupGeometry

    var body: some View {
        ZStack {
            ForEach(Geometry.leftButtons, id: \.centre) { button in
                sideButton(length: button.length)
                    .position(x: Geometry.buttonWidth / 2, y: button.centre)
            }
            ForEach(Geometry.rightButtons, id: \.centre) { button in
                sideButton(length: button.length)
                    .position(x: Geometry.size.width - Geometry.buttonWidth / 2, y: button.centre)
            }

            phoneBody

            screen
                .frame(width: Geometry.screen.width, height: Geometry.screen.height)
                .clipShape(RoundedRectangle(cornerRadius: Geometry.screenCornerRadius, style: .continuous))
                .overlay(alignment: .top) {
                    dynamicIsland
                        .padding(.top, Geometry.islandTop)
                }
        }
        .frame(width: Geometry.size.width, height: Geometry.size.height)
    }

    /// Black glass inside a band that catches the light: brighter at its top-left, darker
    /// across the middle, with a hairline along its outer edge.
    private var phoneBody: some View {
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
    private func sideButton(length: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 2, style: .continuous)
        return shape
            .fill(.black)
            .overlay { shape.fill(.white.opacity(0.26)) }
            .frame(width: Geometry.buttonWidth, height: length)
    }

    /// The island, with the front camera a lens barely lighter than the black around it.
    private var dynamicIsland: some View {
        Capsule()
            .fill(.black)
            .overlay(alignment: .trailing) {
                Circle()
                    .fill(.white.opacity(0.08))
                    .frame(width: 11, height: 11)
                    .padding(.trailing, 14)
            }
            .frame(width: Geometry.island.width, height: Geometry.island.height)
    }
}
#endif
