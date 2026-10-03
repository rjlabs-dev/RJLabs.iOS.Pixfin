import Models
import SwiftUI
import WatchUI

/// An Apple Watch wearing the real tank glance: the `watch-bezel` artwork with the
/// shipped `TankGlancePage` composited into its display.
///
/// Two surfaces draw it, both beside the home-screen widget and both showing that
/// widget's tank: onboarding's home-screen page, and `GlanceShowcaseView`, the second
/// screen the App Store deck's 06_Glance frame cuts its widget and watch from. It is a
/// view of its own so the second reuses the first's composite rather than a copy of the
/// display geometry, which would drift the first time the artwork changed.
///
/// **The glance is the real one.** `TankGlanceShowcase` wraps the shipped page in a
/// store seeded with the snapshot and nothing else, so the watch cannot show a glance
/// the watch app does not render. Only the tank state is fixture.
///
/// **Drawn at any width.** The glance is pinned to the watch canvas it was authored for
/// and scaled to fill the display, rather than handed the display's size directly:
/// laying a watch page out in a box of any other size keeps its fonts and moves every
/// proportion around them, so it would stop looking like a watch. `glanceScale(forWidth:)`
/// is that scale. Past 1 the glance is resampled up and arrives soft, which is what
/// `unmagnifiedHeight` lets a caller stay under.
///
/// **The glance is forced to Dark**, as a watch face is.
public struct WatchGlanceMockup: View {

    /// Width ÷ height of the whole mock-up, strap included.
    public static let aspectRatio: CGFloat = WatchBezel.aspectRatio

    /// The tallest the mock-up can be drawn before its glance is magnified past the
    /// canvas it was authored at: about 362 pt.
    ///
    /// The display's height is what binds, rather than its width, because the bezel's
    /// display is a little squatter than the 45 mm canvas the glance is laid out for.
    public static var unmagnifiedHeight: CGFloat {
        let width = max(
            TankGlanceShowcase.canvas.width / WatchBezel.displayWidthFraction,
            TankGlanceShowcase.canvas.height * WatchBezel.aspectRatio / WatchBezel.displayHeightFraction
        )
        return width / WatchBezel.aspectRatio
    }

    /// How much the glance is scaled to fill the display of a mock-up `width` points
    /// wide.
    ///
    /// `min` on the two axes keeps it undistorted, so it can never overflow the display.
    /// The clip in the body is there for the display's rounded corners, and for the
    /// ~1 pt of letterbox the axis that didn't win leaves behind.
    public static func glanceScale(forWidth width: CGFloat) -> CGFloat {
        let display = displaySize(forWidth: width)
        return min(
            display.width / TankGlanceShowcase.canvas.width,
            display.height / TankGlanceShowcase.canvas.height
        )
    }

    private static func displaySize(forWidth width: CGFloat) -> CGSize {
        CGSize(
            width: width * WatchBezel.displayWidthFraction,
            height: width / WatchBezel.aspectRatio * WatchBezel.displayHeightFraction
        )
    }

    private let snapshot: WatchTankSnapshot
    private let width: CGFloat
    private let fadesStrap: Bool

    /// - Parameters:
    ///   - snapshot: The tank the glance shows.
    ///   - width: The mock-up's width, strap included. Its height follows from
    ///     `aspectRatio`.
    ///   - fadesStrap: Whether the band fades out at both cropped ends into whatever is
    ///     behind the watch, as it does on a page. Off only where the watch is captured to be
    ///     cut out of the capture by its bezel's outline, which wants the band whole.
    public init(snapshot: WatchTankSnapshot, width: CGFloat, fadesStrap: Bool = true) {
        self.snapshot = snapshot
        self.width = width
        self.fadesStrap = fadesStrap
    }

    public var body: some View {
        let height = width / WatchBezel.aspectRatio
        let display = Self.displaySize(forWidth: width)

        return ZStack {
            if let bezel = WatchBezel.image {
                bezel
                    .resizable()
                    .scaledToFit()
            }

            TankGlanceShowcase(snapshot: snapshot)
                .frame(width: TankGlanceShowcase.canvas.width, height: TankGlanceShowcase.canvas.height)
                .scaleEffect(Self.glanceScale(forWidth: width))
                .frame(width: display.width, height: display.height)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: display.width * WatchBezel.displayCornerRadiusFraction,
                        style: .continuous
                    )
                )
                .environment(\.colorScheme, .dark)
                .offset(
                    x: width * WatchBezel.displayOffsetXFraction,
                    y: height * WatchBezel.displayOffsetYFraction
                )
        }
        .frame(width: width, height: height)
        .mask { strapFade }
    }

    /// Fades the flat crop at each end of the strap into whatever is behind the watch.
    /// Applied to the whole composite rather than the bezel alone because the display
    /// sits at 19.7%…86.5% of the height, far inside both bands.
    ///
    /// Opaque from end to end when the band is kept whole, rather than no mask at all, so
    /// turning the fade off never changes the view's structure.
    private var strapFade: some View {
        let stops: [Gradient.Stop] = fadesStrap
            ? [
                .init(color: .clear, location: 0),
                .init(color: .black, location: WatchBezel.strapFadeFraction),
                .init(color: .black, location: 1 - WatchBezel.strapFadeFraction),
                .init(color: .clear, location: 1),
            ]
            : [
                .init(color: .black, location: 0),
                .init(color: .black, location: 1),
            ]
        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }
}
