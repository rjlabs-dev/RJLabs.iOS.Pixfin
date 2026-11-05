import SharedUI
import SwiftUI
import UIKit
import WidgetKit
import Widgets

/// A 13-inch iPad's Home Screen in jiggle mode, at one moment of adding a widget, drawn for the
/// widget how-to's steps on an iPad. It is laid out at `PadMockupGeometry.screen` and goes inside a
/// `PadMockup`.
///
/// **Measured off a recording of iPadOS 27** on the Simulator's iPad Pro 13-inch (M5), 1032 x 1376
/// pt, so its proportions are a real iPad's: 68 pt icons in five columns 164 pt apart and rows 196.3
/// pt apart, a minus badge over each icon's corner, the paintbrush and checkmark buttons tucked into
/// the screen's top corners where the status bar was, the page dots in a capsule over the dock, and
/// the dock floating 8 pt above the foot of the screen with two recent apps past a divider.
/// `Metrics` holds the numbers.
///
/// **Where it parts from the iPhone's** (`HomeScreenMockup`): the paintbrush's menu hangs from the
/// screen's corner; Add Widget opens a gallery across the screen with the apps in a sidebar
/// (`PadWidgetGallery`), so Pixfin is tapped in a list rather than searched for; Pixfin's page shows
/// one size at a time over four dots, and the pictures take the extra-large one, which only an iPad
/// has, as the recording does; and once it lands at the top of the Home Screen, iPadOS reflows the
/// apps under it into four columns, and puts no name under a widget.
///
/// **Everything else is the iPhone's**: the wallpaper (`StillWaterWallpaper`), the stand-in apps
/// with bars for their names, Pixfin's own icon and its real widget, the jiggle, the badges and the
/// glass, and the menu's words and glyphs, in iOS's own wording for each language.
struct PadHomeScreenMockup: View {

    /// Which moment of adding a widget the picture shows.
    enum Moment: CaseIterable {
        /// A finger touching and holding an empty spot, the apps jiggling: step 1.
        case holding
        /// The paintbrush's menu open, a finger on Add Widget: step 2.
        case editMenu
        /// The gallery Add Widget opens, a finger on Pixfin in its sidebar: step 3.
        case widgetList
        /// Pixfin picked, its extra-large widget over the four sizes' dots, a finger on Add
        /// Widget: step 4.
        case widgetSizes
        /// The widget at the top of the Home Screen, still in jiggle mode, a finger on the
        /// checkmark that ends it: step 5.
        case widgetAdded

        /// Where the finger is.
        var touchPoint: CGPoint {
            switch self {
            case .holding:     Metrics.holdPoint
            case .editMenu:    Metrics.addWidgetPoint
            case .widgetList:  CGPoint(x: Metrics.pixfinRowTouchX, y: PadWidgetGalleryLayout.homeScreen.pixfinRowCentreY)
            case .widgetSizes: Metrics.addWidgetButtonPoint
            case .widgetAdded: Metrics.checkmarkPoint
            }
        }

        /// Whether the apps are in sight enough for their jiggle to show: behind the gallery only
        /// a strip of them is left, dimmed.
        var showsJiggle: Bool {
            switch self {
            case .holding, .editMenu, .widgetAdded: true
            case .widgetList, .widgetSizes:         false
            }
        }

        /// The apps on the grid: five columns, until the widget takes the top of the Home Screen
        /// and the apps reflow into four under it.
        var grid: [Metrics.PlacedIcon] {
            self == .widgetAdded ? Metrics.gridUnderWidget : Metrics.grid
        }
    }

    let moment: Moment

    /// Whether the apps jiggle.
    let jiggles: Bool

    /// What Pixfin's widget draws right now, for the moments that show it. `nil` until the how-to
    /// has read it, when a plain card stands where the widget goes.
    var widget: TankWidgetEntry? = nil

    /// Whether the Home Screen is out of jiggle mode, with the widget already placed: no badges,
    /// no buttons, no finger, and the status bar back. For `.widgetAdded` only: the paywall's
    /// showcase.
    var atRest = false

    var body: some View {
        let animates = jiggles && moment.showsJiggle && !atRest
        ZStack(alignment: .topLeading) {
            scenery

            TimelineView(.animation(paused: !animates)) { context in
                icons(turnedAt: animates ? context.date.timeIntervalSinceReferenceDate : nil)
            }

            switch moment {
            case .widgetAdded where atRest:
                PadStatusBarMockup(date: .now)
            case .holding, .widgetAdded:
                topButton(symbol: "paintbrush.fill")
                    .position(Metrics.leadingTopButtonCentre)
                topButton(symbol: "checkmark")
                    .position(Metrics.trailingTopButtonCentre)
            case .editMenu:
                // The menu grows out of the paintbrush, so the button is gone while it is open.
                topButton(symbol: "checkmark")
                    .position(Metrics.trailingTopButtonCentre)
                editMenu
            case .widgetList:
                // The gallery dims what it covers, and hides jiggle mode's buttons with it.
                Color.black.opacity(HomeScreenMockup.Metrics.sheetDimming)
                PadWidgetGallery(layout: .homeScreen, selection: .noRow) {
                    EmptyView()
                }
            case .widgetSizes:
                Color.black.opacity(HomeScreenMockup.Metrics.sheetDimming)
                PadWidgetGallery(layout: .homeScreen, selection: .pixfin) {
                    widgetSizesPane
                }
            }

            if !atRest {
                TouchMark()
                    .position(moment.touchPoint)
            }
        }
        .frame(width: Metrics.screen.width, height: Metrics.screen.height)
    }

    // MARK: - The Home Screen

    /// Everything that stands still: the wallpaper, the dock, its divider, the page dots and the
    /// apps' names.
    private var scenery: some View {
        ZStack(alignment: .topLeading) {
            StillWaterWallpaper()

            MockGlass(shape: RoundedRectangle(cornerRadius: Metrics.dockCornerRadius, style: .continuous))
                .frame(width: Metrics.dock.width, height: Metrics.dock.height)
                .position(x: Metrics.dock.midX, y: Metrics.dock.midY)

            Capsule()
                .fill(.white.opacity(0.3))
                .frame(width: 1, height: Metrics.dockDividerHeight)
                .position(x: Metrics.dockDividerX, y: Metrics.dock.midY)

            pageDots
                .position(x: Metrics.pageDots.midX, y: Metrics.pageDots.midY)

            ForEach(Array(moment.grid.enumerated()), id: \.offset) { _, placed in
                label(for: placed)
                    .position(Metrics.labelCentre(placed))
            }
        }
    }

    /// The apps on the grid and in the dock, each turned by its jiggle at `time`, or all still
    /// when there is no time, and Pixfin's widget above them once it has been added.
    private func icons(turnedAt time: TimeInterval?) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(moment.grid.enumerated()), id: \.offset) { index, placed in
                HomeScreenIcon(icon: placed.icon, badged: !atRest)
                    .rotationEffect(jiggle(index, at: time))
                    .position(Metrics.iconCentre(placed))
            }
            ForEach(Array(Metrics.dockIcons.enumerated()), id: \.offset) { index, icon in
                HomeScreenIcon(icon: icon, badged: !atRest)
                    .rotationEffect(jiggle(moment.grid.count + index, at: time))
                    .position(x: Metrics.dockIconCentreXs[index], y: Metrics.dock.midY)
            }
            if moment == .widgetAdded {
                placedWidget
                    .rotationEffect(
                        jiggle(
                            moment.grid.count + Metrics.dockIcons.count,
                            at: time,
                            scale: HomeScreenMockup.Metrics.iconSize / Metrics.placedWidgetFrame.width
                        )
                    )
                    .position(x: Metrics.placedWidgetFrame.midX, y: Metrics.placedWidgetFrame.midY)
            }
        }
    }

    /// Pixfin's extra-large widget where it lands, across the top two rows: the real widget, the
    /// minus badge over its top-left corner and the handle round its bottom-right one.
    private var placedWidget: some View {
        let shape = RoundedRectangle(cornerRadius: HomeScreenMockup.Metrics.widgetCornerRadius, style: .continuous)
        return widgetContent(.systemExtraLarge)
            .frame(width: Metrics.placedWidgetFrame.width, height: Metrics.placedWidgetFrame.height)
            .clipShape(shape)
            .overlay { shape.strokeBorder(.white.opacity(0.22), lineWidth: 1) }
            .overlay {
                if !atRest {
                    ResizeHandle(cornerRadius: HomeScreenMockup.Metrics.widgetCornerRadius)
                }
            }
            .overlay(alignment: .topLeading) {
                if !atRest {
                    MinusBadge()
                        .offset(
                            x: Metrics.placedWidgetBadgeCentre.x - HomeScreenMockup.Metrics.badgeDiameter / 2,
                            y: Metrics.placedWidgetBadgeCentre.y - HomeScreenMockup.Metrics.badgeDiameter / 2
                        )
                }
            }
    }

    /// Pixfin's widget in `family` from `widget`, or a plain card until the entry has been read.
    @ViewBuilder
    private func widgetContent(_ family: WidgetFamily) -> some View {
        if let widget {
            TankWidgetShowcase(entry: widget, family: family)
        } else {
            Color(uiColor: .tertiarySystemFill)
        }
    }

    /// One of the two buttons jiggle mode tucks into the screen's top corners: the paintbrush,
    /// whose menu holds Add Widget, and the checkmark that ends jiggle mode.
    private func topButton(symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: Metrics.topButtonGlyphSize, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: Metrics.topButton.width, height: Metrics.topButton.height)
            .background { MockGlass(shape: Capsule()) }
    }

    /// Three page dots in a glass capsule, the middle page showing, as jiggle mode adds a page.
    private var pageDots: some View {
        HStack(spacing: Metrics.pageDotPitch - Metrics.pageDotDiameter) {
            ForEach(0..<Metrics.pageCount, id: \.self) { index in
                Circle()
                    .fill(.white.opacity(index == Metrics.currentPage ? 1 : 0.5))
                    .frame(width: Metrics.pageDotDiameter, height: Metrics.pageDotDiameter)
            }
        }
        .frame(width: Metrics.pageDots.width, height: Metrics.pageDots.height)
        .background { MockGlass(shape: Capsule()) }
    }

    /// An app's name: Pixfin's own, or a bar where another app's would be.
    @ViewBuilder
    private func label(for placed: Metrics.PlacedIcon) -> some View {
        switch placed.icon {
        case .pixfin:
            Text(verbatim: "Pixfin")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize()
                .shadow(color: .black.opacity(0.3), radius: 1.5, y: 0.5)
        case .watch, .tile:
            Capsule()
                .fill(.white.opacity(0.7))
                .frame(width: placed.labelWidth, height: 6)
        }
    }

    /// How far icon `index` is turned at `time`: the iPhone's jiggle (`HomeScreenMockup`), each
    /// icon at its own point in the swing, and `scale` narrowing it for something wider than an
    /// icon so its corners move as far as an icon's do.
    private func jiggle(_ index: Int, at time: TimeInterval?, scale: Double = 1) -> Angle {
        guard let time else { return .zero }
        let phase = Double(index) * 2.1 + (index.isMultiple(of: 2) ? 0 : .pi)
        let metrics = HomeScreenMockup.Metrics.self
        return .degrees(metrics.jiggleDegrees * scale * sin(2 * .pi * metrics.jiggleFrequency * time + phase))
    }

    // MARK: - The paintbrush's menu

    /// The menu the paintbrush opens, hanging from the screen's top-left corner: Add Widget,
    /// Customize, Edit Wallpaper and Edit Pages, on glass that shows the Home Screen under it,
    /// blurred, as the iPhone's does.
    ///
    /// **Smaller than the iPhone's**: 15.5 pt words on 38.4 pt rows, 224.7 pt across in English,
    /// or wider for a longer item.
    private var editMenu: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.menuCornerRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(EditMenuItem.allCases, id: \.self) { item in
                menuRow(item)
            }
        }
        .padding(.vertical, Metrics.menuVerticalPadding)
        .padding(.trailing, Metrics.menuTrailingPadding)
        .frame(minWidth: Metrics.menuMinWidth, alignment: .leading)
        .background { Color.white.opacity(0.12) }
        .background(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                scenery
                icons(turnedAt: nil)
            }
            .frame(width: Metrics.screen.width, height: Metrics.screen.height)
            .offset(x: -Metrics.menuOrigin.x, y: -Metrics.menuOrigin.y)
            .blur(radius: 18)
            .saturation(1.4)
            .brightness(0.06)
        }
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0.6), .white.opacity(0.15)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
        }
        .fixedSize()
        .offset(x: Metrics.menuOrigin.x, y: Metrics.menuOrigin.y)
    }

    /// One of the menu's items: its glyph centred in the leading column, then its name.
    private func menuRow(_ item: EditMenuItem) -> some View {
        HStack(spacing: 0) {
            EditMenuGlyph(item: item, device: .iPad)
                .font(.system(size: Metrics.menuFontSize))
                .frame(width: Metrics.menuGlyphColumnWidth)
                .padding(.leading, Metrics.menuGlyphColumnLeading)
            Text(item.titleKey, bundle: .module)
                .font(.system(size: Metrics.menuFontSize))
                .lineLimit(1)
                .fixedSize()
                .padding(.leading, Metrics.menuTitleGap)
        }
        .foregroundStyle(.white)
        .frame(height: Metrics.menuRowHeight)
    }

    // MARK: - Pixfin's page in the gallery

    /// Pixfin's page in the gallery's pane, once Pixfin is picked: the widget's name and
    /// description at the top, its extra-large widget over the four sizes' dots, and Add Widget at
    /// the foot.
    ///
    /// **The widget and its words are the real ones**, as on the iPhone's sheet: the entry the
    /// widget would draw now, and the name and description the widget declares to the gallery.
    ///
    /// **The extra-large one**, the last of the four sizes, since the recording picks it and only
    /// an iPad has it; the dots say there are three more a swipe away.
    private var widgetSizesPane: some View {
        ZStack(alignment: .topLeading) {
            onBaseline(Metrics.paneTitleBaseline) {
                TankWidget.displayName
                    .font(.system(size: Metrics.paneTitleFontSize, weight: .bold))
                    .foregroundStyle(.primary)
            }
            onBaseline(Metrics.paneDescriptionBaseline, firstLine: true) {
                TankWidget.galleryDescription
                    .font(.system(size: Metrics.paneDescriptionFontSize))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(width: Metrics.paneTextWidth)
            }

            widgetPreview
                .position(x: Metrics.paneCentreX, y: Metrics.widgetPreviewCentreY)

            // Four sizes, the extra-large one showing.
            HStack(spacing: Metrics.sizeDotPitch - Metrics.sizeDotDiameter) {
                ForEach(0..<Metrics.sizeCount, id: \.self) { index in
                    Circle()
                        .fill(index == Metrics.sizeCount - 1 ? Color.primary : Color(uiColor: .systemGray3))
                        .frame(width: Metrics.sizeDotDiameter, height: Metrics.sizeDotDiameter)
                }
            }
            .position(x: Metrics.paneCentreX, y: Metrics.sizeDotsCentreY)

            HStack(spacing: Metrics.addWidgetButtonSpacing) {
                Image(systemName: "plus.circle.fill")
                Text(EditMenuItem.addWidget.titleKey, bundle: .module)
                    .lineLimit(1)
                    .fixedSize()
            }
            .font(.system(size: Metrics.addWidgetButtonFontSize))
            .foregroundStyle(.white)
            .frame(width: Metrics.addWidgetButton.width, height: Metrics.addWidgetButton.height)
            .background { Capsule().fill(Color.blue.opacity(0.82)) }
            .position(x: Metrics.addWidgetButton.midX, y: Metrics.addWidgetButton.midY)
        }
        .frame(width: Metrics.screen.width, height: Metrics.screen.height, alignment: .topLeading)
    }

    /// The extra-large widget on its canvas on this iPad, shown at the gallery's scale of it. A
    /// plain card stands in until the entry has been read.
    private var widgetPreview: some View {
        widgetContent(.systemExtraLarge)
            .frame(width: Metrics.extraLargeWidget.width, height: Metrics.extraLargeWidget.height)
            .clipShape(RoundedRectangle(cornerRadius: HomeScreenMockup.Metrics.widgetCornerRadius, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
            .scaleEffect(Metrics.widgetPreviewScale)
    }

    /// `content` centred across the pane with its baseline `y` points down the screen, or its first
    /// line's baseline when it may wrap, so a longer language grows down the screen rather than up.
    private func onBaseline(
        _ y: CGFloat,
        firstLine: Bool = false,
        @ViewBuilder content: () -> some View
    ) -> some View {
        Color.clear
            .frame(width: Metrics.paneWidth, height: 0)
            .overlay(alignment: Alignment(horizontal: .center, vertical: firstLine ? .firstTextBaseline : .lastTextBaseline)) {
                content()
                    .fixedSize()
            }
            .position(x: Metrics.paneCentreX, y: y)
    }

    // MARK: - Metrics

    /// Where everything sits on the 1032 x 1376 pt screen, measured off the recording.
    enum Metrics {

        static let screen = PadMockupGeometry.screen

        /// The grid: five columns centred 188 pt in and 164 pt apart, their rows 196.3 pt apart
        /// from 134 pt down, with each name centred 12 pt below its icon. The icons are the
        /// iPhone's 68 pt.
        static let fiveColumns = Columns(firstCentreX: 188, pitch: 164)
        static let firstRowCentreY: CGFloat = 134
        static let rowPitch: CGFloat = 196.3
        static let labelDrop: CGFloat = 12

        /// Once the extra-large widget is there: four columns centred 218.3 pt in and 198.5 pt
        /// apart, as wide as the widget above them, on the same rows.
        static let fourColumns = Columns(firstCentreX: 218.3, pitch: 198.5)

        /// A grid's columns: where the first one's middle is and how far apart they are.
        struct Columns {
            let firstCentreX: CGFloat
            let pitch: CGFloat
        }

        /// The paintbrush and checkmark buttons: 75.1 x 33.4 pt capsules tucked into the screen's
        /// top corners, 8.5 pt in from its sides and 12.3 pt down, with 19 pt glyphs.
        static let topButton = CGSize(width: 75.1, height: 33.4)
        static let leadingTopButtonCentre = CGPoint(x: 8.5 + 75.1 / 2, y: 12.3 + 33.4 / 2)
        static let trailingTopButtonCentre = CGPoint(x: screen.width - 8.5 - 75.1 / 2, y: 12.3 + 33.4 / 2)
        static let topButtonGlyphSize: CGFloat = 19

        /// Where the finger taps in step 5: the checkmark's capsule a little left of its middle,
        /// since the button sits so near the screen's edge that a hand on its middle would reach
        /// past it.
        static let checkmarkPoint = CGPoint(x: 974, y: trailingTopButtonCentre.y)

        /// The page dots: three 7 pt dots 18 pt apart in an 83.5 x 35.9 pt capsule centred over
        /// the dock, the middle page showing.
        static let pageDots = CGRect(x: 516 - 83.5 / 2, y: 1208.6, width: 83.5, height: 35.9)
        static let pageDotDiameter: CGFloat = 7
        static let pageDotPitch: CGFloat = 18
        static let pageCount = 3
        static let currentPage = 1

        /// The dock: 652 x 107.3 pt, centred, its foot 8.3 pt above the screen's, with 36 pt
        /// corners; five apps 87.6 pt apart, a 67 pt divider, and two recent apps past it.
        static let dock = CGRect(x: 190.1, y: 1260.4, width: 651.9, height: 107.3)
        static let dockCornerRadius: CGFloat = 36
        static let dockIconCentreXs: [CGFloat] = [243.4, 331, 418.6, 506.2, 593.8, 701.1, 788.7]
        static let dockDividerX: CGFloat = 648.4
        static let dockDividerHeight: CGFloat = 67

        /// The paintbrush's menu: its top-left corner 9.5 pt in and 30.4 pt down, 224.7 pt across
        /// in English, with 24 pt corners, 38.4 pt rows of 15.5 pt words with 7.1 pt above and
        /// below them, each glyph centred 35.5 pt in and each name starting 56.5 pt in.
        static let menuOrigin = CGPoint(x: 9.5, y: 30.4)
        static let menuMinWidth: CGFloat = 224.7
        static let menuCornerRadius: CGFloat = 24
        static let menuVerticalPadding: CGFloat = 7.1
        static let menuTrailingPadding: CGFloat = 24
        static let menuRowHeight: CGFloat = 38.4
        static let menuFontSize: CGFloat = 15.5
        static let menuGlyphColumnLeading: CGFloat = 20
        static let menuGlyphColumnWidth: CGFloat = 31
        static let menuTitleGap: CGFloat = 5.5

        /// Where the finger holds in step 1: the empty half of the second row, between its
        /// fourth and fifth columns.
        static let holdPoint = CGPoint(x: 762, y: 340)

        /// Where the finger taps in step 2: Add Widget's glyph, the first row of the menu.
        static let addWidgetPoint = CGPoint(
            x: menuOrigin.x + menuGlyphColumnLeading + menuGlyphColumnWidth / 2,
            y: menuOrigin.y + menuVerticalPadding + menuRowHeight / 2
        )

        /// Where the finger taps in step 3: Pixfin's row in the gallery's sidebar, beside its
        /// name, so the name stays in sight.
        static let pixfinRowTouchX: CGFloat = 170

        /// Pixfin's page in the pane, which runs from the sidebar's edge to the sheet's: its middle
        /// 627 pt in; the widget's name in 28 pt bold on a baseline 204.6 pt down and its
        /// description in 17 pt under it, the first line's baseline 231.3 pt down, both wrapping at
        /// 700 pt.
        static let paneCentreX: CGFloat = 627
        static let paneWidth: CGFloat = 794
        static let paneTitleFontSize: CGFloat = 28
        static let paneTitleBaseline: CGFloat = 204.6
        static let paneDescriptionFontSize: CGFloat = 17
        static let paneDescriptionBaseline: CGFloat = 231.3
        static let paneTextWidth: CGFloat = 700

        /// The extra-large widget's canvas on this iPad, Apple's size for a 13-inch one and what
        /// the recording's widget measures once added: 748 x 356 pt. The gallery shows it at 95%,
        /// centred 700 pt down.
        static let extraLargeWidget = CGSize(width: 748, height: 356)
        static let widgetPreviewScale: CGFloat = 0.95
        static let widgetPreviewCentreY: CGFloat = 700

        /// The dots under the sizes: four 7.5 pt dots 18.1 pt apart, 1188 pt down.
        static let sizeCount = 4
        static let sizeDotDiameter: CGFloat = 7.5
        static let sizeDotPitch: CGFloat = 18.1
        static let sizeDotsCentreY: CGFloat = 1188

        /// Add Widget at the foot of the pane: a 461 x 51 pt capsule centred 1275.8 pt down, its
        /// glyph and words in 17 pt, 6.7 pt apart.
        static let addWidgetButton = CGRect(x: 627.7 - 461 / 2, y: 1275.8 - 51 / 2, width: 461, height: 51)
        static let addWidgetButtonFontSize: CGFloat = 17
        static let addWidgetButtonSpacing: CGFloat = 6.7

        /// Where the finger taps in step 4: Add Widget, past the end of its words.
        static let addWidgetButtonPoint = CGPoint(x: 760, y: 1275.8)

        /// The widget once added: across the top two rows, 748 x 356 pt from 142 pt in and 53.8 pt
        /// down, its minus badge centred 4.3 pt in and 4.6 pt down from its corner.
        static let placedWidgetFrame = CGRect(x: 142, y: 53.8, width: 748, height: 356)
        static let placedWidgetBadgeCentre = CGPoint(x: 4.3, y: 4.6)

        static func iconCentre(_ placed: PlacedIcon) -> CGPoint {
            CGPoint(
                x: placed.columns.firstCentreX + CGFloat(placed.column) * placed.columns.pitch,
                y: firstRowCentreY + CGFloat(placed.row) * rowPitch
            )
        }

        static func labelCentre(_ placed: PlacedIcon) -> CGPoint {
            let icon = iconCentre(placed)
            return CGPoint(x: icon.x, y: icon.y + HomeScreenMockup.Metrics.iconSize / 2 + labelDrop)
        }

        /// An icon on the grid, the grid's columns, and the width of the bar standing in for its
        /// name.
        struct PlacedIcon {
            let icon: HomeScreenMockup.Icon
            let column: Int
            let row: Int
            var columns: Columns = Metrics.fiveColumns
            var labelWidth: CGFloat = 0
        }

        /// A full first row and three apps on the second, as the recording has, with Pixfin
        /// third on the second and room beside it for a finger.
        static let grid: [PlacedIcon] = [
            PlacedIcon(icon: .tile(symbol: "person.fill", tint: .gray), column: 0, row: 0, labelWidth: 50),
            PlacedIcon(icon: .tile(symbol: "square.stack.3d.up.fill", tint: .indigo), column: 1, row: 0, labelWidth: 52),
            PlacedIcon(icon: .tile(symbol: "key.fill", tint: .black), column: 2, row: 0, labelWidth: 56),
            PlacedIcon(icon: .tile(symbol: "photo.fill", tint: .blue), column: 3, row: 0, labelWidth: 44),
            PlacedIcon(icon: .tile(symbol: "heart.fill", tint: .pink), column: 4, row: 0, labelWidth: 38),
            PlacedIcon(icon: .tile(symbol: "figure.run", tint: .green), column: 0, row: 1, labelWidth: 40),
            PlacedIcon(icon: .tile(symbol: "wallet.pass.fill", tint: .orange), column: 1, row: 1, labelWidth: 36),
            PlacedIcon(icon: .pixfin, column: 2, row: 1),
        ]

        /// The same apps once the widget is there, reflowed as the recording's are: the first
        /// four under the widget, and the second row's three and the fifth after them.
        static let gridUnderWidget: [PlacedIcon] = [
            PlacedIcon(icon: grid[0].icon, column: 0, row: 2, columns: fourColumns, labelWidth: grid[0].labelWidth),
            PlacedIcon(icon: grid[1].icon, column: 1, row: 2, columns: fourColumns, labelWidth: grid[1].labelWidth),
            PlacedIcon(icon: grid[2].icon, column: 2, row: 2, columns: fourColumns, labelWidth: grid[2].labelWidth),
            PlacedIcon(icon: grid[3].icon, column: 3, row: 2, columns: fourColumns, labelWidth: grid[3].labelWidth),
            PlacedIcon(icon: grid[5].icon, column: 0, row: 3, columns: fourColumns, labelWidth: grid[5].labelWidth),
            PlacedIcon(icon: grid[6].icon, column: 1, row: 3, columns: fourColumns, labelWidth: grid[6].labelWidth),
            PlacedIcon(icon: .pixfin, column: 2, row: 3, columns: fourColumns),
            PlacedIcon(icon: grid[4].icon, column: 3, row: 3, columns: fourColumns, labelWidth: grid[4].labelWidth),
        ]

        /// The dock's seven, which carry no names: five apps, and past the divider the two
        /// recent ones.
        static let dockIcons: [HomeScreenMockup.Icon] = [
            .tile(symbol: "message.fill", tint: .green),
            .tile(symbol: "safari.fill", tint: .blue),
            .tile(symbol: "calendar", tint: .red),
            .tile(symbol: "photo.fill", tint: .orange),
            .tile(symbol: "sparkles", tint: .indigo),
            .tile(symbol: "music.note", tint: .pink),
            .tile(symbol: "square.grid.2x2.fill", tint: .gray),
        ]
    }
}
