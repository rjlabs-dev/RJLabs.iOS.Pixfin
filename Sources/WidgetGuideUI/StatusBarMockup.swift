import SwiftUI

/// The status bar, in white, drawn for the how-to's pictures of the Lock Screen and the Home
/// Screen: at its left end the time, or on the Lock Screen the carrier's name, and at its right
/// end the signal, the Wi-Fi fan and the battery. It is laid out on `PhoneMockupGeometry.screen`
/// from the screen's top-left corner, so it goes in a screen's own `ZStack`.
///
/// **One status bar for every picture that shows one**, so the Lock Screen and the Home Screen
/// read as the same phone.
///
/// **The time is the Lock Screen clock's 9:41**, written the way the reader's clock writes it
/// (`LockScreenMockup.Metrics.time(in:)`), in 19 pt semibold, which is how iOS 27 sets it: its
/// figures measure 14 pt tall off a recording, where SF Pro's reach that at 19 pt.
///
/// **The carrier's name is a bar**, as other apps' names are on the Home Screen, so no network's
/// name ships in Pixfin. The signal bars and the battery are drawn from their measurements; the
/// Wi-Fi fan is the system's own symbol.
struct StatusBarMockup: View {

    /// What sits at the status bar's left end.
    enum Leading {
        /// The time, as on every screen but the Lock Screen.
        case time
        /// The carrier's name, as on the Lock Screen, whose clock is below it.
        case carrier
    }

    let leading: Leading

    /// The reader's locale, whose clock the time is written in.
    @Environment(\.locale) private var locale

    var body: some View {
        ZStack(alignment: .topLeading) {
            switch leading {
            case .time:
                Text(verbatim: LockScreenMockup.Metrics.time(in: locale))
                    .font(.system(size: Metrics.timeFontSize, weight: .semibold))
                    .foregroundStyle(.white)
                    .fixedSize()
                    .position(Metrics.timeCentre)
            case .carrier:
                Capsule()
                    .fill(.white.opacity(0.75))
                    .frame(width: Metrics.carrierBar.width, height: Metrics.carrierBar.height)
                    .position(x: Metrics.carrierBar.midX, y: Metrics.carrierBar.midY)
            }

            signalBars
                .position(x: Metrics.signalBars.midX, y: Metrics.signalBars.midY)

            Image(systemName: "wifi")
                .font(.system(size: Metrics.wifiGlyphSize, weight: .semibold))
                .foregroundStyle(.white)
                .position(Metrics.wifiCentre)

            battery
                .position(Metrics.batteryCentre)
        }
    }

    /// Four bars rising to the right, all lit.
    private var signalBars: some View {
        HStack(alignment: .bottom, spacing: Metrics.signalBarGap) {
            ForEach(Metrics.signalBarHeights, id: \.self) { height in
                RoundedRectangle(cornerRadius: Metrics.signalBarCornerRadius, style: .continuous)
                    .fill(.white)
                    .frame(width: Metrics.signalBarWidth, height: height)
            }
        }
        .frame(width: Metrics.signalBars.width, height: Metrics.signalBars.height, alignment: .bottom)
    }

    /// A full battery: a white pill, and the stub of its terminal a hair beyond it.
    private var battery: some View {
        HStack(spacing: Metrics.batteryCapGap) {
            RoundedRectangle(cornerRadius: Metrics.batteryCornerRadius, style: .continuous)
                .fill(.white)
                .frame(width: Metrics.batteryBody.width, height: Metrics.batteryBody.height)
            Capsule()
                .fill(.white.opacity(0.4))
                .frame(width: Metrics.batteryCap.width, height: Metrics.batteryCap.height)
        }
    }

    /// Where everything sits on the 430 x 932 pt screen.
    enum Metrics {

        /// The time: 19 pt semibold, centred 67.2 pt in and 29 pt down, where the recording's
        /// figures are.
        static let timeFontSize: CGFloat = 19
        static let timeCentre = CGPoint(x: 67.2, y: 29)

        /// The carrier's name: 12.7 pt capitals from 40 pt in, centred 29.7 pt down, drawn as a
        /// bar as long as a short name, and a little fainter than white, as the Home Screen's
        /// bars for names are, so it reads as words rather than a button.
        static let carrierBar = CGRect(x: 40, y: 25.7, width: 60, height: 8)

        /// The signal: four bars 3.7 pt wide at a 6 pt pitch, 7, 9.3, 12.3 and 15 pt tall, standing
        /// on a line 37 pt down from 302.7 pt in.
        static let signalBars = CGRect(x: 302.7, y: 22, width: 21.7, height: 15)
        static let signalBarWidth: CGFloat = 3.7
        static let signalBarGap: CGFloat = 2.3
        static let signalBarHeights: [CGFloat] = [7, 9.3, 12.3, 15]
        static let signalBarCornerRadius: CGFloat = 1.2

        /// The Wi-Fi fan, 20 x 15 pt, and the size of the symbol that draws it that big.
        static let wifiCentre = CGPoint(x: 343.5, y: 29.2)
        static let wifiGlyphSize: CGFloat = 19

        /// The battery: a 29.3 x 15.4 pt pill from 361.7 pt in, and 1.7 pt beyond it its
        /// terminal, 1.6 x 4.7 pt.
        static let batteryBody = CGSize(width: 29.3, height: 15.4)
        static let batteryCornerRadius: CGFloat = 5
        static let batteryCapGap: CGFloat = 1.7
        static let batteryCap = CGSize(width: 1.6, height: 4.7)
        static let batteryCentre = CGPoint(x: 361.7 + (29.3 + 1.7 + 1.6) / 2, y: 29)
    }
}
