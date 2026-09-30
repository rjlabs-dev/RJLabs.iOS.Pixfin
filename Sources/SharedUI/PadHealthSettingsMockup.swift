#if os(iOS)
import SwiftUI
import UIKit

/// iPadOS Settings at one moment of turning on Steps for Pixfin, drawn for the Health access
/// guide's steps on an iPad (`HealthAccessGuideSheet`). It is laid out at
/// `PadMockupGeometry.screen` and goes inside a `PadMockup`, as the widget how-to's iPad screens do.
///
/// **Measured off a recording of iPadOS 27** on the Simulator's iPad Pro 13-inch (M5), 1032 x 1376
/// pt, from Pixfin's Go to Settings to Health's Sources: Settings as it opened, its Apps list
/// searched for Health, Health's settings, and Sources. `Metrics` holds the numbers.
///
/// **Where it parts from the iPhone's** (`HealthSettingsMockup`): Settings keeps its sections in a
/// sidebar down the left of the screen and opens every screen of the path in the column beside it,
/// so the way to Apps is its row in that list rather than a back button. The recording's Settings
/// opened on General rather than on Pixfin's own page, and the first picture shows it there; Apps
/// in the sidebar leads to the same list from either. The Apps list's search field is in its
/// navigation bar rather than over the keyboard, and the keyboard stays below anything a picture
/// keeps.
///
/// **Three screens are the iPhone's, laid out in the iPad's column**, since the Simulator could not
/// show them: its Sources lists no apps, none having asked it for Health data, so the apps in
/// Sources, Pixfin's Health access and Steps' come from the phone's recording, in the same stand-ins
/// and the same words.
///
/// **Everything else is the iPhone's too**: stand-ins for every row a step is not about, iOS's own
/// words for the rows it is about, the lists' pieces (`SettingsColumn`), and the reader's
/// appearance. The status bar is the iPad's (`PadStatusBarMockup`), naming Settings as the iPad
/// names the app on screen.
struct PadHealthSettingsMockup: View {

    /// Which moment of the path the picture shows.
    enum Moment: CaseIterable {
        /// Settings as Go to Settings opens it, General beside the sidebar, a finger on Apps in the
        /// sidebar: step 1.
        case landing
        /// The Apps list with "Health" typed into its search field, a finger on Health: step 2.
        case appsSearch
        /// Health's settings, a finger on Data Access & Devices: step 3.
        case healthSettings
        /// Health's Sources, a finger on Pixfin: step 4.
        case sources
        /// Pixfin's Health access, a finger on Steps: step 5.
        case pixfinHealth
        /// Steps' access, a finger on Full Access: step 6.
        case stepsAccess

        /// The stretch of the iPad a step shows, as shares of its height from the top.
        ///
        /// **The same share on every step, so the cards are one height**, as the widget how-to's
        /// iPad pictures are, and the least that clears the fade at the picture's foot for the
        /// lowest finger, on Pixfin in Sources, hand and all. The steps after the first keep the
        /// top of the iPad, where each screen's rows are; the first keeps its foot, where Apps is in
        /// the sidebar.
        var visibleRange: ClosedRange<CGFloat> {
            switch self {
            case .landing:
                (1 - Metrics.pictureShare)...1
            case .appsSearch, .healthSettings, .sources, .pixfinHealth, .stepsAccess:
                0...Metrics.pictureShare
            }
        }

        /// Where the finger is, on the iPad's screen: on Apps in the sidebar past its name, and on a
        /// row of the column past the longest of the rows' names, Data Access & Devices.
        var touchPoint: CGPoint {
            let rowHeight = HealthSettingsMockup.Metrics.rowHeight
            return switch self {
            case .landing:
                CGPoint(x: Metrics.sidebarTouchX, y: Metrics.sidebarRowCentreY(.apps))
            case .appsSearch:
                CGPoint(x: Metrics.columnTouchX, y: Metrics.searchResultTop + rowHeight / 2)
            case .healthSettings:
                CGPoint(x: Metrics.columnTouchX, y: Metrics.healthDataCardTop + Metrics.healthRowHeight / 2)
            case .sources:
                CGPoint(
                    x: Metrics.columnTouchX,
                    y: Metrics.firstCardTop
                        + (CGFloat(HealthSettingsMockup.Metrics.pixfinSourceIndex) + 0.5)
                        * HealthSettingsMockup.Metrics.sourceRowHeight
                )
            case .pixfinHealth:
                CGPoint(x: Metrics.columnTouchX, y: Metrics.stepsCardTop + rowHeight / 2)
            case .stepsAccess:
                CGPoint(
                    x: Metrics.columnTouchX,
                    y: Metrics.firstCardTop + rowHeight + 1.5 * HealthSettingsMockup.Metrics.accessRowHeight
                )
            }
        }

        /// The sidebar's picked row: General as Settings opens, then Apps.
        var sidebarSelection: SidebarItem {
            switch self {
            case .landing:
                .general
            case .appsSearch, .healthSettings, .sources, .pixfinHealth, .stepsAccess:
                .apps
            }
        }

        /// Whether the picked row has the focus, which draws it in the tint: all but while the Apps
        /// list is searched, when the search field has it and the row goes grey.
        var sidebarHasFocus: Bool {
            switch self {
            case .appsSearch:
                false
            case .landing, .healthSettings, .sources, .pixfinHealth, .stepsAccess:
                true
            }
        }
    }

    /// A row of the sidebar.
    enum SidebarItem: Equatable {
        /// Another section, drawn as a stand-in.
        case section(Metrics.StandIn)
        /// General, which Settings shows as Go to Settings opens it, drawn as a stand-in too.
        case general
        /// Apps, which the steps go through: its own icon, and iOS's word for it.
        case apps
    }

    let moment: Moment

    /// The lists' columns beside the sidebar: on a screen Settings shows first, and on one it
    /// pushes, whose cards are 8 pt wider.
    private static let topLevelColumn = SettingsColumn(
        midX: Metrics.columnMidX,
        cardWidth: Metrics.topLevelCardWidth,
        chevronCentreX: Metrics.topLevelCardWidth - Metrics.topLevelChevronInset,
        backButton: Metrics.backButton,
        titleWidth: Metrics.titleWidth
    )

    private static let pushedColumn = SettingsColumn(
        midX: Metrics.columnMidX,
        cardWidth: Metrics.pushedCardWidth,
        chevronCentreX: Metrics.pushedCardWidth - Metrics.pushedChevronInset,
        backButton: Metrics.backButton,
        titleWidth: Metrics.titleWidth
    )

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(uiColor: .systemGroupedBackground)

            sidebar

            switch moment {
            case .landing:        general
            case .appsSearch:     appsSearch
            case .healthSettings: healthSettings
            case .sources:        sources
            case .pixfinHealth:   pixfinHealth
            case .stepsAccess:    stepsAccess
            }

            PadStatusBarMockup(
                date: .now,
                appName: Text("HealthAccessGuide.Picture.Settings", bundle: .module),
                ink: .primary
            )

            TouchMark()
                .position(moment.touchPoint)
        }
        .frame(width: Metrics.screen.width, height: Metrics.screen.height)
    }

    // MARK: - The sidebar

    /// The sidebar: its search field, the Apple Account, and the sections in their groups, the
    /// picked one in a capsule.
    private var sidebar: some View {
        ZStack(alignment: .topLeading) {
            sidebarGround
                .frame(width: Metrics.sidebarWidth, height: Metrics.screen.height)

            sidebarSearchField
            appleAccount

            ForEach(Metrics.sidebarRows.indices, id: \.self) { index in
                let row = Metrics.sidebarRows[index]
                sidebarRow(row.item, centreY: row.centreY)
            }
        }
    }

    /// The sidebar's ground: the grouped background with a little blue in it, which is how the
    /// recording's measures, (221, 227, 239) in Light mode against the column's (242, 242, 247).
    private var sidebarGround: some View {
        Color(uiColor: .secondarySystemBackground)
            .overlay(Color.black.opacity(0.04))
            .overlay(Color.blue.opacity(0.05))
    }

    /// The search field at the sidebar's top: the magnifier, a bar where its placeholder is, and the
    /// microphone.
    private var sidebarSearchField: some View {
        let field = Metrics.sidebarSearchField
        return ZStack(alignment: .topLeading) {
            Capsule()
                .fill(Color(uiColor: .secondarySystemGroupedBackground).opacity(0.45))
                .overlay { Capsule().strokeBorder(Color(uiColor: .separator), lineWidth: 0.5) }
                .frame(width: field.width, height: field.height)
                .position(x: field.midX, y: field.midY)

            Image(systemName: "magnifyingglass")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.primary)
                .position(x: Metrics.sidebarSearchGlyphCentreX, y: field.midY)

            Capsule()
                .fill(Color(uiColor: .placeholderText))
                .frame(width: Metrics.sidebarSearchPlaceholderWidth, height: HealthSettingsMockup.Metrics.nameBarHeight)
                .modifier(
                    TopLeadingPlacement(
                        x: Metrics.sidebarSearchPlaceholderLeading,
                        y: field.midY - HealthSettingsMockup.Metrics.nameBarHeight / 2
                    )
                )

            Image(systemName: "mic")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.primary)
                .position(x: Metrics.sidebarMicrophoneCentreX, y: field.midY)
        }
    }

    /// The Apple Account under the search field: a picture, and bars for the name and the lines
    /// under it.
    private var appleAccount: some View {
        ZStack(alignment: .topLeading) {
            Circle()
                .fill(Color(uiColor: .systemGray3).gradient)
                .overlay {
                    Image(systemName: "person.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(.white)
                }
                .frame(width: Metrics.accountPictureSize, height: Metrics.accountPictureSize)
                .position(Metrics.accountPictureCentre)

            Capsule()
                .fill(Color(uiColor: .secondaryLabel))
                .frame(width: Metrics.accountNameBar.width, height: Metrics.accountNameBar.height)
                .modifier(
                    TopLeadingPlacement(
                        x: Metrics.accountTextLeading,
                        y: Metrics.accountNameCentreY - Metrics.accountNameBar.height / 2
                    )
                )

            ForEach(Metrics.accountDetailWidths.indices, id: \.self) { index in
                Capsule()
                    .fill(Color(uiColor: .tertiaryLabel))
                    .frame(width: Metrics.accountDetailWidths[index], height: Metrics.accountDetailBarHeight)
                    .modifier(
                        TopLeadingPlacement(
                            x: Metrics.accountTextLeading,
                            y: Metrics.accountDetailCentreYs[index] - Metrics.accountDetailBarHeight / 2
                        )
                    )
            }
        }
    }

    /// One of the sidebar's rows, its middle `centreY` down the screen: the capsule round it when it
    /// is picked, its icon, and its name.
    private func sidebarRow(_ item: SidebarItem, centreY: CGFloat) -> some View {
        let isPicked = item == moment.sidebarSelection
        let isLit = isPicked && moment.sidebarHasFocus
        return ZStack(alignment: .topLeading) {
            if isPicked {
                Capsule()
                    .fill(isLit ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(uiColor: .systemFill)))
                    .frame(width: Metrics.selectionSize.width, height: Metrics.selectionSize.height)
                    .position(x: Metrics.selectionLeading + Metrics.selectionSize.width / 2, y: centreY)
            }

            sidebarIcon(item)
                .position(x: Metrics.sidebarIconCentreX, y: centreY)

            sidebarName(item, lit: isLit)
                .frame(width: Metrics.sidebarNameWidth, alignment: .leading)
                .position(x: Metrics.sidebarNameLeading + Metrics.sidebarNameWidth / 2, y: centreY)
        }
    }

    /// A row's icon: a stand-in's tile, General's gear on grey, or Apps' own.
    @ViewBuilder
    private func sidebarIcon(_ item: SidebarItem) -> some View {
        let column = Self.pushedColumn
        switch item {
        case .section(let standIn):
            column.standInTile(symbol: standIn.symbol, tint: standIn.tint)
        case .general:
            column.standInTile(symbol: "gear", tint: .gray)
        case .apps:
            appsIcon
        }
    }

    /// A row's name: iOS's word for Apps, or a bar for another section's, white on a lit capsule.
    @ViewBuilder
    private func sidebarName(_ item: SidebarItem, lit: Bool) -> some View {
        let barColour = lit ? Color.white.opacity(0.85) : Color(uiColor: .secondaryLabel)
        switch item {
        case .section(let standIn):
            Self.pushedColumn.bar(width: standIn.nameWidth, color: barColour)
        case .general:
            Self.pushedColumn.bar(width: Metrics.generalNameWidth, color: barColour)
        case .apps:
            Text("HealthAccessGuide.Picture.Apps", bundle: .module)
                .font(.system(size: HealthSettingsMockup.Metrics.nameFontSize))
                .foregroundStyle(lit ? Color.white : Color.primary)
                .lineLimit(1)
                .fixedSize()
        }
    }

    /// Settings' own icon for Apps: nine coloured squares on a violet tile.
    private var appsIcon: some View {
        RoundedRectangle(cornerRadius: HealthSettingsMockup.Metrics.iconCornerRadius, style: .continuous)
            .fill(Color.indigo.gradient)
            .overlay {
                VStack(spacing: Metrics.appsIconSquareGap) {
                    ForEach(0..<3, id: \.self) { row in
                        HStack(spacing: Metrics.appsIconSquareGap) {
                            ForEach(0..<3, id: \.self) { column in
                                RoundedRectangle(cornerRadius: 1, style: .continuous)
                                    .fill(Metrics.appsIconColours[row * 3 + column])
                                    .frame(width: Metrics.appsIconSquare, height: Metrics.appsIconSquare)
                            }
                        }
                    }
                }
            }
            .frame(width: HealthSettingsMockup.Metrics.iconSize, height: HealthSettingsMockup.Metrics.iconSize)
    }

    // MARK: - Step 1: General, as Settings opens

    /// General, as the recording's Settings opened on it: the card at its head, with its icon, its
    /// name and what it holds, then its rows in their cards.
    private var general: some View {
        let column = Self.topLevelColumn
        return ZStack(alignment: .topLeading) {
            column.card(top: Metrics.generalHeaderCardTop, height: Metrics.generalHeaderCardHeight) {
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: Metrics.generalIconCornerRadius, style: .continuous)
                        .fill(Color.gray.gradient)
                        .overlay {
                            Image(systemName: "gear")
                                .font(.system(size: 36, weight: .medium))
                                .foregroundStyle(.white)
                        }
                        .frame(width: Metrics.generalIconSize, height: Metrics.generalIconSize)
                        .offset(x: Metrics.generalIconOrigin.x, y: Metrics.generalIconOrigin.y)

                    Capsule()
                        .fill(Color(uiColor: .secondaryLabel))
                        .frame(width: Metrics.generalTitleBar.width, height: Metrics.generalTitleBar.height)
                        .offset(x: Metrics.generalTitleBar.minX, y: Metrics.generalTitleBar.minY)

                    ForEach(Metrics.generalDescriptionWidths.indices, id: \.self) { index in
                        Capsule()
                            .fill(Color(uiColor: .tertiaryLabel))
                            .frame(
                                width: Metrics.generalDescriptionWidths[index],
                                height: HealthSettingsMockup.Metrics.nameBarHeight
                            )
                            .offset(
                                x: Metrics.generalIconOrigin.x,
                                y: Metrics.generalDescriptionCentreYs[index] - HealthSettingsMockup.Metrics.nameBarHeight / 2
                            )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }

            ForEach(Metrics.generalCards.indices, id: \.self) { index in
                let card = Metrics.generalCards[index]
                column.card(top: card.top, height: CGFloat(card.rows.count) * HealthSettingsMockup.Metrics.rowHeight) {
                    ForEach(card.rows.indices, id: \.self) { rowIndex in
                        let row = card.rows[rowIndex]
                        column.standInRow(
                            symbol: row.symbol,
                            tint: row.tint,
                            nameWidth: row.nameWidth,
                            separated: rowIndex < card.rows.count - 1
                        )
                    }
                }
            }
        }
    }

    // MARK: - Step 2: the Apps list, searched

    /// The Apps list with "Health" typed into the search field in its navigation bar, which has
    /// grown left for it, and the one result at the top.
    private var appsSearch: some View {
        let column = Self.topLevelColumn
        return ZStack(alignment: .topLeading) {
            column.title(Text("HealthAccessGuide.Picture.Apps", bundle: .module))
            column.searchField(frame: Metrics.searchField)

            column.card(top: Metrics.searchResultTop, height: HealthSettingsMockup.Metrics.rowHeight) {
                column.row(separated: false) {
                    column.healthIcon
                } name: {
                    column.rowText("HealthAccessGuide.Picture.Health")
                }
            }
        }
    }

    // MARK: - Step 3: Health's settings

    /// Health's settings: what Health may access, Medical Details, and the Data card with
    /// Data Access & Devices in it.
    private var healthSettings: some View {
        let column = Self.pushedColumn
        return ZStack(alignment: .topLeading) {
            column.navigationBar(Text("HealthAccessGuide.Picture.Health", bundle: .module))

            column.headerBar(width: 180, top: Metrics.firstCardTop - Metrics.headerToCard)
            column.card(top: Metrics.firstCardTop, height: 2 * Metrics.healthRowHeight) {
                column.standInRow(symbol: "sparkles", tint: .indigo, nameWidth: 34, height: Metrics.healthRowHeight)
                column.standInRow(
                    symbol: "magnifyingglass",
                    tint: .gray,
                    nameWidth: 58,
                    height: Metrics.healthRowHeight,
                    separated: false
                )
            }

            column.headerBar(width: 120, top: Metrics.medicalDetailsCardTop - Metrics.headerToCard)
            column.card(top: Metrics.medicalDetailsCardTop, height: Metrics.healthRowHeight) {
                column.textRow(nameWidth: 104, height: Metrics.healthRowHeight, separated: false)
            }

            column.headerBar(width: 40, top: Metrics.healthDataCardTop - Metrics.headerToCard)
            column.card(top: Metrics.healthDataCardTop, height: Metrics.healthRowHeight) {
                column.row(height: Metrics.healthRowHeight, separated: false, iconless: true) {
                    EmptyView()
                } name: {
                    column.rowText("HealthAccessGuide.Picture.DataAccess")
                }
            }
        }
    }

    // MARK: - Step 4: Sources

    /// Health's Sources: its Apps heading over the phone's apps, Pixfin among them, then the
    /// footnote under them, Research Studies and Devices, as the Simulator's Sources has them.
    private var sources: some View {
        let column = Self.pushedColumn
        return ZStack(alignment: .topLeading) {
            column.navigationBar(Text("HealthAccessGuide.Picture.Sources", bundle: .module))

            column.header("HealthAccessGuide.Picture.AppsHeader", top: Metrics.firstCardTop - Metrics.headerToCard)
            column.sourceAppsCard(top: Metrics.firstCardTop)
            footnote(column, under: Metrics.sourcesCardBottom, widths: [513])

            column.headerBar(width: 136, top: Metrics.researchCardTop - Metrics.headerToCard)
            column.card(top: Metrics.researchCardTop, height: Metrics.placeholderRowHeight) {
                column.bar(width: 38, color: Color(uiColor: .tertiaryLabel))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, HealthSettingsMockup.Metrics.textRowLeading)
                    .frame(height: Metrics.placeholderRowHeight)
            }
            footnote(column, under: Metrics.researchCardTop + Metrics.placeholderRowHeight, widths: [620, 460])

            column.headerBar(width: 61, top: Metrics.devicesCardTop - Metrics.headerToCard)
            column.card(top: Metrics.devicesCardTop, height: Metrics.placeholderRowHeight) {
                column.row(height: Metrics.placeholderRowHeight, separated: false) {
                    Image(systemName: "ipad")
                        .font(.system(size: 19))
                        .foregroundStyle(.tint)
                } name: {
                    column.bar(width: 60, color: Color(uiColor: .secondaryLabel))
                }
            }
        }
    }

    // MARK: - Step 5: Pixfin's Health access

    /// Pixfin's page in Health: the phone's, in the column, its footnotes each a line shorter for
    /// the width.
    private var pixfinHealth: some View {
        let column = Self.pushedColumn
        return ZStack(alignment: .topLeading) {
            column.navigationBar(Text(verbatim: "Pixfin"))

            column.buttonCard(top: Metrics.turnOffAllTop, barWidth: 96, color: .red)
            column.buttonCard(top: Metrics.changeAccessTop, barWidth: 118, color: .accentColor)

            column.headerBar(width: 190, top: Metrics.readHeaderTop)
            footnoteLines(column, top: Metrics.explanationTop, widths: [494])
            column.headerBar(width: 66, top: Metrics.activityHeaderTop)

            column.card(top: Metrics.stepsCardTop, height: HealthSettingsMockup.Metrics.rowHeight) {
                column.stepsRow
            }

            footnoteLines(column, top: Metrics.stepsFooterTop, widths: [420, 0, 506])

            column.card(top: Metrics.dataFromTop, height: HealthSettingsMockup.Metrics.rowHeight) {
                column.textRow(nameWidth: 170, separated: false)
            }
        }
    }

    // MARK: - Step 6: Steps

    /// Steps' access: the phone's, in the column.
    private var stepsAccess: some View {
        let column = Self.pushedColumn
        return ZStack(alignment: .topLeading) {
            column.navigationBar(Text("HealthAccessGuide.Picture.Steps", bundle: .module))

            column.header("HealthAccessGuide.Picture.DataAccessHeader", top: Metrics.firstCardTop - Metrics.headerToCard)
            column.accessCard(top: Metrics.firstCardTop)
        }
    }

    // MARK: - Footnotes

    /// A footnote's lines under a card whose foot is `cardBottom` down the screen.
    private func footnote(_ column: SettingsColumn, under cardBottom: CGFloat, widths: [CGFloat]) -> some View {
        footnoteLines(column, top: cardBottom + Metrics.footnoteDrop, widths: widths)
    }

    /// A footnote's lines from `top` down, in the iPad's 13 pt.
    private func footnoteLines(_ column: SettingsColumn, top: CGFloat, widths: [CGFloat]) -> some View {
        column.footnoteBars(
            top: top,
            widths: widths,
            lineHeight: Metrics.footnoteLineHeight,
            barHeight: Metrics.footnoteBarHeight
        )
    }

    // MARK: - Metrics

    /// Where everything sits on the 1032 x 1376 pt screen, measured off the recording. A row's own
    /// sizes are the phone's (`HealthSettingsMockup.Metrics`), which the recording matches.
    enum Metrics {

        static let screen = PadMockupGeometry.screen

        /// The share of the iPad's height every step's picture keeps (`Moment.visibleRange`).
        static let pictureShare: CGFloat = 0.56

        /// A stand-in row: its tile, and the length of the bar for its name.
        struct StandIn: Equatable {
            let symbol: String
            let tint: Color
            let nameWidth: CGFloat
        }

        // MARK: The sidebar

        /// The sidebar: down the screen's left 320 pt, under the status bar.
        static let sidebarWidth: CGFloat = 320

        /// Its search field: a 288 x 44 pt capsule 16 pt in and 85.4 pt down, the magnifier centred
        /// 38.2 pt in, the placeholder from 56 pt in, and the microphone centred 278.8 pt in.
        static let sidebarSearchField = CGRect(x: 16, y: 85.4, width: 288, height: 44)
        static let sidebarSearchGlyphCentreX: CGFloat = 38.2
        static let sidebarSearchPlaceholderLeading: CGFloat = 56
        static let sidebarSearchPlaceholderWidth: CGFloat = 52
        static let sidebarMicrophoneCentreX: CGFloat = 278.8

        /// The Apple Account: a 60 pt picture centred 61.5 pt in and 190.5 pt down, its name in 20 pt
        /// bold from 100 pt in, its middle 163 pt down, and under it three lines of 13 pt 18 pt apart.
        static let accountPictureCentre = CGPoint(x: 61.5, y: 190.5)
        static let accountPictureSize: CGFloat = 60
        static let accountTextLeading: CGFloat = 100
        static let accountNameCentreY: CGFloat = 163
        static let accountNameBar = CGSize(width: 136, height: 12)
        static let accountDetailCentreYs: [CGFloat] = [186, 204, 222]
        static let accountDetailWidths: [CGFloat] = [174, 158, 112]
        static let accountDetailBarHeight: CGFloat = 7

        /// The sections: 29 pt tiles centred 44 pt in and names in 17 pt from 67 pt in, the first row
        /// centred 276.6 pt down, each 52 pt below the last, and 10 pt more where a group starts.
        static let sidebarIconCentreX: CGFloat = 44
        static let sidebarNameLeading: CGFloat = 67
        static let sidebarNameWidth: CGFloat = 220
        static let sidebarFirstRowCentreY: CGFloat = 276.6
        static let sidebarRowPitch: CGFloat = 52
        static let sidebarGroupGap: CGFloat = 10

        /// The picked row's capsule: 288 x 52 pt from 16 pt in, round the row.
        static let selectionLeading: CGFloat = 16
        static let selectionSize = CGSize(width: 288, height: 52)

        /// The bar for General's name.
        static let generalNameWidth: CGFloat = 58

        /// Where the finger taps Apps: past its name, which stays in sight.
        static let sidebarTouchX: CGFloat = 170

        /// The sections in their groups, as the Simulator lists them, Apps and all: a suggestion
        /// Settings makes, the device's settings, Screen Time, Passcode and Privacy & Security, Game
        /// Center and iCloud, Apps, and Developer. A real iPad lists more, but its Apps is the same
        /// row, the same word, near the foot of the list.
        static let sidebarGroups: [[SidebarItem]] = [
            [.section(StandIn(symbol: "arrow.triangle.2.circlepath", tint: .blue, nameWidth: 199))],
            [
                .general,
                .section(StandIn(symbol: "accessibility", tint: .blue, nameWidth: 94)),
                .section(StandIn(symbol: "circle.lefthalf.filled", tint: .black, nameWidth: 91)),
                .section(StandIn(symbol: "camera.fill", tint: .gray, nameWidth: 58)),
                .section(StandIn(symbol: "apps.ipad", tint: .blue, nameWidth: 210)),
                .section(StandIn(symbol: "rectangle.split.3x1.fill", tint: .blue, nameWidth: 180)),
                .section(StandIn(symbol: "magnifyingglass", tint: .gray, nameWidth: 51)),
                .section(StandIn(symbol: "sparkles", tint: .indigo, nameWidth: 22)),
            ],
            [.section(StandIn(symbol: "hourglass", tint: .indigo, nameWidth: 93))],
            [
                .section(StandIn(symbol: "lock.fill", tint: .red, nameWidth: 71)),
                .section(StandIn(symbol: "hand.raised.fill", tint: .blue, nameWidth: 136)),
            ],
            [
                .section(StandIn(symbol: "gamecontroller.fill", tint: .gray, nameWidth: 100)),
                .section(StandIn(symbol: "icloud.fill", tint: .blue, nameWidth: 46)),
            ],
            [.apps],
            [.section(StandIn(symbol: "hammer.fill", tint: .gray, nameWidth: 75))],
        ]

        /// A section of the sidebar, and its middle's distance down the screen.
        struct PlacedSidebarItem {
            let item: SidebarItem
            let centreY: CGFloat
        }

        /// Every row of the sidebar, in order, where it sits.
        static let sidebarRows: [PlacedSidebarItem] = {
            var rows: [PlacedSidebarItem] = []
            var centreY = sidebarFirstRowCentreY
            for (index, group) in sidebarGroups.enumerated() {
                if index > 0 {
                    centreY += sidebarGroupGap
                }
                for item in group {
                    rows.append(PlacedSidebarItem(item: item, centreY: centreY))
                    centreY += sidebarRowPitch
                }
            }
            return rows
        }()

        /// Where `item`'s row's middle is down the screen.
        static func sidebarRowCentreY(_ item: SidebarItem) -> CGFloat {
            sidebarRows.first { $0.item == item }?.centreY ?? 0
        }

        /// Apps' icon: 5.5 pt squares 1.5 pt apart, in the icon's colours, row by row.
        static let appsIconSquare: CGFloat = 5.5
        static let appsIconSquareGap: CGFloat = 1.5
        static let appsIconColours: [Color] = [.green, .yellow, .orange, .red, .gray, .pink, .purple, .blue, .teal]

        // MARK: The column beside the sidebar

        /// The lists beside the sidebar: their cards' middle 676 pt in, the middle of the 712 pt
        /// column. On a screen Settings pushes they are 680 pt across, 16 pt in from the column's
        /// sides, their chevrons centred 24 pt in from their trailing edge; on one it shows first,
        /// 672 pt, 20 pt in, and 26 pt.
        static let columnMidX: CGFloat = 676
        static let pushedCardWidth: CGFloat = 680
        static let pushedChevronInset: CGFloat = 24
        static let topLevelCardWidth: CGFloat = 672
        static let topLevelChevronInset: CGFloat = 26

        /// The navigation bar: the back button a 44 pt circle centred 32 pt into the column and 54 pt
        /// down, level with the 17 pt semibold title.
        static let backButton = CGPoint(x: 352, y: 54)
        static let titleWidth: CGFloat = 260

        /// Where the finger taps a row of the column: past the longest of the names the steps tap,
        /// Data Access & Devices, which ends 530 pt in.
        static let columnTouchX: CGFloat = 600

        /// A pushed screen's first card, 141 pt down, and the 27 pt from a heading's top to the card
        /// under it, as on the phone.
        static let firstCardTop: CGFloat = 141
        static let headerToCard: CGFloat = 27

        /// A footnote: 13 pt lines 16 pt apart, drawn as 6 pt bars standing on their baselines, the
        /// first 20 pt under the card above it.
        static let footnoteLineHeight: CGFloat = 16
        static let footnoteBarHeight: CGFloat = 6
        static let footnoteDrop: CGFloat = 14

        /// General: the card at its head from 120.3 pt down, 187.2 pt tall, its 60 pt icon 20 pt in
        /// and 15.7 pt down with 13.5 pt corners; its name in 22 pt bold, the bar for it 78 x 12 pt
        /// with its middle 108.6 pt into the card; and two lines of 17 pt under it, their middles
        /// 139.3 and 161.8 pt in.
        static let generalHeaderCardTop: CGFloat = 120.3
        static let generalHeaderCardHeight: CGFloat = 187.2
        static let generalIconOrigin = CGPoint(x: 20, y: 15.7)
        static let generalIconSize: CGFloat = 60
        static let generalIconCornerRadius: CGFloat = 13.5
        static let generalTitleBar = CGRect(x: 20, y: 102.6, width: 78, height: 12)
        static let generalDescriptionWidths: [CGFloat] = [597, 337]
        static let generalDescriptionCentreYs: [CGFloat] = [139.3, 161.8]

        /// A card of General's rows: its top, and its rows.
        struct StandInCard {
            let top: CGFloat
            let rows: [StandIn]
        }

        /// General's rows in their cards: About, Screen Capture, six more, and VPN & Device
        /// Management, from 342.4, 429.4, 516.4 and 863.5 pt down.
        static let generalCards: [StandInCard] = [
            StandInCard(top: 342.4, rows: [StandIn(symbol: "info", tint: .gray, nameWidth: 44)]),
            StandInCard(top: 429.4, rows: [StandIn(symbol: "camera.viewfinder", tint: .gray, nameWidth: 116)]),
            StandInCard(top: 516.4, rows: [
                StandIn(symbol: "key.fill", tint: .gray, nameWidth: 157),
                StandIn(symbol: "book.closed.fill", tint: .blue, nameWidth: 75),
                StandIn(symbol: "textformat", tint: .gray, nameWidth: 40),
                StandIn(symbol: "keyboard.fill", tint: .gray, nameWidth: 69),
                StandIn(symbol: "globe", tint: .blue, nameWidth: 145),
                StandIn(symbol: "hand.point.up.left.fill", tint: .gray, nameWidth: 69),
            ]),
            StandInCard(top: 863.5, rows: [StandIn(symbol: "gear", tint: .gray, nameWidth: 208)]),
        ]

        /// The Apps list searched: the field in its navigation bar, 281.6 x 43.5 pt from 741 pt in
        /// and 31.6 pt down, having grown 40 pt left of where it rests, and the one result 120.3 pt
        /// down.
        static let searchField = CGRect(x: 741, y: 31.6, width: 281.6, height: 43.5)
        static let searchResultTop: CGFloat = 120.3

        /// Health's settings: rows of 53 pt, two of what Health may access from the first card's
        /// top, Medical Details' card from 302.4 pt, and the Data card from 411 pt.
        ///
        /// **Unlike the phone's, Medical Details is drawn**, and Health may access two things rather
        /// than three: the Simulator's list, which has room above the picture's fade.
        static let healthRowHeight: CGFloat = 53
        static let medicalDetailsCardTop: CGFloat = 302.4
        static let healthDataCardTop: CGFloat = 411

        /// Sources: the phone's apps from the first card's top in rows of 53 pt, then the
        /// Simulator's own: Research Studies' card 75.4 pt below them and Devices' 83.9 pt below
        /// that, each 60 pt tall.
        static var sourcesCardBottom: CGFloat {
            firstCardTop
                + CGFloat(HealthSettingsMockup.Metrics.sourceApps.count) * HealthSettingsMockup.Metrics.sourceRowHeight
        }

        static var researchCardTop: CGFloat {
            sourcesCardBottom + 75.4
        }

        static var devicesCardTop: CGFloat {
            researchCardTop + placeholderRowHeight + 83.9
        }

        static let placeholderRowHeight: CGFloat = 60

        /// Pixfin's page in Health: the phone's, 27 pt further up under the iPad's shorter status
        /// bar, with each footnote on the fewer lines the column's width sets it in.
        static let turnOffAllTop: CGFloat = 121
        static let changeAccessTop: CGFloat = 191
        static let readHeaderTop: CGFloat = 279
        static let explanationTop: CGFloat = 316
        static let activityHeaderTop: CGFloat = 350
        static let stepsCardTop: CGFloat = 377
        static let stepsFooterTop: CGFloat = 447
        static let dataFromTop: CGFloat = 508
    }
}
#endif
