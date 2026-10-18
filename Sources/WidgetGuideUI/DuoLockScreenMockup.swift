import SharedUI
import SwiftUI
import UIKit
import WidgetKit
import Widgets

/// An iPhone Duo's Lock Screen, folded or open, at one moment of adding a widget to it, drawn for
/// the widget how-to's Lock Screen steps on a Duo. It is laid out at
/// `DuoMockupGeometry.screen(posture)` and goes inside a `DuoMockup`.
///
/// **Measured off screenshots and recordings of the Simulator's iPhone Duo (Xcode 27.1)**, folded at
/// 1.233 px a point and open at 1.395, of each step of adding a widget to the Lock Screen.
/// `Metrics` holds the numbers.
///
/// **It takes the iPhone's steps, not the iPad's**: in both postures Add Widgets is a box under the
/// clock, the apps are a list on a sheet of glass, and Pixfin's widgets a light sheet in its place,
/// as on an iPhone (`LockScreenMockup`). What differs:
///
/// - **No status bar.** At rest the Lock Screen shows only the ring round the Wi-Fi fan from the
///   Duo's status cluster (`DuoStatusBarMockup`), under the camera when folded, and no flashlight or
///   camera buttons at its foot.
/// - **Folded, the date and the clock stand left of the camera's column**, centred 197 pt in rather
///   than across the screen, and the editor's boxes with them.
/// - **The editor's Cancel and Done are an ✕ and a checkmark**, glass circles stacked in the
///   top-right corner where jiggle mode's buttons are on the Home Screen, under the camera when
///   folded. So step 6 says to tap the checkmark (its `.Duo` key).
/// - **The gallery's card carries no Focus button**, and two wallpapers' dots under it, the card
///   first with the next one's edge to its right, as an iPad's is.
/// - **The list of apps opens at its top**, under the sheet's title, Add Widgets, with Pixfin the
///   second app, as the recording's list is. Open, the widgets' box drops while the list is up, as
///   the recording's does; folded, it stays where it is.
///
/// **Everything else is the iPhone's**: the wallpaper (`StillWaterWallpaper`), 9:41 on Tuesday 9
/// January, the glass of the date and the clock, the editor's boxes and the handle on the clock's,
/// the stand-in apps with bars for names, the words in iOS's own wording for each language, and
/// Pixfin's real widget, white as the Lock Screen draws it.
///
/// **The foot of the editor is not drawn**, as on the iPhone: the look's name and dots, the layers
/// button and the flashlight's slot. No step's picture reaches that far down.
struct DuoLockScreenMockup: View {

    /// Which moment of adding a widget the picture shows: the iPhone's six.
    enum Moment: CaseIterable, Hashable, Sendable {
        /// The Lock Screen, a finger touching and holding an empty spot below the clock: step 1.
        case holding
        /// The gallery of wallpapers the hold opens, a finger on Customize: step 2.
        case gallery
        /// The editor Customize opens, a finger on Add Widgets under the clock: step 3.
        case editor
        /// The list of apps Add Widgets opens, a finger on Pixfin: step 4.
        case widgetList
        /// Pixfin's sheet, a finger on its rectangular widget: step 5.
        case widgetSheet
        /// The editor again, Pixfin's rectangular widget in the widgets' box, a finger on the
        /// checkmark: step 6.
        case widgetAdded
    }

    let posture: DuoPosture
    let moment: Moment

    /// What Pixfin's widget draws right now, for the moments that show it. `nil` until the how-to
    /// has read it, when the sheet's platters stand empty and the widgets' box stays empty.
    var widget: TankWidgetEntry? = nil

    /// The reader's locale, whose clock the time is written in.
    @Environment(\.locale) private var locale

    private typealias FaceStyle = LockScreenMockup.FaceStyle
    private typealias PhoneMetrics = LockScreenMockup.Metrics

    private var layout: Metrics.Layout {
        Metrics.layout(posture)
    }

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
                .position(Metrics.touchPoint(moment, posture))
        }
        .frame(width: layout.screen.width, height: layout.screen.height)
        // The date is made in UTC and its style formats it in UTC; this keeps it the 9th should
        // the date's text take its time zone from the environment instead.
        .environment(\.timeZone, .gmt)
    }

    // MARK: - The Lock Screen

    /// The Lock Screen at rest: its face, the Wi-Fi ring and the home indicator.
    private var lockScreen: some View {
        ZStack(alignment: .topLeading) {
            face(.solid, dateBaseline: layout.dateBaseline, clockBaseline: layout.clockBaseline)
            DuoStatusBarMockup(posture: posture, showsTime: false)
            Capsule()
                .fill(.white)
                .frame(width: layout.homeIndicator.width, height: layout.homeIndicator.height)
                .position(x: layout.homeIndicator.midX, y: layout.homeIndicator.midY)
        }
    }

    /// The wallpaper, the date and the clock, at full size.
    private func face(_ style: FaceStyle, dateBaseline: CGFloat, clockBaseline: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            StillWaterWallpaper()
            onBaseline(dateBaseline, x: layout.faceCentreX) {
                Text(PhoneMockupClock.date, format: PhoneMetrics.dateStyle)
                    .font(.system(size: PhoneMetrics.dateFontSize, weight: .semibold))
                    .foregroundStyle(.white.opacity(style == .glass ? PhoneMetrics.glassOpacity : PhoneMetrics.dateOpacity))
                    .blendMode(.plusLighter)
            }
            onBaseline(clockBaseline, x: layout.faceCentreX) {
                Text(verbatim: PhoneMockupClock.time(in: locale))
                    .font(.system(size: Metrics.clockFontSize, weight: .semibold, design: .rounded))
                    .tracking(Metrics.clockTracking)
                    .foregroundStyle(.white.opacity(style == .glass ? PhoneMetrics.glassOpacity : 1))
                    .blendMode(style == .glass ? .plusLighter : .normal)
            }
        }
        .frame(width: layout.screen.width, height: layout.screen.height)
    }

    /// `content` centred on `x` with its baseline `y` points down the screen. Words that may wrap
    /// hang from their first line's baseline, `firstLine`, so a longer language grows down the
    /// screen rather than up into the line above.
    private func onBaseline(
        _ y: CGFloat,
        x: CGFloat,
        firstLine: Bool = false,
        @ViewBuilder content: () -> some View
    ) -> some View {
        Color.clear
            .frame(width: layout.screen.width, height: 0)
            .overlay(alignment: Alignment(horizontal: .center, vertical: firstLine ? .firstTextBaseline : .lastTextBaseline)) {
                content()
                    .fixedSize()
            }
            .position(x: x, y: y)
    }

    // MARK: - The gallery

    /// The gallery of wallpapers on black: the collection's name, the Lock Screen as a card with
    /// the next wallpaper's edge to its right, two pages' dots, and Customize with the + beside it.
    private var gallery: some View {
        let card = layout.card
        return ZStack(alignment: .topLeading) {
            Color.black

            wallpaperCard(StandInWallpaper(palette: PhoneMetrics.nextWallpaperPalette))
                .position(x: card.midX + card.width + Metrics.cardGap, y: card.midY)
            wallpaperCard(
                face(.glass, dateBaseline: layout.dateBaseline, clockBaseline: layout.clockBaseline)
                    .scaleEffect(Metrics.cardScale)
            )
            .position(x: card.midX, y: card.midY)

            onBaseline(layout.collectionBaseline, x: layout.screen.width / 2) {
                Text("WidgetGuide.Picture.LockScreen.Collections", bundle: .module)
                    .font(.system(size: PhoneMetrics.collectionFontSize, weight: .semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(.white)
            }

            HStack(spacing: Metrics.pageDotPitch - PhoneMetrics.pageDotDiameter) {
                ForEach(0..<2, id: \.self) { index in
                    Circle()
                        .fill(index == 0 ? Color.white : Color(white: 0.46))
                        .frame(width: PhoneMetrics.pageDotDiameter, height: PhoneMetrics.pageDotDiameter)
                }
            }
            .position(x: card.midX, y: layout.pageDotsCentreY)

            Text("WidgetGuide.Picture.LockScreen.Customize", bundle: .module)
                .font(.system(size: PhoneMetrics.galleryButtonFontSize, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize()
                .frame(width: layout.customizeButton.width, height: layout.customizeButton.height)
                .background { DarkGlass(shape: Capsule()) }
                .position(x: layout.customizeButton.midX, y: layout.customizeButton.midY)

            Image(systemName: "plus")
                .font(.system(size: PhoneMetrics.addWallpaperGlyphSize, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: PhoneMetrics.addWallpaperButtonDiameter, height: PhoneMetrics.addWallpaperButtonDiameter)
                .background { DarkGlass(shape: Circle()) }
                .position(layout.addWallpaperButtonCentre)
        }
    }

    /// A wallpaper in the gallery: `content` cut to the card's size and corners, with the faint rim
    /// iOS draws round each.
    private func wallpaperCard(_ content: some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: layout.cardCornerRadius, style: .continuous)
        return content
            .frame(width: layout.card.width, height: layout.card.height)
            .clipShape(shape)
            .overlay { shape.strokeBorder(.white.opacity(0.15), lineWidth: 1.5) }
    }

    // MARK: - The editor

    /// The editor Customize opens: the date, the clock and the widgets under them each in a box,
    /// the clock's with its handle, and the ✕ and the checkmark stacked in the top-right corner. The
    /// widgets' box holds Add Widgets until a widget is added, `withWidget`, and then Pixfin's
    /// rectangular widget.
    private func editor(withWidget: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            face(.glass, dateBaseline: layout.editorDateBaseline, clockBaseline: layout.editorClockBaseline)

            editingBox(layout.dateBox)
            clockBoxWithHandle
            editingBox(layout.widgetBox)

            if withWidget {
                placedWidget
            } else {
                addWidgetsLabel
                    .position(x: layout.widgetBox.midX, y: layout.widgetBox.midY)
            }

            Image(systemName: "xmark")
                .font(.system(size: Metrics.editorGlyphSize, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: Metrics.editorButtonDiameter, height: Metrics.editorButtonDiameter)
                .background { PaleGlass(shape: Circle()) }
                .position(layout.cancelCentre)
            Image(systemName: "checkmark")
                .font(.system(size: Metrics.editorGlyphSize, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: Metrics.editorButtonDiameter, height: Metrics.editorButtonDiameter)
                .background { MockGlass(shape: Circle()) }
                .position(layout.doneCentre)
        }
    }

    /// One of the editor's boxes, the iPhone's line of glass: brighter for the widgets' box while
    /// the list is open, since it is where a widget will land.
    private func editingBox(_ frame: CGRect, opacity: Double = PhoneMetrics.editingBoxOpacity) -> some View {
        PhoneMetrics.editingBoxLine(frame)
            .fill(.white.opacity(opacity))
            .blendMode(.plusLighter)
    }

    /// The clock's box, and the handle at its lower right that resizes the clock, as the iPhone
    /// draws them.
    private var clockBoxWithHandle: some View {
        let handle = PhoneMetrics.clockHandleOutline(round: layout.clockBox)
        return ZStack(alignment: .topLeading) {
            PhoneMetrics.editingBoxLine(layout.clockBox)
                .subtracting(handle)
                .fill(.white.opacity(PhoneMetrics.editingBoxOpacity))
                .blendMode(.plusLighter)
            handle
                .fill(.white.opacity(PhoneMetrics.clockHandleOpacity))
                .blendMode(.plusLighter)
            handle
                .stroke(.white.opacity(PhoneMetrics.clockHandleRimOpacity), lineWidth: 1)
                .blendMode(.plusLighter)
        }
    }

    /// Add Widgets, alone in the widgets' box, as the iPhone's is.
    private var addWidgetsLabel: some View {
        HStack(spacing: PhoneMetrics.addWidgetsSpacing) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: PhoneMetrics.addWidgetsGlyphSize, weight: .semibold))
            Text("WidgetGuide.Picture.LockScreen.AddWidgets", bundle: .module)
                .font(.system(size: PhoneMetrics.addWidgetsFontSize, weight: .semibold))
                .textCase(.uppercase)
                .lineLimit(1)
        }
        .foregroundStyle(.white.opacity(PhoneMetrics.glassOpacity))
        .blendMode(.plusLighter)
        .fixedSize()
    }

    /// Pixfin's rectangular widget where it lands in the widgets' box, drawn vibrant, as the Lock
    /// Screen draws it. The box stays empty until the entry has been read.
    @ViewBuilder
    private var placedWidget: some View {
        if let widget {
            let canvas = Metrics.accessoryCanvas(.accessoryRectangular)
            TankWidgetShowcase(
                entry: widget,
                family: .accessoryRectangular,
                contentMargin: PhoneMetrics.accessoryContentMargin(.accessoryRectangular)
            )
            .environment(\.colorScheme, .dark)
            .environment(\.tankAccessoryTint, .white)
            .frame(width: canvas.width, height: canvas.height)
            .compositingGroup()
            .opacity(PhoneMetrics.glassOpacity)
            .blendMode(.plusLighter)
            .position(x: layout.widgetBox.minX + Metrics.placedWidgetInset + canvas.width / 2, y: layout.widgetBox.midY)
        }
    }

    // MARK: - The list of apps

    /// The list Add Widgets opens, over the editor: the editor keeps its date, its clock and the
    /// widgets' box, which brightens, and the list's sheet of glass covers the rest.
    private var widgetList: some View {
        ZStack(alignment: .topLeading) {
            face(.glass, dateBaseline: layout.editorDateBaseline, clockBaseline: layout.editorClockBaseline)
            editingBox(layout.listWidgetBox, opacity: PhoneMetrics.targetBoxOpacity)
            addWidgetsLabel
                .position(x: layout.listWidgetBox.midX, y: layout.listWidgetBox.midY)
            listSheet
        }
    }

    /// The list's sheet: the wallpaper through glass, the grabber, the sheet's title and the apps'
    /// rows from the top of the list.
    private var listSheet: some View {
        let sheet = layout.sheet
        let shape = sheetShape
        return ZStack(alignment: .topLeading) {
            // The wallpaper where the sheet is, so the glass lies over the very water beside it.
            StillWaterWallpaper()
                .saturation(PhoneMetrics.listGlassSaturation)
                .contrast(PhoneMetrics.listGlassContrast)
                .brightness(PhoneMetrics.listGlassBrightness)
                .frame(width: layout.screen.width, height: layout.screen.height)
                .offset(x: -sheet.minX, y: -sheet.minY)

            Capsule()
                .fill(.white.opacity(PhoneMetrics.listGrabberOpacity))
                .blendMode(.plusLighter)
                .frame(width: PhoneMetrics.listGrabber.width, height: PhoneMetrics.listGrabber.height)
                .position(x: sheet.width / 2, y: Metrics.listGrabberDrop)

            Text("WidgetGuide.Picture.LockScreen.AddWidgets", bundle: .module)
                .font(.system(size: Metrics.listTitleFontSize, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize()
                .position(x: sheet.width / 2, y: Metrics.listTitleCentreDrop)

            VStack(spacing: 0) {
                ForEach(Metrics.listRows.indices, id: \.self) { index in
                    listRow(Metrics.listRows[index])
                }
            }
            .offset(y: layout.firstRowCentreY - layout.rowPitch / 2 - sheet.minY)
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
    /// bar where another app's would be, and the hairline under it from the name to the sheet's
    /// edge.
    private func listRow(_ row: PhoneMetrics.ListRow) -> some View {
        HStack(spacing: layout.nameLeading - layout.iconCentreX - Metrics.listIconSize / 2) {
            appIcon(row.icon, size: Metrics.listIconSize)
            if row.isPixfin {
                Text(verbatim: "Pixfin")
                    .font(.system(size: PhoneMetrics.listNameFontSize, weight: .semibold))
                    .foregroundStyle(.white)
                    .fixedSize()
            } else {
                Capsule()
                    .fill(.white.opacity(0.7))
                    .frame(width: row.nameWidth, height: PhoneMetrics.listNameBarHeight)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, layout.iconCentreX - Metrics.listIconSize / 2 - layout.sheet.minX)
        .frame(width: layout.sheet.width, height: layout.rowPitch)
        .overlay(alignment: .bottomTrailing) {
            Rectangle()
                .fill(.white.opacity(PhoneMetrics.listSeparatorOpacity))
                .blendMode(.plusLighter)
                .frame(width: layout.sheet.maxX - layout.nameLeading, height: 1.0 / 3.0)
        }
    }

    /// An app's icon, `size` across: Pixfin's own, or a stand-in tile as the Home Screen's are.
    private func appIcon(_ icon: HomeScreenMockup.Icon, size: CGFloat) -> some View {
        let shape = RoundedRectangle(
            cornerRadius: size * HomeScreenMockup.Metrics.iconCornerRadius / HomeScreenMockup.Metrics.iconSize,
            style: .continuous
        )
        return ZStack {
            if let tile = icon.tile {
                shape.fill(tile.tint.color.gradient)
                Image(systemName: tile.symbol)
                    .font(.system(size: PhoneMetrics.listTileGlyphSize, weight: .medium))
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

    /// The shape of the sheets over the editor: round at the top, and at the foot as round as the
    /// screen's own corners, less the gap round the sheet. Folded, the hinge side's corners are
    /// tight.
    private var sheetShape: UnevenRoundedRectangle {
        let corners = layout.sheetBottomCorners
        return UnevenRoundedRectangle(
            topLeadingRadius: Metrics.sheetTopCornerRadius,
            bottomLeadingRadius: corners.leading,
            bottomTrailingRadius: corners.trailing,
            topTrailingRadius: Metrics.sheetTopCornerRadius,
            style: .continuous
        )
    }

    // MARK: - Pixfin's widget sheet

    /// Pixfin's sheet, in the list's place: the app's icon and name with the close button, the
    /// widget's name and description, its circular and rectangular faces side by side, and how to
    /// add one, on the iPhone's light glass, with the real widget and its real words.
    private var widgetSheet: some View {
        let sheet = layout.sheet
        let centreX = layout.sheetContentCentreX
        return ZStack(alignment: .topLeading) {
            face(.glass, dateBaseline: layout.editorDateBaseline, clockBaseline: layout.editorClockBaseline)
            editingBox(layout.listWidgetBox, opacity: PhoneMetrics.targetBoxOpacity)
            addWidgetsLabel
                .position(x: layout.listWidgetBox.midX, y: layout.listWidgetBox.midY)

            ZStack(alignment: .topLeading) {
                StillWaterWallpaper()
                    .frame(width: layout.screen.width, height: layout.screen.height)
                    .offset(x: -sheet.minX, y: -sheet.minY)
                Color(uiColor: .systemBackground)
                    .opacity(PhoneMetrics.widgetSheetCover)
            }
            .frame(width: sheet.width, height: sheet.height, alignment: .topLeading)
            .clipShape(sheetShape)
            .position(x: sheet.midX, y: sheet.midY)

            appIcon(.pixfin, size: Metrics.sheetAppIconSize)
                .position(layout.sheetAppIconCentre)
            Text(verbatim: "Pixfin")
                .font(.system(size: PhoneMetrics.sheetAppNameFontSize, weight: .semibold))
                .foregroundStyle(.primary)
                .fixedSize()
                .frame(width: PhoneMetrics.sheetAppNameWidth, alignment: .leading)
                .position(
                    x: layout.sheetAppNameLeading + PhoneMetrics.sheetAppNameWidth / 2,
                    y: layout.sheetAppIconCentre.y
                )
            Image(systemName: "xmark")
                .font(.system(size: PhoneMetrics.sheetCloseGlyphSize))
                .foregroundStyle(.primary)
                .position(layout.sheetCloseCentre)

            onBaseline(layout.widgetTitleBaseline, x: centreX) {
                TankWidget.displayName
                    .font(.system(size: PhoneMetrics.widgetTitleFontSize, weight: .bold))
                    .foregroundStyle(.primary)
            }
            onBaseline(layout.widgetDescriptionBaseline, x: centreX, firstLine: true) {
                TankWidget.galleryDescription
                    .font(.system(size: PhoneMetrics.widgetDescriptionFontSize))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(width: layout.sheetTextWidth)
            }

            widgetPreview(.accessoryCircular)
                .position(layout.circularPreviewCentre)
            widgetPreview(.accessoryRectangular)
                .position(layout.rectangularPreviewCentre)

            onBaseline(layout.widgetFooterBaseline, x: centreX, firstLine: true) {
                Text("WidgetGuide.Picture.LockScreen.TapOrDrag", bundle: .module)
                    .font(.system(size: PhoneMetrics.widgetFooterFontSize))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(width: layout.sheetTextWidth)
            }
        }
    }

    /// One of Pixfin's widgets as the sheet previews it: its face for `family` on the Duo's Lock
    /// Screen canvas, on the gallery's dark platter, shown at the iPhone's 96%, white as the Lock
    /// Screen draws it. The platter stands empty until the entry has been read.
    private func widgetPreview(_ family: WidgetFamily) -> some View {
        let canvas = Metrics.accessoryCanvas(family)
        let platter = RoundedRectangle(cornerRadius: PhoneMetrics.accessoryPlatterCornerRadius, style: .continuous)
        return ZStack {
            platter.fill(.black.opacity(PhoneMetrics.accessoryPlatterOpacity))
            if let widget {
                TankWidgetShowcase(entry: widget, family: family, contentMargin: PhoneMetrics.accessoryContentMargin(family))
                    .environment(\.colorScheme, .dark)
                    .environment(\.tankAccessoryTint, .white)
            }
        }
        .frame(width: canvas.width, height: canvas.height)
        .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
        .scaleEffect(PhoneMetrics.widgetPreviewScale)
    }

    // MARK: - Metrics

    /// Where everything sits on each of the Duo's screens, measured off the screenshots.
    enum Metrics {

        /// The clock: figures 76 pt tall in both postures, which SF Pro Rounded reaches at 105 pt,
        /// set as much tighter as the iPhone's.
        static let clockFontSize: CGFloat = 105
        static let clockTracking: CGFloat = -1.7

        /// The gallery's card: the Lock Screen at 70%, the next wallpaper 24 pt to its right.
        static let cardScale: CGFloat = 0.7
        static let cardGap: CGFloat = 24

        /// Two pages' dots, 17 pt apart.
        static let pageDotPitch: CGFloat = 17

        /// The editor's ✕ and checkmark: 48 pt glass circles 60 pt apart, the ✕ on top.
        static let editorButtonDiameter: CGFloat = 48
        static let editorGlyphSize: CGFloat = 20

        /// Pixfin's rectangular widget in the widgets' box: its canvas 9 pt in from the box's left
        /// edge, as the iPhone's nearly is, and centred down the box.
        static let placedWidgetInset: CGFloat = 9

        /// The list's sheet: 28 pt corners at the top, the grabber 7 pt below its top edge and
        /// the title's baseline 45 pt below it, its middle 39 pt, in 17 pt semibold; the apps'
        /// icons 48 pt across.
        static let sheetTopCornerRadius: CGFloat = 28
        static let listGrabberDrop: CGFloat = 7
        static let listTitleCentreDrop: CGFloat = 39
        static let listTitleFontSize: CGFloat = 17
        static let listIconSize: CGFloat = 48

        /// The list, top to bottom, Pixfin second, as the recording's is.
        static let listRows: [LockScreenMockup.Metrics.ListRow] = [
            .init(icon: .tile(symbol: "bolt.fill", tint: .green), nameWidth: 70),
            .init(icon: .pixfin),
            .init(icon: .tile(symbol: "bed.double.fill", tint: .indigo), nameWidth: 46),
            .init(icon: .tile(symbol: "music.note", tint: .pink), nameWidth: 58),
            .init(icon: .tile(symbol: "cloud.sun.fill", tint: .cyan), nameWidth: 50),
            .init(icon: .tile(symbol: "figure.walk", tint: .orange), nameWidth: 78),
        ]

        /// The sheet's head: the app's 32 pt icon.
        static let sheetAppIconSize: CGFloat = 32

        /// The Lock Screen's canvas for `family` on a Duo: 76 pt square for the circle, 163 x 76 pt
        /// for the rectangle, which the recording's sheet previews at 73 x 73 and 156.5 x 73 pt.
        static func accessoryCanvas(_ family: WidgetFamily) -> CGSize {
            family == .accessoryRectangular ? CGSize(width: 163, height: 76) : CGSize(width: 76, height: 76)
        }

        /// The stretch of the Duo's height each picture keeps, as shares of it from the top, the
        /// Home Screen's shares (`DuoHomeScreenMockup.Metrics`), so a posture's cards are all one
        /// height.
        ///
        /// **Folded, 70% of it**: the top for the Lock Screen, the editor and the widget added, and
        /// the foot for the gallery, whose Customize is there, and for the list and Pixfin's sheet,
        /// from just above their sheet's top edge. **Open, 58%**: the top and the foot the same way
        /// but for the list and Pixfin's sheet, which keep a window from just above their sheet down
        /// to the widgets under its head, since the open screen is tall enough for a window at its
        /// foot to cut off the sheet's head.
        static func visibleRange(_ moment: Moment, _ posture: DuoPosture) -> ClosedRange<CGFloat> {
            switch (moment, posture) {
            case (.holding, .folded), (.editor, .folded), (.widgetAdded, .folded):        0...0.7
            case (.gallery, .folded), (.widgetList, .folded), (.widgetSheet, .folded):    0.3...1
            case (.holding, .open), (.editor, .open), (.widgetAdded, .open):              0...0.58
            case (.gallery, .open):                                                       0.42...1
            case (.widgetList, .open), (.widgetSheet, .open):                             0.3...0.88
            }
        }

        /// Where the finger is: the empty wallpaper below the clock; Customize beside its word and
        /// high enough on the button for the hand to stay on the screen; the widgets' box to the
        /// right of Add Widgets; Pixfin's row beside its name; the rectangular widget low on its
        /// right; and the checkmark, a little left of its middle, so the hand stays on the screen.
        static func touchPoint(_ moment: Moment, _ posture: DuoPosture) -> CGPoint {
            let numbers = layout(posture)
            switch moment {
            case .holding:
                return numbers.holdPoint
            case .gallery:
                return numbers.customizePoint
            case .editor:
                return CGPoint(x: numbers.addWidgetsTouchX, y: numbers.widgetBox.midY)
            case .widgetList:
                let pixfin = CGFloat(listRows.firstIndex(where: \.isPixfin) ?? 0)
                return CGPoint(x: numbers.nameLeading + 70, y: numbers.firstRowCentreY + pixfin * numbers.rowPitch)
            case .widgetSheet:
                return numbers.rectangularWidgetPoint
            case .widgetAdded:
                return CGPoint(x: numbers.doneCentre.x - 8, y: numbers.doneCentre.y)
            }
        }

        /// One screen's numbers.
        struct Layout {
            let screen: CGSize

            /// Where the date and the clock are centred across, and their baselines at rest and in
            /// the editor.
            let faceCentreX: CGFloat
            let dateBaseline: CGFloat
            let clockBaseline: CGFloat
            let editorDateBaseline: CGFloat
            let editorClockBaseline: CGFloat

            let homeIndicator: CGRect
            let holdPoint: CGPoint

            /// The gallery: the card, its corners, the collection's name, the dots, Customize and
            /// the +, and where the finger taps Customize.
            let card: CGRect
            let cardCornerRadius: CGFloat
            let collectionBaseline: CGFloat
            let pageDotsCentreY: CGFloat
            let customizeButton: CGRect
            let addWallpaperButtonCentre: CGPoint
            let customizePoint: CGPoint

            /// The editor's boxes, the widgets' box while the list is open, the ✕ and the
            /// checkmark, and where the finger taps Add Widgets.
            let dateBox: CGRect
            let clockBox: CGRect
            let widgetBox: CGRect
            let listWidgetBox: CGRect
            let cancelCentre: CGPoint
            let doneCentre: CGPoint
            let addWidgetsTouchX: CGFloat

            /// The sheets: their frame and bottom corners, and the list's rows.
            let sheet: CGRect
            let sheetBottomCorners: (leading: CGFloat, trailing: CGFloat)
            let firstRowCentreY: CGFloat
            let rowPitch: CGFloat
            let iconCentreX: CGFloat
            let nameLeading: CGFloat

            /// Pixfin's sheet: its head, where its content is centred across, its words and its
            /// previews, and where the finger taps the rectangular widget.
            let sheetAppIconCentre: CGPoint
            let sheetAppNameLeading: CGFloat
            let sheetCloseCentre: CGPoint
            let sheetContentCentreX: CGFloat
            let sheetTextWidth: CGFloat
            let widgetTitleBaseline: CGFloat
            let widgetDescriptionBaseline: CGFloat
            let widgetFooterBaseline: CGFloat
            let circularPreviewCentre: CGPoint
            let rectangularPreviewCentre: CGPoint
            let rectangularWidgetPoint: CGPoint
        }

        /// **Folded**, on the 466 x 678 pt outer screen: the date and the clock centred 197 pt in,
        /// left of the camera's column, the date's baseline 55.5 pt down at rest and 41 in the
        /// editor, the clock's 151 in both; the editor's boxes 340 pt wide from 27.5 pt in, the ✕
        /// and the checkmark under the camera, where jiggle mode's buttons are. The gallery's card
        /// from 102.5 pt down, Customize 606 pt down. The sheets 448 pt wide from 9 pt in and 300
        /// pt down, the list's rows 71.75 pt apart from 416 pt down; Pixfin's sheet's content
        /// centred 195 pt in.
        ///
        /// **Open**, on the 669 x 951 pt inner screen: the date and the clock centred across, the
        /// date's baseline 83 pt down at rest and 57 in the editor, the clock's 177.5 and 168.5; the
        /// editor's date and widgets' boxes 349 pt wide from 159 pt in and the clock's 425 from
        /// 121, the ✕ and the checkmark in the top-right corner. The widgets' box drops to 245 pt
        /// down while the list is up. The gallery's card from 142.5 pt down, Customize 860 pt down.
        /// The sheets 651 pt wide from 9 pt in and 364 pt down, the list's rows 72 pt apart from
        /// 481.5 pt down.
        static func layout(_ posture: DuoPosture) -> Layout {
            switch posture {
            case .folded: folded
            case .open:   open
            }
        }

        static let folded: Layout = {
            let screen = DuoMockupGeometry.screen(.folded)
            let card = CGSize(width: screen.width * cardScale, height: screen.height * cardScale)
            return Layout(
                screen: screen,
                faceCentreX: 197,
                dateBaseline: 55.5,
                clockBaseline: 151,
                editorDateBaseline: 41,
                editorClockBaseline: 151,
                homeIndicator: CGRect(x: 150, y: 662.5, width: 166, height: 5),
                holdPoint: CGPoint(x: 230, y: 310),
                card: CGRect(x: (screen.width - card.width) / 2, y: 102.5, width: card.width, height: card.height),
                cardCornerRadius: 26,
                collectionBaseline: 75,
                pageDotsCentreY: 590,
                customizeButton: CGRect(x: 125, y: 606, width: 217.5, height: 48),
                addWallpaperButtonCentre: CGPoint(x: 420, y: 629),
                customizePoint: CGPoint(x: 310, y: 612),
                dateBox: CGRect(x: 27.5, y: 19, width: 340, height: 29),
                clockBox: CGRect(x: 27.5, y: 56, width: 340, height: 108),
                widgetBox: CGRect(x: 27.5, y: 172.5, width: 340, height: 87.5),
                listWidgetBox: CGRect(x: 27.5, y: 172.5, width: 340, height: 87.5),
                cancelCentre: CGPoint(x: 418.5, y: 106),
                doneCentre: CGPoint(x: 418.5, y: 166),
                addWidgetsTouchX: 330,
                sheet: CGRect(x: 9, y: 300, width: 448, height: 369),
                sheetBottomCorners: (leading: 4, trailing: 50),
                firstRowCentreY: 416,
                rowPitch: 71.75,
                iconCentreX: 67,
                nameLeading: 108,
                sheetAppIconCentre: CGPoint(x: 49, y: 339),
                sheetAppNameLeading: 82,
                sheetCloseCentre: CGPoint(x: 426.5, y: 329.5),
                sheetContentCentreX: 195,
                sheetTextWidth: 300,
                widgetTitleBaseline: 406,
                widgetDescriptionBaseline: 433,
                widgetFooterBaseline: 580,
                circularPreviewCentre: CGPoint(x: 107, y: 512),
                rectangularPreviewCentre: CGPoint(x: 242, y: 512),
                rectangularWidgetPoint: CGPoint(x: 300, y: 520)
            )
        }()

        static let open: Layout = {
            let screen = DuoMockupGeometry.screen(.open)
            let card = CGSize(width: screen.width * cardScale, height: screen.height * cardScale)
            return Layout(
                screen: screen,
                faceCentreX: screen.width / 2,
                dateBaseline: 83,
                clockBaseline: 177.5,
                editorDateBaseline: 57,
                editorClockBaseline: 168.5,
                homeIndicator: CGRect(x: (screen.width - 220) / 2, y: 935, width: 220, height: 5),
                holdPoint: CGPoint(x: 334, y: 360),
                card: CGRect(x: (screen.width - card.width) / 2, y: 142.5, width: card.width, height: card.height),
                cardCornerRadius: 38.5,
                collectionBaseline: 118,
                pageDotsCentreY: 834,
                customizeButton: CGRect(x: 232.5, y: 860, width: 198.5, height: 49),
                addWallpaperButtonCentre: CGPoint(x: 598.5, y: 884),
                customizePoint: CGPoint(x: 405, y: 880),
                dateBox: CGRect(x: 159, y: 30, width: 349, height: 37.5),
                clockBox: CGRect(x: 121, y: 76, width: 425, height: 109),
                widgetBox: CGRect(x: 159, y: 192.5, width: 349, height: 99),
                listWidgetBox: CGRect(x: 159, y: 245, width: 349, height: 100),
                cancelCentre: CGPoint(x: 619.5, y: 44),
                doneCentre: CGPoint(x: 619.5, y: 104.5),
                addWidgetsTouchX: 470,
                sheet: CGRect(x: 9, y: 364, width: 651, height: 578),
                sheetBottomCorners: (leading: 46, trailing: 46),
                firstRowCentreY: 481.5,
                rowPitch: 72,
                iconCentreX: 63,
                nameLeading: 103.5,
                sheetAppIconCentre: CGPoint(x: 45.5, y: 405),
                sheetAppNameLeading: 77.5,
                sheetCloseCentre: CGPoint(x: 624.5, y: 395),
                sheetContentCentreX: 330,
                sheetTextWidth: 560,
                widgetTitleBaseline: 472.5,
                widgetDescriptionBaseline: 500,
                widgetFooterBaseline: 855,
                circularPreviewCentre: CGPoint(x: 242, y: 671.5),
                rectangularPreviewCentre: CGPoint(x: 377, y: 671.5),
                rectangularWidgetPoint: CGPoint(x: 440, y: 672)
            )
        }()
    }
}
