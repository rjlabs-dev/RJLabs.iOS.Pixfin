import SharedUI
import SwiftUI
import UIKit

/// The Watch app on the iPhone, at one moment of installing Pixfin's watch app, drawn for the
/// widget how-to's watch steps. It is laid out at `PhoneMockupGeometry.screen` and goes inside a
/// `PhoneMockup`.
///
/// **Measured off a recording of iOS 27** on a 430 x 932 pt iPhone, opening the Watch app,
/// scrolling My Watch to its foot, tapping Apps and scrolling that list to its foot, so its
/// proportions are the real app's: cards of 52 pt rows 20 pt in from the sides, their corners
/// round enough to make a card of one row a capsule, round icons, and the tab bar floating over
/// the foot of the screen. `Metrics` holds the numbers.
///
/// **Only the foot is drawn**, since that is where each step leaves the screen: My Watch's last
/// cards, with Apps alone in the last of them, and the Apps list's last installed apps, then
/// Available Apps, both over the tab bar. The status bar, the navigation bar and the cards at the
/// top of each screen are not drawn: the steps' pictures are cut off well below them.
///
/// **In the reader's appearance**, as the system's own screens are: system backgrounds and
/// label colours, and the Watch app's orange, which marks My Watch on the tab bar and the
/// Install buttons.
///
/// **Other rows are stand-ins**, as on the Home Screen: a tinted disc with a symbol for the icon
/// and a bar for the name, so no other company's icon or name ships in Pixfin. The rows the
/// steps are about are the real ones: Apps, under the dots the Watch app draws for it, and
/// Pixfin under Available Apps, its icon round as a watch draws it, beside its Install button.
///
/// **The words are the Watch app's own**, in each language, taken from the app itself in the
/// iOS 27 runtime: My Watch, Face Gallery and Discover on the tab bar, Apps, Available Apps and
/// Install, which the app writes in capitals. Italian's My Watch is "Apple Watch", as it is in
/// the Italian app.
struct WatchAppMockup: View {

    /// Which moment of installing Pixfin's watch app the picture shows.
    enum Moment {
        /// My Watch scrolled to its foot, a finger on Apps: the watch's step 2.
        case myWatch
        /// The list Apps opens, scrolled to its foot, a finger on Install beside Pixfin under
        /// Available Apps: the watch's step 3.
        case availableApps

        /// Where the finger is.
        var touchPoint: CGPoint {
            switch self {
            case .myWatch:       Metrics.appsRowPoint
            case .availableApps: Metrics.installPoint
            }
        }
    }

    let moment: Moment

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(uiColor: .systemGroupedBackground)

            switch moment {
            case .myWatch:
                myWatch
            case .availableApps:
                appsList
            }

            tabBar

            Capsule()
                .fill(.primary)
                .frame(width: Metrics.homeIndicator.width, height: Metrics.homeIndicator.height)
                .position(x: Metrics.homeIndicator.midX, y: Metrics.homeIndicator.midY)

            TouchMark()
                .position(moment.touchPoint)
        }
        .frame(width: Metrics.screen.width, height: Metrics.screen.height)
    }

    // MARK: - My Watch

    /// My Watch at its foot: the last of the watch's settings, its passcode, emergency call and
    /// privacy, Wallet, and Apps alone in the last card.
    private var myWatch: some View {
        let tops = Metrics.myWatchCardTops
        return ZStack(alignment: .topLeading) {
            ForEach(Metrics.settingCards.indices, id: \.self) { index in
                let settings = Metrics.settingCards[index]
                card(top: tops[index], height: CGFloat(settings.count) * Metrics.settingRowHeight) {
                    ForEach(settings.indices, id: \.self) { row in
                        settingRow(separated: row < settings.count - 1) {
                            standInDisc(symbol: settings[row].symbol, tint: settings[row].tint)
                        } name: {
                            nameBar(width: settings[row].nameWidth)
                        }
                    }
                }
            }

            card(top: Metrics.appsCardTop, height: Metrics.settingRowHeight) {
                settingRow(separated: false) {
                    appsIcon
                } name: {
                    Text("WidgetGuide.Picture.Watch.Apps", bundle: .module)
                        .font(.system(size: Metrics.nameFontSize))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        }
    }

    /// A row of My Watch: the setting's disc, its name, and the chevron that says it opens a
    /// screen of its own, over the hairline that parts it from the next row.
    private func settingRow(
        separated: Bool,
        @ViewBuilder icon: () -> some View,
        @ViewBuilder name: () -> some View
    ) -> some View {
        ZStack(alignment: .leading) {
            icon()
                .frame(width: Metrics.iconSize, height: Metrics.iconSize)
                .position(x: Metrics.settingIconCentreX, y: Metrics.settingRowHeight / 2)
            name()
                .padding(.leading, Metrics.settingNameLeading)
            chevron
                .position(x: Metrics.settingChevronCentreX, y: Metrics.settingRowHeight / 2)
        }
        .frame(width: Metrics.cardWidth, height: Metrics.settingRowHeight)
        .overlay(alignment: .bottomTrailing) {
            if separated {
                separator(leading: Metrics.settingSeparatorLeading)
            }
        }
    }

    /// The Watch app's own icon for Apps: seven coloured dots in a honeycomb on a black disc,
    /// as a watch lays out its apps, with a faint rim that keeps the disc apart from a dark card.
    private var appsIcon: some View {
        ZStack {
            Circle()
                .fill(.black)
            Circle()
                .strokeBorder(.white.opacity(0.25), lineWidth: 0.5)
            ForEach(Metrics.appsIconDots.indices, id: \.self) { index in
                let dot = Metrics.appsIconDots[index]
                Circle()
                    .fill(dot.color)
                    .frame(width: Metrics.appsIconDotDiameter, height: Metrics.appsIconDotDiameter)
                    .offset(x: dot.x * Metrics.appsIconDotPitch, y: dot.y * Metrics.appsIconDotPitch)
            }
        }
    }

    // MARK: - The Apps list

    /// The list Apps opens, at its foot: the last of the apps installed on the watch, then
    /// Available Apps, with Pixfin last and every app beside its Install button.
    private var appsList: some View {
        let installedHeight = CGFloat(Metrics.installedApps.count) * Metrics.installedRowHeight
        let availableHeight = CGFloat(Metrics.availableApps.count) * Metrics.availableRowHeight
        return ZStack(alignment: .topLeading) {
            card(top: Metrics.installedCardBottom - installedHeight, height: installedHeight) {
                ForEach(Metrics.installedApps.indices, id: \.self) { index in
                    appRow(
                        Metrics.installedApps[index],
                        height: Metrics.installedRowHeight,
                        separated: index < Metrics.installedApps.count - 1
                    ) {
                        chevron
                            .position(x: Metrics.appChevronCentreX, y: Metrics.installedRowHeight / 2)
                    }
                }
            }

            Text("WidgetGuide.Picture.Watch.AvailableApps", bundle: .module)
                .font(.system(size: Metrics.nameFontSize))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
                .onBaseline(x: Metrics.availableHeadingLeading, y: Metrics.availableHeadingBaseline)

            card(top: Metrics.availableCardTop, height: availableHeight) {
                ForEach(Metrics.availableApps.indices, id: \.self) { index in
                    appRow(
                        Metrics.availableApps[index],
                        height: Metrics.availableRowHeight,
                        separated: index < Metrics.availableApps.count - 1
                    ) {
                        installButton
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .padding(.trailing, Metrics.cardWidth - Metrics.installTrailing)
                    }
                }
            }
        }
    }

    /// A row of the Apps list: the app's round icon, Pixfin's name or a bar where another app's
    /// would be, `accessory` at its trailing end, and the hairline under it.
    private func appRow(
        _ app: Metrics.AppRow,
        height: CGFloat,
        separated: Bool,
        @ViewBuilder accessory: () -> some View
    ) -> some View {
        ZStack(alignment: .leading) {
            appIcon(app.icon)
                .frame(width: Metrics.iconSize, height: Metrics.iconSize)
                .position(x: Metrics.appIconCentreX, y: height / 2)

            Group {
                if app.isPixfin {
                    Text(verbatim: "Pixfin")
                        .font(.system(size: Metrics.nameFontSize))
                        .foregroundStyle(.primary)
                        .fixedSize()
                } else {
                    nameBar(width: app.nameWidth)
                }
            }
            .padding(.leading, Metrics.appNameLeading)

            accessory()
        }
        .frame(width: Metrics.cardWidth, height: height)
        .overlay(alignment: .bottomTrailing) {
            if separated {
                separator(leading: Metrics.appSeparatorLeading)
            }
        }
    }

    /// An app's icon as the Watch app shows it, round: Pixfin's own, or a stand-in disc.
    @ViewBuilder
    private func appIcon(_ icon: HomeScreenMockup.Icon) -> some View {
        if let tile = icon.tile {
            standInDisc(symbol: tile.symbol, tint: tile.tint)
        } else {
            Image.pixfinAppIcon
                .resizable()
                .interpolation(.high)
                .clipShape(Circle())
        }
    }

    /// Install: the Watch app's word for it in its orange, in a thin orange outline, as wide as
    /// the word needs and its right edge where English's is.
    private var installButton: some View {
        Text("WidgetGuide.Picture.Watch.Install", bundle: .module)
            .font(.system(size: Metrics.installFontSize))
            .foregroundStyle(.orange)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Metrics.installPadding)
            .frame(height: Metrics.installHeight)
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.installCornerRadius, style: .continuous)
                    .strokeBorder(.orange, lineWidth: 1)
            }
    }

    // MARK: - Shared pieces

    /// A card of rows from `top` down, `height` tall: the system's grouped cell colour, with
    /// corners round enough to make a card of one row a capsule.
    private func card(top: CGFloat, height: CGFloat, @ViewBuilder rows: () -> some View) -> some View {
        VStack(spacing: 0) {
            rows()
        }
        .frame(width: Metrics.cardWidth, height: height, alignment: .top)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: Metrics.cardCornerRadius, style: .continuous)
        )
        .position(x: Metrics.screen.width / 2, y: top + height / 2)
    }

    /// A stand-in's icon: its symbol in white on a disc of its colour.
    private func standInDisc(symbol: String, tint: HomeScreenMockup.Tint) -> some View {
        Circle()
            .fill(tint.color.gradient)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: Metrics.standInGlyphSize, weight: .semibold))
                    .foregroundStyle(.white)
            }
    }

    /// A bar where a name would be, as long as the name, as the Home Screen's are.
    private func nameBar(width: CGFloat) -> some View {
        Capsule()
            .fill(Color(uiColor: .secondaryLabel))
            .frame(width: width, height: Metrics.nameBarHeight)
    }

    /// The chevron at the end of a row that opens a screen of its own.
    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: Metrics.chevronSize, weight: .semibold))
            .foregroundStyle(Color(uiColor: .tertiaryLabel))
    }

    /// The hairline under a row, from `leading` into the card to 20 pt short of its edge.
    private func separator(leading: CGFloat) -> some View {
        Rectangle()
            .fill(Color(uiColor: .separator))
            .frame(width: Metrics.cardWidth - Metrics.separatorTrailingInset - leading, height: 1.0 / 3.0)
            .padding(.trailing, Metrics.separatorTrailingInset)
    }

    // MARK: - The tab bar

    /// The tab bar floating over the foot of the screen: a capsule of glass with My Watch, Face
    /// Gallery and Discover, My Watch picked out in the Watch app's orange on a pill of its own,
    /// since both steps happen on that tab.
    ///
    /// **Drawn plainly, as `MockGlass` is**: a fill and a rim for the glass, which does not
    /// render offscreen. The fill follows the appearance, as the glass does over the list's
    /// black or its pale grey: grey over black, white over grey, and the pill darker than the
    /// capsule in both.
    private var tabBar: some View {
        ZStack(alignment: .topLeading) {
            TabBarGlass()
                .frame(width: Metrics.tabBar.width, height: Metrics.tabBar.height)
                .position(x: Metrics.tabBar.midX, y: Metrics.tabBar.midY)

            ForEach(TabItem.allCases, id: \.self) { tab in
                let tint: Color = tab == .myWatch ? .orange : .primary
                Image(systemName: tab.symbol)
                    .font(.system(size: Metrics.tabIconSize))
                    .foregroundStyle(tint)
                    .position(x: tab.centreX, y: Metrics.tabIconCentreY)
                Text(tab.titleKey, bundle: .module)
                    .font(.system(size: Metrics.tabLabelFontSize, weight: .medium))
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: Metrics.tabLabelWidth)
                    .position(x: tab.centreX, y: Metrics.tabLabelCentreY)
            }
        }
    }

    /// The Watch app's three tabs, in its order.
    enum TabItem: CaseIterable {
        case myWatch, faceGallery, discover

        /// The tab's glyph, the public symbol nearest the app's own: a watch from the side for
        /// My Watch, a watch face for Face Gallery and a compass for Discover.
        var symbol: String {
            switch self {
            case .myWatch:     "applewatch.side.right"
            case .faceGallery: "applewatch.watchface"
            case .discover:    "safari.fill"
            }
        }

        /// The tab's name as the Watch app shows it in the reader's language.
        var titleKey: LocalizedStringKey {
            switch self {
            case .myWatch:     "WidgetGuide.Picture.Watch.MyWatch"
            case .faceGallery: "WidgetGuide.Picture.Watch.FaceGallery"
            case .discover:    "WidgetGuide.Picture.Watch.Discover"
            }
        }

        /// How far in the tab's centre is: 93 pt apart, the first 54.3 pt into the capsule.
        var centreX: CGFloat {
            let index = CGFloat(TabItem.allCases.firstIndex(of: self) ?? 0)
            return Metrics.tabBar.minX + Metrics.firstTabInset + index * Metrics.tabPitch
        }
    }

    // MARK: - Metrics

    /// Where everything sits on the 430 x 932 pt screen, measured off the recording.
    enum Metrics {

        static let screen = PhoneMockupGeometry.screen

        /// The cards: 390 pt across, 20 pt in from each side, with 26 pt corners, and 35 pt apart
        /// where no heading comes between them.
        static let cardWidth: CGFloat = 390
        static let cardCornerRadius: CGFloat = 26
        static let cardGap: CGFloat = 35

        /// Every row's icon is a 29 pt disc, and its name 17 pt, or a 9 pt bar where a name
        /// would be. A stand-in's glyph is 13 pt on its disc.
        static let iconSize: CGFloat = 29
        static let nameFontSize: CGFloat = 17
        static let nameBarHeight: CGFloat = 9
        static let standInGlyphSize: CGFloat = 13

        /// A row's chevron, 14 pt semibold, and the hairline under a row, which stops 20 pt short
        /// of the card's edge.
        static let chevronSize: CGFloat = 14
        static let separatorTrailingInset: CGFloat = 20

        /// My Watch's rows: 52 pt tall, the disc centred 32.2 pt into the card, the name from
        /// 60.7 pt, the chevron centred 364.2 pt, and the hairline from 60 pt, where the name is.
        static let settingRowHeight: CGFloat = 52
        static let settingIconCentreX: CGFloat = 32.2
        static let settingNameLeading: CGFloat = 60.7
        static let settingChevronCentreX: CGFloat = 364.2
        static let settingSeparatorLeading: CGFloat = 60

        /// A setting of the watch's standing in for the real one: its symbol on a disc of its
        /// colour, and a bar as long as its name.
        struct Setting {
            let symbol: String
            let tint: HomeScreenMockup.Tint
            let nameWidth: CGFloat
        }

        /// My Watch's cards above Apps, top to bottom, as iOS 27 has them: the last of the
        /// watch's settings, from General to Sounds & Haptics, then its passcode, emergency call
        /// and privacy, then Wallet alone.
        static let settingCards: [[Setting]] = [
            [
                Setting(symbol: "gearshape.fill", tint: .gray, nameWidth: 62),
                Setting(symbol: "antenna.radiowaves.left.and.right", tint: .green, nameWidth: 112),
                Setting(symbol: "sun.max.fill", tint: .blue, nameWidth: 158),
                Setting(symbol: "hand.point.up.fill", tint: .blue, nameWidth: 72),
                Setting(symbol: "accessibility", tint: .blue, nameWidth: 94),
                Setting(symbol: "waveform", tint: .purple, nameWidth: 28),
                Setting(symbol: "speaker.wave.2.fill", tint: .pink, nameWidth: 124),
            ],
            [
                Setting(symbol: "lock.fill", tint: .red, nameWidth: 72),
                Setting(symbol: "sos", tint: .red, nameWidth: 122),
                Setting(symbol: "hand.raised.fill", tint: .blue, nameWidth: 56),
            ],
            [
                Setting(symbol: "wallet.pass.fill", tint: .orange, nameWidth: 142),
            ],
        ]

        /// Apps' card, My Watch's last, from 774.3 pt down.
        static let appsCardTop: CGFloat = 774.3

        /// The top of each of the settings' cards, laid from Apps' card up, each 35 pt clear of
        /// the one below it.
        static var myWatchCardTops: [CGFloat] {
            var tops: [CGFloat] = []
            var nextTop = appsCardTop
            for settings in settingCards.reversed() {
                nextTop -= cardGap + CGFloat(settings.count) * settingRowHeight
                tops.insert(nextTop, at: 0)
            }
            return tops
        }

        /// Apps' dots: seven in a honeycomb, 5.2 pt across at a 6.4 pt pitch, as offsets from
        /// the disc's centre in pitches, each in its colour.
        struct Dot {
            let x: CGFloat
            let y: CGFloat
            let color: Color
        }

        static let appsIconDotDiameter: CGFloat = 5.2
        static let appsIconDotPitch: CGFloat = 6.4
        static let appsIconDots: [Dot] = [
            Dot(x: -0.5, y: -0.866, color: .pink),
            Dot(x: 0.5, y: -0.866, color: .green),
            Dot(x: -1, y: 0, color: .orange),
            Dot(x: 0, y: 0, color: .white),
            Dot(x: 1, y: 0, color: .orange),
            Dot(x: -0.5, y: 0.866, color: .green),
            Dot(x: 0.5, y: 0.866, color: .blue),
        ]

        /// Where the finger taps in step 2: Apps' row, well to the right of its word, so the word
        /// stays in sight in every language, and above the tab bar's icons.
        static let appsRowPoint = CGPoint(x: 250, y: appsCardTop + settingRowHeight / 2)

        /// The Apps list's rows: the disc centred 34.5 pt into the card, the name from 79.3 pt,
        /// the chevron centred 365.8 pt, and the hairline from 64.2 pt.
        static let appIconCentreX: CGFloat = 34.5
        static let appNameLeading: CGFloat = 79.3
        static let appChevronCentreX: CGFloat = 365.8
        static let appSeparatorLeading: CGFloat = 64.2

        /// An app in the list, with the width of the bar standing in for its name.
        struct AppRow {
            let icon: HomeScreenMockup.Icon
            var nameWidth: CGFloat = 0

            var isPixfin: Bool {
                if case .pixfin = icon { true } else { false }
            }
        }

        /// The apps installed on the watch: rows of 53 pt, their card ending 548.3 pt down, and
        /// enough of them that it starts above the screen, as a list scrolled to its foot does.
        static let installedRowHeight: CGFloat = 53
        static let installedCardBottom: CGFloat = 548.3
        static let installedApps: [AppRow] = [
            AppRow(icon: .tile(symbol: "cloud.sun.fill", tint: .cyan), nameWidth: 58),
            AppRow(icon: .tile(symbol: "bolt.fill", tint: .green), nameWidth: 66),
            AppRow(icon: .tile(symbol: "map.fill", tint: .blue), nameWidth: 72),
            AppRow(icon: .tile(symbol: "music.note", tint: .pink), nameWidth: 52),
            AppRow(icon: .tile(symbol: "figure.walk", tint: .orange), nameWidth: 88),
            AppRow(icon: .tile(symbol: "clock.fill", tint: .indigo), nameWidth: 44),
            AppRow(icon: .tile(symbol: "book.fill", tint: .teal), nameWidth: 62),
            AppRow(icon: .tile(symbol: "leaf.fill", tint: .green), nameWidth: 76),
            AppRow(icon: .tile(symbol: "flame.fill", tint: .orange), nameWidth: 110),
            AppRow(icon: .tile(symbol: "newspaper.fill", tint: .gray), nameWidth: 80),
            AppRow(icon: .tile(symbol: "globe", tint: .blue), nameWidth: 46),
        ]

        /// Available Apps: its heading in 17 pt from 40 pt in, on a baseline 593.1 pt down, then
        /// its card from 603.7 pt down, rows of 52 pt, with Pixfin last, as the list's
        /// alphabetical order puts it after the three before it.
        static let availableHeadingLeading: CGFloat = 40
        static let availableHeadingBaseline: CGFloat = 593.1
        static let availableCardTop: CGFloat = 603.7
        static let availableRowHeight: CGFloat = 52
        static let availableApps: [AppRow] = [
            AppRow(icon: .tile(symbol: "mountain.2.fill", tint: .green), nameWidth: 102),
            AppRow(icon: .tile(symbol: "gamecontroller.fill", tint: .purple), nameWidth: 40),
            AppRow(icon: .tile(symbol: "creditcard.fill", tint: .teal), nameWidth: 70),
            AppRow(icon: .pixfin),
        ]

        /// Install: its word in 15 pt, 6.25 pt clear of a 1 pt outline either side, 23 pt tall
        /// with 4 pt corners, the outline's right edge 375 pt into the card: 71 pt wide in
        /// English, and wider leftwards in a language with a longer word.
        static let installFontSize: CGFloat = 15
        static let installPadding: CGFloat = 6.25
        static let installHeight: CGFloat = 23
        static let installCornerRadius: CGFloat = 4
        static let installTrailing: CGFloat = 375

        /// Where the finger taps in step 3: Pixfin's Install, towards its right end, which stays
        /// where it is in every language, and short of the screen's edge, so the hand under the
        /// finger stays on the screen.
        static let installPoint = CGPoint(
            x: 380,
            y: availableCardTop + (CGFloat(availableApps.count) - 0.5) * availableRowHeight
        )

        /// The tab bar: a 295 x 62 pt capsule centred across the screen from 849 pt down, and
        /// My Watch's pill 4 pt inside its left end, 101 x 54 pt. The tabs are 93 pt apart, the
        /// first 54.3 pt into the capsule; their 19 pt glyphs are centred 872.7 pt down and their
        /// names in 11 pt medium 893.7 pt down, each name up to 100 pt across, which the widest
        /// of the Watch app's names, Spanish and Italian's Face Gallery, just clear.
        static let tabBar = CGRect(x: 67.7, y: 849, width: 295, height: 62)
        static let tabBarSelection = CGRect(x: 71.7, y: 853, width: 101, height: 54)
        static let firstTabInset: CGFloat = 54.3
        static let tabPitch: CGFloat = 93
        static let tabIconSize: CGFloat = 19
        static let tabIconCentreY: CGFloat = 872.7
        static let tabLabelFontSize: CGFloat = 11
        static let tabLabelCentreY: CGFloat = 893.7
        static let tabLabelWidth: CGFloat = 100

        /// The home indicator, 154 x 5 pt, as on the Lock Screen.
        static let homeIndicator = CGRect(x: 138, y: 919, width: 154, height: 5)
    }
}

/// The tab bar's glass, drawn plainly: the capsule and the pill picking out My Watch in it, in
/// the reader's appearance.
private struct TabBarGlass: View {

    @Environment(\.colorScheme) private var colorScheme

    private typealias Metrics = WatchAppMockup.Metrics

    var body: some View {
        let dark = colorScheme == .dark
        Capsule()
            .fill(dark ? Color(white: 0.2) : Color.white)
            .overlay {
                Capsule()
                    .strokeBorder(dark ? Color.white.opacity(0.12) : Color.black.opacity(0.06), lineWidth: 1)
            }
            .shadow(color: .black.opacity(dark ? 0.3 : 0.12), radius: 12, y: 4)
            .overlay(alignment: .topLeading) {
                Capsule()
                    .fill(dark ? Color(white: 0.07) : Color(white: 0.9))
                    .frame(width: Metrics.tabBarSelection.width, height: Metrics.tabBarSelection.height)
                    .offset(
                        x: Metrics.tabBarSelection.minX - Metrics.tabBar.minX,
                        y: Metrics.tabBarSelection.minY - Metrics.tabBar.minY
                    )
            }
    }
}

private extension View {

    /// Places the view with its leading edge `x` points in and its baseline `y` points down: the
    /// base is a point with no size, and a view with no text has its baseline at its bottom.
    func onBaseline(x: CGFloat, y: CGFloat) -> some View {
        Color.clear
            .frame(width: 0, height: 0)
            .overlay(alignment: Alignment(horizontal: .leading, vertical: .lastTextBaseline)) {
                self
            }
            .position(x: x, y: y)
    }
}
