#if os(iOS)
import SwiftUI

/// A device's drawing laid out at full size, scaled to the width it is offered and cut to a window
/// of its height: what `PhoneMockup` and `PadMockup` both draw.
///
/// **Laid out at full size, then scaled down.** The drawing is built on `size`, the device's own
/// measurements, and scaled to the width offered, which only ever shrinks it: scaling down stays
/// sharp, where `WatchGlanceMockup` records that scaling up goes soft.
///
/// **Cropped to a window.** `visibleRange` keeps that stretch of the drawing's height, as shares
/// of it from the top, and fades each edge it cuts through into whatever is behind, the top over
/// `topFadeFraction` of the picture's height and the foot over `bottomFadeFraction`. A whole device
/// is drawn with no mask at all, which is the one a picture that moves wants: a mask is an
/// offscreen pass, and onboarding's first page turns three devices at once.
///
/// **Held at the default text size.** The screen's own text is sized in points, but a real widget
/// drawn inside it follows Dynamic Type, and a picture of a device at a large size would no longer
/// look like one, or fit its widget's canvas.
///
/// **Width is the caller's.** The picture takes the width it is offered and the height that width
/// implies, so a caller sizes it with a frame and nothing else.
struct MockupWindow<Drawing: View>: View {

    /// The drawing's full size, in points.
    let size: CGSize

    /// The stretch of the drawing's height to show, as shares of it from the top, clamped by
    /// `MockupWindowRange.clamped(_:)`.
    let visibleRange: ClosedRange<CGFloat>

    /// The shares of the picture's height that fade out where the window cuts through the
    /// drawing, at the top and at the foot.
    let topFadeFraction: CGFloat
    let bottomFadeFraction: CGFloat

    let drawing: Drawing

    var body: some View {
        let share = visibleRange.upperBound - visibleRange.lowerBound
        let picture = Color.clear
            .aspectRatio(size.width / (size.height * share), contentMode: .fit)
            .overlay(alignment: .topLeading) {
                GeometryReader { proxy in
                    let scale = proxy.size.width / size.width
                    drawing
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
        // A picture of a device: the words beside it say what it shows.
        .accessibilityHidden(true)
    }

    /// Whether the window cuts through the drawing at either end. Fixed for the life of the
    /// picture, so the two branches in `body` never swap under it.
    private var isCropped: Bool {
        visibleRange.lowerBound > 0 || visibleRange.upperBound < 1
    }

    /// Fades each edge the window cuts through the drawing into what is behind it. An edge of the
    /// device itself is left alone.
    private var fade: LinearGradient {
        let cutsTop = visibleRange.lowerBound > 0
        let cutsBottom = visibleRange.upperBound < 1
        return LinearGradient(
            stops: [
                .init(color: cutsTop ? .clear : .black, location: 0),
                .init(color: .black, location: cutsTop ? topFadeFraction : 0),
                .init(color: .black, location: cutsBottom ? 1 - bottomFadeFraction : 1),
                .init(color: cutsBottom ? .clear : .black, location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// The windows a device's picture can be cut to.
public enum MockupWindowRange {

    /// `range` kept inside the drawing and at least a tenth of it: from 0 to 0.9 at the top, and
    /// a tenth or more below that at the foot, up to 1.
    public static func clamped(_ range: ClosedRange<CGFloat>) -> ClosedRange<CGFloat> {
        let lower = min(max(range.lowerBound, 0), 0.9)
        let upper = min(max(range.upperBound, lower + 0.1), 1)
        return lower...upper
    }
}
#endif
