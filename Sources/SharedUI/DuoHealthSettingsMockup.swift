#if os(iOS)
import SwiftUI
import UIKit

/// iOS Settings at one moment of turning on Steps for Pixfin, drawn for the Health access guide's
/// steps on an iPhone Duo, folded or open (`HealthAccessGuideSheet`). It is laid out at
/// `DuoMockupGeometry.screen(posture)` and goes inside a `DuoMockup`. The moments are the phone's
/// (`HealthSettingsMockup.Moment`), since the path is the phone's on either screen.
///
/// **Measured off the Simulator's iPhone Duo (Xcode 27.1)**, at 1.40 px a point folded and 1.39 open.
/// Its runtime has no Health app, so the screens were recorded with Safari in Health's place:
/// Pixfin's own page in Settings, the Apps list searched, and Safari's page, which is laid out as
/// every pushed screen of the path is. The rest is the phone's path in the Duo's layout, its lists
/// at the phone's sizes (`SettingsColumn`).
///
/// **Folded, Settings is the phone's with its chrome moved into a column down the right**, as
/// every app on the outer screen is: the status cluster under the camera, the back button under
/// it, and the screen's title small at the top-left over the list rather than centred. The Apps
/// list's search field rests over the keyboard, with its close button beside it in that column.
///
/// **Open, it is an iPad's**, a sidebar of sections down the left with Apps picked and every screen
/// of the path in the column beside it, its back button and title along the top. Unlike the iPad's
/// recording it opens on Pixfin's own page, under Apps, so the first step goes back as a phone's
/// does. Searching, the keyboard comes up across the whole screen, the sidebar's foot included,
/// with the field and its close button resting over it in the column, as on the folded screen.
/// The recording's Simulator used the Mac's keyboard, so its field rested at the column's foot;
/// the picture draws what a reader's Duo shows, with its own keyboard up.
///
/// **Everything else is the phone's and the iPad's**: stand-ins for every row a step is not about,
/// iOS's own words for the rows it is about, and the reader's appearance.
struct DuoHealthSettingsMockup: View {

    typealias Moment = HealthSettingsMockup.Moment

    let posture: DuoPosture
    let moment: Moment

    private var column: SettingsColumn {
        Metrics.column(posture)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(uiColor: .systemGroupedBackground)

            if posture == .open {
                sidebar
            }

            switch moment {
            case .pixfinSettings: pixfinSettings
            case .appsSearch:     appsSearch
            case .healthSettings: healthSettings
            case .sources:        sources
            case .pixfinHealth:   pixfinHealth
            case .stepsAccess:    stepsAccess
            }

            DuoStatusBarMockup(posture: posture, ink: .primary)

            TouchMark()
                .position(Metrics.touchPoint(moment, posture))
        }
        .frame(width: Metrics.screen(posture).width, height: Metrics.screen(posture).height)
    }

    // MARK: - The open Duo's sidebar

    /// The sidebar: a suggestion scrolled up under its top, the sections in their groups with Apps
    /// picked, and the search field at its foot.
    private var sidebar: some View {
        ZStack(alignment: .topLeading) {
            Color(uiColor: .secondarySystemGroupedBackground)
                .frame(width: Metrics.sidebarWidth, height: Metrics.screen(.open).height)

            suggestion

            Rectangle()
                .fill(Color(uiColor: .separator))
                .frame(width: Metrics.sidebarWidth, height: 1.0 / 3.0)
                .offset(y: Metrics.sidebarHeaderBottom)

            Capsule()
                .fill(Color(uiColor: .secondarySystemFill))
                .frame(width: Metrics.selection.width, height: Metrics.selection.height)
                .position(x: Metrics.selection.midX, y: Metrics.sidebarRowCentreY(.apps))

            ForEach(Metrics.sidebarRows.indices, id: \.self) { index in
                let row = Metrics.sidebarRows[index]
                sidebarRow(row.item)
                    .frame(width: Metrics.sidebarNameWidth, alignment: .leading)
                    .position(x: Metrics.sidebarNameLeading + Metrics.sidebarNameWidth / 2, y: row.centreY)
                sidebarIcon(row.item)
                    .position(x: Metrics.sidebarIconCentreX, y: row.centreY)
            }

            sidebarSearchField
        }
    }

    /// The suggestion Settings shows at the head of its sections, scrolled up under the sidebar's
    /// top and blurred there.
    private var suggestion: some View {
        ZStack(alignment: .topLeading) {
            column.standInTile(symbol: "magnifyingglass", tint: .blue)
                .position(x: Metrics.sidebarIconCentreX, y: Metrics.suggestionCentreY)
            VStack(alignment: .leading, spacing: 9) {
                column.bar(width: 130, color: Color(uiColor: .secondaryLabel))
                column.bar(width: 50, color: Color(uiColor: .secondaryLabel))
            }
            .modifier(TopLeadingPlacement(x: Metrics.sidebarNameLeading, y: Metrics.suggestionCentreY - 13.5))
        }
        .blur(radius: 3)
        .opacity(0.35)
    }

    /// A section's name: iOS's word for Apps, or a bar or two for another's.
    @ViewBuilder
    private func sidebarRow(_ item: Metrics.SidebarItem) -> some View {
        switch item {
        case .standIn(_, _, let nameWidths):
            VStack(alignment: .leading, spacing: 9) {
                ForEach(nameWidths.indices, id: \.self) { index in
                    column.bar(width: nameWidths[index], color: Color(uiColor: .secondaryLabel))
                }
            }
        case .apps:
            Text("HealthAccessGuide.Picture.Apps", bundle: .module)
                .font(.system(size: HealthSettingsMockup.Metrics.nameFontSize))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .fixedSize()
        }
    }

    /// A section's icon: a stand-in's tile, or Apps' own.
    @ViewBuilder
    private func sidebarIcon(_ item: Metrics.SidebarItem) -> some View {
        switch item {
        case .standIn(let symbol, let tint, _):
            column.standInTile(symbol: symbol, tint: tint)
        case .apps:
            column.appsIcon
        }
    }

    /// The search field at the sidebar's foot: the magnifier, a bar where its placeholder is, and
    /// the microphone.
    private var sidebarSearchField: some View {
        let field = Metrics.sidebarSearchField
        return Capsule()
            .fill(Color(uiColor: .secondarySystemGroupedBackground))
            .overlay { Capsule().strokeBorder(Color(uiColor: .separator), lineWidth: 0.5) }
            .shadow(color: .black.opacity(0.06), radius: 4, y: 1)
            .overlay(alignment: .leading) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.primary)
                    Capsule()
                        .fill(Color(uiColor: .placeholderText))
                        .frame(width: 52, height: HealthSettingsMockup.Metrics.nameBarHeight)
                    Spacer(minLength: 0)
                    Image(systemName: "mic")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 14)
            }
            .frame(width: field.width, height: field.height)
            .position(x: field.midX, y: field.midY)
    }

    // MARK: - Step 1: Pixfin's page in Settings

    /// Pixfin's own page: what it may access, none of it Health, then its language.
    private var pixfinSettings: some View {
        ZStack(alignment: .topLeading) {
            column.navigationBar(Text(verbatim: "Pixfin"))

            column.headerBar(width: 196, top: Metrics.pixfinAccessHeaderTop)
            column.card(
                top: Metrics.firstCardTop,
                height: 3 * HealthSettingsMockup.Metrics.rowHeight + HealthSettingsMockup.Metrics.tallRowHeight
            ) {
                column.standInRow(symbol: "sparkles", tint: .indigo, nameWidth: 34)
                column.standInRow(symbol: "magnifyingglass", tint: .gray, nameWidth: 58)
                column.standInRow(
                    symbol: "bell.badge.fill",
                    tint: .red,
                    nameWidth: 106,
                    height: HealthSettingsMockup.Metrics.tallRowHeight,
                    subtitleWidth: 24
                )
                column.standInRow(
                    symbol: "antenna.radiowaves.left.and.right",
                    tint: .green,
                    nameWidth: 96,
                    separated: false,
                    toggle: true
                )
            }

            column.headerBar(width: 150, top: Metrics.pixfinLanguageHeaderTop)
            column.card(top: Metrics.pixfinLanguageCardTop, height: HealthSettingsMockup.Metrics.rowHeight) {
                column.standInRow(symbol: "globe", tint: .blue, nameWidth: 82, separated: false)
            }
        }
    }

    // MARK: - Step 2: the Apps list, searched

    /// The Apps list with "Health" typed into its search field: the one result at the top, the
    /// field over the keyboard, its close button beside it.
    private var appsSearch: some View {
        ZStack(alignment: .topLeading) {
            if posture == .open {
                column.title(Text("HealthAccessGuide.Picture.Apps", bundle: .module))
            }

            column.card(top: Metrics.searchResultTop(posture), height: HealthSettingsMockup.Metrics.rowHeight) {
                column.row(separated: false) {
                    column.healthIcon
                } name: {
                    column.rowText("HealthAccessGuide.Picture.Health")
                }
            }

            keyboard

            column.searchField(frame: Metrics.searchField(posture))
            column.searchCancelButton(
                centre: Metrics.searchCancelCentre(posture),
                size: Metrics.backButtonSize
            )
        }
    }

    /// The keyboard across the foot of the screen: its three rows of letter keys and the row of
    /// 123, the globe, the emoji, space and dictation, with the search key at its end. The keys
    /// carry no letters, since which letters depends on the reader's keyboard rather than their
    /// language.
    private var keyboard: some View {
        let layout = Metrics.keyboard(posture)
        let width = Metrics.screen(posture).width
        return ZStack(alignment: .topLeading) {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                .fill(Color(uiColor: .systemGray5))
                .frame(width: width, height: Metrics.screen(posture).height - layout.top)
                .offset(y: layout.top)

            ForEach(Metrics.keyRows.indices, id: \.self) { rowIndex in
                let row = Metrics.keyRows[rowIndex]
                let y = layout.rowCentres[rowIndex]
                ForEach(0..<row, id: \.self) { index in
                    let start = (width - CGFloat(row) * layout.pitch) / 2
                    key(width: layout.keyWidth, height: layout.keyHeight)
                        .position(x: start + (CGFloat(index) + 0.5) * layout.pitch, y: y)
                }
            }

            // The shift and delete keys either side of the last row of letters.
            key(width: layout.wideKeyWidth, height: layout.keyHeight, dim: true)
                .position(x: layout.shiftCentreX, y: layout.rowCentres[2])
            key(width: layout.wideKeyWidth, height: layout.keyHeight, dim: true)
                .position(x: width - layout.shiftCentreX, y: layout.rowCentres[2])

            ForEach(layout.bottomKeys.indices, id: \.self) { index in
                let bottomKey = layout.bottomKeys[index]
                key(width: bottomKey.width, height: layout.keyHeight, dim: bottomKey.dim)
                    .position(x: bottomKey.centreX, y: layout.rowCentres[3])
            }

            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(.tint)
                .overlay {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.white)
                }
                .frame(width: layout.searchKeyWidth, height: layout.keyHeight)
                .position(x: layout.searchKeyCentreX, y: layout.rowCentres[3])
        }
    }

    /// A key: a rounded tile a shade off the keyboard, darker for the keys that are not letters.
    private func key(width: CGFloat, height: CGFloat, dim: Bool = false) -> some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(dim ? Color(uiColor: .systemGray3) : Color(uiColor: .secondarySystemGroupedBackground))
            .frame(width: width, height: height)
    }

    // MARK: - Step 3: Health's settings

    /// Health's settings: what Health may access, and the Data card with Data Access & Devices in
    /// it. Medical Details is left out, as on the phone, which keeps the row the step is about high
    /// on the short folded screen.
    private var healthSettings: some View {
        ZStack(alignment: .topLeading) {
            column.navigationBar(Text("HealthAccessGuide.Picture.Health", bundle: .module))

            column.headerBar(width: 180, top: Metrics.firstHeaderTop)
            column.card(
                top: Metrics.firstCardTop,
                height: 2 * HealthSettingsMockup.Metrics.rowHeight + HealthSettingsMockup.Metrics.tallRowHeight
            ) {
                column.standInRow(symbol: "sparkles", tint: .indigo, nameWidth: 34)
                column.standInRow(symbol: "magnifyingglass", tint: .gray, nameWidth: 58)
                column.standInRow(
                    symbol: "bell.badge.fill",
                    tint: .red,
                    nameWidth: 106,
                    height: HealthSettingsMockup.Metrics.tallRowHeight,
                    subtitleWidth: 176,
                    separated: false
                )
            }

            column.headerBar(width: 40, top: Metrics.healthDataHeaderTop)
            column.card(top: Metrics.healthDataCardTop, height: HealthSettingsMockup.Metrics.rowHeight) {
                column.row(separated: false, iconless: true) {
                    EmptyView()
                } name: {
                    column.rowText("HealthAccessGuide.Picture.DataAccess")
                }
            }

            column.buttonCard(top: Metrics.checklistCardTop, barWidth: 170, color: .accentColor)
        }
    }

    // MARK: - Step 4: Sources

    /// Health's Sources: its Apps heading over the phone's apps, Pixfin among them.
    private var sources: some View {
        ZStack(alignment: .topLeading) {
            column.navigationBar(Text("HealthAccessGuide.Picture.Sources", bundle: .module))

            column.header("HealthAccessGuide.Picture.AppsHeader", top: Metrics.firstHeaderTop)
            column.sourceAppsCard(top: Metrics.firstCardTop)
        }
    }

    // MARK: - Step 5: Pixfin's Health access

    /// Pixfin's page in Health: the phone's, its footnotes set for the narrower column.
    private var pixfinHealth: some View {
        ZStack(alignment: .topLeading) {
            column.navigationBar(Text(verbatim: "Pixfin"))

            column.buttonCard(top: Metrics.turnOffAllTop, barWidth: 96, color: .red)
            column.buttonCard(top: Metrics.changeAccessTop, barWidth: 118, color: .accentColor)

            column.headerBar(width: 190, top: Metrics.readHeaderTop)
            column.footnoteBars(top: Metrics.explanationTop, widths: [314, 180])
            column.headerBar(width: 66, top: Metrics.activityHeaderTop)

            column.card(top: Metrics.stepsCardTop, height: HealthSettingsMockup.Metrics.rowHeight) {
                column.stepsRow
            }

            column.footnoteBars(top: Metrics.stepsFooterTop, widths: [318, 140, 0, 316, 220])

            column.card(top: Metrics.dataFromTop, height: HealthSettingsMockup.Metrics.rowHeight) {
                column.textRow(nameWidth: 170, separated: false)
            }
        }
    }

    // MARK: - Step 6: Steps

    /// Steps' access: None, Limited Access, and Full Access, ticked, as the step leaves it.
    private var stepsAccess: some View {
        ZStack(alignment: .topLeading) {
            column.navigationBar(Text("HealthAccessGuide.Picture.Steps", bundle: .module))

            column.header("HealthAccessGuide.Picture.DataAccessHeader", top: Metrics.firstHeaderTop)
            column.accessCard(top: Metrics.firstCardTop)
        }
    }

    // MARK: - Metrics

    /// Where everything sits on the Duo's screens, folded 466 x 678 pt and open 669 x 951 pt,
    /// measured off the Simulator. A row's own sizes are the phone's (`HealthSettingsMockup.Metrics`),
    /// which the Duo's match.
    enum Metrics {

        static func screen(_ posture: DuoPosture) -> CGSize {
            DuoMockupGeometry.screen(posture)
        }

        // MARK: The column

        /// The back button: 48 pt across, a little wider than the phone's.
        static let backButtonSize: CGFloat = 48

        /// The back button's middle: folded, in the column down the right under the status
        /// cluster; open, at the top-left of the column beside the sidebar, level with the title.
        static let foldedBackButton = CGPoint(x: 418, y: 197)
        static let openBackButton = CGPoint(x: 293.6, y: 47.4)

        /// The lists: folded, 362 pt across from 20 pt in, left of the column down the right; open,
        /// 377 pt across in the 419 pt column beside the 250 pt sidebar.
        static func cardWidth(_ posture: DuoPosture) -> CGFloat {
            switch posture {
            case .folded: 362
            case .open:   377
            }
        }

        static func columnMidX(_ posture: DuoPosture) -> CGFloat {
            switch posture {
            case .folded: 201
            case .open:   459
            }
        }

        /// Where a card's leading edge is across the screen.
        static func cardLeading(_ posture: DuoPosture) -> CGFloat {
            columnMidX(posture) - cardWidth(posture) / 2
        }

        /// The lists' column. Chevrons are centred 26 pt in from a card's trailing edge, as on the
        /// iPad's screens Settings shows first. Folded, the title starts at the top-left, over the
        /// list; open, it is centred, clear of the back button on its left and the status cluster's
        /// time on its right.
        @MainActor
        static func column(_ posture: DuoPosture) -> SettingsColumn {
            switch posture {
            case .folded:
                SettingsColumn(
                    midX: columnMidX(.folded),
                    cardWidth: cardWidth(.folded),
                    chevronCentreX: cardWidth(.folded) - 26,
                    backButton: foldedBackButton,
                    titleWidth: 340,
                    backButtonSize: backButtonSize,
                    titleLeadingOrigin: CGPoint(x: 20, y: 48)
                )
            case .open:
                SettingsColumn(
                    midX: columnMidX(.open),
                    cardWidth: cardWidth(.open),
                    chevronCentreX: cardWidth(.open) - 26,
                    backButton: openBackButton,
                    titleWidth: 170,
                    backButtonSize: backButtonSize
                )
            }
        }

        /// Every pushed screen's first card, 122 pt down on either screen, and the 27 pt from a
        /// heading's top to the card under it, as on the phone.
        static let firstCardTop: CGFloat = 122
        static let firstHeaderTop: CGFloat = firstCardTop - 27

        /// Pixfin's page: its access heading, the card of four rows, then the language heading and
        /// its card, at the phone's distances apart.
        static let pixfinAccessHeaderTop: CGFloat = firstCardTop - 30
        static let pixfinLanguageHeaderTop: CGFloat = 377
        static let pixfinLanguageCardTop: CGFloat = 407

        /// The search: the one result at the top, 60 pt down folded with no title over it and
        /// 117 pt down open, under "Apps". The 48 pt field rests 8 pt over the keyboard across the
        /// list's width, its close button beside it: folded, in the column on the right.
        static func searchResultTop(_ posture: DuoPosture) -> CGFloat {
            switch posture {
            case .folded: 60
            case .open:   117
            }
        }

        static func searchField(_ posture: DuoPosture) -> CGRect {
            switch posture {
            case .folded: CGRect(x: 20, y: 317.8, width: 362, height: 48)
            case .open:   CGRect(x: 270, y: keyboard(.open).top - 56, width: 318, height: 48)
            }
        }

        static func searchCancelCentre(_ posture: DuoPosture) -> CGPoint {
            switch posture {
            case .folded: CGPoint(x: 418.6, y: 341.8)
            case .open:   CGPoint(x: 623.8, y: keyboard(.open).top - 32)
            }
        }

        /// A keyboard's rows: three of letters, 10, 9 and 7 keys, centred across the screen.
        static let keyRows = [10, 9, 7]

        /// A key on a keyboard's last row, other than search.
        struct BottomKey {
            let centreX: CGFloat
            let width: CGFloat
            let dim: Bool
        }

        /// Where a keyboard's keys are: its top, its four rows' middles, the letters' pitch and
        /// size, shift and delete, and the last row.
        struct Keyboard {
            let top: CGFloat
            let rowCentres: [CGFloat]
            let pitch: CGFloat
            let keyWidth: CGFloat
            let keyHeight: CGFloat
            let wideKeyWidth: CGFloat
            let shiftCentreX: CGFloat
            let bottomKeys: [BottomKey]
            let searchKeyCentreX: CGFloat
            let searchKeyWidth: CGFloat
        }

        /// Folded, measured off the Simulator: from 373.6 pt down, rows of 44 pt keys 46 pt apart and
        /// 39 pt wide, shift and delete 53 pt wide. Open, the same keyboard drawn across the wider
        /// screen, as iOS draws a phone's keyboard on a wide one: keys 62 pt apart, 54 x 52 pt, under
        /// a 44 pt bar of suggestions, its top 310 pt above the screen's foot.
        static func keyboard(_ posture: DuoPosture) -> Keyboard {
            switch posture {
            case .folded:
                Keyboard(
                    top: 373.6,
                    rowCentres: [447.1, 502.9, 558.6, 615],
                    pitch: 46,
                    keyWidth: 39,
                    keyHeight: 44,
                    wideKeyWidth: 53,
                    shiftCentreX: 33,
                    bottomKeys: [
                        BottomKey(centreX: 26, width: 39, dim: true),
                        BottomKey(centreX: 71.4, width: 39, dim: true),
                        BottomKey(centreX: 117.9, width: 39, dim: true),
                        BottomKey(centreX: 244.6, width: 201, dim: false),
                        BottomKey(centreX: 371, width: 39, dim: true),
                    ],
                    searchKeyCentreX: 428.6,
                    searchKeyWidth: 63
                )
            case .open:
                Keyboard(
                    top: 641,
                    rowCentres: [719, 781, 843, 905],
                    pitch: 62,
                    keyWidth: 54,
                    keyHeight: 52,
                    wideKeyWidth: 80,
                    shiftCentreX: 64,
                    bottomKeys: [
                        BottomKey(centreX: 56, width: 80, dim: true),
                        BottomKey(centreX: 132, width: 54, dim: true),
                        BottomKey(centreX: 195, width: 54, dim: true),
                        BottomKey(centreX: 351, width: 240, dim: false),
                        BottomKey(centreX: 507, width: 54, dim: true),
                    ],
                    searchKeyCentreX: 598,
                    searchKeyWidth: 110
                )
            }
        }

        /// Health's settings: what Health may access, the Data card 32 pt under it with
        /// Data Access & Devices, and the Health Checklist's card under that.
        static let healthDataHeaderTop: CGFloat = 330
        static let healthDataCardTop: CGFloat = 356
        static let checklistCardTop: CGFloat = 444

        /// Pixfin's page in Health: the phone's, 47 pt further up under the Duo's title.
        static let turnOffAllTop: CGFloat = 101
        static let changeAccessTop: CGFloat = 171
        static let readHeaderTop: CGFloat = 259
        static let explanationTop: CGFloat = 296
        static let activityHeaderTop: CGFloat = 350
        static let stepsCardTop: CGFloat = 377
        static let stepsFooterTop: CGFloat = 447
        static let dataFromTop: CGFloat = 556

        // MARK: The open Duo's sidebar

        /// The sidebar: down the open screen's left 250 pt, a hairline under its top 81 pt, where a
        /// suggestion is scrolled up under the status bar.
        static let sidebarWidth: CGFloat = 250
        static let sidebarHeaderBottom: CGFloat = 81
        static let suggestionCentreY: CGFloat = 38

        /// The sections: 29 pt tiles centred 47.4 pt in, names in 17 pt from 69.6 pt in, and the
        /// picked one in a 210 x 50 pt capsule 19.4 pt in.
        static let sidebarIconCentreX: CGFloat = 47.4
        static let sidebarNameLeading: CGFloat = 69.6
        static let sidebarNameWidth: CGFloat = 160
        static let selection = CGRect(x: 19.4, y: 0, width: 210.3, height: 50)

        /// The search field at the sidebar's foot, level with the column's.
        static let sidebarSearchField = CGRect(x: 19.4, y: 880.5, width: 210.3, height: 48)

        /// A row of the sidebar: a stand-in, a tile and a bar or two for its name, or Apps.
        enum SidebarItem: Equatable {
            case standIn(symbol: String, tint: Color, nameWidths: [CGFloat])
            case apps
        }

        struct PlacedSidebarItem {
            let item: SidebarItem
            let centreY: CGFloat
        }

        /// The sections as the Simulator lists them, where their middles are down the screen:
        /// General to StandBy, Screen Time, Passcode and Privacy & Security, Game Center and
        /// iCloud, Apps, and Developer. Home Screen & App Library takes two lines.
        static let sidebarRows: [PlacedSidebarItem] = [
            PlacedSidebarItem(item: .standIn(symbol: "gear", tint: .gray, nameWidths: [58]), centreY: 90.5),
            PlacedSidebarItem(item: .standIn(symbol: "accessibility", tint: .blue, nameWidths: [94]), centreY: 142.9),
            PlacedSidebarItem(item: .standIn(symbol: "circle.lefthalf.filled", tint: .black, nameWidths: [91]), centreY: 195.3),
            PlacedSidebarItem(item: .standIn(symbol: "apps.iphone", tint: .blue, nameWidths: [120, 92]), centreY: 253.4),
            PlacedSidebarItem(item: .standIn(symbol: "magnifyingglass", tint: .gray, nameWidths: [52]), centreY: 315.2),
            PlacedSidebarItem(item: .standIn(symbol: "sparkles", tint: .indigo, nameWidths: [23]), centreY: 367.6),
            PlacedSidebarItem(item: .standIn(symbol: "clock.fill", tint: .black, nameWidths: [64]), centreY: 420),
            PlacedSidebarItem(item: .standIn(symbol: "hourglass", tint: .indigo, nameWidths: [95]), centreY: 482.4),
            PlacedSidebarItem(item: .standIn(symbol: "lock.fill", tint: .red, nameWidths: [73]), centreY: 544.2),
            PlacedSidebarItem(item: .standIn(symbol: "hand.raised.fill", tint: .blue, nameWidths: [138]), centreY: 594.4),
            PlacedSidebarItem(item: .standIn(symbol: "gamecontroller.fill", tint: .gray, nameWidths: [100]), centreY: 658.3),
            PlacedSidebarItem(item: .standIn(symbol: "icloud.fill", tint: .blue, nameWidths: [48]), centreY: 710.7),
            PlacedSidebarItem(item: .apps, centreY: 772.4),
            PlacedSidebarItem(item: .standIn(symbol: "hammer.fill", tint: .gray, nameWidths: [77]), centreY: 834.9),
        ]

        static func sidebarRowCentreY(_ item: SidebarItem) -> CGFloat {
            sidebarRows.first { $0.item == item }?.centreY ?? 0
        }

        // MARK: Each moment

        /// The stretch of the Duo a step shows, as shares of its height from the top: down far
        /// enough that the row the finger is on, and the hand under it, sit clear of the fade at the
        /// picture's foot. The search shows the whole Duo, so the field the reader types into is in
        /// sight over the keyboard, and so do Sources folded,
        /// whose Pixfin is low on the short screen.
        static func visibleRange(_ moment: Moment, _ posture: DuoPosture) -> ClosedRange<CGFloat> {
            switch (moment, posture) {
            case (.pixfinSettings, .folded): 0...0.62
            case (.pixfinSettings, .open):   0...0.56
            case (.appsSearch, _):           0...1
            case (.healthSettings, .folded): 0...0.84
            case (.healthSettings, .open):   0...0.62
            case (.sources, .folded):        0...1
            case (.sources, .open):          0...0.72
            case (.pixfinHealth, .folded):   0...0.88
            case (.pixfinHealth, .open):     0...0.66
            case (.stepsAccess, .folded):    0...0.66
            case (.stepsAccess, .open):      0...0.5
            }
        }

        /// Where the finger is, on the Duo's screen. Folded, it taps the back button a little left
        /// of its middle, so the hand stays on the screen beside the edge.
        static func touchPoint(_ moment: Moment, _ posture: DuoPosture) -> CGPoint {
            let rowHeight = HealthSettingsMockup.Metrics.rowHeight
            let leading = cardLeading(posture)
            return switch moment {
            case .pixfinSettings:
                switch posture {
                case .folded: CGPoint(x: 412, y: 197)
                case .open:   openBackButton
                }
            case .appsSearch:
                CGPoint(x: leading + 230, y: searchResultTop(posture) + rowHeight / 2)
            case .healthSettings:
                CGPoint(x: leading + 230, y: healthDataCardTop + rowHeight / 2)
            case .sources:
                CGPoint(
                    x: leading + 230,
                    y: firstCardTop
                        + (CGFloat(HealthSettingsMockup.Metrics.pixfinSourceIndex) + 0.5)
                        * HealthSettingsMockup.Metrics.sourceRowHeight
                )
            case .pixfinHealth:
                CGPoint(x: leading + 210, y: stepsCardTop + rowHeight / 2)
            case .stepsAccess:
                CGPoint(
                    x: leading + 210,
                    y: firstCardTop + rowHeight + 1.5 * HealthSettingsMockup.Metrics.accessRowHeight
                )
            }
        }
    }
}
#endif
