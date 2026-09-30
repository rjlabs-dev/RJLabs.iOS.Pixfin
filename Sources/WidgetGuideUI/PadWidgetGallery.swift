import SharedUI
import SwiftUI
import UIKit

/// The widget gallery as iPadOS 27 shows it on a 13-inch iPad: a sheet across the screen with the
/// apps that have widgets in a sidebar on its left, under a search field, and the one picked on
/// its right. It is laid out in the screen's own coordinates (`PadMockupGeometry.screen`), so it
/// goes in a screen's `ZStack` as it is, and draws `pane` over its right side in the same
/// coordinates.
///
/// **The Home Screen's and the Lock Screen's are one sheet laid out two ways** (`Layout`),
/// measured off recordings of the Simulator's iPad Pro 13-inch (M5). The Home Screen's
/// (`PadHomeScreenMockup`) is nearly the whole screen, its sidebar narrow, every app with a widget
/// in it and Other at its foot. The Lock Screen's (`PadLockScreenMockup`) is the lower part of the
/// screen, its sidebar wider, only the apps with Lock Screen widgets in it and a close button over
/// its pane. Both keep 8 pt clear of the screen's sides and foot.
///
/// **This is where an iPad and an iPhone part ways most.** On an iPhone Add Widget opens a search,
/// and the Lock Screen's opens a list that Pixfin's own sheet replaces; on an iPad both open this,
/// and Pixfin is tapped in the sidebar, which turns it blue and puts its widgets in the pane.
///
/// **Other apps are the Home Screen's stand-ins**: tinted tiles, with bars for their names, so no
/// other company's icon or name ships in Pixfin. Pixfin's icon and name are the one real row. The
/// words are iOS 27's own, in each language: the search field's placeholder, Suggestions and Other.
///
/// **In the reader's appearance**, as the system's own sheet is: system backgrounds and label
/// colours, where the screen behind it keeps its wallpaper's.
struct PadWidgetGallery<Pane: View>: View {

    typealias Layout = PadWidgetGalleryLayout

    let layout: Layout
    let selection: PadWidgetGallerySelection
    let pane: Pane

    init(layout: Layout, selection: PadWidgetGallerySelection, @ViewBuilder pane: () -> Pane) {
        self.layout = layout
        self.selection = selection
        self.pane = pane()
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            sheet

            searchField

            ForEach(Array(layout.rows.enumerated()), id: \.offset) { index, row in
                rowView(row, isSelected: isSelected(row))
                    .position(x: layout.sidebar.midX, y: layout.rowCentreY(index))
            }

            if let otherRowCentreY = layout.otherRowCentreY {
                rowLabel(glyph: Image(systemName: "ellipsis"), name: Text("WidgetGuide.Picture.Other", bundle: .module))
                    .foregroundStyle(.secondary)
                    .frame(width: layout.sidebar.width, height: layout.rowPitch, alignment: .leading)
                    .position(x: layout.sidebar.midX, y: otherRowCentreY)
            }

            if let closeButtonCentre = layout.closeButtonCentre {
                closeButton
                    .position(closeButtonCentre)
            }

            pane
        }
        .frame(width: PadMockupGeometry.screen.width, height: PadMockupGeometry.screen.height, alignment: .topLeading)
    }

    // MARK: - The sheet

    /// The sheet: the pane's colour across all of it, and the sidebar's over its left side, both
    /// cut to the sheet's corners, round at the top and at the foot as round as the screen's own
    /// corners less the gap round the sheet.
    private var sheet: some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: Layout.topCornerRadius,
            bottomLeadingRadius: Layout.bottomCornerRadius,
            bottomTrailingRadius: Layout.bottomCornerRadius,
            topTrailingRadius: Layout.topCornerRadius,
            style: .continuous
        )
        return ZStack(alignment: .topLeading) {
            Color(uiColor: .secondarySystemBackground)
            sidebarColor
                .frame(width: layout.sidebar.width)
        }
        .frame(width: layout.sheet.width, height: layout.sheet.height, alignment: .topLeading)
        .clipShape(shape)
        .shadow(color: .black.opacity(0.12), radius: 20, y: -2)
        .position(x: layout.sheet.midX, y: layout.sheet.midY)
    }

    /// The sidebar's colour: the system's grey, a shade cooler, as iPadOS's sidebar is.
    private var sidebarColor: some View {
        ZStack {
            Color(uiColor: .systemGray5)
            Color(uiColor: .systemBlue).opacity(0.04)
        }
    }

    /// The search field at the top of the sidebar: a capsule with its magnifying glass and
    /// placeholder centred in it, as iPadOS sets them.
    private var searchField: some View {
        let field = layout.searchField
        return HStack(spacing: Layout.searchGlyphGap) {
            Image(systemName: "magnifyingglass")
            Text("WidgetGuide.Picture.SearchWidgets", bundle: .module)
                .lineLimit(1)
                .fixedSize()
        }
        .font(.system(size: Layout.fontSize))
        .foregroundStyle(.secondary)
        .frame(width: field.width, height: field.height)
        .background {
            Capsule()
                .fill(Color(uiColor: .tertiarySystemBackground))
                .overlay { Capsule().strokeBorder(Color(uiColor: .separator), lineWidth: 0.5) }
                .shadow(color: .black.opacity(0.06), radius: 4, y: 1)
        }
        .position(x: field.midX, y: field.midY)
    }

    // MARK: - The rows

    private func isSelected(_ row: Layout.Row) -> Bool {
        switch (selection, row) {
        case (.suggestions, .suggestions): true
        case (.pixfin, .app(.pixfin, _)):  true
        default:                           false
        }
    }

    /// A row of the sidebar, as wide as the sidebar and as tall as the rows are apart: its
    /// highlight when picked, its glyph or icon, and its name.
    private func rowView(_ row: Layout.Row, isSelected: Bool) -> some View {
        let highlight = RoundedRectangle(cornerRadius: Layout.selectionCornerRadius, style: .continuous)
        return ZStack(alignment: .leading) {
            if isSelected {
                highlight
                    .fill(row.isPixfin ? Color(uiColor: .systemBlue) : Color(uiColor: .systemGray4).opacity(0.6))
                    .frame(width: layout.selectionWidth, height: layout.rowPitch)
                    .offset(x: layout.selectionMinX - layout.sidebar.minX)
            }

            switch row {
            case .suggestions:
                rowLabel(
                    glyph: Image(systemName: "rectangle.3.group"),
                    name: Text("WidgetGuide.Picture.Suggestions", bundle: .module)
                )
                .foregroundStyle(.secondary)
            case let .app(icon, nameWidth):
                HStack(spacing: 0) {
                    appIcon(icon)
                        .frame(width: layout.iconColumnWidth)
                    Group {
                        switch icon {
                        case .pixfin:
                            Text(verbatim: "Pixfin")
                                .font(.system(size: Layout.fontSize))
                                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                                .fixedSize()
                        case .watch, .tile:
                            Capsule()
                                .fill(Color(uiColor: .tertiaryLabel))
                                .frame(width: nameWidth, height: Layout.nameBarHeight)
                        }
                    }
                    .padding(.leading, layout.nameLeading - layout.iconColumnMaxX)
                }
                .padding(.leading, layout.iconColumnMinX - layout.sidebar.minX)
            }
        }
        .frame(width: layout.sidebar.width, height: layout.rowPitch, alignment: .leading)
    }

    /// A glyph in the icons' column and a name after it: Suggestions', or Other's at the foot of
    /// the Home Screen's list.
    private func rowLabel(glyph: Image, name: Text) -> some View {
        HStack(spacing: 0) {
            glyph
                .font(.system(size: Layout.fontSize))
                .frame(width: layout.iconColumnWidth)
            name
                .font(.system(size: Layout.fontSize))
                .lineLimit(1)
                .fixedSize()
                .padding(.leading, layout.nameLeading - layout.iconColumnMaxX)
        }
        .padding(.leading, layout.iconColumnMinX - layout.sidebar.minX)
    }

    /// An app's icon at the sidebar's size: Pixfin's own, or a stand-in tile as the Home Screen's
    /// are, rounded and edged in light as the Home Screen rounds and edges its icons.
    private func appIcon(_ icon: HomeScreenMockup.Icon) -> some View {
        let size = layout.iconSize
        let shape = RoundedRectangle(
            cornerRadius: size * HomeScreenMockup.Metrics.iconCornerRadius / HomeScreenMockup.Metrics.iconSize,
            style: .continuous
        )
        return ZStack {
            if let tile = icon.tile {
                shape.fill(tile.tint.color.gradient)
                Image(systemName: tile.symbol)
                    .font(.system(size: size * Layout.tileGlyphShare, weight: .medium))
                    .foregroundStyle(.white)
            } else {
                Image.pixfinAppIcon
                    .resizable()
                    .interpolation(.high)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.22), lineWidth: 1) }
    }

    /// The Lock Screen's close button: a cross in a grey disc at the pane's top right.
    private var closeButton: some View {
        Image(systemName: "xmark")
            .font(.system(size: Layout.closeGlyphSize, weight: .semibold))
            .foregroundStyle(Color.primary.opacity(0.75))
            .frame(width: Layout.closeButtonDiameter, height: Layout.closeButtonDiameter)
            .background { Circle().fill(Color(uiColor: .tertiarySystemFill)) }
    }
}

// MARK: - Layout

/// The row of the widget gallery's sidebar that is picked (`PadWidgetGallery`).
enum PadWidgetGallerySelection {
    /// No row: the Home Screen's gallery opens on its sidebar alone.
    case noRow
    /// Suggestions, grey, which the Lock Screen's gallery opens on.
    case suggestions
    /// Pixfin, blue, once it has been tapped.
    case pixfin
}

/// Where one widget gallery's parts sit on the 1032 x 1376 pt screen (`PadWidgetGallery`).
struct PadWidgetGalleryLayout {

    /// A row of the sidebar: Suggestions, or an app, Pixfin or a stand-in with the width of
    /// the bar standing in for its name.
    enum Row {
        case suggestions
        case app(HomeScreenMockup.Icon, nameWidth: CGFloat = 0)

        var isPixfin: Bool {
            if case .app(.pixfin, _) = self { true } else { false }
        }
    }

    /// The sheet, 8 pt in from the screen's sides and foot.
    let sheet: CGRect

    /// How far across the sheet the sidebar reaches, from the screen's left edge.
    let sidebarMaxX: CGFloat

    /// The search field at the sidebar's top.
    let searchField: CGRect

    /// The rows: the first one's middle, and how far apart they are, which is also how tall
    /// each is and how tall the highlight of the one picked is.
    let firstRowCentreY: CGFloat
    let rowPitch: CGFloat
    let rows: [Row]

    /// The highlight of the row picked: from `selectionMinX` to 12 pt short of the sidebar's
    /// right edge.
    let selectionMinX: CGFloat

    /// The icons, `iconSize` across, their middles `iconCentreX` in, and the names from
    /// `nameLeading` in, all from the screen's left edge.
    let iconSize: CGFloat
    let iconCentreX: CGFloat
    let nameLeading: CGFloat

    /// Other at the foot of the list, where the gallery has it: the Home Screen's.
    let otherRowCentreY: CGFloat?

    /// The close button's middle, where the gallery has one: the Lock Screen's.
    let closeButtonCentre: CGPoint?

    var sidebar: CGRect {
        CGRect(x: sheet.minX, y: sheet.minY, width: sidebarMaxX - sheet.minX, height: sheet.height)
    }

    var selectionWidth: CGFloat {
        sidebarMaxX - Self.selectionTrailingInset - selectionMinX
    }

    /// The column the icons and the glyphs are centred in: the icons' own width.
    var iconColumnMinX: CGFloat { iconCentreX - iconSize / 2 }
    var iconColumnMaxX: CGFloat { iconCentreX + iconSize / 2 }
    var iconColumnWidth: CGFloat { iconSize }

    func rowCentreY(_ index: Int) -> CGFloat {
        firstRowCentreY + CGFloat(index) * rowPitch
    }

    /// The middle of Pixfin's row.
    var pixfinRowCentreY: CGFloat {
        rowCentreY(rows.firstIndex(where: \.isPixfin) ?? 0)
    }

    /// The sheet's corners: 38 pt at the top, and at the foot the screen's 30 pt corners less
    /// the 8 pt gap round the sheet.
    static let topCornerRadius: CGFloat = 38
    static let bottomCornerRadius = PadMockupGeometry.screenCornerRadius - 8

    /// The words and glyphs: 17 pt, the glass 6 pt from the placeholder.
    static let fontSize: CGFloat = 17
    static let searchGlyphGap: CGFloat = 6

    /// The highlight: 12 pt short of the sidebar's right edge, with 12 pt corners.
    static let selectionTrailingInset: CGFloat = 12
    static let selectionCornerRadius: CGFloat = 12

    /// A stand-in's glyph, as a share of its tile, the Home Screen's 30 pt on 68.
    static let tileGlyphShare: CGFloat = 30.0 / 68.0

    /// The bar standing in for another app's name.
    static let nameBarHeight: CGFloat = 9

    /// The close button: a 31 pt disc with a 14 pt cross.
    static let closeButtonDiameter: CGFloat = 31
    static let closeGlyphSize: CGFloat = 14

    /// The Home Screen's: from 142 pt down to 8 pt above the foot, its sidebar 222 pt wide,
    /// the search field from 172.4 pt down, and the rows 56 pt apart from 266.4 pt down, with
    /// 32 pt icons centred 48.9 pt in and the names from 76.3 pt in. Pixfin is the sixth
    /// app, clear of the fade at the foot of the step's picture and of the one at the top of
    /// the next step's, which shows the same list with Pixfin picked. Seventeen apps, as the
    /// recording has, and Other at the foot.
    static let homeScreen = PadWidgetGalleryLayout(
        sheet: CGRect(x: 8, y: 142, width: 1016, height: 1226),
        sidebarMaxX: 230,
        searchField: CGRect(x: 23.3, y: 172.4, width: 190.9, height: 43),
        firstRowCentreY: 266.4,
        rowPitch: 56,
        rows: [
            .suggestions,
            .app(.tile(symbol: "music.note", tint: .indigo), nameWidth: 86),
            .app(.tile(symbol: "bolt.fill", tint: .green), nameWidth: 60),
            .app(.tile(symbol: "calendar", tint: .red), nameWidth: 58),
            .app(.tile(symbol: "person.fill", tint: .gray), nameWidth: 62),
            .app(.tile(symbol: "folder.fill", tint: .blue), nameWidth: 34),
            .app(.pixfin),
            .app(.tile(symbol: "heart.fill", tint: .pink), nameWidth: 46),
            .app(.tile(symbol: "map.fill", tint: .green), nameWidth: 34),
            .app(.tile(symbol: "newspaper.fill", tint: .red), nameWidth: 38),
            .app(.tile(symbol: "photo.fill", tint: .orange), nameWidth: 46),
            .app(.tile(symbol: "checklist", tint: .orange), nameWidth: 68),
            .app(.tile(symbol: "safari.fill", tint: .blue), nameWidth: 44),
            .app(.tile(symbol: "hourglass", tint: .purple), nameWidth: 76),
            .app(.tile(symbol: "square.stack.3d.up.fill", tint: .indigo), nameWidth: 64),
            .app(.tile(symbol: "bed.double.fill", tint: .teal), nameWidth: 38),
            .app(.tile(symbol: "sparkles", tint: .cyan), nameWidth: 80),
            .app(.tile(symbol: "wallet.pass.fill", tint: .black), nameWidth: 44),
        ],
        selectionMinX: 20.4,
        iconSize: 32,
        iconCentreX: 48.9,
        nameLeading: 76.3,
        otherRowCentreY: 1309.6,
        closeButtonCentre: nil
    )

    /// The Lock Screen's: from 566 pt down to 8 pt above the foot, its sidebar 315 pt wide,
    /// the search field from 595.2 pt down, and the rows 55.1 pt apart from 688.3 pt down, with
    /// 31 pt icons centred 71.8 pt in and the names from 98.6 pt in. Pixfin is the sixth app,
    /// as in the recording, whose list holds the nine apps with Lock Screen widgets; the close
    /// button sits 38 pt below the sheet's top and 37 pt in from its right.
    static let lockScreen = PadWidgetGalleryLayout(
        sheet: CGRect(x: 8, y: 566, width: 1016, height: 802),
        sidebarMaxX: 323.2,
        searchField: CGRect(x: 23.3, y: 595.2, width: 284, height: 44.1),
        firstRowCentreY: 688.3,
        rowPitch: 55.1,
        rows: [
            .suggestions,
            .app(.tile(symbol: "bolt.fill", tint: .green), nameWidth: 60),
            .app(.tile(symbol: "calendar", tint: .red), nameWidth: 58),
            .app(.tile(symbol: "heart.fill", tint: .pink), nameWidth: 46),
            .app(.tile(symbol: "map.fill", tint: .green), nameWidth: 34),
            .app(.tile(symbol: "newspaper.fill", tint: .red), nameWidth: 38),
            .app(.pixfin),
            .app(.tile(symbol: "checklist", tint: .orange), nameWidth: 68),
            .app(.tile(symbol: "square.stack.3d.up.fill", tint: .indigo), nameWidth: 64),
            .app(.tile(symbol: "bed.double.fill", tint: .teal), nameWidth: 38),
        ],
        selectionMinX: 43.8,
        iconSize: 31,
        iconCentreX: 71.8,
        nameLeading: 98.6,
        otherRowCentreY: nil,
        closeButtonCentre: CGPoint(x: 986.8, y: 604)
    )
}
