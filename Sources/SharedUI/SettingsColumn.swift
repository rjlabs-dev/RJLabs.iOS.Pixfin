#if os(iOS)
import SwiftUI
import UIKit

/// A column of iOS Settings' grouped lists, drawn for the Health access guide's pictures: the whole
/// of an iPhone's screen (`HealthSettingsMockup`), the column beside an iPad's sidebar
/// (`PadHealthSettingsMockup`), or an iPhone Duo's, folded or open (`DuoHealthSettingsMockup`).
///
/// **The pieces every screen of the path is made of**, drawn where the column puts them: the
/// navigation bar, the headings and footnotes, and cards of rows, the rows a step is not about as
/// stand-ins and the ones it is about in iOS's own words. They are laid out on the screen the
/// column is in, in its points, as the pictures' screens are.
///
/// **One size of row on both devices.** The recordings of iOS 27 and iPadOS 27 put a row's icon,
/// name and chevron the same distances into a card, in the same 17 pt, so a column is only where
/// its cards sit and how wide they are: 390 pt across the phone, and beside the iPad's sidebar 680
/// pt on a screen Settings pushes, or 672 pt on one it shows first, whose margins are wider. The
/// sizes are `HealthSettingsMockup.Metrics`, measured off the phone's recording.
@MainActor
struct SettingsColumn {

    /// The cards' middle across the screen, and how wide they are.
    let midX: CGFloat
    let cardWidth: CGFloat

    /// How far into a card a row's chevron's middle is.
    let chevronCentreX: CGFloat

    /// The back button's middle, level with the screen's title, and how wide the title may run.
    let backButton: CGPoint
    let titleWidth: CGFloat

    /// The back button's width: the phone's 44 pt, or the 48 pt an iPhone Duo draws.
    var backButtonSize: CGFloat = HealthSettingsMockup.Metrics.backButtonSize

    /// Where a title starting at the leading edge starts, and its middle's distance down the
    /// screen: a folded iPhone Duo's, which sits top-left over the list while its back button
    /// stands in the column down the right. `nil` centres the title over the column, level with
    /// the back button, as every other screen does.
    var titleLeadingOrigin: CGPoint?

    /// Where a heading's and a footnote's words start across the screen: as far into the column as
    /// a card of words alone starts its rows' words.
    var headerLeading: CGFloat {
        midX - cardWidth / 2 + Metrics.textRowLeading
    }

    private typealias Metrics = HealthSettingsMockup.Metrics

    // MARK: - The navigation bar

    /// The navigation bar: the back button in its glass circle, and the screen's title.
    func navigationBar(_ title: Text) -> some View {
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
                .frame(width: backButtonSize, height: backButtonSize)
                .position(backButton)

            self.title(title)
        }
    }

    /// The screen's title alone, centred over the column level with where the back button goes, or
    /// from `titleLeadingOrigin` where the column has one: a list Settings shows first has no back
    /// button.
    func title(_ title: Text) -> some View {
        let styled = title
            .font(.system(size: Metrics.nameFontSize, weight: .semibold))
            .foregroundStyle(.primary)
            .lineLimit(1)
        let alignment: Alignment = titleLeadingOrigin == nil ? .center : .leading
        let centre = titleLeadingOrigin.map { CGPoint(x: $0.x + titleWidth / 2, y: $0.y) }
            ?? CGPoint(x: midX, y: backButton.y)
        return styled
            .frame(width: titleWidth, alignment: alignment)
            .position(centre)
    }

    // MARK: - Headings and footnotes

    /// A section's heading in iOS's words, from `top` down.
    func header(_ key: LocalizedStringKey, top: CGFloat) -> some View {
        Text(key, bundle: .module)
            .font(.system(size: Metrics.nameFontSize, weight: .semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .modifier(TopLeadingPlacement(x: headerLeading, y: top))
    }

    /// A bar where a section's heading would be.
    func headerBar(width: CGFloat, top: CGFloat) -> some View {
        bar(width: width, color: Color(uiColor: .secondaryLabel))
            .modifier(TopLeadingPlacement(x: headerLeading, y: top + 6))
    }

    /// Bars `barHeight` tall where a footnote's lines would be, `lineHeight` apart from `top` down; a
    /// width of 0 is a blank line. The phone's footnotes run 20 pt apart; an iPad sets its in 13 pt,
    /// 16 pt apart.
    func footnoteBars(
        top: CGFloat,
        widths: [CGFloat],
        lineHeight: CGFloat = 20,
        barHeight: CGFloat = 7
    ) -> some View {
        ForEach(widths.indices, id: \.self) { index in
            if widths[index] > 0 {
                Capsule()
                    .fill(Color(uiColor: .tertiaryLabel))
                    .frame(width: widths[index], height: barHeight)
                    .modifier(TopLeadingPlacement(x: headerLeading, y: top + CGFloat(index) * lineHeight))
            }
        }
    }

    // MARK: - Cards

    /// A card of rows from `top` down, `height` tall, across the column.
    func card(top: CGFloat, height: CGFloat, @ViewBuilder rows: () -> some View) -> some View {
        VStack(spacing: 0) {
            rows()
        }
        .frame(width: cardWidth, height: height, alignment: .top)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: Metrics.cardCornerRadius, style: .continuous)
        )
        .position(x: midX, y: top + height / 2)
    }

    /// A card holding one button: a bar in the button's colour where its words would be.
    func buttonCard(top: CGFloat, barWidth: CGFloat, color: Color) -> some View {
        card(top: top, height: Metrics.rowHeight) {
            bar(width: barWidth, color: color)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, Metrics.textRowLeading)
                .frame(height: Metrics.rowHeight)
        }
    }

    /// Health's Sources: the apps that have asked for Health data, in rows of 53 pt, Pixfin among
    /// them where the list's alphabetical order puts it.
    func sourceAppsCard(top: CGFloat) -> some View {
        card(top: top, height: CGFloat(Metrics.sourceApps.count) * Metrics.sourceRowHeight) {
            ForEach(Metrics.sourceApps.indices, id: \.self) { index in
                let app = Metrics.sourceApps[index]
                let separated = index < Metrics.sourceApps.count - 1
                if let app {
                    standInRow(
                        symbol: app.symbol,
                        tint: app.tint,
                        nameWidth: app.nameWidth,
                        height: Metrics.sourceRowHeight,
                        separated: separated
                    )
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

    /// Steps' access: None, Limited Access, and Full Access, ticked, as the step leaves it - the
    /// tick shows the choice to make rather than the None the reader will find there.
    func accessCard(top: CGFloat) -> some View {
        card(top: top, height: Metrics.rowHeight + 2 * Metrics.accessRowHeight) {
            accessRow("HealthAccessGuide.Picture.None", subtitleWidth: nil, checked: false, height: Metrics.rowHeight)
            accessRow("HealthAccessGuide.Picture.Limited", subtitleWidth: 250, checked: false, height: Metrics.accessRowHeight)
            accessRow(
                "HealthAccessGuide.Picture.Full",
                subtitleWidth: 110,
                checked: true,
                height: Metrics.accessRowHeight,
                separated: false
            )
        }
    }

    // MARK: - Rows

    /// A row: its icon, its name, the chevron that opens a screen of its own, and the hairline under
    /// it.
    func row(
        height: CGFloat = HealthSettingsMockup.Metrics.rowHeight,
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
                .position(x: chevronCentreX, y: height / 2)
        }
        .frame(width: cardWidth, height: height)
        .overlay(alignment: .bottomTrailing) {
            if separated {
                separator(leading: iconless ? Metrics.textRowLeading : Metrics.nameLeading)
            }
        }
    }

    /// A stand-in row: a tile and a bar for another app's or setting's icon and name, a second bar
    /// under it where the row has a line of detail, and a switch where it has one.
    func standInRow(
        symbol: String,
        tint: Color,
        nameWidth: CGFloat,
        height: CGFloat = HealthSettingsMockup.Metrics.rowHeight,
        subtitleWidth: CGFloat? = nil,
        separated: Bool = true,
        toggle: Bool = false
    ) -> some View {
        ZStack(alignment: .leading) {
            standInTile(symbol: symbol, tint: tint)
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
                    .position(x: cardWidth - 50, y: height / 2)
            } else {
                chevron
                    .position(x: chevronCentreX, y: height / 2)
            }
        }
        .frame(width: cardWidth, height: height)
        .overlay(alignment: .bottomTrailing) {
            if separated {
                separator(leading: Metrics.nameLeading)
            }
        }
    }

    /// A row of words alone: a bar for them and the chevron.
    func textRow(nameWidth: CGFloat, height: CGFloat = HealthSettingsMockup.Metrics.rowHeight, separated: Bool = true) -> some View {
        row(height: height, separated: separated, iconless: true) {
            EmptyView()
        } name: {
            bar(width: nameWidth, color: Color(uiColor: .secondaryLabel))
        }
    }

    /// Steps in Pixfin's Health access: HealthKit's flame for Activity, its name, and the access
    /// Pixfin has to it, None, before the chevron.
    var stepsRow: some View {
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
            .padding(.trailing, cardWidth - chevronCentreX + 14)
        }
    }

    /// A choice of access: its name in iOS's words, a bar for the dates under it, and the tick on
    /// the one chosen.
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
        .frame(width: cardWidth, height: height)
        .overlay(alignment: .bottomTrailing) {
            if separated {
                separator(leading: Metrics.textRowLeading)
            }
        }
    }

    // MARK: - Small pieces

    /// The search field of Settings' Apps list with "Health" typed into it, the caret after it and
    /// the button that clears it, filling `frame`: over the keyboard on an iPhone, in the navigation
    /// bar on an iPad.
    func searchField(frame: CGRect) -> some View {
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
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
    }

    /// The button beside the Apps list's search field that ends the search, `size` across with its
    /// middle at `centre`: over the keyboard on an iPhone, at the foot of the column on an open
    /// iPhone Duo.
    func searchCancelButton(centre: CGPoint, size: CGFloat) -> some View {
        Circle()
            .fill(Color(uiColor: .secondarySystemGroupedBackground))
            .overlay { Circle().strokeBorder(Color(uiColor: .separator), lineWidth: 0.5) }
            .overlay {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.primary)
            }
            .frame(width: size, height: size)
            .position(centre)
    }

    /// Settings' own icon for Apps, in the sidebar an iPad and an open iPhone Duo list their
    /// sections in: nine coloured squares on a violet tile.
    var appsIcon: some View {
        typealias Pad = PadHealthSettingsMockup.Metrics
        return RoundedRectangle(cornerRadius: Metrics.iconCornerRadius, style: .continuous)
            .fill(Color.indigo.gradient)
            .overlay {
                VStack(spacing: Pad.appsIconSquareGap) {
                    ForEach(0..<3, id: \.self) { row in
                        HStack(spacing: Pad.appsIconSquareGap) {
                            ForEach(0..<3, id: \.self) { column in
                                RoundedRectangle(cornerRadius: 1, style: .continuous)
                                    .fill(Pad.appsIconColours[row * 3 + column])
                                    .frame(width: Pad.appsIconSquare, height: Pad.appsIconSquare)
                            }
                        }
                    }
                }
            }
            .frame(width: Metrics.iconSize, height: Metrics.iconSize)
    }

    /// Health's own icon: a pink heart on white.
    var healthIcon: some View {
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

    /// A stand-in's icon: a tile of `tint` with `symbol` in white.
    func standInTile(symbol: String, tint: Color) -> some View {
        RoundedRectangle(cornerRadius: Metrics.iconCornerRadius, style: .continuous)
            .fill(tint.gradient)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: Metrics.standInGlyphSize, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: Metrics.iconSize, height: Metrics.iconSize)
    }

    /// A row's name in iOS's words.
    func rowText(_ key: LocalizedStringKey) -> some View {
        Text(key, bundle: .module)
            .font(.system(size: Metrics.nameFontSize))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    /// A bar where words would be.
    func bar(width: CGFloat, color: Color) -> some View {
        Capsule()
            .fill(color)
            .frame(width: width, height: Metrics.nameBarHeight)
    }

    /// The chevron at the end of a row that opens a screen of its own.
    var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: Metrics.chevronSize, weight: .semibold))
            .foregroundStyle(Color(uiColor: .tertiaryLabel))
    }

    /// The hairline under a row, from `leading` into the card to 20 pt short of its edge.
    func separator(leading: CGFloat) -> some View {
        Rectangle()
            .fill(Color(uiColor: .separator))
            .frame(width: cardWidth - 20 - leading, height: 1.0 / 3.0)
            .padding(.trailing, 20)
    }
}

/// Places a view with its top-leading corner `x` points in and `y` points down on a screen's
/// `ZStack`.
struct TopLeadingPlacement: ViewModifier {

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
