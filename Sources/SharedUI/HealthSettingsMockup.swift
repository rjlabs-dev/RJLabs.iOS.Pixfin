#if os(iOS)
import SwiftUI
import UIKit

/// iOS Settings at one moment of turning on Steps for Pixfin, drawn for the Health access guide's
/// steps (`HealthAccessGuideSheet`). It is laid out at `PhoneMockupGeometry.screen` and goes
/// inside a `PhoneMockup`, as the widget how-to's screens do.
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
        var visibleRange: ClosedRange<CGFloat> {
            switch self {
            case .pixfinSettings: 0...0.5
            case .appsSearch:     0...0.78
            case .healthSettings: 0...0.66
            case .sources:        0...0.78
            case .pixfinHealth:   0...0.7
            case .stepsAccess:    0...0.5
            }
        }
    }

    let moment: Moment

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
                .position(touchPoint)
        }
        .frame(width: Metrics.screen.width, height: Metrics.screen.height)
    }

    /// Where the finger is.
    private var touchPoint: CGPoint {
        switch moment {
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

    // MARK: - Step 1: Pixfin's page in Settings

    /// Pixfin's own page: what it may access, none of it Health, then its language.
    private var pixfinSettings: some View {
        ZStack(alignment: .topLeading) {
            navigationBar(Text(verbatim: "Pixfin"))

            headerBar(width: 196, top: Metrics.pixfinAccessHeaderTop)
            card(top: Metrics.pixfinAccessCardTop, height: 3 * Metrics.rowHeight + Metrics.tallRowHeight) {
                standInRow(symbol: "sparkles", tint: .indigo, nameWidth: 34)
                standInRow(symbol: "magnifyingglass", tint: .gray, nameWidth: 58)
                standInRow(symbol: "bell.badge.fill", tint: .red, nameWidth: 106, height: Metrics.tallRowHeight, subtitleWidth: 24)
                standInRow(symbol: "antenna.radiowaves.left.and.right", tint: .green, nameWidth: 96, separated: false, toggle: true)
            }

            headerBar(width: 150, top: Metrics.pixfinLanguageHeaderTop)
            card(top: Metrics.pixfinLanguageCardTop, height: Metrics.rowHeight) {
                standInRow(symbol: "globe", tint: .blue, nameWidth: 82, separated: false)
            }
        }
    }

    // MARK: - Step 2: the Apps list, searched

    /// The Apps list with "Health" typed into its search field: the one result at the top, the
    /// field over the keyboard at the foot.
    private var appsSearch: some View {
        ZStack(alignment: .topLeading) {
            card(top: Metrics.searchResultTop, height: Metrics.rowHeight) {
                row(separated: false) {
                    healthIcon
                } name: {
                    rowText("HealthAccessGuide.Picture.Health")
                }
            }

            searchField
            keyboard
        }
    }

    /// The search field, with "Health" in it and the cancel button beside it.
    private var searchField: some View {
        ZStack(alignment: .topLeading) {
            Capsule()
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                .overlay { Capsule().strokeBorder(Color(uiColor: .separator), lineWidth: 0.5) }
                .overlay(alignment: .leading) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(.primary)
                        Text("HealthAccessGuide.Picture.Health", bundle: .module)
                            .font(.system(size: 17))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Capsule()
                            .fill(.tint)
                            .frame(width: 2, height: 22)
                        Spacer(minLength: 0)
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 17))
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 14)
                }
                .frame(width: Metrics.searchField.width, height: Metrics.searchField.height)
                .position(x: Metrics.searchField.midX, y: Metrics.searchField.midY)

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
            navigationBar(Text("HealthAccessGuide.Picture.Health", bundle: .module))

            headerBar(width: 180, top: Metrics.healthAccessHeaderTop)
            card(top: Metrics.healthAccessCardTop, height: 2 * Metrics.rowHeight + Metrics.tallRowHeight) {
                standInRow(symbol: "sparkles", tint: .indigo, nameWidth: 34)
                standInRow(symbol: "magnifyingglass", tint: .gray, nameWidth: 58)
                standInRow(symbol: "bell.badge.fill", tint: .red, nameWidth: 106, height: Metrics.tallRowHeight, subtitleWidth: 176, separated: false)
            }

            headerBar(width: 40, top: Metrics.healthDataHeaderTop)
            card(top: Metrics.healthDataCardTop, height: Metrics.rowHeight) {
                row(separated: false, iconless: true) {
                    EmptyView()
                } name: {
                    rowText("HealthAccessGuide.Picture.DataAccess")
                }
            }

            card(top: Metrics.checklistCardTop, height: Metrics.rowHeight) {
                bar(width: 170, color: .accentColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, Metrics.textRowLeading)
                    .frame(height: Metrics.rowHeight)
            }
        }
    }

    // MARK: - Step 4: Sources

    /// Health's Sources: its Apps heading over the apps that have asked for Health data, Pixfin
    /// among them.
    private var sources: some View {
        ZStack(alignment: .topLeading) {
            navigationBar(Text("HealthAccessGuide.Picture.Sources", bundle: .module))

            header("HealthAccessGuide.Picture.AppsHeader", top: Metrics.sourcesHeaderTop)
            card(top: Metrics.sourcesCardTop, height: CGFloat(Metrics.sourceApps.count) * Metrics.sourceRowHeight) {
                ForEach(Metrics.sourceApps.indices, id: \.self) { index in
                    let app = Metrics.sourceApps[index]
                    let separated = index < Metrics.sourceApps.count - 1
                    if let app {
                        standInRow(symbol: app.symbol, tint: app.tint, nameWidth: app.nameWidth, height: Metrics.sourceRowHeight, separated: separated)
                    } else {
                        row(height: Metrics.sourceRowHeight, separated: separated) {
                            Image.pixfinAppIcon
                                .resizable()
                                .interpolation(.high)
                                .clipShape(RoundedRectangle(cornerRadius: Metrics.iconCornerRadius, style: .continuous))
                        } name: {
                            Text(verbatim: "Pixfin")
                                .font(.system(size: Metrics.nameFontSize))
                                .foregroundStyle(.primary)
                                .fixedSize()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Step 5: Pixfin's Health access

    /// Pixfin's page in Health: the switches for all of it, what Pixfin says it reads for, and
    /// Steps under Activity, at None.
    private var pixfinHealth: some View {
        ZStack(alignment: .topLeading) {
            navigationBar(Text(verbatim: "Pixfin"))

            card(top: Metrics.turnOffAllTop, height: Metrics.rowHeight) {
                bar(width: 96, color: .red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, Metrics.textRowLeading)
                    .frame(height: Metrics.rowHeight)
            }
            card(top: Metrics.changeAccessTop, height: Metrics.rowHeight) {
                bar(width: 118, color: .accentColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, Metrics.textRowLeading)
                    .frame(height: Metrics.rowHeight)
            }

            headerBar(width: 190, top: Metrics.readHeaderTop)
            footnoteBars(top: Metrics.explanationTop, widths: [344, 150])
            headerBar(width: 66, top: Metrics.activityHeaderTop)

            card(top: Metrics.stepsCardTop, height: Metrics.rowHeight) {
                row(separated: false) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.orange)
                } name: {
                    HStack(spacing: 8) {
                        rowText("HealthAccessGuide.Picture.Steps")
                        Spacer(minLength: 8)
                        Text("HealthAccessGuide.Picture.None", bundle: .module)
                            .font(.system(size: Metrics.nameFontSize))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .padding(.trailing, Metrics.cardWidth - Metrics.chevronCentreX + 14)
                }
            }

            footnoteBars(top: Metrics.stepsFooterTop, widths: [330, 90, 0, 346, 160])

            card(top: Metrics.dataFromTop, height: Metrics.rowHeight) {
                textRow(nameWidth: 170, separated: false)
            }
        }
    }

    // MARK: - Step 6: Steps

    /// Steps' access: None, Limited Access, and Full Access, ticked, as the step leaves it -
    /// the tick shows the choice to make rather than the None the reader will find there.
    private var stepsAccess: some View {
        ZStack(alignment: .topLeading) {
            navigationBar(Text("HealthAccessGuide.Picture.Steps", bundle: .module))

            header("HealthAccessGuide.Picture.DataAccessHeader", top: Metrics.sourcesHeaderTop)
            card(top: Metrics.sourcesCardTop, height: Metrics.rowHeight + 2 * Metrics.accessRowHeight) {
                accessRow("HealthAccessGuide.Picture.None", subtitleWidth: nil, checked: false, height: Metrics.rowHeight)
                accessRow("HealthAccessGuide.Picture.Limited", subtitleWidth: 250, checked: false, height: Metrics.accessRowHeight)
                accessRow("HealthAccessGuide.Picture.Full", subtitleWidth: 110, checked: true, height: Metrics.accessRowHeight, separated: false)
            }
        }
    }

    /// A choice of access: its name in iOS's words, a bar for the dates under it, and the tick
    /// on the one chosen.
    private func accessRow(
        _ key: LocalizedStringKey,
        subtitleWidth: CGFloat?,
        checked: Bool,
        height: CGFloat,
        separated: Bool = true
    ) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 8) {
                rowText(key)
                if let subtitleWidth {
                    bar(width: subtitleWidth, color: Color(uiColor: .tertiaryLabel))
                }
            }
            Spacer(minLength: 8)
            if checked {
                Image(systemName: "checkmark")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.tint)
            }
        }
        .padding(.leading, Metrics.textRowLeading)
        .padding(.trailing, 22)
        .frame(width: Metrics.cardWidth, height: height)
        .overlay(alignment: .bottomTrailing) {
            if separated {
                separator(leading: Metrics.textRowLeading)
            }
        }
    }

    // MARK: - Shared pieces

    /// The navigation bar: the back button in its glass circle, and the screen's title.
    private func navigationBar(_ title: Text) -> some View {
        ZStack(alignment: .topLeading) {
            Circle()
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                .overlay { Circle().strokeBorder(Color(uiColor: .separator), lineWidth: 0.5) }
                .shadow(color: .black.opacity(0.08), radius: 4, y: 1)
                .overlay {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.primary)
                }
                .frame(width: Metrics.backButtonSize, height: Metrics.backButtonSize)
                .position(Metrics.backButton)

            title
                .font(.system(size: Metrics.nameFontSize, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .frame(width: Metrics.titleWidth)
                .position(x: Metrics.screen.width / 2, y: Metrics.backButton.y)
        }
    }

    /// A section's heading in iOS's words.
    private func header(_ key: LocalizedStringKey, top: CGFloat) -> some View {
        Text(key, bundle: .module)
            .font(.system(size: Metrics.nameFontSize, weight: .semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .modifier(TopLeadingPlacement(x: Metrics.headerLeading, y: top))
    }

    /// A bar where a section's heading would be.
    private func headerBar(width: CGFloat, top: CGFloat) -> some View {
        bar(width: width, color: Color(uiColor: .secondaryLabel))
            .modifier(TopLeadingPlacement(x: Metrics.headerLeading, y: top + 6))
    }

    /// Bars where a footnote's lines would be, 20 pt apart; a width of 0 is a blank line.
    private func footnoteBars(top: CGFloat, widths: [CGFloat]) -> some View {
        ForEach(widths.indices, id: \.self) { index in
            if widths[index] > 0 {
                Capsule()
                    .fill(Color(uiColor: .tertiaryLabel))
                    .frame(width: widths[index], height: 7)
                    .modifier(TopLeadingPlacement(x: Metrics.headerLeading, y: top + CGFloat(index) * 20))
            }
        }
    }

    /// A card of rows from `top` down, `height` tall, 20 pt in from each side.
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

    /// A row: its icon, its name, the chevron that opens a screen of its own, and the hairline
    /// under it.
    private func row(
        height: CGFloat = Metrics.rowHeight,
        separated: Bool,
        iconless: Bool = false,
        @ViewBuilder icon: () -> some View,
        @ViewBuilder name: () -> some View
    ) -> some View {
        ZStack(alignment: .leading) {
            if !iconless {
                icon()
                    .frame(width: Metrics.iconSize, height: Metrics.iconSize)
                    .position(x: Metrics.iconCentreX, y: height / 2)
            }
            name()
                .padding(.leading, iconless ? Metrics.textRowLeading : Metrics.nameLeading)
            chevron
                .position(x: Metrics.chevronCentreX, y: height / 2)
        }
        .frame(width: Metrics.cardWidth, height: height)
        .overlay(alignment: .bottomTrailing) {
            if separated {
                separator(leading: iconless ? Metrics.textRowLeading : Metrics.nameLeading)
            }
        }
    }

    /// A stand-in row: a tile and a bar for another app's or setting's icon and name, a second
    /// bar under it where the row has a line of detail, and a switch where it has one.
    private func standInRow(
        symbol: String,
        tint: Color,
        nameWidth: CGFloat,
        height: CGFloat = Metrics.rowHeight,
        subtitleWidth: CGFloat? = nil,
        separated: Bool = true,
        toggle: Bool = false
    ) -> some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: Metrics.iconCornerRadius, style: .continuous)
                .fill(tint.gradient)
                .overlay {
                    Image(systemName: symbol)
                        .font(.system(size: Metrics.standInGlyphSize, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: Metrics.iconSize, height: Metrics.iconSize)
                .position(x: Metrics.iconCentreX, y: height / 2)

            VStack(alignment: .leading, spacing: 9) {
                bar(width: nameWidth, color: Color(uiColor: .secondaryLabel))
                if let subtitleWidth {
                    bar(width: subtitleWidth, color: Color(uiColor: .tertiaryLabel))
                }
            }
            .padding(.leading, Metrics.nameLeading)

            if toggle {
                Capsule()
                    .fill(Color.green)
                    .overlay(alignment: .trailing) {
                        Circle().fill(.white).padding(2)
                    }
                    .frame(width: 63, height: 28)
                    .position(x: Metrics.cardWidth - 50, y: height / 2)
            } else {
                chevron
                    .position(x: Metrics.chevronCentreX, y: height / 2)
            }
        }
        .frame(width: Metrics.cardWidth, height: height)
        .overlay(alignment: .bottomTrailing) {
            if separated {
                separator(leading: Metrics.nameLeading)
            }
        }
    }

    /// A row of words alone: a bar for them and the chevron.
    private func textRow(nameWidth: CGFloat, separated: Bool = true) -> some View {
        row(separated: separated, iconless: true) {
            EmptyView()
        } name: {
            bar(width: nameWidth, color: Color(uiColor: .secondaryLabel))
        }
    }

    /// Health's own icon: a pink heart on white.
    private var healthIcon: some View {
        RoundedRectangle(cornerRadius: Metrics.iconCornerRadius, style: .continuous)
            .fill(.white)
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.iconCornerRadius, style: .continuous)
                    .strokeBorder(.black.opacity(0.08), lineWidth: 0.5)
            }
            .overlay {
                Image(systemName: "heart.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(.pink)
                    .offset(y: -2)
            }
    }

    /// A row's name in iOS's words.
    private func rowText(_ key: LocalizedStringKey) -> some View {
        Text(key, bundle: .module)
            .font(.system(size: Metrics.nameFontSize))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    /// A bar where words would be.
    private func bar(width: CGFloat, color: Color) -> some View {
        Capsule()
            .fill(color)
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
            .frame(width: Metrics.cardWidth - 20 - leading, height: 1.0 / 3.0)
            .padding(.trailing, 20)
    }

    // MARK: - Metrics

    /// Where everything sits on the 430 x 932 pt screen, measured off the recording.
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
        static let headerLeading: CGFloat = 40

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

/// Places a view with its top-leading corner `x` points in and `y` points down on a screen's
/// `ZStack`.
private struct TopLeadingPlacement: ViewModifier {

    let x: CGFloat
    let y: CGFloat

    func body(content: Content) -> some View {
        content
            .fixedSize()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.leading, x)
            .padding(.top, y)
    }
}
#endif
