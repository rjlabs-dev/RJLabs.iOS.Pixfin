import SharedUI
import SwiftUI
import UIKit
import WidgetKit
import Widgets

/// The Lock Screen, at one moment of adding a widget to it, drawn for the widget how-to's steps.
/// It is laid out at `PhoneMockupGeometry.screen` and goes inside a `PhoneMockup`.
///
/// **Measured off iOS 27**, a screenshot of the Lock Screen and a recording of the whole flow on
/// a 430 x 932 pt iPhone, so its proportions are a real Lock Screen's: the status bar, the date
/// over the clock, and the flashlight and camera buttons above the home indicator; the gallery
/// of wallpapers that touching and holding it opens, the Lock Screen shrunk into a card over
/// Customize; the editor Customize opens, where the date, the clock and the widgets under them
/// each sit in a box; the list of apps Add Widgets opens over it; Pixfin's sheet in the list's
/// place; and the editor again, with Pixfin's widget in its box. `Metrics` holds the numbers.
///
/// **Other apps in the list are the Home Screen's stand-ins**: tinted tiles, with bars for
/// their names, so no other company's icon or name ships in Pixfin. Pixfin's icon and name are
/// the one real row.
///
/// **The system's words are its own**: Customize, Focus, the collection's name, Cancel, Done,
/// Add Widgets and the line on how to add a widget are the strings iOS 27 itself shows, in each
/// language, taken from its Lock Screen frameworks. So German's Cancel is iOS's own
/// abbreviation, "Abbr.", which fits the editor's narrow button.
///
/// **Pixfin's widget is the real one**, as on the Home Screen's sheet: its sheet draws the
/// widget's own faces from the entry the widget would draw now, white as the Lock Screen draws
/// them, and its name and description are the ones the widget declares to the gallery.
///
/// **The time and date never change**: 9:41 on Tuesday 9 January, the time and day of the first
/// iPhone's keynote, which Apple's own pictures of its screens show. They are formatted in the
/// reader's locale and hour cycle, so the picture follows the language and stays the same in
/// every snapshot. Both are made and formatted in UTC, so no time zone turns 9:41 into another
/// hour or the 9th into the 8th.
///
/// **The clock is SF Pro Rounded**, the nearest public face to the Lock Screen's own, whose
/// figures have the same rounded ends: semibold, set a little tighter than the face sets
/// itself, it is as tall and about as wide. On the Lock Screen the date is vibrant, white
/// lightened onto the wallpaper, and the clock plain white. In the gallery and the editor both
/// are glass, as iOS draws them there: paler, a tint of the wallpaper.
///
/// **The wallpapers either side of the card are other water from the app**, maple-leaf gold
/// and blackwater indigo, standing in for whatever else a reader has set up, as the Home
/// Screen's tiles stand in for other apps.
///
/// **The carrier's name is a bar**, as other apps' names are on the Home Screen, so no network's
/// name ships in Pixfin. The signal bars and the battery are drawn from their measurements; the
/// Wi-Fi fan and the two buttons' glyphs are the system's own symbols.
///
/// **The wallpaper is Pixfin's Still Water** (`StillWaterWallpaper`), the Home Screen's too.
struct LockScreenMockup: View {

    /// Which moment of adding a widget the picture shows.
    enum Moment {
        /// The Lock Screen, a finger touching and holding an empty spot below the clock: step 1.
        case holding
        /// The gallery of wallpapers the hold opens, a finger on Customize: step 2.
        case gallery
        /// The editor Customize opens, a finger on Add Widgets under the clock: step 3.
        case editor
        /// The list of apps Add Widgets opens, scrolled down to Pixfin, a finger on it: step 4.
        case widgetList
        /// Pixfin's sheet, which tapping Pixfin opens, a finger on its rectangular widget: step 5.
        case widgetSheet
        /// The editor again, the lists closed and Pixfin's rectangular widget in the widgets'
        /// box, a finger on Done: step 6.
        case widgetAdded

        /// Where the finger is.
        var touchPoint: CGPoint {
            switch self {
            case .holding: Metrics.holdPoint
            case .gallery: Metrics.customizePoint
            case .editor: Metrics.addWidgetsPoint
            case .widgetList: Metrics.pixfinRowPoint
            case .widgetSheet: Metrics.rectangularWidgetPoint
            case .widgetAdded: Metrics.donePoint
            }
        }
    }

    /// How the date and the clock are drawn: as the Lock Screen draws them, or as glass while
    /// the Lock Screen is being chosen or edited.
    enum FaceStyle {
        case solid, glass
    }

    let moment: Moment

    /// What Pixfin's widget draws right now, for the moment its sheet is open. `nil` until the
    /// how-to has read it, when the sheet's platters stand empty.
    var widget: TankWidgetEntry? = nil

    /// The reader's locale, whose clock the time is written in.
    @Environment(\.locale) private var locale

    var body: some View {
        ZStack(alignment: .topLeading) {
            switch moment {
            case .holding:
                lockScreen
            case .gallery:
                gallery
            case .editor:
                editor(withWidget: false)
            case .widgetList:
                widgetList
            case .widgetSheet:
                widgetSheet
            case .widgetAdded:
                editor(withWidget: true)
            }

            TouchMark()
                .position(moment.touchPoint)
        }
        .frame(width: Metrics.screen.width, height: Metrics.screen.height)
        // The date is made in UTC and its style formats it in UTC; this keeps it the 9th should
        // the date's text take its time zone from the environment instead.
        .environment(\.timeZone, .gmt)
    }

    // MARK: - The Lock Screen

    /// The Lock Screen at rest: its face, the status bar over it and the two buttons and the
    /// home indicator at its foot.
    private var lockScreen: some View {
        ZStack(alignment: .topLeading) {
            face(.solid)
            statusBar

            quickActionButton(symbol: "flashlight.off.fill", glyphSize: Metrics.flashlightGlyphSize)
                .position(Metrics.flashlightCentre)
            quickActionButton(symbol: "camera.fill", glyphSize: Metrics.cameraGlyphSize)
                .position(Metrics.cameraCentre)
            Capsule()
                .fill(.white)
                .frame(width: Metrics.homeIndicator.width, height: Metrics.homeIndicator.height)
                .position(x: Metrics.homeIndicator.midX, y: Metrics.homeIndicator.midY)
        }
    }

    /// The Lock Screen's wallpaper, date and clock, at full size: the Lock Screen at rest under
    /// its status bar, all of it the gallery's card shows, and the editor under its boxes. The
    /// editor raises the date into a box of its own above the clock's, so it says where the
    /// date's baseline is.
    private func face(_ style: FaceStyle, dateBaseline: CGFloat = Metrics.dateBaseline) -> some View {
        ZStack(alignment: .topLeading) {
            StillWaterWallpaper()
            dateLine(style, baseline: dateBaseline)
            clock(style)
        }
        .frame(width: Metrics.screen.width, height: Metrics.screen.height)
    }

    // MARK: - The status bar

    /// The carrier's name on the left, the signal, Wi-Fi and battery on the right, and under
    /// those the short line that says Control Center is a swipe down away.
    private var statusBar: some View {
        ZStack(alignment: .topLeading) {
            Capsule()
                .fill(.white.opacity(0.75))
                .frame(width: Metrics.carrierBar.width, height: Metrics.carrierBar.height)
                .position(x: Metrics.carrierBar.midX, y: Metrics.carrierBar.midY)

            signalBars
                .position(x: Metrics.signalBars.midX, y: Metrics.signalBars.midY)

            Image(systemName: "wifi")
                .font(.system(size: Metrics.wifiGlyphSize, weight: .semibold))
                .foregroundStyle(.white)
                .position(Metrics.wifiCentre)

            battery
                .position(Metrics.batteryCentre)

            Capsule()
                .fill(.white.opacity(0.3))
                .frame(width: Metrics.controlCenterLine.width, height: Metrics.controlCenterLine.height)
                .position(x: Metrics.controlCenterLine.midX, y: Metrics.controlCenterLine.midY)
        }
    }

    /// Four bars rising to the right, all lit.
    private var signalBars: some View {
        HStack(alignment: .bottom, spacing: Metrics.signalBarGap) {
            ForEach(Metrics.signalBarHeights, id: \.self) { height in
                RoundedRectangle(cornerRadius: Metrics.signalBarCornerRadius, style: .continuous)
                    .fill(.white)
                    .frame(width: Metrics.signalBarWidth, height: height)
            }
        }
        .frame(width: Metrics.signalBars.width, height: Metrics.signalBars.height, alignment: .bottom)
    }

    /// A full battery: a white pill, and the stub of its terminal a hair beyond it.
    private var battery: some View {
        HStack(spacing: Metrics.batteryCapGap) {
            RoundedRectangle(cornerRadius: Metrics.batteryCornerRadius, style: .continuous)
                .fill(.white)
                .frame(width: Metrics.batteryBody.width, height: Metrics.batteryBody.height)
            Capsule()
                .fill(.white.opacity(0.4))
                .frame(width: Metrics.batteryCap.width, height: Metrics.batteryCap.height)
        }
    }

    // MARK: - The date and the clock

    /// The date, over the clock: vibrant, so it takes a little of the wallpaper's colour, and
    /// more of it as glass.
    private func dateLine(_ style: FaceStyle, baseline: CGFloat) -> some View {
        onBaseline(baseline) {
            Text(Metrics.date, format: Metrics.dateStyle)
                .font(.system(size: Metrics.dateFontSize, weight: .semibold))
                .foregroundStyle(.white.opacity(style == .glass ? Metrics.glassOpacity : Metrics.dateOpacity))
                .blendMode(.plusLighter)
        }
    }

    /// The time, as the reader's clock writes it and without AM or PM, as the Lock Screen shows
    /// it: white, or glass, a pale tint lightened onto the wallpaper.
    private func clock(_ style: FaceStyle) -> some View {
        onBaseline(Metrics.clockBaseline) {
            Text(verbatim: Metrics.time(in: locale))
                .font(.system(size: Metrics.clockFontSize, weight: .semibold, design: .rounded))
                .tracking(Metrics.clockTracking)
                .foregroundStyle(.white.opacity(style == .glass ? Metrics.glassOpacity : 1))
                .blendMode(style == .glass ? .plusLighter : .normal)
        }
    }

    /// `content` centred across the screen with its baseline `y` points down it: the base is a
    /// line of no height at `y`, and a view with no text has its baseline at its bottom. Words
    /// that may wrap onto a second line hang from their first line's baseline, `firstLine`, so a
    /// longer language grows down the screen rather than up into the line above.
    private func onBaseline(
        _ y: CGFloat,
        firstLine: Bool = false,
        @ViewBuilder content: () -> some View
    ) -> some View {
        Color.clear
            .frame(width: Metrics.screen.width, height: 0)
            .overlay(alignment: Alignment(horizontal: .center, vertical: firstLine ? .firstTextBaseline : .lastTextBaseline)) {
                content()
                    .fixedSize()
            }
            .position(x: Metrics.screen.width / 2, y: y)
    }

    // MARK: - The foot of the screen

    /// The flashlight or the camera: its glyph on a glass disc.
    private func quickActionButton(symbol: String, glyphSize: CGFloat) -> some View {
        Image(systemName: symbol)
            .font(.system(size: glyphSize))
            .foregroundStyle(.white)
            .frame(width: Metrics.quickActionDiameter, height: Metrics.quickActionDiameter)
            .background { MockGlass(shape: Circle()) }
    }

    // MARK: - The gallery

    /// The gallery of wallpapers on black: the collection's name, the Lock Screen as a card with
    /// the next wallpapers' edges either side, the Focus button on the card, the page dots, and
    /// Customize with the + that adds a wallpaper beside it.
    private var gallery: some View {
        ZStack(alignment: .topLeading) {
            Color.black

            wallpaperCard(StandInWallpaper(palette: Metrics.previousWallpaperPalette))
                .position(x: Metrics.card.midX - Metrics.cardPitch, y: Metrics.card.midY)
            wallpaperCard(StandInWallpaper(palette: Metrics.nextWallpaperPalette))
                .position(x: Metrics.card.midX + Metrics.cardPitch, y: Metrics.card.midY)
            wallpaperCard(
                face(.glass)
                    .scaleEffect(Metrics.cardScale)
            )
            .position(x: Metrics.card.midX, y: Metrics.card.midY)

            onBaseline(Metrics.collectionBaseline) {
                Text("WidgetGuide.Picture.LockScreen.Collections", bundle: .module)
                    .font(.system(size: Metrics.collectionFontSize, weight: .semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(.white)
            }

            focusButton
                .position(Metrics.focusButtonCentre)
            pageDots
                .position(x: Metrics.screen.width / 2, y: Metrics.pageDotsCentreY)
            customizeButton
                .position(x: Metrics.customizeButton.midX, y: Metrics.customizeButton.midY)
            addWallpaperButton
                .position(Metrics.addWallpaperButtonCentre)
        }
    }

    /// A wallpaper in the gallery: `content` cut to the card's size and corners, with the faint
    /// rim iOS draws round each.
    private func wallpaperCard(_ content: some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.cardCornerRadius, style: .continuous)
        return content
            .frame(width: Metrics.card.width, height: Metrics.card.height)
            .clipShape(shape)
            .overlay { shape.strokeBorder(.white.opacity(0.15), lineWidth: 1.5) }
    }

    /// The Focus button on the card: a link glyph and the word, on glass.
    private var focusButton: some View {
        HStack(spacing: Metrics.focusSpacing) {
            Image(systemName: "link")
                .font(.system(size: Metrics.focusGlyphSize, weight: .semibold))
            Text("WidgetGuide.Picture.LockScreen.Focus", bundle: .module)
                .font(.system(size: Metrics.focusFontSize, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(.white)
        .fixedSize()
        .padding(.horizontal, Metrics.focusHorizontalPadding)
        .frame(height: Metrics.focusButtonHeight)
        .background { MockGlass(shape: Capsule()) }
    }

    /// One dot per wallpaper, the one showing lit.
    private var pageDots: some View {
        HStack(spacing: Metrics.pageDotPitch - Metrics.pageDotDiameter) {
            ForEach(0..<Metrics.pageCount, id: \.self) { index in
                Circle()
                    .fill(index == Metrics.currentPage ? Color.white : Color(white: 0.46))
                    .frame(width: Metrics.pageDotDiameter, height: Metrics.pageDotDiameter)
            }
        }
    }

    /// Customize: its word on a capsule of dark glass.
    private var customizeButton: some View {
        Text("WidgetGuide.Picture.LockScreen.Customize", bundle: .module)
            .font(.system(size: Metrics.galleryButtonFontSize, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .frame(width: Metrics.customizeButton.width, height: Metrics.customizeButton.height)
            .background { DarkGlass(shape: Capsule()) }
    }

    /// The + that adds a new wallpaper, on a disc of dark glass.
    private var addWallpaperButton: some View {
        Image(systemName: "plus")
            .font(.system(size: Metrics.addWallpaperGlyphSize, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: Metrics.addWallpaperButtonDiameter, height: Metrics.addWallpaperButtonDiameter)
            .background { DarkGlass(shape: Circle()) }
    }

    // MARK: - The editor

    /// The editor Customize opens: the Lock Screen with its status bar gone, Cancel and Done in
    /// its place, and the date, the clock and the widgets under them each in a box to edit,
    /// the clock's with the handle that resizes it. The widgets' box holds Add Widgets until a
    /// widget is added, `withWidget`, and then Pixfin's rectangular widget.
    ///
    /// **Its foot is not drawn**: the flashlight and camera with the badges that remove them,
    /// and the button that changes the wallpaper's look. No step's picture reaches that far
    /// down.
    private func editor(withWidget: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            face(.glass, dateBaseline: Metrics.editorDateBaseline)

            editingBox(Metrics.dateBox)
            clockBoxWithHandle
            editingBox(Metrics.widgetBox)

            if withWidget {
                placedWidget
            } else {
                addWidgetsLabel
                    .position(x: Metrics.widgetBox.midX, y: Metrics.widgetBox.midY)
            }

            HStack(spacing: 0) {
                editorButton("WidgetGuide.Picture.LockScreen.Cancel")
                Spacer(minLength: 0)
                editorButton("WidgetGuide.Picture.LockScreen.Done")
            }
            .padding(.horizontal, Metrics.editorButtonInset)
            .frame(width: Metrics.screen.width)
            .position(x: Metrics.screen.width / 2, y: Metrics.editorButtonsCentreY)
        }
    }

    /// One of the editor's boxes, round the date or the widgets: a line of glass with round
    /// corners, which round the date's short box into a capsule. The widgets' box is brighter
    /// while the list of apps is open, since it is where a widget will land.
    private func editingBox(_ frame: CGRect, opacity: Double = Metrics.editingBoxOpacity) -> some View {
        Metrics.editingBoxLine(frame)
            .fill(.white.opacity(opacity))
            .blendMode(.plusLighter)
    }

    /// The clock's box, and the handle at its lower right that resizes the clock: a short,
    /// thick bar of glass bent round the box's corner, which hides the box's line under it.
    private var clockBoxWithHandle: some View {
        let handle = Metrics.clockHandleOutline
        return ZStack(alignment: .topLeading) {
            Metrics.editingBoxLine(Metrics.clockBox)
                .subtracting(handle)
                .fill(.white.opacity(Metrics.editingBoxOpacity))
                .blendMode(.plusLighter)
            handle
                .fill(.white.opacity(Metrics.clockHandleOpacity))
                .blendMode(.plusLighter)
            handle
                .stroke(.white.opacity(Metrics.clockHandleRimOpacity), lineWidth: 1)
                .blendMode(.plusLighter)
        }
    }

    /// Add Widgets, alone in the widgets' box: a + in a circle and the words in capitals, both
    /// glass.
    private var addWidgetsLabel: some View {
        HStack(spacing: Metrics.addWidgetsSpacing) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: Metrics.addWidgetsGlyphSize, weight: .semibold))
            Text("WidgetGuide.Picture.LockScreen.AddWidgets", bundle: .module)
                .font(.system(size: Metrics.addWidgetsFontSize, weight: .semibold))
                .textCase(.uppercase)
                .lineLimit(1)
        }
        .foregroundStyle(.white.opacity(Metrics.glassOpacity))
        .blendMode(.plusLighter)
        .fixedSize()
    }

    /// Pixfin's rectangular widget where it lands in the widgets' box: the real widget on its
    /// canvas at the box's first place, drawn vibrant, as the Lock Screen draws it, white
    /// lightened onto the wallpaper. The box stays empty until the entry has been read.
    ///
    /// **One widget, the rectangular one**: the recording adds the circular one first, but the
    /// how-to asks for one widget and adds the one that says the most, the creature's name, the
    /// day, the tank's bar and today's walk.
    @ViewBuilder
    private var placedWidget: some View {
        if let widget {
            let canvas = Metrics.accessoryCanvas(.accessoryRectangular)
            TankWidgetShowcase(
                entry: widget,
                family: .accessoryRectangular,
                contentMargin: Metrics.accessoryContentMargin(.accessoryRectangular)
            )
            .environment(\.colorScheme, .dark)
            .environment(\.tankAccessoryTint, .white)
            .frame(width: canvas.width, height: canvas.height)
            .compositingGroup()
            .opacity(Metrics.glassOpacity)
            .blendMode(.plusLighter)
            .position(x: Metrics.placedWidgetLeading + canvas.width / 2, y: Metrics.widgetBox.midY)
        }
    }

    /// Cancel or Done: its word on a capsule of pale glass, as wide as English's unless the
    /// word needs more.
    private func editorButton(_ key: LocalizedStringKey) -> some View {
        Text(key, bundle: .module)
            .font(.system(size: Metrics.editorButtonFontSize, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Metrics.editorButtonPadding)
            .frame(minWidth: Metrics.editorButtonMinWidth)
            .frame(height: Metrics.editorButtonHeight)
            .background { PaleGlass(shape: Capsule()) }
    }

    // MARK: - The list of apps

    /// The list Add Widgets opens, over the editor: the editor keeps only its date, its clock
    /// and the widgets' box, which brightens, and the list's sheet of glass covers the rest.
    private var widgetList: some View {
        ZStack(alignment: .topLeading) {
            face(.glass, dateBaseline: Metrics.editorDateBaseline)
            editingBox(Metrics.widgetBox, opacity: Metrics.targetBoxOpacity)
            addWidgetsLabel
                .position(x: Metrics.widgetBox.midX, y: Metrics.widgetBox.midY)
            listSheet
        }
    }

    /// The list's sheet: the wallpaper through glass, which deepens its colour, the grabber,
    /// and the apps' rows, scrolled so that Pixfin's is the second whole one.
    ///
    /// **Scrolled as the recording is**: the suggested widgets above the list are out of
    /// sight, and a row sits half under the sheet's top edge, so the list reads as one the
    /// reader has scrolled down.
    private var listSheet: some View {
        let sheet = Metrics.listSheet
        let shape = sheetShape
        return ZStack(alignment: .topLeading) {
            // The wallpaper where the sheet is, so the glass lies over the very water beside it.
            StillWaterWallpaper()
                .saturation(Metrics.listGlassSaturation)
                .contrast(Metrics.listGlassContrast)
                .brightness(Metrics.listGlassBrightness)
                .frame(width: Metrics.screen.width, height: Metrics.screen.height)
                .offset(x: -sheet.minX, y: -sheet.minY)

            VStack(spacing: 0) {
                ForEach(Metrics.listRows.indices, id: \.self) { index in
                    listRow(Metrics.listRows[index])
                }
            }
            .offset(y: Metrics.listTop - sheet.minY)

            Capsule()
                .fill(.white.opacity(Metrics.listGrabberOpacity))
                .blendMode(.plusLighter)
                .frame(width: Metrics.listGrabber.width, height: Metrics.listGrabber.height)
                .position(x: sheet.width / 2, y: Metrics.listGrabberDrop)
        }
        .frame(width: sheet.width, height: sheet.height, alignment: .topLeading)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0.55), .white.opacity(0.1), .white.opacity(0.45)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1
            )
        }
        .position(x: sheet.midX, y: sheet.midY)
    }

    /// A row of the list, as tall as the rows are apart: the app's icon, its name, Pixfin's or a
    /// bar where another app's would be, and the hairline under it from the name to the
    /// sheet's edge.
    private func listRow(_ row: Metrics.ListRow) -> some View {
        HStack(spacing: Metrics.listIconToName) {
            appIcon(row.icon)
            if row.isPixfin {
                Text(verbatim: "Pixfin")
                    .font(.system(size: Metrics.listNameFontSize))
                    .foregroundStyle(.white)
                    .fixedSize()
            } else {
                Capsule()
                    .fill(.white.opacity(0.7))
                    .frame(width: row.nameWidth, height: Metrics.listNameBarHeight)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, Metrics.listIconCentreX - Metrics.listIconSize / 2 - Metrics.listSheet.minX)
        .frame(width: Metrics.listSheet.width, height: Metrics.listRowPitch)
        .overlay(alignment: .bottomTrailing) {
            Rectangle()
                .fill(.white.opacity(Metrics.listSeparatorOpacity))
                .blendMode(.plusLighter)
                .frame(width: Metrics.listSheet.maxX - Metrics.listNameLeading, height: 1.0 / 3.0)
        }
    }

    /// An app's icon, `size` across: Pixfin's own, or a stand-in tile as the Home Screen's are,
    /// rounded and edged in light as the Home Screen rounds and edges its icons.
    private func appIcon(_ icon: HomeScreenMockup.Icon, size: CGFloat = Metrics.listIconSize) -> some View {
        let shape = RoundedRectangle(
            cornerRadius: size * HomeScreenMockup.Metrics.iconCornerRadius / HomeScreenMockup.Metrics.iconSize,
            style: .continuous
        )
        return ZStack {
            switch icon {
            case .pixfin:
                Image.pixfinAppIcon
                    .resizable()
                    .interpolation(.high)
            case let .tile(symbol, tint):
                shape.fill(tint.color.gradient)
                Image(systemName: symbol)
                    .font(.system(size: Metrics.listTileGlyphSize, weight: .medium))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.22), lineWidth: 1) }
    }

    /// The shape of the sheets over the editor: round at the top, and at the foot as round as
    /// the screen's own corners, less the gap round the sheet.
    private var sheetShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: Metrics.sheetTopCornerRadius,
            bottomLeadingRadius: Metrics.sheetBottomCornerRadius,
            bottomTrailingRadius: Metrics.sheetBottomCornerRadius,
            topTrailingRadius: Metrics.sheetTopCornerRadius,
            style: .continuous
        )
    }

    // MARK: - Pixfin's widget sheet

    /// Pixfin's sheet, which tapping Pixfin in the list opens in the list's place: the app's
    /// icon and name with the close button, the widget's name and description, its circular and
    /// rectangular faces side by side, and how to add one.
    ///
    /// **Light glass, in the reader's appearance**, as the system's own sheet is: the wallpaper
    /// under it all but covered by the system's background colour, and the system's label
    /// colours on it.
    ///
    /// **The widget and its words are the real ones**, as on the Home Screen's sheet: the faces
    /// are drawn from the entry the widget would draw now, and the name and description are the
    /// ones the widget declares to the gallery.
    private var widgetSheet: some View {
        ZStack(alignment: .topLeading) {
            face(.glass, dateBaseline: Metrics.editorDateBaseline)
            editingBox(Metrics.widgetBox, opacity: Metrics.targetBoxOpacity)
            addWidgetsLabel
                .position(x: Metrics.widgetBox.midX, y: Metrics.widgetBox.midY)

            widgetSheetBackground

            appIcon(.pixfin, size: Metrics.sheetAppIconSize)
                .position(Metrics.sheetAppIconCentre)
            Text(verbatim: "Pixfin")
                .font(.system(size: Metrics.sheetAppNameFontSize, weight: .semibold))
                .foregroundStyle(.primary)
                .fixedSize()
                .frame(width: Metrics.sheetAppNameWidth, alignment: .leading)
                .position(
                    x: Metrics.sheetAppNameLeading + Metrics.sheetAppNameWidth / 2,
                    y: Metrics.sheetAppIconCentre.y
                )
            Image(systemName: "xmark")
                .font(.system(size: Metrics.sheetCloseGlyphSize))
                .foregroundStyle(.primary)
                .position(Metrics.sheetCloseCentre)

            onBaseline(Metrics.widgetTitleBaseline) {
                TankWidget.displayName
                    .font(.system(size: Metrics.widgetTitleFontSize, weight: .bold))
                    .foregroundStyle(.primary)
            }
            onBaseline(Metrics.widgetDescriptionBaseline, firstLine: true) {
                TankWidget.galleryDescription
                    .font(.system(size: Metrics.widgetDescriptionFontSize))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(width: Metrics.sheetTextWidth)
            }

            widgetPreview(.accessoryCircular)
                .position(Metrics.circularPreviewCentre)
            widgetPreview(.accessoryRectangular)
                .position(Metrics.rectangularPreviewCentre)

            onBaseline(Metrics.widgetFooterBaseline, firstLine: true) {
                Text("WidgetGuide.Picture.LockScreen.TapOrDrag", bundle: .module)
                    .font(.system(size: Metrics.widgetFooterFontSize))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(width: Metrics.sheetTextWidth)
            }
        }
    }

    /// The widget sheet's light glass: the wallpaper under it, all but covered by the system's
    /// background colour, cut to the sheet's shape.
    private var widgetSheetBackground: some View {
        let sheet = Metrics.widgetSheet
        return ZStack(alignment: .topLeading) {
            StillWaterWallpaper()
                .frame(width: Metrics.screen.width, height: Metrics.screen.height)
                .offset(x: -sheet.minX, y: -sheet.minY)
            Color(uiColor: .systemBackground)
                .opacity(Metrics.widgetSheetCover)
        }
        .frame(width: sheet.width, height: sheet.height, alignment: .topLeading)
        .clipShape(sheetShape)
        .position(x: sheet.midX, y: sheet.midY)
    }

    /// One of Pixfin's widgets as the sheet previews it: its face for `family` on the Lock
    /// Screen's own canvas for this iPhone, on the dark platter the gallery gives each widget,
    /// shown a little smaller than the Lock Screen shows it. The platter stands empty until the
    /// entry has been read.
    ///
    /// **White, as the Lock Screen draws it.** The Lock Screen renders a widget vibrant, which
    /// WidgetKit does outside the widget's own code, so drawn here its words are the dark
    /// appearance's and its ring and bar are tinted white by hand, where they would otherwise be
    /// the watch face's green.
    private func widgetPreview(_ family: WidgetFamily) -> some View {
        let canvas = Metrics.accessoryCanvas(family)
        let platter = RoundedRectangle(cornerRadius: Metrics.accessoryPlatterCornerRadius, style: .continuous)
        return ZStack {
            platter.fill(.black.opacity(Metrics.accessoryPlatterOpacity))
            if let widget {
                TankWidgetShowcase(entry: widget, family: family, contentMargin: Metrics.accessoryContentMargin(family))
                    .environment(\.colorScheme, .dark)
                    .environment(\.tankAccessoryTint, .white)
            }
        }
        .frame(width: canvas.width, height: canvas.height)
        .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
        .scaleEffect(Metrics.widgetPreviewScale)
    }

    // MARK: - Metrics

    /// Where everything sits on the 430 x 932 pt screen, measured off the screenshot and the
    /// recording.
    enum Metrics {

        static let screen = PhoneMockupGeometry.screen

        /// 9:41 on Tuesday 9 January 2007, in UTC.
        static let date = Date(timeIntervalSince1970: 1_168_335_660)

        /// "Tue 9 Jan", in the reader's order and words.
        static var dateStyle: Date.FormatStyle {
            Date.FormatStyle(timeZone: .gmt).weekday(.abbreviated).day().month(.abbreviated)
        }

        /// 9:41 as the reader's clock writes it: "09:41" where the locale pads a 24-hour
        /// clock's hours, as British English, German and French do, and "9:41" where it
        /// doesn't, as American English, Spanish and Japanese don't.
        ///
        /// **From the locale's own time pattern, not a format style.** Asked for the hour alone,
        /// `Date.FormatStyle` drops the padding a locale's clock carries, so German would read
        /// 9:41 where its Lock Screen says 09:41. The pattern keeps it, and loses only the day
        /// period, which the Lock Screen never shows.
        static func time(in locale: Locale) -> String {
            let pattern = DateFormatter.dateFormat(fromTemplate: "jmm", options: 0, locale: locale) ?? "H:mm"
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.timeZone = .gmt
            formatter.dateFormat = withoutDayPeriod(pattern)
            return formatter.string(from: date)
        }

        /// `pattern` without its day period, AM or PM or a word for the time of day, and the
        /// space beside it. Letters inside quotes are words, not fields, so they stay.
        static func withoutDayPeriod(_ pattern: String) -> String {
            var result = ""
            var quoted = false
            for character in pattern {
                if character == "'" {
                    quoted.toggle()
                }
                if !quoted, "abB".contains(character) {
                    continue
                }
                result.append(character)
            }
            return result.trimmingCharacters(in: .whitespaces)
        }

        /// The carrier's name: 12.7 pt capitals from 40 pt in, centred 29.7 pt down, drawn as a
        /// bar as long as a short name, and a little fainter than white, as the Home Screen's
        /// bars for names are, so it reads as words rather than a button.
        static let carrierBar = CGRect(x: 40, y: 25.7, width: 60, height: 8)

        /// The signal: four bars 3.7 pt wide at a 6 pt pitch, 7, 9.3, 12.3 and 15 pt tall, standing
        /// on a line 37 pt down from 302.7 pt in.
        static let signalBars = CGRect(x: 302.7, y: 22, width: 21.7, height: 15)
        static let signalBarWidth: CGFloat = 3.7
        static let signalBarGap: CGFloat = 2.3
        static let signalBarHeights: [CGFloat] = [7, 9.3, 12.3, 15]
        static let signalBarCornerRadius: CGFloat = 1.2

        /// The Wi-Fi fan, 20 x 15 pt, and the size of the symbol that draws it that big.
        static let wifiCentre = CGPoint(x: 343.5, y: 29.2)
        static let wifiGlyphSize: CGFloat = 19

        /// The battery: a 29.3 x 15.4 pt pill from 361.7 pt in, and 1.7 pt beyond it its
        /// terminal, 1.6 x 4.7 pt.
        static let batteryBody = CGSize(width: 29.3, height: 15.4)
        static let batteryCornerRadius: CGFloat = 5
        static let batteryCapGap: CGFloat = 1.7
        static let batteryCap = CGSize(width: 1.6, height: 4.7)
        static let batteryCentre = CGPoint(x: 361.7 + (29.3 + 1.7 + 1.6) / 2, y: 29)

        /// The line under the right of the status bar, 60 x 2.3 pt.
        static let controlCenterLine = CGRect(x: 317.7, y: 45, width: 60, height: 2.3)

        /// The date: 22 pt semibold, its baseline 98.7 pt down, lightened onto the wallpaper
        /// in 85% white.
        static let dateFontSize: CGFloat = 22
        static let dateBaseline: CGFloat = 98.7
        static let dateOpacity: Double = 0.85

        /// The clock: figures 92 pt tall from 114 pt down, which SF Pro Rounded reaches at
        /// 127 pt, since its rounded ends stand a little proud of its capitals, and 2 pt tighter
        /// than it sets, since the Lock Screen's face is a little narrower.
        static let clockFontSize: CGFloat = 127
        static let clockBaseline: CGFloat = 205
        static let clockTracking: CGFloat = -2

        /// How much white glass words lighten onto the wallpaper, the date, the clock and Add
        /// Widgets: on the recording's blue they come out the pale blue iOS draws.
        static let glassOpacity: Double = 0.6

        /// The flashlight and camera: 58 pt glass discs centred 82.7 pt in from each side and
        /// 844.7 pt down, the flashlight's glyph 32 pt tall and the camera's 28 pt wide.
        static let quickActionDiameter: CGFloat = 58
        static let flashlightCentre = CGPoint(x: 82.7, y: 844.7)
        static let cameraCentre = CGPoint(x: 347.3, y: 844.7)
        static let flashlightGlyphSize: CGFloat = 28
        static let cameraGlyphSize: CGFloat = 23.5

        /// The home indicator, 154 x 5 pt.
        static let homeIndicator = CGRect(x: 138, y: 919, width: 154, height: 5)

        /// Where the finger holds in step 1: the empty wallpaper below the clock.
        static let holdPoint = CGPoint(x: 300, y: 350)

        /// The gallery's card: the Lock Screen at 70%, from 64.5 pt in and 139.3 pt down, its
        /// corners the screen's at the same scale, and the wallpapers either side of it 24 pt
        /// away.
        static let cardScale: CGFloat = 0.7
        static let card = CGRect(x: 64.5, y: 139.3, width: screen.width * cardScale, height: screen.height * cardScale)
        static let cardCornerRadius = PhoneMockupGeometry.screenCornerRadius * cardScale
        static let cardPitch = card.width + 24

        /// The stand-ins for the wallpapers either side: two of the app's own waters.
        static let previousWallpaperPalette = "Journey.MapleFall"
        static let nextWallpaperPalette = "Journey.BlackwaterNight"

        /// The collection's name over the card: 15 pt semibold capitals on a baseline 112.3 pt
        /// down.
        static let collectionFontSize: CGFloat = 15
        static let collectionBaseline: CGFloat = 112.3

        /// The Focus button near the foot of the card: a 31 pt glass capsule centred 737.2 pt
        /// down, 85 pt wide in English, a 12 pt link glyph 7 pt from the word in 13.5 pt
        /// semibold.
        static let focusButtonCentre = CGPoint(x: 215, y: 737.2)
        static let focusButtonHeight: CGFloat = 31
        static let focusHorizontalPadding: CGFloat = 12.5
        static let focusGlyphSize: CGFloat = 12
        static let focusFontSize: CGFloat = 13.5
        static let focusSpacing: CGFloat = 5

        /// A dot for each of four wallpapers, 7.7 pt at a 17.4 pt pitch, 816.3 pt down, the
        /// third lit, as the recording's is.
        static let pageCount = 4
        static let currentPage = 2
        static let pageDotDiameter: CGFloat = 7.7
        static let pageDotPitch: CGFloat = 17.4
        static let pageDotsCentreY: CGFloat = 816.3

        /// Customize: a 200.7 x 50 pt capsule with its word in 17 pt semibold, and beside it
        /// the 50 pt disc of + with a 21 pt glyph.
        static let customizeButton = CGRect(x: 115.7, y: 841, width: 200.7, height: 50)
        static let galleryButtonFontSize: CGFloat = 17
        static let addWallpaperButtonCentre = CGPoint(x: 364.5, y: 866)
        static let addWallpaperButtonDiameter: CGFloat = 50
        static let addWallpaperGlyphSize: CGFloat = 21

        /// Where the finger taps in step 2: Customize, beside its word, so the word stays in
        /// sight in every language, and short of the + beside it.
        static let customizePoint = CGPoint(x: 288, y: 866)

        /// The editor's Cancel and Done: 28 pt capsules centred 29.8 pt down, Cancel's from
        /// 50 pt in and Done's to 50 pt from the right, both 68 pt wide in English, their
        /// words in 17 pt semibold.
        static let editorButtonsCentreY: CGFloat = 29.8
        static let editorButtonHeight: CGFloat = 28
        static let editorButtonMinWidth: CGFloat = 68
        static let editorButtonPadding: CGFloat = 6.7
        static let editorButtonInset: CGFloat = 50
        static let editorButtonFontSize: CGFloat = 17

        /// The editor's boxes: 388 pt wide from 21 pt in and 6 pt apart, the date's 32 pt tall,
        /// the clock's 134 pt and the widgets' 94 pt, each drawn in a 3 pt line of 20% white
        /// with 16 pt corners.
        static let dateBox = CGRect(x: 21, y: 55.3, width: 388, height: 32)
        static let clockBox = CGRect(x: 21, y: 93.3, width: 388, height: 134)
        static let widgetBox = CGRect(x: 21, y: 233.3, width: 388, height: 94)
        static let editingBoxLineWidth: CGFloat = 3
        static let editingBoxCornerRadius: CGFloat = 16
        static let editingBoxOpacity: Double = 0.2

        /// A box's line, inside `frame`, round its corners.
        static func editingBoxLine(_ frame: CGRect) -> Path {
            let inset = editingBoxLineWidth / 2
            return RoundedRectangle(cornerRadius: editingBoxCornerRadius - inset, style: .continuous)
                .path(in: frame.insetBy(dx: inset, dy: inset))
                .strokedPath(StrokeStyle(lineWidth: editingBoxLineWidth))
        }

        /// The date in the editor: raised 19.3 pt into its box, its baseline 79.4 pt down. The
        /// clock stays where it is.
        static let editorDateBaseline: CGFloat = 79.4

        /// The clock's handle: a 13.3 pt bar with round ends, laid along the clock box's line
        /// round its lower right corner and 4.4 pt on up the side and along the foot, in 22%
        /// white with a 35% rim.
        static let clockHandleThickness: CGFloat = 13.3
        static let clockHandleReach: CGFloat = 4.4
        static let clockHandleOpacity: Double = 0.22
        static let clockHandleRimOpacity: Double = 0.35

        /// The handle's outline: the line it is laid along, 13.3 pt thick with round ends.
        static var clockHandleOutline: Path {
            clockHandlePath.strokedPath(StrokeStyle(lineWidth: clockHandleThickness, lineCap: .round))
        }

        /// The line the handle is laid along: the middle of the clock box's line, round its
        /// lower right corner.
        static var clockHandlePath: Path {
            let inset = editingBoxLineWidth / 2
            let line = clockBox.insetBy(dx: inset, dy: inset)
            let radius = editingBoxCornerRadius - inset
            let centre = CGPoint(x: line.maxX - radius, y: line.maxY - radius)
            var path = Path()
            path.move(to: CGPoint(x: line.maxX, y: centre.y - clockHandleReach))
            path.addLine(to: CGPoint(x: line.maxX, y: centre.y))
            path.addArc(center: centre, radius: radius, startAngle: .zero, endAngle: .degrees(90), clockwise: false)
            path.addLine(to: CGPoint(x: centre.x - clockHandleReach, y: line.maxY))
            return path
        }

        /// Add Widgets: a + in a circle 15.3 pt across, 4 pt from the words in 15 pt semibold
        /// capitals, centred in the widgets' box.
        static let addWidgetsGlyphSize: CGFloat = 14.3
        static let addWidgetsFontSize: CGFloat = 15
        static let addWidgetsSpacing: CGFloat = 4

        /// Where the finger taps in step 3: the widgets' box, to the right of Add Widgets, clear
        /// of the words in every language.
        static let addWidgetsPoint = CGPoint(x: 355, y: 280.3)

        /// How bright the widgets' box's line is while the list of apps is open: nearly twice
        /// the editor's.
        static let targetBoxOpacity: Double = 0.38

        /// The list's sheet: glass from 406.5 pt down, 7.7 pt in from the sides and 8.2 pt up
        /// from the foot, and a 57.3 x 4 pt grabber 7.8 pt below its top. Both sheets have its
        /// corners: 37 pt at the top, and at the foot the screen's, less the gap round them.
        static let listSheet = CGRect(x: 7.7, y: 406.5, width: 414.6, height: 517.3)
        static let sheetTopCornerRadius: CGFloat = 37
        static let sheetBottomCornerRadius = PhoneMockupGeometry.screenCornerRadius - 7.7
        static let listGrabber = CGSize(width: 57.3, height: 4)
        static let listGrabberDrop: CGFloat = 7.8
        static let listGrabberOpacity: Double = 0.3

        /// What the glass does to the wallpaper under it: its colour deepened, its light and dark
        /// drawn towards each other and the whole lifted a little, as the recording's sheet
        /// makes its wallpaper more vivid than the wallpaper round it.
        static let listGlassSaturation: Double = 1.7
        static let listGlassContrast: Double = 0.85
        static let listGlassBrightness: Double = 0.05

        /// The list's rows, 69.3 pt apart: 46.5 pt icons centred 57.3 pt in, the names from
        /// 95.8 pt in in 17 pt, and a hairline between each row from the names to the sheet's
        /// edge. Pixfin's row is centred 530.5 pt down. The stand-ins' glyphs are the Home
        /// Screen tiles', scaled to the list's icons.
        static let listRowPitch: CGFloat = 69.3
        static let listIconSize: CGFloat = 46.5
        static let listIconCentreX: CGFloat = 57.3
        static let listNameLeading: CGFloat = 95.8
        static let listIconToName = listNameLeading - listIconCentreX - listIconSize / 2
        static let listNameFontSize: CGFloat = 17
        static let listNameBarHeight: CGFloat = 9
        static let listTileGlyphSize: CGFloat = 20.5
        static let listSeparatorOpacity: Double = 0.1
        static let pixfinRowCentreY: CGFloat = 530.5

        /// An app in the list, with the width of the bar standing in for its name.
        struct ListRow {
            let icon: HomeScreenMockup.Icon
            var nameWidth: CGFloat = 0

            var isPixfin: Bool {
                if case .pixfin = icon { true } else { false }
            }
        }

        /// The list, top to bottom, with Pixfin third, since the first row is half under the
        /// sheet's top edge.
        static let listRows: [ListRow] = [
            ListRow(icon: .tile(symbol: "bolt.fill", tint: .green), nameWidth: 66),
            ListRow(icon: .tile(symbol: "map.fill", tint: .blue), nameWidth: 72),
            ListRow(icon: .pixfin),
            ListRow(icon: .tile(symbol: "music.note", tint: .pink), nameWidth: 58),
            ListRow(icon: .tile(symbol: "cloud.sun.fill", tint: .cyan), nameWidth: 50),
            ListRow(icon: .tile(symbol: "figure.walk", tint: .orange), nameWidth: 78),
            ListRow(icon: .tile(symbol: "clock.fill", tint: .indigo), nameWidth: 44),
            ListRow(icon: .tile(symbol: "book.fill", tint: .teal), nameWidth: 62),
        ]

        /// Where the list's first row starts, so that Pixfin's row is centred where it is.
        static var listTop: CGFloat {
            let pixfinIndex = listRows.firstIndex(where: \.isPixfin) ?? 0
            return pixfinRowCentreY - (CGFloat(pixfinIndex) + 0.5) * listRowPitch
        }

        /// Where the finger taps in step 4: Pixfin's row, beside its name, so the name stays in
        /// sight.
        static let pixfinRowPoint = CGPoint(x: 178, y: pixfinRowCentreY)

        /// Pixfin's widget sheet: light glass from 412.2 pt down, as wide as the list's, the
        /// wallpaper under it all but covered by the system's background colour.
        static let widgetSheet = CGRect(x: 7.7, y: 412.2, width: 414.6, height: 511.6)
        static let widgetSheetCover: Double = 0.82

        /// Its head: the app's 31 pt icon centred 47.5 pt in and 451.7 pt down, its name in 16 pt
        /// semibold from 78.3 pt in, and the close button's 19 pt cross centred 391 pt in and
        /// 442.7 pt down.
        static let sheetAppIconSize: CGFloat = 31
        static let sheetAppIconCentre = CGPoint(x: 47.5, y: 451.7)
        static let sheetAppNameLeading: CGFloat = 78.3
        static let sheetAppNameWidth: CGFloat = 200
        static let sheetAppNameFontSize: CGFloat = 16
        static let sheetCloseCentre = CGPoint(x: 391, y: 442.7)
        static let sheetCloseGlyphSize: CGFloat = 19

        /// The widget's name in 27 pt bold on a baseline 517.1 pt down; its description in 16 pt
        /// under it, the first line's baseline 543.3 pt down; and the footer in 15 pt, its first
        /// baseline 839.2 pt down. The description and the footer wrap at 382 pt.
        static let widgetTitleFontSize: CGFloat = 27
        static let widgetTitleBaseline: CGFloat = 517.1
        static let widgetDescriptionFontSize: CGFloat = 16
        static let widgetDescriptionBaseline: CGFloat = 543.3
        static let widgetFooterFontSize: CGFloat = 15
        static let widgetFooterBaseline: CGFloat = 839.2
        static let sheetTextWidth: CGFloat = 382

        /// The Lock Screen's canvas for `family` on this iPhone, Apple's size for a 430 x 932 pt
        /// screen: 76 pt square for the circle, 172 x 76 pt for the rectangle.
        static func accessoryCanvas(_ family: WidgetFamily) -> CGSize {
            family == .accessoryRectangular ? CGSize(width: 172, height: 76) : CGSize(width: 76, height: 76)
        }

        /// The margin inside the canvas: none round the circle, whose gauge keeps its own inset,
        /// and 7 pt round the rectangle, where the name starts on the Lock Screen.
        static func accessoryContentMargin(_ family: WidgetFamily) -> CGFloat {
            family == .accessoryRectangular ? 7 : 0
        }

        /// The sheet's previews: each canvas on a platter of 38% black with 10 pt corners as
        /// shown, all of it shown at 96%, the circle centred 121.5 pt in and the rectangle
        /// 261.2 pt in, both 685.8 pt down.
        static let widgetPreviewScale: CGFloat = 73.0 / 76.0
        static let accessoryPlatterCornerRadius: CGFloat = 10.4
        static let accessoryPlatterOpacity: Double = 0.38
        static let circularPreviewCentre = CGPoint(x: 121.5, y: 685.8)
        static let rectangularPreviewCentre = CGPoint(x: 261.2, y: 685.8)

        /// Where the finger taps in step 5: the rectangular widget, low on its right, clear of
        /// the name and the day and past the end of today's walk.
        static let rectangularWidgetPoint = CGPoint(x: 330, y: 704)

        /// Pixfin's rectangular widget in the widgets' box: its canvas from 30.8 pt in, the box's
        /// first place, where the name starts 39 pt in as it does in the recording and on the
        /// Lock Screen, and centred down the box.
        static let placedWidgetLeading: CGFloat = 30.8

        /// Where the finger taps in step 6: Done, towards its right end, which stays 50 pt from
        /// the screen's edge in every language.
        static let donePoint = CGPoint(x: 375, y: 38)
    }
}

/// A wallpaper standing in for one the reader has set up: one of the app's waters, top to
/// bottom.
private struct StandInWallpaper: View {

    /// The water's colour set, without its stop: `Journey.MapleFall`.
    let palette: String

    var body: some View {
        LinearGradient(
            colors: (1...4).map { Color("\(palette).Stop\($0)", bundle: .sharedUI) },
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// The dark glass of the gallery's buttons on its black: a near-black fill and a rim that
/// catches the light along the top.
///
/// **Not `MockGlass`**, whose pale fill is the glass of a button over a wallpaper; on black,
/// iOS's glass reads as a dark lens with a bright edge.
private struct DarkGlass<S: InsettableShape>: View {

    let shape: S

    var body: some View {
        shape
            .fill(Color(white: 0.1))
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.45), .white.opacity(0.1), .white.opacity(0.25)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
            }
    }
}

/// The pale glass of the editor's Cancel and Done: far lighter than `MockGlass`, lightened onto
/// the wallpaper, with a rim that catches the light along the top and the foot.
private struct PaleGlass<S: InsettableShape>: View {

    let shape: S

    var body: some View {
        shape
            .fill(.white.opacity(0.4))
            .blendMode(.plusLighter)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.6), .white.opacity(0.1), .white.opacity(0.45)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
            }
    }
}
