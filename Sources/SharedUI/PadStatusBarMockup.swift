#if os(iOS)
import SwiftUI

/// The iPad's status bar, drawn for pictures of an iPad's screen (`PadMockup`): at its left end
/// the time, the day's date and the name of the app on screen, and at its right end the Wi-Fi fan
/// and the battery with its charge written in it. It is laid out on `PadMockupGeometry.screen`
/// from the screen's top-left corner, so it goes in a screen's own `ZStack`, as the phone's does
/// (`StatusBarMockup`).
///
/// **9:41 on the day the picture is drawn.** An iPad's status bar carries the date, and the phone's
/// 9:41 on the day the first iPhone was shown would date every screen in the picture to 2007; so
/// the time is the phone's and the day is the caller's, which on onboarding's first page is today.
///
/// **Written the way the iPad writes them, in the reader's language** (`PadMockupClock`): the time
/// in the locale's own clock with its AM or PM, which an iPad's status bar keeps where a phone's
/// drops it, and the date in SpringBoard's own form for that language.
///
/// **Measured off screenshots of the Simulator's iPad Pro 13-inch (M5)**: the time and the date in
/// 14 pt, the app's name in 14 pt semibold, their figures standing on a line 20.6 pt down from 25.5
/// pt in; the Wi-Fi fan 13.8 pt wide, 6.8 pt from a 26.1 x 13.1 pt battery whose terminal ends
/// 26.8 pt from the screen's right edge. There is no signal: the Simulator's iPad is a Wi-Fi one.
///
/// **The Lock Screen's has no left end** (`lockScreen(ink:)`): its clock and date are under it.
public struct PadStatusBarMockup: View {

    /// The day the left end shows, or `nil` for the Lock Screen, whose left end is empty.
    let date: Date?
    let appName: Text?
    let ink: Color

    /// The reader's locale, calendar and time zone, which the time and the date are written in.
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    /// - Parameters:
    ///   - date: The day the status bar shows.
    ///   - appName: The app on screen, which the iPad names after the date; `nil` for the Home
    ///     Screen, which has none.
    ///   - ink: What it is drawn in: white over wallpaper, `.primary` over an app's screen.
    public init(date: Date, appName: Text? = nil, ink: Color = .white) {
        self.init(day: date, appName: appName, ink: ink)
    }

    /// The Lock Screen's status bar: the Wi-Fi fan and the battery alone.
    ///
    /// - Parameter ink: What it is drawn in: white over the Lock Screen's wallpaper.
    public static func lockScreen(ink: Color = .white) -> PadStatusBarMockup {
        PadStatusBarMockup(day: nil, appName: nil, ink: ink)
    }

    private init(day: Date?, appName: Text?, ink: Color) {
        self.date = day
        self.appName = appName
        self.ink = ink
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            if let date {
                leading(date)
                    .fixedSize()
                    .padding(.leading, Metrics.leadingInset)
                    .frame(height: 2 * Metrics.textCentreY)
            }

            trailing
                .fixedSize()
                .padding(.trailing, Metrics.trailingInset)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .frame(height: 2 * Metrics.iconCentreY)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The time, the date and the app's name, on one baseline.
    private func leading(_ date: Date) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.itemSpacing) {
            Text(verbatim: PadMockupClock.time(in: locale))
            Text(verbatim: PadMockupClock.day(date, locale: locale, calendar: calendar, timeZone: timeZone))
            if let appName {
                appName
                    .fontWeight(.semibold)
            }
        }
        .font(.system(size: Metrics.fontSize))
        .foregroundStyle(ink)
        .lineLimit(1)
    }

    /// The Wi-Fi fan and the battery.
    private var trailing: some View {
        HStack(spacing: Metrics.iconSpacing) {
            Image(systemName: "wifi")
                .font(.system(size: Metrics.wifiGlyphSize, weight: .semibold))
                .foregroundStyle(ink)
            battery
        }
    }

    /// A full battery: a pill in the bar's ink with its charge cut out of it, and the stub of its
    /// terminal a hair beyond it.
    private var battery: some View {
        HStack(spacing: Metrics.batteryCapGap) {
            RoundedRectangle(cornerRadius: Metrics.batteryCornerRadius, style: .continuous)
                .fill(ink)
                .frame(width: Metrics.batteryBody.width, height: Metrics.batteryBody.height)
                .overlay {
                    Text(Metrics.charge, format: .number)
                        .font(.system(size: Metrics.chargeFontSize, weight: .bold))
                        .blendMode(.destinationOut)
                }
                .compositingGroup()
            Capsule()
                .fill(ink.opacity(0.4))
                .frame(width: Metrics.batteryCap.width, height: Metrics.batteryCap.height)
        }
    }

    /// Where everything sits on the 1032 x 1376 pt screen.
    enum Metrics {

        /// The time, the date and the app's name: 14 pt, from 25.5 pt in, their line's middle
        /// 15.3 pt down, which stands their figures on a line 20.6 pt down, as the Simulator's do,
        /// and 11.5 pt apart.
        static let fontSize: CGFloat = 14
        static let leadingInset: CGFloat = 25.5
        static let textCentreY: CGFloat = 15.3
        static let itemSpacing: CGFloat = 11.5

        /// The Wi-Fi fan and the battery: their middles 16 pt down, 6.8 pt apart, the battery's
        /// terminal ending 26.8 pt from the screen's right edge.
        static let iconCentreY: CGFloat = 16
        static let iconSpacing: CGFloat = 6.8
        static let trailingInset: CGFloat = 26.8

        /// The Wi-Fi fan, 13.8 pt wide, and the size of the symbol that draws it that big.
        static let wifiGlyphSize: CGFloat = 13

        /// The battery: a 26.1 x 13.1 pt pill with its charge in 11.5 pt bold figures, and 0.7 pt
        /// beyond it its terminal, 2.1 x 5.5 pt.
        static let batteryBody = CGSize(width: 26.1, height: 13.1)
        static let batteryCornerRadius: CGFloat = 4
        static let chargeFontSize: CGFloat = 11.5
        static let charge = 100
        static let batteryCapGap: CGFloat = 0.7
        static let batteryCap = CGSize(width: 2.1, height: 5.5)
    }
}

/// The time and the date an iPad's status bar shows in a picture: 9:41, as every picture of a phone
/// shows (`PhoneMockupClock`), on the day the caller says.
public enum PadMockupClock {

    /// 9:41 as an iPad's status bar writes it in `locale`: the locale's own clock, "09:41" where it
    /// pads a 24-hour clock's hours and "9:41 AM" where it keeps a 12-hour one. Unlike the phone's
    /// (`PhoneMockupClock.time(in:)`) the day period stays: an iPad's status bar has room for it,
    /// and shows it.
    public static func time(in locale: Locale) -> String {
        let pattern = DateFormatter.dateFormat(fromTemplate: "jmm", options: 0, locale: locale) ?? "H:mm"
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = .gmt
        formatter.dateFormat = pattern
        return formatter.string(from: PhoneMockupClock.date)
    }

    /// `date`'s day as an iPad's status bar writes it in `locale`: "Wed Sep 30", "Wed 30 Sep",
    /// "Mittwoch 30. Sept.", "9月30日(水)".
    ///
    /// **SpringBoard's own rule, read off the iOS 27 runtime** (`SpringBoard.strings`,
    /// `STATUS_BAR_DATE_FORMAT_STRING` and `STATUS_BAR_DATE_FORMAT_SEPARATOR_TO_STRIP`): a template
    /// for each language, written in the reader's locale, less one separator - English's comma,
    /// Japanese and Traditional Chinese's enumeration comma, and Simplified Chinese's space. So
    /// English abbreviates the weekday where German, Spanish, French and Portuguese spell it out,
    /// and Spanish, French and Portuguese spell out the month too. Its first letter is a capital,
    /// as the Simulator writes the French "Mercredi", which the locale's own sentence-start
    /// capitalisation gives.
    public static func day(_ date: Date, locale: Locale, calendar: Calendar, timeZone: TimeZone) -> String {
        let style = DayStyle(locale: locale)
        let pattern = DateFormatter.dateFormat(fromTemplate: style.template, options: 0, locale: locale)
            ?? style.template
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = timeZone
        formatter.formattingContext = .beginningOfSentence
        formatter.dateFormat = pattern
        let written = formatter.string(from: date)
        guard !style.separator.isEmpty else { return written }
        return written.replacingOccurrences(of: style.separator, with: "")
    }

    /// SpringBoard's date template for a language, and the separator it takes out of what the
    /// template writes. Every other language takes English's, as SpringBoard's own table falls back
    /// to it; Italian's `dMMMEEE` is English's fields in another order, which a template ignores.
    struct DayStyle: Equatable {
        let template: String
        let separator: String

        init(locale: Locale) {
            switch locale.language.languageCode?.identifier ?? "" {
            case "de":
                template = "EEEEMMMd"
                separator = ","
            case "es":
                template = "EEEEMMMMd"
                separator = ","
            case "fr", "pt":
                template = "EEEEdMMMM"
                separator = ","
            case "ja":
                template = "EEEMMMd"
                separator = "、"
            case "zh":
                template = "EEEMMMd"
                separator = Self.isTraditionalChinese(locale) ? "、" : " "
            default:
                template = "EEEMMMd"
                separator = ","
            }
        }

        /// Traditional Chinese: written in the Hant script, or with no script named, in Taiwan,
        /// Hong Kong or Macau, where SpringBoard's table has its own entries.
        private static func isTraditionalChinese(_ locale: Locale) -> Bool {
            if let script = locale.language.script?.identifier {
                return script == "Hant"
            }
            return ["TW", "HK", "MO"].contains(locale.region?.identifier ?? "")
        }
    }
}
#endif
