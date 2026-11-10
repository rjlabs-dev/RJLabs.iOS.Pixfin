import SharedUI
import SwiftUI
import UIKit
import WidgetKit
import Widgets

/// The Home Screen in jiggle mode, at one moment of adding a widget, or at rest with a finger on
/// the Watch app, drawn for the widget how-to's steps. It is laid out at
/// `PhoneMockupGeometry.screen` and goes inside a `PhoneMockup`.
///
/// **Measured off a recording of iOS 27** on a 430 x 932 pt iPhone, so its proportions are a
/// real Home Screen's: 68 pt icons on a 99 x 107 pt grid, a minus badge over each icon's corner,
/// the paintbrush and checkmark buttons either side of the Dynamic Island where the status bar
/// was, the paintbrush's menu, the sheets its Add Widget opens, the widget once added with
/// its resize handle, the page dots and the dock. `Metrics` holds the numbers.
///
/// **At rest it is the same Home Screen out of jiggle mode**, for the watch's first step: no
/// badges, the status bar (`StatusBarMockup`) where the two buttons were, and the Watch app on
/// the grid. The button iOS 27 shows at rest where the page dots were, Search, is not drawn: the
/// step's picture is cut off well above it.
///
/// **Other apps are plain tiles**: a tinted squircle and a symbol reads as an app without being
/// anyone's icon, and their names are bars rather than words, so no other company's artwork
/// ships in Pixfin. Pixfin's own icon is the one real one, over its own name, and the Watch app
/// the one other app named, since it is what the reader has to find: a black tile with a watch
/// on it, over the name iOS gives it. The menu's items are real words, since they are what the
/// reader has to find, in iOS's own wording for each language.
///
/// **Pixfin's widget is the real one.** Its sheet, and the Home Screen once it is added, draw
/// `TankWidgetShowcase` from `widget`, the entry the widget itself would draw right now, so
/// the reader sees their own creature in the widget they are about to add.
///
/// **The wallpaper is Pixfin's Still Water** (`StillWaterWallpaper`), the Lock Screen's too.
///
/// **The apps jiggle**, as they do in jiggle mode, unless `jiggles` is false: the card holds
/// them still under Reduce Motion and while it is scrolled out of sight. A still Home Screen
/// with minus badges on it still says the same thing.
struct HomeScreenMockup: View {

    /// Which moment the picture shows: one of adding a widget, or the Home Screen at rest for
    /// the watch's first step.
    enum Moment {
        /// A finger touching and holding an empty spot, the apps jiggling: step 1.
        case holding
        /// The paintbrush's menu open, a finger on Add Widget: step 2.
        case editMenu
        /// The sheet Add Widget opens, "Pixfin" searched for, a finger on the result: step 3.
        case widgetSearch
        /// Pixfin's own sheet, its widget between the other sizes, a finger on Add Widget:
        /// step 4.
        case widgetSizes
        /// The widget on the Home Screen, still in jiggle mode, a finger on the checkmark that
        /// ends it: step 5.
        case widgetAdded
        /// The Home Screen at rest, a finger on the Watch app: the watch's step 1.
        case watchApp
        /// The Home Screen at rest with Pixfin's widget across its top two rows and no finger:
        /// the paywall's showcase, where the widget is already where the reader would put it.
        case widgetResting

        /// Where the finger is.
        var touchPoint: CGPoint {
            switch self {
            case .holding:      Metrics.holdPoint
            case .editMenu:     Metrics.addWidgetPoint
            case .widgetSearch: Metrics.searchResultPoint
            case .widgetSizes:  Metrics.addWidgetButtonPoint
            case .widgetAdded:  Metrics.trailingTopButtonCentre
            case .watchApp:     Metrics.watchAppPoint
            case .widgetResting: .zero
            }
        }

        /// Whether the Home Screen is in jiggle mode, with a minus badge on every app and the
        /// page dots showing: every moment but the one at rest.
        var isEditing: Bool {
            self != .watchApp && self != .widgetResting
        }

        /// Whether the apps are in sight enough for their jiggle to show. Behind a sheet only a
        /// strip of them is left, dimmed, and animating it would be work nobody sees. At rest
        /// nothing jiggles.
        var showsJiggle: Bool {
            switch self {
            case .holding, .editMenu, .widgetAdded:     true
            case .widgetSearch, .widgetSizes, .watchApp, .widgetResting: false
            }
        }

        /// Whether Pixfin's widget takes the top of the Home Screen, pushing the apps down.
        var placesWidget: Bool {
            self == .widgetAdded || self == .widgetResting
        }

        /// The apps on the grid: the Home Screen at rest is full to its fourth row, with the
        /// Watch app in the third, where jiggle mode leaves room for the finger that holds.
        /// Whether Pixfin's widget is on the Home Screen: once added, and at rest in the showcase.
        var showsPlacedWidget: Bool {
            self == .widgetAdded || self == .widgetResting
        }

        var grid: [Metrics.PlacedIcon] {
            self == .watchApp ? Metrics.restGrid : Metrics.grid
        }
    }

    let moment: Moment

    /// Whether the apps jiggle.
    let jiggles: Bool

    /// What Pixfin's widget draws right now, for the moment its sheet is open. `nil` until the
    /// how-to has read it, when the sheet draws a plain card where the widget goes.
    var widget: TankWidgetEntry? = nil

    /// The size the widget is placed at: the medium one in the how-to, any of the three on the
    /// Home Screen at rest, the paywall's showcase.
    var placedSize: HomeScreenWidgetPicture.Size = .medium

    /// Where the placed widget sits.
    private var placedFrame: CGRect { Metrics.placedFrame(for: placedSize) }

    /// How many rows the apps sit below their places: as many as the widget is rows tall once
    /// it has taken the top of the Home Screen.
    private var gridRowOffset: Int {
        moment.placesWidget ? Metrics.widgetRows(placedSize) : 0
    }

    /// The apps that still fit above the page dots once the widget has pushed them down.
    private var shownGrid: [Metrics.PlacedIcon] {
        moment.grid.filter { $0.row + gridRowOffset <= Metrics.lastRow }
    }

    var body: some View {
        let animates = jiggles && moment.showsJiggle
        ZStack(alignment: .topLeading) {
            scenery

            TimelineView(.animation(paused: !animates)) { context in
                icons(turnedAt: animates ? context.date.timeIntervalSinceReferenceDate : nil)
            }

            switch moment {
            case .holding, .widgetAdded:
                topButton(symbol: "paintbrush.fill")
                    .position(x: Metrics.leadingTopButtonCentre.x, y: Metrics.leadingTopButtonCentre.y)
                topButton(symbol: "checkmark")
                    .position(x: Metrics.trailingTopButtonCentre.x, y: Metrics.trailingTopButtonCentre.y)
            case .editMenu:
                // The menu grows out of the paintbrush, so the button is gone while it is open.
                topButton(symbol: "checkmark")
                    .position(x: Metrics.trailingTopButtonCentre.x, y: Metrics.trailingTopButtonCentre.y)
                editMenu
            case .widgetSearch:
                // A sheet dims what it covers, and hides jiggle mode's buttons with it.
                Color.black.opacity(Metrics.sheetDimming)
                widgetSearchSheet
            case .widgetSizes:
                Color.black.opacity(Metrics.sheetDimming)
                widgetSizesSheet
            case .watchApp, .widgetResting:
                StatusBarMockup(leading: .time)
            }

            if moment != .widgetResting {
                TouchMark()
                    .position(moment.touchPoint)
            }
        }
        .frame(width: Metrics.screen.width, height: Metrics.screen.height)
    }

    // MARK: - The Home Screen

    /// Everything that stands still: the wallpaper, the dock and the page dots, and the apps'
    /// names.
    private var scenery: some View {
        ZStack(alignment: .topLeading) {
            StillWaterWallpaper()

            MockGlass(shape: RoundedRectangle(cornerRadius: Metrics.dockCornerRadius, style: .continuous))
                .frame(width: Metrics.dock.width, height: Metrics.dock.height)
                .position(x: Metrics.dock.midX, y: Metrics.dock.midY)

            if moment.isEditing {
                pageDots
                    .position(x: Metrics.pageDots.midX, y: Metrics.pageDots.midY)
            }

            ForEach(Array(shownGrid.enumerated()), id: \.offset) { _, placed in
                label(for: placed)
                    .position(Metrics.labelCentre(column: placed.column, row: placed.row + gridRowOffset))
            }

            if moment == .widgetAdded {
                // A widget carries its app's name under it, as an app does. Not in the paywall's
                // resting picture, where the name only clutters the widget it is showing off.
                pixfinLabel
                    .position(x: placedFrame.midX, y: placedFrame.maxY + Metrics.placedWidgetLabelDrop)
            }
        }
    }

    /// The apps on the grid and in the dock, each turned by its jiggle at `time`, or all still
    /// when there is no time, and Pixfin's widget above them once it has been added.
    private func icons(turnedAt time: TimeInterval?) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(shownGrid.enumerated()), id: \.offset) { index, placed in
                HomeScreenIcon(icon: placed.icon, badged: moment.isEditing)
                    .rotationEffect(jiggle(index, at: time))
                    .position(Metrics.iconCentre(column: placed.column, row: placed.row + gridRowOffset))
            }
            ForEach(Array(Metrics.dockIcons.enumerated()), id: \.offset) { index, icon in
                HomeScreenIcon(icon: icon, badged: moment.isEditing)
                    .rotationEffect(jiggle(moment.grid.count + index, at: time))
                    .position(Metrics.dockIconCentre(column: index))
            }
            if moment.showsPlacedWidget {
                placedWidget
                    .rotationEffect(
                        jiggle(
                            moment.grid.count + Metrics.dockIcons.count,
                            at: time,
                            scale: Metrics.iconSize / placedFrame.width
                        )
                    )
                    .position(x: placedFrame.midX, y: placedFrame.midY)
            }
        }
    }

    /// Pixfin's widget where it lands on the Home Screen, across the top two rows: the real
    /// widget, the minus badge over its top-left corner and the handle iOS 27 puts round its
    /// bottom-right one to resize it.
    private var placedWidget: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.widgetCornerRadius, style: .continuous)
        return widgetContent(placedSize.family)
            .frame(width: placedFrame.width, height: placedFrame.height)
            .clipShape(shape)
            .overlay { shape.strokeBorder(.white.opacity(0.22), lineWidth: 1) }
            .overlay {
                if moment.isEditing {
                    ResizeHandle(cornerRadius: Metrics.widgetCornerRadius)
                }
            }
            .overlay(alignment: .topLeading) {
                if moment.isEditing {
                    MinusBadge()
                        .offset(
                            x: Metrics.placedWidgetBadgeCentre.x - Metrics.badgeDiameter / 2,
                            y: Metrics.placedWidgetBadgeCentre.y - Metrics.badgeDiameter / 2
                        )
                }
            }
    }

    /// Pixfin's widget in `family` from `widget`, or a plain card until the entry has been
    /// read.
    @ViewBuilder
    private func widgetContent(_ family: WidgetFamily) -> some View {
        if let widget {
            TankWidgetShowcase(entry: widget, family: family)
        } else {
            Color(uiColor: .tertiarySystemFill)
        }
    }

    /// Pixfin's name under its icon or its widget. The brand, the same word in every language.
    private var pixfinLabel: some View {
        appName(Text(verbatim: "Pixfin"))
    }

    /// An app's name under its icon, white on the wallpaper, as the Home Screen writes it.
    private func appName(_ name: Text) -> some View {
        name
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .shadow(color: .black.opacity(0.3), radius: 1.5, y: 0.5)
    }

    /// One of the two buttons jiggle mode puts either side of the Dynamic Island: the
    /// paintbrush, whose menu holds Add Widget, and the checkmark that ends jiggle mode. iOS 27
    /// draws both with these same public symbols.
    private func topButton(symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: Metrics.topButton.width, height: Metrics.topButton.height)
            .background { MockGlass(shape: Capsule()) }
    }

    /// Four page dots in a glass capsule, the third page showing.
    private var pageDots: some View {
        HStack(spacing: 7.2) {
            ForEach(Array(Metrics.pageDotDiameters.enumerated()), id: \.offset) { index, diameter in
                Circle()
                    .fill(.white.opacity(index == Metrics.currentPage ? 1 : 0.5))
                    .frame(width: diameter, height: diameter)
            }
        }
        .frame(width: Metrics.pageDots.width, height: Metrics.pageDots.height)
        .background { MockGlass(shape: Capsule()) }
    }

    /// An app's name: Pixfin's own, the Watch app's as iOS names it in the reader's language, or
    /// a bar where another app's would be.
    @ViewBuilder
    private func label(for placed: Metrics.PlacedIcon) -> some View {
        switch placed.icon {
        case .pixfin:
            pixfinLabel
        case .watch:
            appName(Text("WidgetGuide.Picture.Watch.AppName", bundle: .module))
        case .tile:
            Capsule()
                .fill(.white.opacity(0.7))
                .frame(width: placed.labelWidth, height: 6)
        }
    }

    /// How far icon `index` is turned at `time`. Neighbours swing against each other and each
    /// starts at its own point in the swing, as the real ones do, rather than the whole grid
    /// rocking as one.
    ///
    /// `scale` narrows the swing for something wider than an icon, so its corners move as far
    /// as an icon's do: a widget five times an icon's width, swung as far, would sweep its ends
    /// up and down by several points.
    private func jiggle(_ index: Int, at time: TimeInterval?, scale: Double = 1) -> Angle {
        guard let time else { return .zero }
        let phase = Double(index) * 2.1 + (index.isMultiple(of: 2) ? 0 : .pi)
        return .degrees(Metrics.jiggleDegrees * scale * sin(2 * .pi * Metrics.jiggleFrequency * time + phase))
    }

    // MARK: - The paintbrush's menu

    /// The menu the paintbrush opens: Add Widget, Customize, Edit Wallpaper and Edit Pages, on
    /// glass, with its top-left corner where the button was.
    ///
    /// **The glass shows the Home Screen under it, blurred**: the scenery and the apps drawn a
    /// second time, still, moved so they line up with the ones behind the menu, then blurred
    /// and brightened as Liquid Glass does. `MockGlass`'s plain fill would leave the apps under
    /// the menu sharp enough to fight its words.
    ///
    /// **As wide as iOS draws it, or wider**: a menu is 253 pt across in English, and grows
    /// with a longer item, as German's does.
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
            EditMenuGlyph(item: item, device: .iPhone)
                .font(.system(size: 17))
                .frame(width: Metrics.menuGlyphColumnWidth)
                .padding(.leading, Metrics.menuGlyphColumnLeading)
            Text(item.titleKey, bundle: .module)
                .font(.system(size: 17))
                .lineLimit(1)
                .fixedSize()
                .padding(.leading, Metrics.menuTitleGap)
        }
        .foregroundStyle(.white)
        .frame(height: Metrics.menuRowHeight)
    }

    // MARK: - Sheets

    /// A sheet from `top` to below the foot of the screen, so its lower corners are never on it,
    /// in the system's own sheet colour, `width` across and centred. One pushed back behind
    /// another is dimmed, as the system dims it.
    private func sheet(top: CGFloat, width: CGFloat = Metrics.screen.width, pushedBack: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.sheetCornerRadius, style: .continuous)
        return shape
            .fill(Color(uiColor: .secondarySystemBackground))
            .overlay { shape.fill(.black.opacity(pushedBack ? 0.1 : 0)) }
            .frame(width: width, height: Metrics.screen.height - top + Metrics.sheetCornerRadius)
            .offset(x: (Metrics.screen.width - width) / 2, y: top)
    }

    /// A sheet's grabber, at the top of the sheet whose top edge is `top`.
    private func grabber(top: CGFloat) -> some View {
        Capsule()
            .fill(Color(uiColor: .systemGray3))
            .frame(width: Metrics.grabber.width, height: Metrics.grabber.height)
            .position(x: Metrics.screen.width / 2, y: top + Metrics.grabberDrop)
    }

    /// Pixfin's icon at `size`, rounded as the Home Screen rounds it.
    private func pixfinIcon(size: CGFloat) -> some View {
        Image.pixfinAppIcon
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(
                RoundedRectangle(cornerRadius: size * Metrics.iconCornerRadius / Metrics.iconSize, style: .continuous)
            )
    }

    // MARK: - The widget search

    /// The sheet Add Widget opens, with "Pixfin" typed into its search field and Pixfin the one
    /// result: the grabber, the search field and its clear button, the close button beside it,
    /// and the result's row with a hairline under it.
    ///
    /// **In the reader's appearance**, as the system's own sheet is: system backgrounds and
    /// label colours, where the Home Screen behind it keeps its wallpaper's.
    ///
    /// **No words to translate**: the field holds the app's name, and the result is the app.
    /// The keyboard the search raises sits below where the step's picture is cut off, so it is
    /// not drawn.
    private var widgetSearchSheet: some View {
        ZStack(alignment: .topLeading) {
            sheet(top: Metrics.sheetTop)
            grabber(top: Metrics.sheetTop)

            Capsule()
                .fill(Color(uiColor: .tertiarySystemBackground))
                .overlay { Capsule().strokeBorder(Color(uiColor: .separator), lineWidth: 0.5) }
                .shadow(color: .black.opacity(0.06), radius: 4, y: 1)
                .frame(width: Metrics.searchField.width, height: Metrics.searchField.height)
                .position(x: Metrics.searchField.midX, y: Metrics.searchField.midY)

            Image(systemName: "magnifyingglass")
                .font(.system(size: 19))
                .foregroundStyle(.secondary)
                .position(x: Metrics.searchGlyphCentreX, y: Metrics.searchField.midY)

            // The query with the cursor after it, from where the field's text starts.
            HStack(spacing: 1.5) {
                Text(verbatim: "Pixfin")
                    .font(.system(size: 19))
                    .foregroundStyle(.primary)
                Capsule()
                    .fill(.tint)
                    .frame(width: 2, height: 22)
            }
            .fixedSize()
            .frame(width: Metrics.searchTextWidth, alignment: .leading)
            .position(x: Metrics.searchTextLeading + Metrics.searchTextWidth / 2, y: Metrics.searchField.midY)

            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(.primary)
                .position(x: Metrics.searchClearCentreX, y: Metrics.searchField.midY)

            Circle()
                .fill(Color(uiColor: .tertiarySystemBackground))
                .overlay { Circle().strokeBorder(Color(uiColor: .separator), lineWidth: 0.5) }
                .shadow(color: .black.opacity(0.06), radius: 4, y: 1)
                .overlay {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                }
                .frame(width: Metrics.searchField.height, height: Metrics.searchField.height)
                .position(x: Metrics.closeButtonCentreX, y: Metrics.searchField.midY)

            pixfinIcon(size: Metrics.resultIconSize)
                .position(x: Metrics.resultIconCentre.x, y: Metrics.resultIconCentre.y)

            Text(verbatim: "Pixfin")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)
                .fixedSize()
                .frame(width: Metrics.searchTextWidth, alignment: .leading)
                .position(x: Metrics.resultNameLeading + Metrics.searchTextWidth / 2, y: Metrics.resultIconCentre.y)

            Rectangle()
                .fill(Color(uiColor: .separator))
                .frame(width: Metrics.screen.width - Metrics.resultNameLeading, height: 1.0 / 3.0)
                .position(
                    x: (Metrics.screen.width + Metrics.resultNameLeading) / 2,
                    y: Metrics.resultSeparatorY
                )
        }
    }

    // MARK: - Pixfin's widget sheet

    /// Pixfin's own sheet in the widget gallery, over the gallery's sheet, which it pushes back:
    /// the app at the top, the widget's name and description, the widget between the other
    /// sizes, the page dots and Add Widget.
    ///
    /// **The widget and its words are the real ones**: `TankWidgetShowcase` draws the entry the
    /// widget would draw now, and the name and description are the ones the widget declares to
    /// the gallery, `TankWidget.displayName` and `.galleryDescription`.
    ///
    /// **The other sizes stand either side, a little further back**, the small one to the left
    /// and the large one to the right, as the gallery shows them: only an edge of each is on
    /// the screen, which is what says there is something to swipe to.
    private var widgetSizesSheet: some View {
        ZStack(alignment: .topLeading) {
            // The gallery's sheet, pushed back behind Pixfin's.
            sheet(top: Metrics.sheetTop, width: Metrics.pushedBackSheetWidth, pushedBack: true)
            sheet(top: Metrics.widgetSheetTop)
            grabber(top: Metrics.widgetSheetTop)

            pixfinIcon(size: Metrics.widgetSheetIconSize)
                .position(Metrics.widgetSheetIconCentre)
            Text(verbatim: "Pixfin")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
                .fixedSize()
                .frame(width: Metrics.searchTextWidth, alignment: .leading)
                .position(
                    x: Metrics.widgetSheetNameLeading + Metrics.searchTextWidth / 2,
                    y: Metrics.widgetSheetIconCentre.y
                )
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.primary)
                .position(Metrics.widgetSheetCloseCentre)

            TankWidget.displayName
                .font(.system(size: 27, weight: .bold))
                .foregroundStyle(.primary)
                .fixedSize()
                .position(x: Metrics.screen.width / 2, y: Metrics.widgetTitleCentreY)
            TankWidget.galleryDescription
                .font(.system(size: 17))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(width: Metrics.widgetDescriptionWidth)
                .fixedSize(horizontal: false, vertical: true)
                .position(x: Metrics.screen.width / 2, y: Metrics.widgetDescriptionCentreY)

            widgetPreview(.systemSmall, canvas: Metrics.smallWidget, scale: Metrics.neighbourScale)
                .position(Metrics.smallWidgetCentre)
            widgetPreview(.systemLarge, canvas: Metrics.largeWidget, scale: Metrics.neighbourScale)
                .position(Metrics.largeWidgetCentre)
            widgetPreview(.systemMedium, canvas: Metrics.mediumWidget, scale: Metrics.previewScale)
                .position(Metrics.mediumWidgetCentre)

            // Three sizes, the medium one showing.
            HStack(spacing: Metrics.sizeDotPitch - Metrics.sizeDotDiameter) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(index == 1 ? Color.primary : Color(uiColor: .systemGray3))
                        .frame(width: Metrics.sizeDotDiameter, height: Metrics.sizeDotDiameter)
                }
            }
            .position(x: Metrics.screen.width / 2, y: Metrics.sizeDotsCentreY)

            HStack(spacing: 6.7) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 18))
                Text(EditMenuItem.addWidget.titleKey, bundle: .module)
                    .font(.system(size: 18))
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(.white)
            .frame(width: Metrics.addWidgetButton.width, height: Metrics.addWidgetButton.height)
            .background { Capsule().fill(Color.blue.opacity(0.82)) }
            .position(x: Metrics.addWidgetButton.midX, y: Metrics.addWidgetButton.midY)
        }
    }

    /// Pixfin's widget in `family`, laid out on the canvas the family has on this phone and
    /// shown at `scale` of it, as the gallery previews it. A plain card stands in until the
    /// entry has been read.
    private func widgetPreview(_ family: WidgetFamily, canvas: CGSize, scale: CGFloat) -> some View {
        widgetContent(family)
            .frame(width: canvas.width, height: canvas.height)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.widgetCornerRadius, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
        .scaleEffect(scale)
    }

    // MARK: - Metrics

    /// Where everything sits on the 430 x 932 pt screen, measured off the recording.
    enum Metrics {

        static let screen = PhoneMockupGeometry.screen

        /// The icon grid: 68 pt icons, their top-left corners from (32.5, 85) at a pitch of
        /// 99 pt across and 107 pt down, with each name centred 13 pt below its icon.
        static let iconSize: CGFloat = 68
        static let iconCornerRadius: CGFloat = 15.2
        static let gridOrigin = CGPoint(x: 32.5, y: 85)
        static let columnPitch: CGFloat = 99
        static let rowPitch: CGFloat = 107
        static let labelDrop: CGFloat = 13

        /// The minus badge: 25.5 pt across, centred 2.5 pt right of and 3.5 pt below its icon's
        /// top-left corner.
        static let badgeDiameter: CGFloat = 25.5
        static let badgeCentre = CGPoint(x: 2.5, y: 3.5)

        /// The paintbrush and checkmark buttons, 42 pt in from each side and level with the
        /// Dynamic Island.
        static let topButton = CGSize(width: 68, height: 27.7)
        static let leadingTopButtonCentre = CGPoint(x: 42 + 34, y: 16 + 13.85)
        static let trailingTopButtonCentre = CGPoint(x: 430 - 42 - 34, y: 16 + 13.85)

        /// The page dots' capsule, with the first dot the smaller one it is on iOS.
        static let pageDots = CGRect(x: 176, y: 756.7, width: 78, height: 29.3)
        static let pageDotDiameters: [CGFloat] = [4.3, 6.5, 6.5, 6.5]
        static let currentPage = 2

        /// The dock: 14.5 pt in from the sides and the bottom, its corners concentric with the
        /// screen's, its icons on the grid's columns.
        static let dock = CGRect(x: 14.5, y: 812.7, width: 401, height: 104.7)
        static let dockCornerRadius: CGFloat = 40.5

        /// The paintbrush's menu: its top-left corner where the button's was, 253 pt across in
        /// English, 42 pt rows of 17 pt text with 10 pt above and below them, each glyph
        /// centred 41.5 pt in and each name starting 65 pt in.
        static let menuOrigin = CGPoint(x: 42, y: 59)
        static let menuMinWidth: CGFloat = 253
        static let menuCornerRadius: CGFloat = 34
        static let menuVerticalPadding: CGFloat = 10
        static let menuTrailingPadding: CGFloat = 24
        static let menuRowHeight: CGFloat = 42
        static let menuGlyphColumnLeading: CGFloat = 22
        static let menuGlyphColumnWidth: CGFloat = 39
        static let menuTitleGap: CGFloat = 4

        /// Where the finger holds in step 1: the empty half of the third row.
        static let holdPoint = CGPoint(x: 314, y: 333)

        /// Where the finger taps in the watch's step 1: the Watch app, towards the top right of
        /// its icon, so the watch on it and the name under it both stay in sight.
        static let watchAppPoint = CGPoint(x: 286, y: 316)

        /// Where the finger taps in step 2: Add Widget's glyph, the first row of the menu.
        static let addWidgetPoint = CGPoint(
            x: menuOrigin.x + menuGlyphColumnLeading + menuGlyphColumnWidth / 2,
            y: menuOrigin.y + menuVerticalPadding + menuRowHeight / 2
        )

        /// The sheets: the widget search's is full width from 118 pt down, with 38 pt corners,
        /// over the Home Screen dimmed by about a quarter, and a 60 x 3.7 pt grabber 14.5 pt
        /// below its top.
        static let sheetTop: CGFloat = 118
        static let sheetCornerRadius: CGFloat = 38
        static let sheetDimming: Double = 0.28
        static let grabber = CGSize(width: 60, height: 3.7)
        static let grabberDrop: CGFloat = 14.5

        /// Its search field, a 44 pt capsule, with the magnifying glass, the query in 19 pt from
        /// 83.7 pt in, and the clear button inside it, and the 44 pt close button beside it.
        static let searchField = CGRect(x: 30, y: 152.7, width: 308, height: 44)
        static let searchGlyphCentreX: CGFloat = 62.7
        static let searchTextLeading: CGFloat = 83.7
        static let searchTextWidth: CGFloat = 200
        static let searchClearCentreX: CGFloat = 310.2
        static let closeButtonCentreX: CGFloat = 378.5

        /// The one result: a 48 pt icon 29 pt in, the name from 94.7 pt in, and a hairline
        /// under the row from the name to the sheet's edge.
        static let resultIconSize: CGFloat = 48
        static let resultIconCentre = CGPoint(x: 53, y: 256.7)
        static let resultNameLeading: CGFloat = 94.7
        static let resultSeparatorY: CGFloat = 291.7

        /// Where the finger taps in step 3: the result's name.
        static let searchResultPoint = CGPoint(x: 118, y: 257)

        /// Pixfin's widget sheet: in front of the gallery's, from 128 pt down, with the gallery's
        /// pushed back behind it to 374 pt across. The app's 30 pt icon and name at its top
        /// left, the close button at its top right, then the widget's name in 27 pt bold and
        /// its description in 17 pt.
        static let widgetSheetTop: CGFloat = 128
        static let pushedBackSheetWidth: CGFloat = 374
        static let widgetSheetIconSize: CGFloat = 30
        static let widgetSheetIconCentre = CGPoint(x: 36, y: 164.3)
        static let widgetSheetNameLeading: CGFloat = 60.3
        static let widgetSheetCloseCentre = CGPoint(x: 397.7, y: 159.5)
        static let widgetTitleCentreY: CGFloat = 238
        static let widgetDescriptionCentreY: CGFloat = 270.6
        static let widgetDescriptionWidth: CGFloat = 390

        /// The widget's canvases on this iPhone under iOS 27, measured off the recording rather
        /// than taken from the older size tables: the medium one lands 372 x 175 pt, as wide as
        /// the four columns of apps and 3.5 pt beyond them either side, and as tall as two rows.
        /// The small and large ones follow the same grid. The corner is the one the app clips
        /// the widget to elsewhere.
        ///
        /// The gallery shows the medium one at 93.5% of its size, centred 534.5 pt down, and
        /// the other two at 90% either side of it, 28 pt away, with only an edge of each on the
        /// screen.
        static let smallWidget = CGSize(width: 175, height: 175)
        static let mediumWidget = CGSize(width: 372, height: 175)
        static let largeWidget = CGSize(width: 372, height: 389)
        /// iOS 27's extra-large portrait tile: the large one's width and six rows tall, measured
        /// off a screenshot of it on this iPhone.
        static let extraLargePortraitWidget = CGSize(width: 372, height: 603)
        static let widgetCornerRadius: CGFloat = 24
        static let previewScale: CGFloat = 0.935
        static let neighbourScale: CGFloat = 0.9
        static let mediumWidgetCentre = CGPoint(x: 215, y: 534.5)
        static let smallWidgetCentre = CGPoint(
            x: mediumWidgetCentre.x - (mediumWidget.width * previewScale + smallWidget.width * neighbourScale) / 2 - 28,
            y: 534.5
        )
        static let largeWidgetCentre = CGPoint(
            x: mediumWidgetCentre.x + (mediumWidget.width * previewScale + largeWidget.width * neighbourScale) / 2 + 28,
            y: 540
        )

        /// The dots under the sizes, and Add Widget at the foot of the sheet.
        static let sizeDotsCentreY: CGFloat = 806
        static let sizeDotDiameter: CGFloat = 7
        static let sizeDotPitch: CGFloat = 17.5
        static let addWidgetButton = CGRect(x: 23.3, y: 823.3, width: 383, height: 52)

        /// Where the finger taps in step 4: Add Widget, beside its words.
        static let addWidgetButtonPoint = CGPoint(x: 283, y: 851)

        /// The widget once added: across the top two rows of apps, its name 11 pt under it, and
        /// its minus badge further in from the corner than an app's, since its corner is rounder.
        static let placedWidgetFrame = CGRect(
            x: (screen.width - mediumWidget.width) / 2,
            y: gridOrigin.y,
            width: mediumWidget.width,
            height: mediumWidget.height
        )
        static let placedWidgetLabelDrop: CGFloat = 11

        /// The widget placed at `size`, from the same top-left corner as the medium one.
        static func placedFrame(for size: HomeScreenWidgetPicture.Size) -> CGRect {
            let canvas = switch size {
            case .medium:     mediumWidget
            case .large:      largeWidget
            case .extraLarge: extraLargePortraitWidget
            }
            return CGRect(x: (screen.width - canvas.width) / 2, y: gridOrigin.y, width: canvas.width, height: canvas.height)
        }

        /// How many rows of apps a widget at `size` takes.
        static func widgetRows(_ size: HomeScreenWidgetPicture.Size) -> Int {
            switch size {
            case .medium:     2
            case .large:      4
            case .extraLarge: 6
            }
        }

        /// The last row an app fits on above the page dots.
        static let lastRow = 5
        static let placedWidgetBadgeCentre = CGPoint(x: 6.4, y: 8.5)

        /// The jiggle: a little wider than a real one, since the picture draws the Home Screen
        /// at well under half its size and a real swing would all but vanish there.
        static let jiggleDegrees: Double = 2.6
        static let jiggleFrequency: Double = 3.8

        static func iconCentre(column: Int, row: Int) -> CGPoint {
            CGPoint(
                x: gridOrigin.x + CGFloat(column) * columnPitch + iconSize / 2,
                y: gridOrigin.y + CGFloat(row) * rowPitch + iconSize / 2
            )
        }

        static func labelCentre(column: Int, row: Int) -> CGPoint {
            CGPoint(
                x: iconCentre(column: column, row: row).x,
                y: gridOrigin.y + CGFloat(row) * rowPitch + iconSize + labelDrop
            )
        }

        static func dockIconCentre(column: Int) -> CGPoint {
            CGPoint(x: iconCentre(column: column, row: 0).x, y: dock.midY)
        }

        /// An icon on the grid, with the width of the bar standing in for its name.
        struct PlacedIcon {
            let icon: Icon
            let column: Int
            let row: Int
            var labelWidth: CGFloat = 0
        }

        /// Two full rows and two apps on the third, so the third row has room for a finger;
        /// Pixfin on the second.
        static let grid: [PlacedIcon] = [
            PlacedIcon(icon: .tile(symbol: "cloud.sun.fill", tint: .cyan), column: 0, row: 0, labelWidth: 44),
            PlacedIcon(icon: .tile(symbol: "calendar", tint: .red), column: 1, row: 0, labelWidth: 50),
            PlacedIcon(icon: .tile(symbol: "photo.fill", tint: .orange), column: 2, row: 0, labelWidth: 38),
            PlacedIcon(icon: .tile(symbol: "clock.fill", tint: .indigo), column: 3, row: 0, labelWidth: 34),
            PlacedIcon(icon: .tile(symbol: "envelope.fill", tint: .blue), column: 0, row: 1, labelWidth: 30),
            PlacedIcon(icon: .tile(symbol: "music.note", tint: .pink), column: 1, row: 1, labelWidth: 36),
            PlacedIcon(icon: .pixfin, column: 2, row: 1),
            PlacedIcon(icon: .tile(symbol: "map.fill", tint: .green), column: 3, row: 1, labelWidth: 30),
            PlacedIcon(icon: .tile(symbol: "book.fill", tint: .teal), column: 0, row: 2, labelWidth: 34),
            PlacedIcon(icon: .tile(symbol: "gamecontroller.fill", tint: .purple), column: 1, row: 2, labelWidth: 46),
        ]

        /// The Home Screen at rest: the same apps, the Watch app and one more filling the third
        /// row, and a fourth row under them, which the picture fades out across.
        static let restGrid: [PlacedIcon] = grid + [
            PlacedIcon(icon: .watch, column: 2, row: 2),
            PlacedIcon(icon: .tile(symbol: "note.text", tint: .orange), column: 3, row: 2, labelWidth: 36),
            PlacedIcon(icon: .tile(symbol: "heart.fill", tint: .red), column: 0, row: 3, labelWidth: 38),
            PlacedIcon(icon: .tile(symbol: "headphones", tint: .indigo), column: 1, row: 3, labelWidth: 46),
            PlacedIcon(icon: .tile(symbol: "cart.fill", tint: .teal), column: 2, row: 3, labelWidth: 40),
            PlacedIcon(icon: .tile(symbol: "figure.run", tint: .green), column: 3, row: 3, labelWidth: 44),
        ]

        /// The dock's four, which carry no names.
        static let dockIcons: [Icon] = [
            .tile(symbol: "phone.fill", tint: .green),
            .tile(symbol: "message.fill", tint: .green),
            .tile(symbol: "globe", tint: .blue),
            .tile(symbol: "camera.fill", tint: .gray),
        ]
    }

    /// An app on the Home Screen: Pixfin, the Watch app, or a stand-in for someone else's.
    enum Icon {
        case pixfin
        /// The Watch app, which the watch's first step opens.
        case watch
        case tile(symbol: String, tint: Tint)

        /// The tile an app is drawn as, its glyph and its colour: every app's but Pixfin's,
        /// whose icon is its own. The Watch app's stands in for Apple's icon as the others'
        /// stand in for theirs: a black tile with a watch on it.
        var tile: (symbol: String, tint: Tint)? {
            switch self {
            case .pixfin:                 nil
            case .watch:                  ("applewatch", .black)
            case let .tile(symbol, tint): (symbol, tint)
            }
        }
    }

    /// A stand-in app's colour: a system colour, so it needs no colour of its own.
    enum Tint {
        case black, blue, cyan, gray, green, indigo, orange, pink, purple, red, teal

        var color: Color {
            switch self {
            case .black:  .black
            case .blue:   .blue
            case .cyan:   .cyan
            case .gray:   .gray
            case .green:  .green
            case .indigo: .indigo
            case .orange: .orange
            case .pink:   .pink
            case .purple: .purple
            case .red:    .red
            case .teal:   .teal
            }
        }
    }
}

/// An item of the paintbrush's menu, in the order iOS 27 lists them.
enum EditMenuItem: CaseIterable {
    case addWidget, customize, editWallpaper, editPages

    /// The item's name as iOS shows it in the reader's language.
    var titleKey: LocalizedStringKey {
        switch self {
        case .addWidget:     "WidgetGuide.Picture.AddWidget"
        case .customize:     "WidgetGuide.Picture.Customize"
        case .editWallpaper: "WidgetGuide.Picture.EditWallpaper"
        case .editPages:     "WidgetGuide.Picture.EditPages"
        }
    }
}

/// An item's glyph, as iOS 27 draws it.
///
/// **Add Widget's is the public `widget.small.badge.plus`; the other three are built here.**
/// Customize's and Edit Pages' are private system symbols no app can load
/// (`apps.iphone.badge.paintbrush` and `apps.iphone.on.rectangle.portrait`), and Edit
/// Wallpaper's flower is in neither the public catalogue nor the private one. A phone with a
/// paintbrush over its corner, a phone with a page behind it and eight petals round a centre
/// are what the three show, at a size where nobody can tell them from the originals. On an iPad
/// Customize's is an iPad under the paintbrush (`apps.ipad`), as iPadOS draws it.
struct EditMenuGlyph: View {

    let item: EditMenuItem

    /// The device whose menu it is: Customize shows that device with a paintbrush over it.
    let device: MockupDevice

    var body: some View {
        switch item {
        case .addWidget:
            Image(systemName: "widget.small.badge.plus")
        case .customize:
            Image(systemName: customizeSymbol)
                .overlay(alignment: .bottomLeading) {
                    Image(systemName: "paintbrush.fill")
                        .font(.system(size: 9, weight: .bold))
                        .offset(x: -3, y: 1)
                }
        case .editWallpaper:
            FlowerGlyph()
        case .editPages:
            PagesGlyph()
        }
    }

    /// The device under Customize's paintbrush: a phone's apps on a phone, an iPad's on an iPad.
    private var customizeSymbol: String {
        switch device {
        case .iPhone, .iPhoneDuoFolded, .iPhoneDuoOpen: "apps.iphone"
        case .iPad:                                     "apps.ipad"
        }
    }
}

/// Edit Wallpaper's flower: eight petals round a small centre, all outlined.
private struct FlowerGlyph: View {

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { petal in
                Ellipse()
                    .stroke(lineWidth: 1.4)
                    .frame(width: 4.6, height: 5.2)
                    .offset(y: -5.6)
                    .rotationEffect(.degrees(Double(petal) * 45))
            }
            Circle()
                .stroke(lineWidth: 1.4)
                .frame(width: 4.8, height: 4.8)
        }
        .frame(width: 20, height: 20)
    }
}

/// Edit Pages' glyph: a phone with its apps, and the edge of a page behind it to the lower
/// right.
private struct PagesGlyph: View {

    var body: some View {
        Canvas { context, _ in
            let phone = CGRect(x: 2.5, y: 0.5, width: 10, height: 16.5)
            let line = StrokeStyle(lineWidth: 1.4)

            // The page behind, only where the phone and a hair round it do not cover it.
            var behind = context
            behind.clip(
                to: Path(roundedRect: phone.insetBy(dx: -1.3, dy: -1.3), cornerRadius: 4),
                options: .inverse
            )
            behind.stroke(
                Path(roundedRect: phone.offsetBy(dx: 4, dy: 2.5), cornerRadius: 2.8),
                with: .color(.white),
                style: line
            )

            // The phone in front: its outline, a grid of apps and the dock's row.
            context.stroke(Path(roundedRect: phone, cornerRadius: 2.8), with: .color(.white), style: line)
            let rows: [CGFloat] = [2.6, 4.8, 7.0, 12.4]
            for row in rows {
                for column in 0..<3 {
                    let dot = CGRect(
                        x: phone.minX + 2.4 + CGFloat(column) * 2.2,
                        y: phone.minY + row,
                        width: 1.3,
                        height: 1.3
                    )
                    context.fill(Path(ellipseIn: dot), with: .color(.white))
                }
            }
        }
        .frame(width: 20, height: 20)
    }
}

/// An app's icon: the icon, a hairline of light round its edge as iOS 26 draws one, and in
/// jiggle mode the minus badge over its top-left corner.
struct HomeScreenIcon: View {

    let icon: HomeScreenMockup.Icon

    /// Whether the minus badge is on it, as it is on every app in jiggle mode.
    let badged: Bool

    private typealias Metrics = HomeScreenMockup.Metrics

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.iconCornerRadius, style: .continuous)
        ZStack {
            if let tile = icon.tile {
                shape.fill(tile.tint.color.gradient)
                Image(systemName: tile.symbol)
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(.white)
            } else {
                Image.pixfinAppIcon
                    .resizable()
                    .interpolation(.high)
            }
        }
        .frame(width: Metrics.iconSize, height: Metrics.iconSize)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.22), lineWidth: 1) }
        .overlay(alignment: .topLeading) {
            if badged {
                MinusBadge()
                    .offset(
                        x: Metrics.badgeCentre.x - Metrics.badgeDiameter / 2,
                        y: Metrics.badgeCentre.y - Metrics.badgeDiameter / 2
                    )
            }
        }
    }
}

/// The badge jiggle mode puts on every app: a pale glass disc with a dark minus in it.
struct MinusBadge: View {

    var body: some View {
        let diameter = HomeScreenMockup.Metrics.badgeDiameter
        Circle()
            .fill(.white.opacity(0.66))
            .overlay { Circle().strokeBorder(.white.opacity(0.6), lineWidth: 0.8) }
            .overlay {
                Capsule()
                    .fill(.black.opacity(0.78))
                    .frame(width: 10.5, height: 2.4)
            }
            .frame(width: diameter, height: diameter)
    }
}

/// The handle iOS 27 puts round a widget's bottom-right corner in jiggle mode, to drag it to
/// another size: a short, thick glass arc that follows the corner just outside it. Laid over
/// the widget's own frame.
struct ResizeHandle: View {

    let cornerRadius: CGFloat

    var body: some View {
        ResizeHandleArc(cornerRadius: cornerRadius)
            .stroke(.white.opacity(0.6), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
            .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
    }
}

/// The handle's arc in the widget's frame: round the centre of the bottom-right corner's curve,
/// 1 pt outside it, from just past where the right edge starts to bend to just short of where
/// the bottom edge straightens, as measured off the recording.
private struct ResizeHandleArc: Shape {

    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let centre = CGPoint(x: rect.maxX - cornerRadius, y: rect.maxY - cornerRadius)
        let radius = cornerRadius + 1
        let steps = 30
        var path = Path()
        for step in 0...steps {
            let angle = (5 + 75 * Double(step) / Double(steps)) * .pi / 180
            let point = CGPoint(
                x: centre.x + radius * CGFloat(cos(angle)),
                y: centre.y + radius * CGFloat(sin(angle))
            )
            if step == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }
}

/// The glass of the Home Screen's own chrome, drawn plainly: a pale fill and a rim brighter at
/// the top.
///
/// **Not `glassSurface`.** Real Liquid Glass does not render offscreen, and the helper's
/// fallback, under Reduce Transparency or in a snapshot, is an opaque panel, which on a picture
/// of a Home Screen would read as grey slabs. At the size a step draws the phone, a fill and a
/// rim are all the glass there is to see.
struct MockGlass<S: InsettableShape>: View {

    let shape: S

    var body: some View {
        shape
            .fill(.white.opacity(0.14))
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.55), .white.opacity(0.14)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
            }
    }
}

/// The Home Screen at rest with Pixfin's widget placed at its top, drawn from `widget` on
/// `device`'s own Home Screen: the phone's widget at `size` across its top rows (iOS 27's
/// portrait tile for the extra-large one, so a caller offers it only there), the iPad's
/// extra-large one, and the Duo's medium one in the posture it is held in. The paywall's showcase
/// puts it inside a `DeviceMockup` of the same device. Laid out at `device.screen`. Still, since
/// nothing on a resting Home Screen moves.
public struct HomeScreenWidgetPicture: View {

    /// Where the widget sits on `device`'s screen, in points of `device.screen`: what a caller
    /// zooms in on.
    public static func widgetFrame(on device: MockupDevice, size: Size = .medium) -> CGRect {
        switch device {
        case .iPhone:          HomeScreenMockup.Metrics.placedFrame(for: size)
        case .iPad:            PadHomeScreenMockup.Metrics.placedWidgetFrame
        case .iPhoneDuoFolded: DuoHomeScreenMockup.Metrics.layout(.folded).placedWidgetFrame
        case .iPhoneDuoOpen:   DuoHomeScreenMockup.Metrics.layout(.open).placedWidgetFrame
        }
    }

    /// The sizes the phone's Home Screen can hold the widget at.
    public enum Size: Hashable, Sendable {
        case medium, large, extraLarge

        /// The family drawn: the portrait tile for the extra-large one where the system has
        /// it, the large one before iOS 27, which has none.
        var family: WidgetFamily {
            switch self {
            case .medium: return .systemMedium
            case .large:  return .systemLarge
            case .extraLarge:
                if #available(iOS 27.0, *) { return .systemExtraLargePortrait }
                return .systemLarge
            }
        }
    }

    private let device: MockupDevice
    private let widget: TankWidgetEntry
    private let size: Size

    public init(device: MockupDevice, widget: TankWidgetEntry, size: Size = .medium) {
        self.device = device
        self.widget = widget
        self.size = size
    }

    public var body: some View {
        switch device {
        case .iPhone:
            HomeScreenMockup(moment: .widgetResting, jiggles: false, widget: widget, placedSize: size)
        case .iPad:
            PadHomeScreenMockup(moment: .widgetAdded, jiggles: false, widget: widget, atRest: true)
        case .iPhoneDuoFolded:
            DuoHomeScreenMockup(posture: .folded, moment: .widgetAdded, jiggles: false, widget: widget, atRest: true)
        case .iPhoneDuoOpen:
            DuoHomeScreenMockup(posture: .open, moment: .widgetAdded, jiggles: false, widget: widget, atRest: true)
        }
    }
}
