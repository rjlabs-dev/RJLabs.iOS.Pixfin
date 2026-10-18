#if os(iOS)
import SwiftUI

/// The status bar, drawn for pictures of an iPhone Duo's screen (`DuoMockup`): not a bar across the
/// top, as a phone's is, but a cluster in the top-right corner, the time beside a ring round the
/// Wi-Fi fan with the signal as four dots under it. Folded, the cluster stands under the front
/// camera, the time over the ring; open, the two sit side by side. It is laid out on
/// `DuoMockupGeometry.screen(posture)` from the screen's top-left corner, so it goes in a screen's
/// own `ZStack`.
///
/// **Measured off the Simulator's iPhone Duo (Xcode 27.1)**, open off its own screen captures and
/// folded off a picture of its outer screen at 1.40 px a point: the time's figures 11 pt tall,
/// which SF Pro's reach at 16 pt semibold, and the ring 41.6 pt across, open along the bottom.
///
/// **The time is every picture's 9:41** (`PhoneMockupClock`), written the way the reader's clock
/// writes it.
public struct DuoStatusBarMockup: View {

    let posture: DuoPosture
    let ink: Color
    let showsTime: Bool

    @Environment(\.locale) private var locale

    /// - Parameters:
    ///   - posture: Which screen it is drawn on.
    ///   - ink: What it is drawn in: `.primary` over a Pixfin screen, as iOS sets it dark over a
    ///     light ground in Light mode and white in Dark.
    ///   - showsTime: Whether the time is drawn beside the ring. The Lock Screen leaves it out, since
    ///     its own clock tells the time, and keeps the ring where it is.
    public init(posture: DuoPosture, ink: Color = .white, showsTime: Bool = true) {
        self.posture = posture
        self.ink = ink
        self.showsTime = showsTime
    }

    public var body: some View {
        let layout = Metrics.layout(posture)
        ZStack(alignment: .topLeading) {
            if showsTime {
                Text(verbatim: PhoneMockupClock.time(in: locale))
                    .font(.system(size: Metrics.timeFontSize, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(ink)
                    .fixedSize()
                    .position(layout.timeCentre)
            }

            ring
                .position(layout.ringCentre)
        }
    }

    /// The ring round the Wi-Fi fan, open along the bottom, and the signal's four dots carrying the
    /// circle on through the gap.
    private var ring: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: Metrics.ringShare)
                .stroke(ink, style: StrokeStyle(lineWidth: Metrics.ringLineWidth, lineCap: .round))
                // The trim starts at the right; turned so its gap is centred at the bottom.
                .rotationEffect(.degrees(90 + 360 * (1 - Metrics.ringShare) / 2))
                .frame(width: 2 * Metrics.ringRadius, height: 2 * Metrics.ringRadius)
            Image(systemName: "wifi")
                .font(.system(size: Metrics.wifiGlyphSize, weight: .semibold))
                .foregroundStyle(ink)
                .offset(y: Metrics.wifiOffsetY)
            ForEach(Metrics.dotAngles, id: \.self) { degrees in
                let angle = degrees * .pi / 180
                Circle()
                    .fill(ink.opacity(0.3))
                    .frame(width: Metrics.dotDiameter, height: Metrics.dotDiameter)
                    .offset(x: Metrics.ringRadius * cos(angle), y: Metrics.ringRadius * sin(angle))
            }
        }
        .frame(width: 2 * Metrics.ringRadius + Metrics.ringLineWidth, height: 2 * Metrics.ringRadius + Metrics.ringLineWidth)
    }

    enum Metrics {

        /// Where the time and the ring are centred on each screen.
        struct Layout {
            let timeCentre: CGPoint
            let ringCentre: CGPoint
        }

        /// Open, side by side in the top-right corner, the ring's right edge 26.7 pt in from the
        /// screen's; folded, stacked under the camera, which is centred 418 pt in.
        static func layout(_ posture: DuoPosture) -> Layout {
            switch posture {
            case .open:
                Layout(timeCentre: CGPoint(x: 569.7, y: 47.8), ringCentre: CGPoint(x: 621.5, y: 48.8))
            case .folded:
                Layout(timeCentre: CGPoint(x: 421.5, y: 91.9), ringCentre: CGPoint(x: 418.3, y: 129.7))
            }
        }

        static let timeFontSize: CGFloat = 16

        /// The ring: 19 pt to the middle of a 3.5 pt stroke, a circle with a gap of 98 degrees at
        /// the bottom, which the signal's dots fill.
        static let ringRadius: CGFloat = 19
        static let ringLineWidth: CGFloat = 3.5
        static let ringShare: CGFloat = 1 - 98.0 / 360

        /// The Wi-Fi fan, a little above the ring's middle.
        static let wifiGlyphSize: CGFloat = 16
        static let wifiOffsetY: CGFloat = -1.5

        /// The signal: four 4 pt dots on the ring's own circle, 20 degrees (6.6 pt) apart and
        /// centred on the bottom of it, so the ring reads as a whole circle whose foot is dotted.
        /// Angles clockwise from the right, as SwiftUI turns.
        static let dotDiameter: CGFloat = 4
        static let dotAngles: [CGFloat] = [60, 80, 100, 120]
    }
}
#endif
