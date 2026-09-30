import SharedUI
import SwiftUI
import UIKit
import WidgetKit
import Widgets

/// A 13-inch iPad's Lock Screen, at one moment of adding a widget to it, drawn for the widget
/// how-to's steps on an iPad. It is laid out at `PadMockupGeometry.screen` and goes inside a
/// `PadMockup`.
///
/// **Measured off a recording of iPadOS 27** on the Simulator's iPad Pro 13-inch (M5), 1032 x 1376
/// pt, so its proportions are a real iPad's: the date over a clock that fills the top half of the
/// screen; the gallery of wallpapers, the Lock Screen shrunk into a card over Customize; the editor
/// Customize opens, where the date and the clock each sit in a box and the widgets' box waits near
/// the foot of the screen; the widget gallery Add Widgets opens across the lower part of the screen
/// (`PadWidgetGallery`), the clock shrinking above it; and the editor again, with Pixfin's widget
/// in its box. `Metrics` holds the numbers.
///
/// **Where it parts from the iPhone's** (`LockScreenMockup`): the clock is iPadOS's tall one; the
/// gallery has no Focus button on its card; Add Widgets is near the foot of the screen rather than
/// under the clock, and the editor's own foot is drawn, since the step's picture reaches it; the
/// apps and Pixfin's widgets share one sheet, the apps in its sidebar, with one close button. The
/// status bar is the iPad's (`PadStatusBarMockup`), which on the Lock Screen has only its Wi-Fi fan
/// and battery.
///
/// **The tall clock is SF Pro at its most compressed, stretched to the clock's height.** iPadOS draws
/// its clock with a face whose height has its own axis, so its strokes stay thin as it grows; no
/// public face does that, and stretching the compressed one is what comes closest: the figures are
/// as tall and as wide as the recording's, and a little heavier across. Drawn as glass, as the
/// recording's is at rest as well as in the gallery and the editor.
///
/// **Everything else is the iPhone's**: the wallpaper (`StillWaterWallpaper`), the time and the day
/// (9:41 on Tuesday 9 January, in the reader's clock and words), the glass styles, the editor's
/// boxes and handle, the stand-in wallpaper beside the card, the words in iOS's own wording for each
/// language, and Pixfin's real widget, white as the Lock Screen draws it.
struct PadLockScreenMockup: View {

    /// Which moment of adding a widget the picture shows.
    enum Moment: CaseIterable {
        /// The Lock Screen, a finger touching and holding an empty spot below the clock: step 1.
        case holding
        /// The gallery of wallpapers the hold opens, a finger on Customize: step 2.
        case gallery
        /// The editor Customize opens, a finger on Add Widgets near the foot of the screen: step 3.
        case editor
        /// The widget gallery Add Widgets opens, a finger on Pixfin in its sidebar: step 4.
        case widgetList
        /// Pixfin picked, its widgets in the pane, a finger on its rectangular one: step 5.
        case widgetSheet
        /// The editor again, the gallery closed and Pixfin's rectangular widget in the widgets'
        /// box, a finger on Done: step 6.
        case widgetAdded

        /// Where the finger is.
        var touchPoint: CGPoint {
            switch self {
            case .holding:     Metrics.holdPoint
            case .gallery:     Metrics.customizePoint
            case .editor:      Metrics.addWidgetsPoint
            case .widgetList:  CGPoint(x: Metrics.pixfinRowTouchX, y: PadWidgetGalleryLayout.lockScreen.pixfinRowCentreY)
            case .widgetSheet: Metrics.rectangularWidgetPoint
            case .widgetAdded: Metrics.donePoint
            }
        }
    }

    /// Which clock the face draws: iPadOS's tall one, or the ordinary one it shrinks to while the
    /// widget gallery takes the lower part of the screen.
    private enum Clock {
        case tall, small
    }

    let moment: Moment

    /// What Pixfin's widget draws right now, for the moments that show it. `nil` until the how-to
    /// has read it, when the gallery's platters stand empty and the widgets' box stays empty.
    var widget: TankWidgetEntry? = nil

    /// The reader's locale, whose clock the time is written in.
    @Environment(\.locale) private var locale

    private typealias FaceStyle = LockScreenMockup.FaceStyle
    private typealias PhoneMetrics = LockScreenMockup.Metrics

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
                widgetGallery(pixfinPicked: false)
            case .widgetSheet:
                widgetGallery(pixfinPicked: true)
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

    /// The Lock Screen at rest: its face, the Wi-Fi fan and the battery over it, and the home
    /// indicator at its foot.
    private var lockScreen: some View {
        ZStack(alignment: .topLeading) {
            face(dateBaseline: Metrics.dateBaseline, dateStyle: .solid, clock: .tall)
            PadStatusBarMockup.lockScreen()
            Capsule()
                .fill(.white)
                .frame(width: Metrics.homeIndicator.width, height: Metrics.homeIndicator.height)
                .position(x: Metrics.homeIndicator.midX, y: Metrics.homeIndicator.midY)
        }
    }

    /// The wallpaper, the date and the clock, at full size.
    private func face(dateBaseline: CGFloat, dateStyle: FaceStyle, clock: Clock) -> some View {
        ZStack(alignment: .topLeading) {
            StillWaterWallpaper()
            dateLine(dateStyle, baseline: dateBaseline)
            switch clock {
            case .tall:  tallClock
            case .small: smallClock
            }
        }
        .frame(width: Metrics.screen.width, height: Metrics.screen.height)
    }

    /// The date, over the clock: vibrant at rest, glass while the Lock Screen is chosen or
    /// edited, as the iPhone's is.
    private func dateLine(_ style: FaceStyle, baseline: CGFloat) -> some View {
        onBaseline(baseline) {
            Text(PhoneMockupClock.date, format: PhoneMetrics.dateStyle)
                .font(.system(size: Metrics.dateFontSize, weight: .semibold))
                .foregroundStyle(.white.opacity(style == .glass ? PhoneMetrics.glassOpacity : PhoneMetrics.dateOpacity))
                .blendMode(.plusLighter)
        }
    }

    /// The time as the reader's clock writes it, without AM or PM, as iPadOS's tall clock draws
    /// it: compressed figures stretched to 560 pt, standing 708 pt down, in glass.
    private var tallClock: some View {
        onBaseline(Metrics.tallClockBaseline) {
            Text(verbatim: PhoneMockupClock.time(in: locale))
                .font(.system(size: Metrics.tallClockFontSize, weight: .medium).width(.compressed))
                .foregroundStyle(.white.opacity(PhoneMetrics.glassOpacity))
                .blendMode(.plusLighter)
                .scaleEffect(x: 1, y: Metrics.tallClockStretch, anchor: Metrics.tallClockBaselineAnchor)
        }
    }

    /// The ordinary clock the tall one shrinks to while the widget gallery is open: SF Pro
    /// Rounded, as the iPhone's clock is, its figures 134 pt tall, in glass.
    private var smallClock: some View {
        onBaseline(Metrics.smallClockBaseline) {
            Text(verbatim: PhoneMockupClock.time(in: locale))
                .font(.system(size: Metrics.smallClockFontSize, weight: .semibold, design: .rounded))
                .tracking(Metrics.smallClockTracking)
                .foregroundStyle(.white.opacity(PhoneMetrics.glassOpacity))
                .blendMode(.plusLighter)
        }
    }

    /// `content` centred on `x` with its baseline `y` points down the screen: the base is a line
    /// of no height at `y`, and a view with no text has its baseline at its bottom. Words that may
    /// wrap hang from their first line's baseline, `firstLine`, so a longer language grows down
    /// the screen rather than up into the line above.
    private func onBaseline(
        _ y: CGFloat,
        x: CGFloat = PadMockupGeometry.screen.width / 2,
        width: CGFloat = PadMockupGeometry.screen.width,
        firstLine: Bool = false,
        @ViewBuilder content: () -> some View
    ) -> some View {
        Color.clear
            .frame(width: width, height: 0)
            .overlay(alignment: Alignment(horizontal: .center, vertical: firstLine ? .firstTextBaseline : .lastTextBaseline)) {
                content()
                    .fixedSize()
            }
            .position(x: x, y: y)
    }

    // MARK: - The gallery

    /// The gallery of wallpapers on black: the collection's name, the Lock Screen as a card with
    /// the next wallpaper's edge beside it, the page dots, and Customize with the + that adds a
    /// wallpaper beside it. There is no Focus button on an iPad's card.
    private var gallery: some View {
        ZStack(alignment: .topLeading) {
            Color.black

            wallpaperCard(StandInWallpaper(palette: Metrics.nextWallpaperPalette))
                .position(x: Metrics.card.midX + Metrics.cardPitch, y: Metrics.card.midY)
            wallpaperCard(
                face(dateBaseline: Metrics.dateBaseline, dateStyle: .glass, clock: .tall)
                    .scaleEffect(Metrics.cardScale)
            )
            .position(x: Metrics.card.midX, y: Metrics.card.midY)

            onBaseline(Metrics.collectionBaseline) {
                Text("WidgetGuide.Picture.LockScreen.Collections", bundle: .module)
                    .font(.system(size: PhoneMetrics.collectionFontSize, weight: .semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(.white)
            }

            HStack(spacing: Metrics.galleryDotPitch - PhoneMetrics.pageDotDiameter) {
                ForEach(0..<Metrics.galleryPageCount, id: \.self) { index in
                    Circle()
                        .fill(index == 0 ? Color.white : Color(white: 0.46))
                        .frame(width: PhoneMetrics.pageDotDiameter, height: PhoneMetrics.pageDotDiameter)
                }
            }
            .position(x: Metrics.screen.width / 2, y: Metrics.galleryDotsCentreY)

            Text("WidgetGuide.Picture.LockScreen.Customize", bundle: .module)
                .font(.system(size: PhoneMetrics.galleryButtonFontSize, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize()
                .frame(width: Metrics.customizeButton.width, height: Metrics.customizeButton.height)
                .background { DarkGlass(shape: Capsule()) }
                .position(x: Metrics.customizeButton.midX, y: Metrics.customizeButton.midY)

            Image(systemName: "plus")
                .font(.system(size: PhoneMetrics.addWallpaperGlyphSize, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: Metrics.addWallpaperButtonDiameter, height: Metrics.addWallpaperButtonDiameter)
                .background { DarkGlass(shape: Circle()) }
                .position(Metrics.addWallpaperButtonCentre)
        }
    }

    /// A wallpaper in the gallery: `content` cut to the card's size and corners, with the faint rim
    /// iOS draws round each.
    private func wallpaperCard(_ content: some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.cardCornerRadius, style: .continuous)
        return content
            .frame(width: Metrics.card.width, height: Metrics.card.height)
            .clipShape(shape)
            .overlay { shape.strokeBorder(.white.opacity(0.15), lineWidth: 1.5) }
    }

    // MARK: - The editor

    /// The editor Customize opens: the Lock Screen with Cancel and Done where its status bar was,
    /// the date and the clock each in a box, the clock's with the handle that resizes it, and near
    /// the foot the widgets' box, holding Add Widgets until a widget is added, `withWidget`, and
    /// then Pixfin's rectangular widget. Under that box, the look's name, its dots, and the button
    /// that stacks the wallpaper's layers.
    private func editor(withWidget: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            face(dateBaseline: Metrics.editorDateBaseline, dateStyle: .glass, clock: .tall)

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

            editorFoot
        }
    }

    /// One of the editor's boxes, the iPhone's line of glass: brighter for the widgets' box while
    /// the widget gallery is open, since it is where a widget will land.
    private func editingBox(_ frame: CGRect, opacity: Double = PhoneMetrics.editingBoxOpacity) -> some View {
        PhoneMetrics.editingBoxLine(frame)
            .fill(.white.opacity(opacity))
            .blendMode(.plusLighter)
    }

    /// The clock's box, and the handle at its lower right that resizes the clock, as the iPhone
    /// draws them.
    private var clockBoxWithHandle: some View {
        let handle = PhoneMetrics.clockHandleOutline(round: Metrics.clockBox)
        return ZStack(alignment: .topLeading) {
            PhoneMetrics.editingBoxLine(Metrics.clockBox)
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

    /// Add Widgets, alone in the widgets' box: a + in a circle and the words in capitals, both
    /// glass, as the iPhone's are.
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

    /// Pixfin's rectangular widget where it lands in the widgets' box: the real widget on its
    /// canvas at the box's first place, drawn vibrant, as the Lock Screen draws it. The box stays
    /// empty until the entry has been read.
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
            .position(x: Metrics.placedWidgetLeading + canvas.width / 2, y: Metrics.widgetBox.midY)
        }
    }

    /// Cancel or Done: its word on a capsule of pale glass, smaller than the iPhone's, as wide as
    /// English's unless the word needs more.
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

    /// The foot of the editor, under the widgets' box: the name of the wallpaper's look, drawn as a
    /// bar since the look is Pixfin's own wallpaper's and has none; a dot for each look, the middle
    /// one showing; and the button that stacks the wallpaper's layers.
    private var editorFoot: some View {
        ZStack(alignment: .topLeading) {
            Capsule()
                .fill(.white.opacity(0.7))
                .frame(width: Metrics.lookNameBar.width, height: Metrics.lookNameBar.height)
                .position(x: Metrics.lookNameBar.midX, y: Metrics.lookNameBar.midY)

            HStack(spacing: Metrics.lookDotPitch - Metrics.lookDotDiameter) {
                ForEach(0..<Metrics.lookCount, id: \.self) { index in
                    Circle()
                        .fill(.white.opacity(index == Metrics.currentLook ? 1 : 0.4))
                        .frame(width: Metrics.lookDotDiameter, height: Metrics.lookDotDiameter)
                }
            }
            .position(x: Metrics.screen.width / 2, y: Metrics.lookDotsCentreY)

            Image(systemName: "square.3.layers.3d")
                .font(.system(size: Metrics.layersGlyphSize, weight: .medium))
                .foregroundStyle(.white)
                .position(Metrics.layersButtonCentre)
        }
    }

    // MARK: - The widget gallery

    /// The widget gallery Add Widgets opens, over the editor: the clock shrinks and the widgets'
    /// box rises under it and brightens, the editor's other boxes and buttons go, and the gallery
    /// takes the lower part of the screen, open on Suggestions until Pixfin is picked, when
    /// Pixfin's widgets fill its pane.
    private func widgetGallery(pixfinPicked: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            face(dateBaseline: Metrics.editorDateBaseline, dateStyle: .glass, clock: .small)
            editingBox(Metrics.raisedWidgetBox, opacity: PhoneMetrics.targetBoxOpacity)
            addWidgetsLabel
                .position(x: Metrics.raisedWidgetBox.midX, y: Metrics.raisedWidgetBox.midY)

            PadWidgetGallery(layout: .lockScreen, selection: pixfinPicked ? .pixfin : .suggestions) {
                if pixfinPicked {
                    widgetSheetPane
                }
            }
        }
    }

    /// Pixfin's page in the gallery's pane: the widget's name and description, its circular and
    /// rectangular faces side by side, and how to add one.
    ///
    /// **The widget and its words are the real ones**, as on the iPhone's sheet: the faces are
    /// drawn from the entry the widget would draw now, and the name and description are the ones
    /// the widget declares to the gallery.
    private var widgetSheetPane: some View {
        ZStack(alignment: .topLeading) {
            onBaseline(Metrics.widgetTitleBaseline, x: Metrics.paneCentreX, width: Metrics.paneWidth) {
                TankWidget.displayName
                    .font(.system(size: Metrics.widgetTitleFontSize, weight: .bold))
                    .foregroundStyle(.primary)
            }
            onBaseline(Metrics.widgetDescriptionBaseline, x: Metrics.paneCentreX, width: Metrics.paneWidth, firstLine: true) {
                TankWidget.galleryDescription
                    .font(.system(size: Metrics.widgetDescriptionFontSize))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(width: Metrics.paneTextWidth)
            }

            widgetPreview(.accessoryCircular)
                .position(Metrics.circularPreviewCentre)
            widgetPreview(.accessoryRectangular)
                .position(Metrics.rectangularPreviewCentre)

            onBaseline(Metrics.widgetFooterBaseline, x: Metrics.paneCentreX, width: Metrics.paneWidth, firstLine: true) {
                Text("WidgetGuide.Picture.LockScreen.TapOrDrag", bundle: .module)
                    .font(.system(size: Metrics.widgetFooterFontSize))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(width: Metrics.paneTextWidth)
            }
        }
        .frame(width: Metrics.screen.width, height: Metrics.screen.height, alignment: .topLeading)
    }

    /// One of Pixfin's widgets as the gallery previews it: its face for `family` on the Lock
    /// Screen's canvas for this iPad, on the dark platter the gallery gives each widget, shown a
    /// little smaller, as the iPhone's are. The platter stands empty until the entry has been read.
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

    /// Where everything sits on the 1032 x 1376 pt screen, measured off the recording.
    enum Metrics {

        static let screen = PadMockupGeometry.screen

        /// The date: 23 pt semibold, on a baseline 122.2 pt down at rest, and 108.6 pt down in the
        /// editor, raised into its box, and over the widget gallery.
        static let dateFontSize: CGFloat = 23
        static let dateBaseline: CGFloat = 122.2
        static let editorDateBaseline: CGFloat = 108.6

        /// The tall clock: its figures 560 pt tall, from 148 pt down to a baseline 708 pt down,
        /// and as wide as SF Pro's compressed medium ones at 497 pt, which is how wide the
        /// recording's are, stretched to that height.
        static let tallClockFontSize: CGFloat = 497
        static let tallClockCapHeight: CGFloat = 560
        static let tallClockBaseline: CGFloat = 708

        /// The tall clock's face, for its measurements.
        static var tallClockFont: UIFont {
            UIFont.systemFont(ofSize: tallClockFontSize, weight: .medium, width: .compressed)
        }

        /// How far the tall clock's figures are stretched: from the face's own capitals to 560 pt.
        static var tallClockStretch: CGFloat {
            tallClockCapHeight / tallClockFont.capHeight
        }

        /// Where the tall clock's baseline is in its line, which the stretch leaves where it is.
        static var tallClockBaselineAnchor: UnitPoint {
            let font = tallClockFont
            return UnitPoint(x: 0.5, y: font.ascender / (font.ascender - font.descender))
        }

        /// The clock over the widget gallery: SF Pro Rounded semibold, its figures 134 pt tall on
        /// a baseline 275 pt down, which it reaches at 185 pt, set as much tighter as the iPhone's.
        static let smallClockFontSize: CGFloat = 185
        static let smallClockBaseline: CGFloat = 275
        static let smallClockTracking: CGFloat = -2.9

        /// The home indicator, 322 x 5 pt, 8.3 pt above the foot of the screen.
        static let homeIndicator = CGRect(x: (1032 - 322) / 2, y: 1376 - 8.3 - 5, width: 322, height: 5)

        /// Where the finger holds in step 1: the empty wallpaper below the clock.
        static let holdPoint = CGPoint(x: 516, y: 760)

        /// The gallery's card: the Lock Screen at 70%, centred across the screen from 206.2 pt
        /// down, its corners the screen's at the same scale, and the next wallpaper 22.8 pt to its
        /// right, the first of two.
        static let cardScale: CGFloat = 0.7
        static let card = CGRect(
            x: (screen.width - screen.width * cardScale) / 2,
            y: 206.2,
            width: screen.width * cardScale,
            height: screen.height * cardScale
        )
        static let cardCornerRadius = PadMockupGeometry.screenCornerRadius * cardScale
        static let cardPitch = card.width + 22.8
        static let nextWallpaperPalette = "Journey.BlackwaterNight"

        /// The collection's name over the card, on a baseline 167 pt down.
        static let collectionBaseline: CGFloat = 167

        /// Two pages' dots under the card, 17.9 pt apart and 1210.7 pt down, the first lit.
        static let galleryPageCount = 2
        static let galleryDotPitch: CGFloat = 17.9
        static let galleryDotsCentreY: CGFloat = 1210.7

        /// Customize: a 200 x 51.7 pt capsule centred 1276.6 pt down, and beside it the 51 pt disc
        /// of +.
        static let customizeButton = CGRect(x: 516.4 - 100, y: 1276.6 - 51.7 / 2, width: 200, height: 51.7)
        static let addWallpaperButtonCentre = CGPoint(x: 933.4, y: 1277.1)
        static let addWallpaperButtonDiameter: CGFloat = 51

        /// Where the finger taps in step 2: Customize, beside its word and short of the + beside it.
        static let customizePoint = CGPoint(x: 588, y: 1276.6)

        /// The editor's Cancel and Done: 26.8 pt capsules centred 30 pt down, 15.6 pt in from the
        /// screen's sides, 66.8 pt wide in English, their words in 14 pt semibold.
        static let editorButtonsCentreY: CGFloat = 30
        static let editorButtonHeight: CGFloat = 26.8
        static let editorButtonMinWidth: CGFloat = 66.8
        static let editorButtonPadding: CGFloat = 6.7
        static let editorButtonInset: CGFloat = 15.6
        static let editorButtonFontSize: CGFloat = 14

        /// The editor's boxes: the date's and the widgets' 388 pt wide and centred, the date's 40.1
        /// pt tall from 80.3 pt down, the clock's round the tall clock, and the widgets' 103.6 pt
        /// tall near the foot of the screen. Over the widget gallery the widgets' box rises to just
        /// under the smaller clock.
        static let dateBox = CGRect(x: 322, y: 80.3, width: 388, height: 40.1)
        static let clockBox = CGRect(x: 111.6, y: 125.4, width: 808.6, height: 603.6)
        static let widgetBox = CGRect(x: 322, y: 1136.5, width: 388, height: 103.6)
        static let raisedWidgetBox = CGRect(x: 322, y: 431.1, width: 388, height: 104.1)

        /// Where the finger taps in step 3: the widgets' box, to the right of Add Widgets, clear
        /// of the words in every language.
        static let addWidgetsPoint = CGPoint(x: 656, y: widgetBox.midY)

        /// The editor's foot: the look's name, a bar centred 1295 pt down; three looks' dots, 17.1
        /// pt apart and 1326 pt down, the middle one lit; and the layers button, centred 985.6 pt
        /// in.
        static let lookNameBar = CGRect(x: 516 - 29, y: 1295 - 4, width: 58, height: 8)
        static let lookCount = 3
        static let currentLook = 1
        static let lookDotDiameter: CGFloat = 7.5
        static let lookDotPitch: CGFloat = 17.1
        static let lookDotsCentreY: CGFloat = 1326
        static let layersButtonCentre = CGPoint(x: 985.6, y: 1326.4)
        static let layersGlyphSize: CGFloat = 22

        /// Pixfin's rectangular widget in the widgets' box: its canvas 9.8 pt in from the box's
        /// left edge, as the iPhone's is, and centred down the box.
        static let placedWidgetLeading = widgetBox.minX + 9.8

        /// Where the finger taps in step 6: Done, towards its right end, with the hand clear of the
        /// screen's edge.
        static let donePoint = CGPoint(x: 980, y: 38)

        /// Where the finger taps in step 4: Pixfin's row in the gallery's sidebar, beside its name.
        static let pixfinRowTouchX: CGFloat = 200

        /// Pixfin's page in the pane, which runs from the sidebar's edge to the sheet's: its middle
        /// 673.6 pt in; the widget's name in 28 pt bold on a baseline 735.8 pt down, its
        /// description in 16.5 pt under it, the first line's baseline 762.4 pt down, and the
        /// footer in 15.5 pt, its first baseline 1293.9 pt down, all wrapping at 620 pt.
        static let paneCentreX: CGFloat = 673.6
        static let paneWidth: CGFloat = 700.8
        static let paneTextWidth: CGFloat = 620
        static let widgetTitleFontSize: CGFloat = 28
        static let widgetTitleBaseline: CGFloat = 735.8
        static let widgetDescriptionFontSize: CGFloat = 16.5
        static let widgetDescriptionBaseline: CGFloat = 762.4
        static let widgetFooterFontSize: CGFloat = 15.5
        static let widgetFooterBaseline: CGFloat = 1293.9

        /// The Lock Screen's canvas for `family` on this iPad: 78 pt square for the circle, 170 x 78
        /// pt for the rectangle, which the gallery shows at the iPhone's 96%, as the recording's
        /// 75.2 pt platters are.
        static func accessoryCanvas(_ family: WidgetFamily) -> CGSize {
            family == .accessoryRectangular ? CGSize(width: 170, height: 78) : CGSize(width: 78, height: 78)
        }

        /// The previews, side by side 1024 pt down, the circle centred 582.5 pt in and the
        /// rectangle 721.6 pt in.
        static let circularPreviewCentre = CGPoint(x: 582.5, y: 1024)
        static let rectangularPreviewCentre = CGPoint(x: 721.6, y: 1024)

        /// Where the finger taps in step 5: the rectangular widget, low on its right, clear of the
        /// name and the day.
        static let rectangularWidgetPoint = CGPoint(x: 790, y: 1042)
    }
}
