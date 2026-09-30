#if os(iOS)
import SwiftUI
import UIKit

/// iOS Settings at one moment of turning on Steps for Pixfin, drawn for the Health access guide's
/// steps on an iPhone (`HealthAccessGuideSheet`). It is laid out at `PhoneMockupGeometry.screen`
/// and goes inside a `PhoneMockup`, as the widget how-to's screens do. An iPad's are
/// `PadHealthSettingsMockup`.
///
/// **Measured off a recording of iOS 27** on a 430 x 932 pt iPhone, from Pixfin's Go to Settings
/// to Steps' Full Access: Pixfin's own page in Settings, the Apps list searched for Health,
/// Health's settings, its Sources, Pixfin's Health access and Steps. `Metrics` holds the numbers.
///
/// **The path is longer than it looks from outside, and the pictures are why the guide has
/// them.** `openSettingsURLString` lands on Pixfin's own page, which in iOS 27 carries Siri,
/// Search, Notifications and Mobile Data but no Health row, so the reader has to go back to
/// Apps and find Health there. Without a picture of that first step, the second makes no sense.
///
/// **Other rows are stand-ins**, as on the widget how-to's screens: a tinted tile with a symbol
/// for the icon and a bar for the name, so no other company's icon or name ships in Pixfin, and
/// the rows a step is not about carry no words to translate. The rows the steps are about are
/// the real ones, in iOS's own words in each language, taken from the iOS 27 runtime: Health
/// (`PSSystemPolicy`), Data Access & Devices (`HealthSettingsSpecifiers`), Sources and its Apps
/// heading (`WellnessDashboard`), Steps (HealthKit's data types), and Health Data Access, None,
/// Limited Access and Full Access (`HealthUI`).
///
/// **Its lists are `SettingsColumn`'s**, the cards, rows and headings the iPad's pictures draw
/// too, here across the whole phone.
///
/// **In the reader's appearance**, as the system's own screens are: grouped backgrounds and
/// label colours.
struct HealthSettingsMockup: View {

    /// Which moment of the path the picture shows.
    enum Moment: CaseIterable {
        /// Pixfin's own page in Settings, a finger on the back button: step 1.
        case pixfinSettings
        /// The Apps list searched for Health, a finger on Health: step 2.
        case appsSearch
        /// Health's settings, a finger on Data Access & Devices: step 3.
        case healthSettings
        /// Health's Sources, a finger on Pixfin: step 4.
        case sources
        /// Pixfin's Health access, a finger on Steps: step 5.
        case pixfinHealth
        /// Steps' access, a finger on Full Access: step 6.
        case stepsAccess

        /// The stretch of the phone a step shows, as shares of its height from the top: from
        /// the top of the screen down far enough that the row the finger is on, and the hand
        /// under it, sit clear of the fade at the picture's foot, which takes its last fifth.
        /// Steps' is 0.52 rather than half the phone, which left the foot of the hand on Full
        /// Access in the fade.
        var visibleRange: ClosedRange<CGFloat> {
            switch self {
            case .pixfinSettings: 0...0.5
            case .appsSearch:     0...0.78
            case .healthSettings: 0...0.66
            case .sources:        0...0.78
            case .pixfinHealth:   0...0.7
            case .stepsAccess:    0...0.52
            }
        }

        /// Where the finger is, on the phone's screen.
        var touchPoint: CGPoint {
            switch self {
            case .pixfinSettings:
                Metrics.backButton
            case .appsSearch:
                CGPoint(x: 250, y: Metrics.searchResultTop + Metrics.rowHeight / 2)
            case .healthSettings:
                CGPoint(x: 250, y: Metrics.healthDataCardTop + Metrics.rowHeight / 2)
            case .sources:
                CGPoint(x: 250, y: Metrics.sourcesCardTop + (CGFloat(Metrics.pixfinSourceIndex) + 0.5) * Metrics.sourceRowHeight)
            case .pixfinHealth:
                CGPoint(x: 230, y: Metrics.stepsCardTop + Metrics.rowHeight / 2)
            case .stepsAccess:
                CGPoint(x: 230, y: Metrics.fullAccessTop + Metrics.accessRowHeight / 2)
            }
        }
    }

    let moment: Moment

    /// The lists' column: the whole phone, its cards 20 pt in from each side.
    private static let phoneColumn = SettingsColumn(
        midX: Metrics.screen.width / 2,
        cardWidth: Metrics.cardWidth,
        chevronCentreX: Metrics.chevronCentreX,
        backButton: Metrics.backButton,
        titleWidth: Metrics.titleWidth
    )

    private var column: SettingsColumn { Self.phoneColumn }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(uiColor: .systemGroupedBackground)

            switch moment {
            case .pixfinSettings: pixfinSettings
            case .appsSearch:     appsSearch
            case .healthSettings: healthSettings
            case .sources:        sources
            case .pixfinHealth:   pixfinHealth
            case .stepsAccess:    stepsAccess
            }

            StatusBarMockup(leading: .time, ink: .primary)

            TouchMark()
                .position(moment.touchPoint)
        }
        .frame(width: Metrics.screen.width, height: Metrics.screen.height)
    }

    // MARK: - Step 1: Pixfin's page in Settings

    /// Pixfin's own page: what it may access, none of it Health, then its language.
    private var pixfinSettings: some View {
        ZStack(alignment: .topLeading) {
            column.navigationBar(Text(verbatim: "Pixfin"))

            column.headerBar(width: 196, top: Metrics.pixfinAccessHeaderTop)
            column.card(top: Metrics.pixfinAccessCardTop, height: 3 * Metrics.rowHeight + Metrics.tallRowHeight) {
                column.standInRow(symbol: "sparkles", tint: .indigo, nameWidth: 34)
                column.standInRow(symbol: "magnifyingglass", tint: .gray, nameWidth: 58)
                column.standInRow(symbol: "bell.badge.fill", tint: .red, nameWidth: 106, height: Metrics.tallRowHeight, subtitleWidth: 24)
                column.standInRow(symbol: "antenna.radiowaves.left.and.right", tint: .green, nameWidth: 96, separated: false, toggle: true)
            }

            column.headerBar(width: 150, top: Metrics.pixfinLanguageHeaderTop)
            column.card(top: Metrics.pixfinLanguageCardTop, height: Metrics.rowHeight) {
                column.standInRow(symbol: "globe", tint: .blue, nameWidth: 82, separated: false)
            }
        }
    }

    // MARK: - Step 2: the Apps list, searched

    /// The Apps list with "Health" typed into its search field: the one result at the top, the
    /// field over the keyboard at the foot.
    private var appsSearch: some View {
        ZStack(alignment: .topLeading) {
            column.card(top: Metrics.searchResultTop, height: Metrics.rowHeight) {
                column.row(separated: false) {
                    column.healthIcon
                } name: {
                    column.rowText("HealthAccessGuide.Picture.Health")
                }
            }

            searchField
            keyboard
        }
    }

    /// The search field, with "Health" in it and the cancel button beside it.
    private var searchField: some View {
        ZStack(alignment: .topLeading) {
            column.searchField(frame: Metrics.searchField)

            Circle()
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                .overlay { Circle().strokeBorder(Color(uiColor: .separator), lineWidth: 0.5) }
                .overlay {
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.primary)
                }
                .frame(width: Metrics.searchCancelSize, height: Metrics.searchCancelSize)
                .position(Metrics.searchCancelCentre)
        }
    }

    /// The keyboard under the field: its three rows of letter keys and the row of 123, space
    /// and search. The keys carry no letters, since which letters depends on the reader's
    /// keyboard rather than their language.
    private var keyboard: some View {
        ZStack(alignment: .topLeading) {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                .fill(Color(uiColor: .systemGray5))
                .frame(width: Metrics.screen.width, height: Metrics.screen.height - Metrics.keyboardTop)
                .offset(y: Metrics.keyboardTop)

            ForEach(Metrics.keyRows.indices, id: \.self) { rowIndex in
                let row = Metrics.keyRows[rowIndex]
                let y = Metrics.keyRowCentres[rowIndex]
                ForEach(0..<row, id: \.self) { index in
                    let start = (Metrics.screen.width - CGFloat(row) * Metrics.keyPitch) / 2
                    key(width: Metrics.keyWidth)
                        .position(x: start + (CGFloat(index) + 0.5) * Metrics.keyPitch, y: y)
                }
            }

            // The shift and delete keys either side of the last row of letters.
            key(width: Metrics.wideKeyWidth, dim: true)
                .position(x: 27, y: Metrics.keyRowCentres[2])
            key(width: Metrics.wideKeyWidth, dim: true)
                .position(x: Metrics.screen.width - 27, y: Metrics.keyRowCentres[2])

            // 123, space, search.
            key(width: 97, dim: true)
                .position(x: 56, y: Metrics.keyRowCentres[3])
            key(width: 204)
                .position(x: 215, y: Metrics.keyRowCentres[3])
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(.tint)
                .overlay {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.white)
                }
                .frame(width: 97, height: Metrics.keyHeight)
                .position(x: Metrics.screen.width - 56, y: Metrics.keyRowCentres[3])
        }
    }

    /// A key: a rounded tile a shade off the keyboard, darker for the keys that are not letters.
    private func key(width: CGFloat, dim: Bool = false) -> some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(dim ? Color(uiColor: .systemGray3) : Color(uiColor: .secondarySystemGroupedBackground))
            .frame(width: width, height: Metrics.keyHeight)
    }

    // MARK: - Step 3: Health's settings

    /// Health's settings: what Health may access, and the Data card with
    /// Data Access & Devices in it.
    private var healthSettings: some View {
        ZStack(alignment: .topLeading) {
            column.navigationBar(Text("HealthAccessGuide.Picture.Health", bundle: .module))

            column.headerBar(width: 180, top: Metrics.healthAccessHeaderTop)
            column.card(top: Metrics.healthAccessCardTop, height: 2 * Metrics.rowHeight + Metrics.tallRowHeight) {
                column.standInRow(symbol: "sparkles", tint: .indigo, nameWidth: 34)
                column.standInRow(symbol: "magnifyingglass", tint: .gray, nameWidth: 58)
                column.standInRow(symbol: "bell.badge.fill", tint: .red, nameWidth: 106, height: Metrics.tallRowHeight, subtitleWidth: 176, separated: false)
            }

            column.headerBar(width: 40, top: Metrics.healthDataHeaderTop)
            column.card(top: Metrics.healthDataCardTop, height: Metrics.rowHeight) {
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

    /// Health's Sources: its Apps heading over the apps that have asked for Health data, Pixfin
    /// among them.
    private var sources: some View {
        ZStack(alignment: .topLeading) {
            column.navigationBar(Text("HealthAccessGuide.Picture.Sources", bundle: .module))

            column.header("HealthAccessGuide.Picture.AppsHeader", top: Metrics.sourcesHeaderTop)
            column.sourceAppsCard(top: Metrics.sourcesCardTop)
        }
    }

    // MARK: - Step 5: Pixfin's Health access

    /// Pixfin's page in Health: the switches for all of it, what Pixfin says it reads for, and
    /// Steps under Activity, at None.
    private var pixfinHealth: some View {
        ZStack(alignment: .topLeading) {
            column.navigationBar(Text(verbatim: "Pixfin"))

            column.buttonCard(top: Metrics.turnOffAllTop, barWidth: 96, color: .red)
            column.buttonCard(top: Metrics.changeAccessTop, barWidth: 118, color: .accentColor)

            column.headerBar(width: 190, top: Metrics.readHeaderTop)
            column.footnoteBars(top: Metrics.explanationTop, widths: [344, 150])
            column.headerBar(width: 66, top: Metrics.activityHeaderTop)

            column.card(top: Metrics.stepsCardTop, height: Metrics.rowHeight) {
                column.stepsRow
            }

            column.footnoteBars(top: Metrics.stepsFooterTop, widths: [330, 90, 0, 346, 160])

            column.card(top: Metrics.dataFromTop, height: Metrics.rowHeight) {
                column.textRow(nameWidth: 170, separated: false)
            }
        }
    }

    // MARK: - Step 6: Steps

    /// Steps' access: None, Limited Access, and Full Access, ticked, as the step leaves it.
    private var stepsAccess: some View {
        ZStack(alignment: .topLeading) {
            column.navigationBar(Text("HealthAccessGuide.Picture.Steps", bundle: .module))

            column.header("HealthAccessGuide.Picture.DataAccessHeader", top: Metrics.sourcesHeaderTop)
            column.accessCard(top: Metrics.sourcesCardTop)
        }
    }

    // MARK: - Metrics

    /// Where everything sits on the 430 x 932 pt screen, measured off the recording. The rows'
    /// sizes are an iPad's too (`PadHealthSettingsMockup`).
    enum Metrics {

        static let screen = PhoneMockupGeometry.screen

        /// The back button: a 44 pt circle centred 41 pt in and 81 pt down, level with the
        /// title, which is 17 pt semibold and centred across the screen.
        static let backButton = CGPoint(x: 41, y: 81)
        static let backButtonSize: CGFloat = 44
        static let titleWidth: CGFloat = 260

        /// The cards: 390 pt across, 20 pt in from each side, with 26 pt corners. Headings sit
        /// 40 pt in, where the rows' words start on a card of words alone.
        static let cardWidth: CGFloat = 390
        static let cardCornerRadius: CGFloat = 26

        /// A row is 52 pt tall, or 72 pt with a line of detail under its name. Its icon is a
        /// 29 pt tile with 7 pt corners, centred 32 pt into the card, and its name starts 60 pt
        /// in, or 20 pt in on a card of words alone. Names are 17 pt, or a 9 pt bar; a stand-in's
        /// glyph is 15 pt on its tile; the chevron is 14 pt semibold, centred 363 pt in.
        static let rowHeight: CGFloat = 52
        static let tallRowHeight: CGFloat = 72
        static let iconSize: CGFloat = 29
        static let iconCornerRadius: CGFloat = 7
        static let iconCentreX: CGFloat = 32
        static let nameLeading: CGFloat = 60
        static let textRowLeading: CGFloat = 20
        static let nameFontSize: CGFloat = 17
        static let nameBarHeight: CGFloat = 9
        static let standInGlyphSize: CGFloat = 15
        static let chevronSize: CGFloat = 14
        static let chevronCentreX: CGFloat = 363

        /// Pixfin's page: its access heading, the card of four rows from 155 pt down, then the
        /// language heading and its card.
        static let pixfinAccessHeaderTop: CGFloat = 125
        static let pixfinAccessCardTop: CGFloat = 155
        static let pixfinLanguageHeaderTop: CGFloat = 410
        static let pixfinLanguageCardTop: CGFloat = 440

        /// The search: its one result from 95 pt down, the field over the keyboard, 48 pt tall
        /// and 8 pt in, the cancel button beside it, and the keyboard from 613 pt down, its rows
        /// of 46 pt keys 42.4 pt apart.
        static let searchResultTop: CGFloat = 95
        static let searchField = CGRect(x: 8, y: 553, width: 354, height: 48)
        static let searchCancelCentre = CGPoint(x: 398, y: 578)
        static let searchCancelSize: CGFloat = 48
        static let keyboardTop: CGFloat = 613
        static let keyRows = [10, 9, 7]
        static let keyRowCentres: [CGFloat] = [659, 714, 771, 827]
        static let keyPitch: CGFloat = 42.4
        static let keyWidth: CGFloat = 38
        static let wideKeyWidth: CGFloat = 46
        static let keyHeight: CGFloat = 46

        /// Health's settings: what Health may access, the Data card with
        /// Data Access & Devices, and the Health Checklist's card under it.
        static let healthAccessHeaderTop: CGFloat = 142
        static let healthAccessCardTop: CGFloat = 169
        ///
        /// **Medical Details is left out**, which is the one place the picture is not the
        /// screen: its card sits between Health's access and the Data card, and drawn in it
        /// pushed Data Access & Devices down into the picture's faded foot. The Data card takes
        /// its place, where the row the step is about reads clearly.
        static let healthDataHeaderTop: CGFloat = 377
        static let healthDataCardTop: CGFloat = 403
        static let checklistCardTop: CGFloat = 491

        /// Sources: its Apps heading, and the card of apps from 169 pt down in rows of 53 pt,
        /// Pixfin among them where the list's alphabetical order puts it.
        static let sourcesHeaderTop: CGFloat = 142
        static let sourcesCardTop: CGFloat = 169
        static let sourceRowHeight: CGFloat = 53

        /// Another app in Sources: its tile and the length of its name. `nil` is Pixfin.
        struct SourceApp {
            let symbol: String
            let tint: Color
            let nameWidth: CGFloat
        }

        static let sourceApps: [SourceApp?] = [
            SourceApp(symbol: "clock.fill", tint: .gray, nameWidth: 46),
            SourceApp(symbol: "mountain.2.fill", tint: .indigo, nameWidth: 96),
            SourceApp(symbol: "circle.circle", tint: .green, nameWidth: 60),
            SourceApp(symbol: "heart.fill", tint: .pink, nameWidth: 58),
            SourceApp(symbol: "figure.run", tint: .orange, nameWidth: 112),
            SourceApp(symbol: "leaf.fill", tint: .teal, nameWidth: 70),
            nil,
            SourceApp(symbol: "bed.double.fill", tint: .purple, nameWidth: 46),
        ]

        static var pixfinSourceIndex: Int {
            sourceApps.firstIndex { $0 == nil } ?? 0
        }

        /// Pixfin's page in Health: the two cards of switches, the reading heading and what
        /// Pixfin says it reads for, the Activity heading, the Steps card, its footnote, and the
        /// card of Pixfin's own data.
        static let turnOffAllTop: CGFloat = 148
        static let changeAccessTop: CGFloat = 218
        static let readHeaderTop: CGFloat = 306
        static let explanationTop: CGFloat = 343
        static let activityHeaderTop: CGFloat = 397
        static let stepsCardTop: CGFloat = 424
        static let stepsFooterTop: CGFloat = 494
        static let dataFromTop: CGFloat = 603

        /// Steps: None's row is 52 pt, Limited Access and Full Access 61 pt, with a line of
        /// dates under each.
        static let accessRowHeight: CGFloat = 61
        static var fullAccessTop: CGFloat {
            sourcesCardTop + rowHeight + accessRowHeight
        }
    }
}
#endif
