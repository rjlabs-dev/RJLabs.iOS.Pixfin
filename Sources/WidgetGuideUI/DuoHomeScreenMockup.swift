import SharedUI
import SwiftUI
import UIKit
import WidgetKit
import Widgets

/// An iPhone Duo's Home Screen in jiggle mode, folded or open, at one moment of adding a widget,
/// drawn for the widget how-to's Home Screen steps on a Duo. It is laid out at
/// `DuoMockupGeometry.screen(posture)` and goes inside a `DuoMockup`.
///
/// **Measured off screenshots of the Simulator's iPhone Duo (Xcode 27.1)**, folded at 1.40 px a
/// point and open at 1.395, of each step of adding a widget. `Metrics` holds the numbers.
///
/// **Where it parts from the iPhone's** (`HomeScreenMockup`): jiggle mode's two buttons are glass
/// circles stacked in the top-right corner where the status cluster was, the checkmark over the
/// paintbrush, under the camera when folded; the paintbrush's menu hangs from the right, its
/// trailing edge under the buttons; and the sheets and the added widget take the Duo's sizes.
/// Folded, the dock is a column down the right side, which jiggle mode stretches into a tall
/// capsule, and the sheets' content is centred left of that column. Open, the recording's Home
/// Screen holds no apps at all, so nothing but the buttons is drawn on it. The paywall's resting
/// screens add two rows of apps below the widget and a two-app dock, vertical when folded.
///
/// **The widget search is the iPhone's, laid out on the Duo's sheet**: the recording shows the
/// sheet before anything is typed, its search field over the list of apps; the step searches for
/// Pixfin, as the iPhone's does, so the field takes the close button beside it the way the
/// iPhone's does and the list gives way to Pixfin's one result in its first row.
///
/// **Everything else is the iPhone's**: the wallpaper (`StillWaterWallpaper`), a stand-in app with
/// no name, Pixfin's own icon and its real widget, the jiggle, the badges and the glass, and the
/// menu's words and glyphs, in iOS's own wording for each language.
struct DuoHomeScreenMockup: View {

    /// Which moment of adding a widget the picture shows: the iPhone's five.
    enum Moment: CaseIterable, Hashable, Sendable {
        /// A finger touching and holding an empty spot, the apps jiggling: step 1.
        case holding
        /// The paintbrush's menu open, a finger on Add Widget: step 2.
        case editMenu
        /// The sheet Add Widget opens, "Pixfin" searched for, a finger on the result: step 3.
        case widgetSearch
        /// Pixfin's own sheet, its widget between the other sizes, a finger on Add Widget: step 4.
        case widgetSizes
        /// The widget on the Home Screen, still in jiggle mode, a finger on the checkmark that
        /// ends it: step 5.
        case widgetAdded

        /// Whether the apps are in sight enough for their jiggle to show: behind a sheet they are
        /// dimmed and all but covered.
        var showsJiggle: Bool {
            switch self {
            case .holding, .editMenu, .widgetAdded: true
            case .widgetSearch, .widgetSizes:       false
            }
        }
    }

    let posture: DuoPosture
    let moment: Moment

    /// Whether the apps jiggle.
    let jiggles: Bool

    /// What Pixfin's widget draws right now, for the moments that show it. `nil` until the how-to
    /// has read it, when a plain card stands where the widget goes.
    var widget: TankWidgetEntry? = nil

    /// Whether the Home Screen is out of jiggle mode, with the widget already placed: no badges,
    /// no buttons, no finger, and the status cluster back. For `.widgetAdded` only: the paywall's
    /// showcase.
    var atRest = false

    private var layout: Metrics.Layout {
        Metrics.layout(posture)
    }

    private var showsRestingApps: Bool {
        moment == .widgetAdded && atRest
    }

    var body: some View {
        let animates = jiggles && moment.showsJiggle && !atRest
        ZStack(alignment: .topLeading) {
            scenery

            if showsRestingApps {
                restingApps
            }

            TimelineView(.animation(paused: !animates)) { context in
                icons(turnedAt: animates ? context.date.timeIntervalSinceReferenceDate : nil)
            }

            switch moment {
            case .widgetAdded where atRest:
                DuoStatusBarMockup(posture: posture)
            case .holding, .widgetAdded:
                circleButton(symbol: "checkmark")
                    .position(layout.checkmarkCentre)
                circleButton(symbol: "paintbrush.fill")
                    .position(layout.paintbrushCentre)
            case .editMenu:
                // The menu grows out of the paintbrush, so the button is gone while it is open.
                circleButton(symbol: "checkmark")
                    .position(layout.checkmarkCentre)
                editMenu
            case .widgetSearch:
                // A sheet dims what it covers, and hides jiggle mode's buttons with it.
                Color.black.opacity(HomeScreenMockup.Metrics.sheetDimming)
                widgetSearchSheet
            case .widgetSizes:
                Color.black.opacity(HomeScreenMockup.Metrics.sheetDimming)
                widgetSizesSheet
            }

            if !atRest {
                TouchMark()
                    .position(Metrics.touchPoint(moment, posture))
            }
        }
        .frame(width: layout.screen.width, height: layout.screen.height)
    }

    // MARK: - The Home Screen

    /// Everything that stands still: the wallpaper, the folded Duo's dock, and the added widget's
    /// name.
    private var scenery: some View {
        ZStack(alignment: .topLeading) {
            StillWaterWallpaper()

            if !showsRestingApps, let dock = layout.jiggleDock {
                MockGlass(shape: RoundedRectangle(cornerRadius: Metrics.dockCornerRadius, style: .continuous))
                    .frame(width: dock.width, height: dock.height)
                    .position(x: dock.midX, y: dock.midY)
            }

            if moment == .widgetAdded && !atRest {
                // A widget carries its app's name under it, as an app does. Not in the paywall's
                // resting picture, where the name only clutters the widget it is showing off.
                Text(verbatim: "Pixfin")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .shadow(color: .black.opacity(0.3), radius: 1.5, y: 0.5)
                    .position(
                        x: layout.placedWidgetFrame.midX,
                        y: layout.placedWidgetFrame.maxY + Metrics.placedWidgetLabelDrop
                    )
            }
        }
    }

    /// The Duo's apps at rest, using the same stand-in icons and labels as the iPhone.
    /// The widget takes the first two rows; the apps keep the reference Home Screen's spacing.
    private var restingApps: some View {
        let metrics = Metrics.Resting.layout(posture)
        return ZStack(alignment: .topLeading) {
            MockGlass(shape: RoundedRectangle(cornerRadius: metrics.dockCornerRadius, style: .continuous))
                .frame(width: metrics.dock.width, height: metrics.dock.height)
                .position(x: metrics.dock.midX, y: metrics.dock.midY)

            ForEach(Array(Metrics.Resting.grid.enumerated()), id: \.offset) { _, placed in
                HomeScreenIcon(icon: placed.icon, badged: false)
                    .scaleEffect(Metrics.Resting.iconSize / HomeScreenMockup.Metrics.iconSize)
                    .position(metrics.iconCentre(placed))

                restingAppLabel(for: placed)
                    .position(metrics.labelCentre(placed))
            }

            ForEach(Array(Metrics.Resting.dockIcons.enumerated()), id: \.offset) { index, icon in
                HomeScreenIcon(icon: icon, badged: false)
                    .scaleEffect(metrics.dockIconSize / HomeScreenMockup.Metrics.iconSize)
                    .position(metrics.dockIconCentre(index))
            }
        }
    }

    @ViewBuilder
    private func restingAppLabel(for placed: HomeScreenMockup.Metrics.PlacedIcon) -> some View {
        switch placed.icon {
        case .pixfin, .watch:
            Group {
                if case .pixfin = placed.icon {
                    Text(verbatim: "Pixfin")
                } else {
                    Text("WidgetGuide.Picture.Watch.AppName", bundle: .module)
                }
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .shadow(color: .black.opacity(0.3), radius: 1.5, y: 0.5)
        case .tile:
            Capsule()
                .fill(.white.opacity(0.7))
                .frame(width: placed.labelWidth, height: 6)
        }
    }

    /// The folded Duo's one app in its dock, turned by its jiggle at `time`, or still when there is
    /// no time, and Pixfin's widget once it has been added.
    private func icons(turnedAt time: TimeInterval?) -> some View {
        ZStack(alignment: .topLeading) {
            if !showsRestingApps, let centre = layout.dockIconCentre {
                // The iPhone's icon, drawn at the Duo's smaller size with its badge.
                HomeScreenIcon(icon: Metrics.dockIcon, badged: !atRest)
                    .scaleEffect(Metrics.iconSize / HomeScreenMockup.Metrics.iconSize)
                    .rotationEffect(jiggle(0, at: time))
                    .position(centre)
            }
            if moment == .widgetAdded {
                placedWidget
                    .rotationEffect(jiggle(1, at: time, scale: Metrics.iconSize / layout.placedWidgetFrame.width))
                    .position(x: layout.placedWidgetFrame.midX, y: layout.placedWidgetFrame.midY)
            }
        }
    }

    /// Pixfin's medium widget where it lands at the top of the Home Screen: the real widget, the
    /// minus badge over its top-left corner and the handle round its bottom-right one.
    private var placedWidget: some View {
        let radius = layout.widgetCornerRadius
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return widgetContent(.systemMedium)
            .frame(width: layout.placedWidgetFrame.width, height: layout.placedWidgetFrame.height)
            .clipShape(shape)
            .overlay { shape.strokeBorder(.white.opacity(0.22), lineWidth: 1) }
            .overlay {
                if !atRest {
                    ResizeHandle(cornerRadius: radius)
                }
            }
            .overlay(alignment: .topLeading) {
                if !atRest {
                    MinusBadge()
                        .offset(
                            x: layout.placedWidgetBadgeCentre.x - HomeScreenMockup.Metrics.badgeDiameter / 2,
                            y: layout.placedWidgetBadgeCentre.y - HomeScreenMockup.Metrics.badgeDiameter / 2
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

    /// One of jiggle mode's two buttons in the top-right corner: the checkmark that ends it, and
    /// the paintbrush under it, whose menu holds Add Widget. Glass circles, with the iPhone's
    /// symbols.
    private func circleButton(symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: Metrics.buttonGlyphSize, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: Metrics.buttonDiameter, height: Metrics.buttonDiameter)
            .background { MockGlass(shape: Circle()) }
    }

    /// How far icon `index` is turned at `time`: the iPhone's jiggle (`HomeScreenMockup`), with
    /// `scale` narrowing it for something wider than an icon.
    private func jiggle(_ index: Int, at time: TimeInterval?, scale: Double = 1) -> Angle {
        guard let time else { return .zero }
        let phase = Double(index) * 2.1 + (index.isMultiple(of: 2) ? 0 : .pi)
        let metrics = HomeScreenMockup.Metrics.self
        return .degrees(metrics.jiggleDegrees * scale * sin(2 * .pi * metrics.jiggleFrequency * time + phase))
    }

    // MARK: - The paintbrush's menu

    /// The menu the paintbrush opens: Add Widget, Customize, Edit Wallpaper and Edit Pages, on glass
    /// that shows the Home Screen under it, blurred, as the iPhone's does.
    ///
    /// **Its trailing edge stays put** under the buttons, so a longer language's menu grows to the
    /// left, into the screen, rather than past its edge. Its rows are the iPhone's.
    private var editMenu: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.menuCornerRadius, style: .continuous)
        let phone = HomeScreenMockup.Metrics.self
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(EditMenuItem.allCases, id: \.self) { item in
                menuRow(item)
            }
        }
        .padding(.vertical, phone.menuVerticalPadding)
        .padding(.trailing, phone.menuTrailingPadding)
        .frame(minWidth: Metrics.menuMinWidth, alignment: .leading)
        .background { Color.white.opacity(0.12) }
        .background(alignment: .topTrailing) {
            ZStack(alignment: .topLeading) {
                scenery
                icons(turnedAt: nil)
            }
            .frame(width: layout.screen.width, height: layout.screen.height)
            // The screen's top-right corner on the menu's, then moved so the screen lines up with
            // what is behind the menu.
            .offset(x: layout.screen.width - layout.menuTrailing, y: -layout.menuTop)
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
        .frame(width: layout.menuTrailing, alignment: .topTrailing)
        .offset(y: layout.menuTop)
    }

    /// One of the menu's items: its glyph centred in the leading column, then its name.
    private func menuRow(_ item: EditMenuItem) -> some View {
        let phone = HomeScreenMockup.Metrics.self
        return HStack(spacing: 0) {
            EditMenuGlyph(item: item, device: posture == .folded ? .iPhoneDuoFolded : .iPhoneDuoOpen)
                .font(.system(size: 17))
                .frame(width: phone.menuGlyphColumnWidth)
                .padding(.leading, phone.menuGlyphColumnLeading)
            Text(item.titleKey, bundle: .module)
                .font(.system(size: 17))
                .lineLimit(1)
                .fixedSize()
                .padding(.leading, phone.menuTitleGap)
        }
        .foregroundStyle(.white)
        .frame(height: phone.menuRowHeight)
    }

    // MARK: - Sheets

    /// A sheet from `top` to below the foot of the screen, in the system's own sheet colour, from
    /// `x` and `width` across. One pushed back behind another is dimmed, as the system dims it.
    private func sheet(top: CGFloat, x: CGFloat, width: CGFloat, pushedBack: Bool = false) -> some View {
        let radius = HomeScreenMockup.Metrics.sheetCornerRadius
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return shape
            .fill(Color(uiColor: .secondarySystemBackground))
            .overlay { shape.fill(.black.opacity(pushedBack ? 0.1 : 0)) }
            .frame(width: width, height: layout.screen.height - top + radius)
            .offset(x: x, y: top)
    }

    /// A sheet's grabber, centred on `centre`.
    private func grabber(_ centre: CGPoint) -> some View {
        let phone = HomeScreenMockup.Metrics.self
        return Capsule()
            .fill(Color(uiColor: .systemGray3))
            .frame(width: phone.grabber.width, height: phone.grabber.height)
            .position(centre)
    }

    /// Pixfin's icon at `size`, rounded as the Home Screen rounds it.
    private func pixfinIcon(size: CGFloat) -> some View {
        let phone = HomeScreenMockup.Metrics.self
        return Image.pixfinAppIcon
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * phone.iconCornerRadius / phone.iconSize, style: .continuous))
    }

    // MARK: - The widget search

    /// The sheet Add Widget opens, with "Pixfin" typed into its search field and Pixfin the one
    /// result, as the iPhone's draws it: the grabber, the field and its clear button, the close
    /// button beside it, and the result's row with a hairline under it.
    ///
    /// **No words to translate**: the field holds the app's name, and the result is the app. The
    /// keyboard the search raises sits below where the step's picture is cut off, so it is not
    /// drawn.
    private var widgetSearchSheet: some View {
        let field = layout.searchField
        let phone = HomeScreenMockup.Metrics.self
        return ZStack(alignment: .topLeading) {
            sheet(top: layout.listSheetTop, x: layout.sheetX, width: layout.sheetWidth)
            grabber(CGPoint(x: layout.sheetMidX, y: layout.listGrabberY))

            Capsule()
                .fill(Color(uiColor: .tertiarySystemBackground))
                .overlay { Capsule().strokeBorder(Color(uiColor: .separator), lineWidth: 0.5) }
                .shadow(color: .black.opacity(0.06), radius: 4, y: 1)
                .frame(width: field.width, height: field.height)
                .position(x: field.midX, y: field.midY)

            Image(systemName: "magnifyingglass")
                .font(.system(size: 19))
                .foregroundStyle(.secondary)
                .position(x: field.minX + Metrics.searchGlyphInset, y: field.midY)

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
            .frame(width: phone.searchTextWidth, alignment: .leading)
            .position(x: field.minX + Metrics.searchTextInset + phone.searchTextWidth / 2, y: field.midY)

            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(.primary)
                .position(x: field.maxX - Metrics.searchClearInset, y: field.midY)

            Circle()
                .fill(Color(uiColor: .tertiarySystemBackground))
                .overlay { Circle().strokeBorder(Color(uiColor: .separator), lineWidth: 0.5) }
                .shadow(color: .black.opacity(0.06), radius: 4, y: 1)
                .overlay {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                }
                .frame(width: field.height, height: field.height)
                .position(x: layout.searchCloseCentreX, y: field.midY)

            pixfinIcon(size: Metrics.resultIconSize)
                .position(layout.resultIconCentre)

            Text(verbatim: "Pixfin")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)
                .fixedSize()
                .frame(width: phone.searchTextWidth, alignment: .leading)
                .position(x: layout.resultNameLeading + phone.searchTextWidth / 2, y: layout.resultIconCentre.y)

            Rectangle()
                .fill(Color(uiColor: .separator))
                .frame(width: layout.separatorTrailing - layout.resultNameLeading, height: 1.0 / 3.0)
                .position(
                    x: (layout.separatorTrailing + layout.resultNameLeading) / 2,
                    y: layout.resultIconCentre.y + Metrics.rowPitch / 2
                )
        }
    }

    // MARK: - Pixfin's widget sheet

    /// Pixfin's own sheet in the widget gallery, over the gallery's sheet, which it pushes back: the
    /// app at the top, the widget's name and description, the widget between the other sizes, the
    /// page dots and Add Widget.
    ///
    /// **The widget and its words are the real ones**, as on the iPhone's sheet: the entry the
    /// widget would draw now, and the name and description the widget declares to the gallery.
    private var widgetSizesSheet: some View {
        let phone = HomeScreenMockup.Metrics.self
        let centreX = layout.sizesContentCentreX
        return ZStack(alignment: .topLeading) {
            // The gallery's sheet, pushed back behind Pixfin's.
            sheet(
                top: layout.pushedBackSheetTop,
                x: layout.sheetMidX - layout.pushedBackSheetWidth / 2,
                width: layout.pushedBackSheetWidth,
                pushedBack: true
            )
            sheet(top: layout.widgetSheetTop, x: layout.sheetX, width: layout.sheetWidth)
            grabber(CGPoint(x: layout.sheetMidX, y: layout.widgetSheetGrabberY))

            pixfinIcon(size: phone.widgetSheetIconSize)
                .position(layout.widgetSheetIconCentre)
            Text(verbatim: "Pixfin")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
                .fixedSize()
                .frame(width: phone.searchTextWidth, alignment: .leading)
                .position(
                    x: layout.widgetSheetNameLeading + phone.searchTextWidth / 2,
                    y: layout.widgetSheetIconCentre.y
                )
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.primary)
                .position(layout.widgetSheetCloseCentre)

            TankWidget.displayName
                .font(.system(size: 27, weight: .bold))
                .foregroundStyle(.primary)
                .fixedSize()
                .position(x: centreX, y: layout.widgetTitleCentreY)
            // From its first line down, so a longer language grows down the sheet.
            Color.clear
                .frame(width: layout.widgetDescriptionWidth, height: 0)
                .overlay(alignment: .top) {
                    TankWidget.galleryDescription
                        .font(.system(size: 17))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(width: layout.widgetDescriptionWidth)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .position(x: centreX, y: layout.widgetDescriptionTop)

            widgetPreview(.systemSmall, canvas: layout.smallWidget, scale: layout.smallWidgetScale)
                .position(layout.smallWidgetCentre)
            widgetPreview(.systemLarge, canvas: layout.largeWidget, scale: layout.largeWidgetScale)
                .position(layout.largeWidgetCentre)
            widgetPreview(.systemMedium, canvas: layout.placedWidgetFrame.size, scale: layout.mediumWidgetScale)
                .position(x: centreX, y: layout.mediumWidgetCentreY)

            // Three sizes, the medium one showing.
            HStack(spacing: phone.sizeDotPitch - phone.sizeDotDiameter) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(index == 1 ? Color.primary : Color(uiColor: .systemGray3))
                        .frame(width: phone.sizeDotDiameter, height: phone.sizeDotDiameter)
                }
            }
            .position(x: centreX, y: layout.sizeDotsCentreY)

            HStack(spacing: 6.7) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 18))
                Text(EditMenuItem.addWidget.titleKey, bundle: .module)
                    .font(.system(size: 18))
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(.white)
            .frame(width: layout.addWidgetButton.width, height: layout.addWidgetButton.height)
            .background { Capsule().fill(Color.blue.opacity(0.82)) }
            .position(x: layout.addWidgetButton.midX, y: layout.addWidgetButton.midY)
        }
    }

    /// Pixfin's widget in `family`, laid out on the canvas the family has on this screen and shown
    /// at `scale` of it, as the gallery previews it. A plain card stands in until the entry has
    /// been read.
    private func widgetPreview(_ family: WidgetFamily, canvas: CGSize, scale: CGFloat) -> some View {
        widgetContent(family)
            .frame(width: canvas.width, height: canvas.height)
            .clipShape(RoundedRectangle(cornerRadius: layout.widgetCornerRadius, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
            .scaleEffect(scale)
    }

    // MARK: - Metrics

    /// Where everything sits on each of the Duo's screens, measured off the screenshots.
    enum Metrics {

        /// Jiggle mode's buttons: 48 pt glass circles 64 pt apart, the checkmark on top.
        static let buttonDiameter: CGFloat = 48
        static let buttonGlyphSize: CGFloat = 20

        /// The folded Duo's apps: 48 pt icons, two thirds of an iPhone's, their badges with them.
        static let iconSize: CGFloat = 48

        /// The folded Duo's dock, a glass column with the corners of a rounded square.
        static let dockCornerRadius: CGFloat = 20

        /// The app in the folded Duo's dock: a stand-in, as the iPhone's are.
        static let dockIcon = HomeScreenMockup.Icon.tile(symbol: "safari.fill", tint: .blue)

        /// The resting Home Screens: 60 pt apps on four columns below the widget. Open, the dock
        /// sits at the bottom; folded, it holds two 48 pt icons down the right side.
        enum Resting {
            static let iconSize: CGFloat = 60
            static let labelDrop: CGFloat = 18

            static let grid: [HomeScreenMockup.Metrics.PlacedIcon] = [
                .init(icon: .tile(symbol: "figure.run", tint: .green), column: 0, row: 0, labelWidth: 44),
                .init(icon: .watch, column: 1, row: 0),
                .init(icon: .tile(symbol: "checklist", tint: .red), column: 2, row: 0, labelWidth: 54),
                .init(icon: .tile(symbol: "folder.fill", tint: .blue), column: 3, row: 0, labelWidth: 30),
                .init(icon: .tile(symbol: "photo.fill", tint: .orange), column: 0, row: 1, labelWidth: 44),
                .init(icon: .tile(symbol: "square.grid.2x2.fill", tint: .purple), column: 1, row: 1, labelWidth: 42),
                .init(icon: .tile(symbol: "person.crop.circle.fill", tint: .gray), column: 2, row: 1, labelWidth: 48),
                .init(icon: .pixfin, column: 3, row: 1),
            ]

            static let dockIcons: [HomeScreenMockup.Icon] = [
                .tile(symbol: "safari.fill", tint: .blue),
                .tile(symbol: "message.fill", tint: .green),
            ]

            static func layout(_ posture: DuoPosture) -> Layout {
                switch posture {
                case .folded: folded
                case .open:   open
                }
            }

            struct Layout {
                let firstIconCentre: CGPoint
                let columnPitch: CGFloat
                let rowPitch: CGFloat
                let dock: CGRect
                let dockCornerRadius: CGFloat
                let dockIconSize: CGFloat
                let dockIconSpacing: CGSize

                func iconCentre(_ placed: HomeScreenMockup.Metrics.PlacedIcon) -> CGPoint {
                    CGPoint(
                        x: firstIconCentre.x + CGFloat(placed.column) * columnPitch,
                        y: firstIconCentre.y + CGFloat(placed.row) * rowPitch
                    )
                }

                func labelCentre(_ placed: HomeScreenMockup.Metrics.PlacedIcon) -> CGPoint {
                    let icon = iconCentre(placed)
                    return CGPoint(x: icon.x, y: icon.y + Resting.iconSize / 2 + Resting.labelDrop)
                }

                func dockIconCentre(_ index: Int) -> CGPoint {
                    let offset = CGFloat(index) - CGFloat(Resting.dockIcons.count - 1) / 2
                    return CGPoint(
                        x: dock.midX + offset * dockIconSpacing.width,
                        y: dock.midY + offset * dockIconSpacing.height
                    )
                }
            }

            static let folded = Layout(
                firstIconCentre: CGPoint(x: 57, y: 280.5),
                columnPitch: 88,
                rowPitch: 98.5,
                dock: CGRect(x: 383, y: 317, width: 72, height: 134),
                dockCornerRadius: 26,
                dockIconSize: 48,
                dockIconSpacing: CGSize(width: 0, height: 64)
            )

            static let open = Layout(
                firstIconCentre: CGPoint(x: 175.5, y: 349),
                columnPitch: 106,
                rowPitch: 118.5,
                dock: CGRect(x: 212, y: 853.5, width: 245, height: 91.5),
                dockCornerRadius: 32,
                dockIconSize: iconSize,
                dockIconSpacing: CGSize(width: 76, height: 0)
            )
        }

        /// The paintbrush's menu: the iPhone's rows, 250 pt across in English, with 28 pt corners.
        static let menuMinWidth: CGFloat = 250
        static let menuCornerRadius: CGFloat = 28

        /// The search field's glyph, text and clear button, from its ends: the iPhone's.
        static let searchGlyphInset: CGFloat = 32.7
        static let searchTextInset: CGFloat = 53.7
        static let searchClearInset: CGFloat = 27.8

        /// The list's rows: 48 pt icons 72 pt apart.
        static let resultIconSize: CGFloat = 48
        static let rowPitch: CGFloat = 72

        /// How far below the added widget its name's middle is.
        static let placedWidgetLabelDrop: CGFloat = 13.5

        /// The stretch of the Duo's height each picture keeps, as shares of it from the top: the
        /// part of the screen the step is about, and the same share on every step of a posture, so
        /// its cards are all one height.
        ///
        /// **Folded, 70% of it**: the top for the buttons, the menu, the search and the added
        /// widget, with the finger holding the wallpaper above the dock's foot, and the foot for
        /// Pixfin's sheet, from just above its widget to Add Widget. **Open, 58%**, the same way:
        /// the open screen is a third as tall again as the folded one for a picture no wider, so
        /// it keeps less of it; the foot's window starts just high enough for the widget to clear
        /// the fade at its top.
        static func visibleRange(_ moment: Moment, _ posture: DuoPosture) -> ClosedRange<CGFloat> {
            switch (moment, posture) {
            case (.widgetSizes, .folded): 0.3...1
            case (_, .folded):            0...0.7
            case (.widgetSizes, .open):   0.42...1
            case (_, .open):              0...0.58
            }
        }

        /// Where the finger is. On the checkmark it is a little left of the button's middle, since
        /// the button sits so near the screen's edge that a hand on its middle would reach past it.
        /// On Add Widget's row it is where the glyph is on the narrowest menu, so a longer
        /// language's wider menu has its words under the finger instead.
        static func touchPoint(_ moment: Moment, _ posture: DuoPosture) -> CGPoint {
            let numbers = Self.layout(posture)
            let phone = HomeScreenMockup.Metrics.self
            switch moment {
            case .holding:
                return numbers.holdPoint
            case .editMenu:
                return CGPoint(
                    x: numbers.menuTrailing - menuMinWidth + phone.menuGlyphColumnLeading + phone.menuGlyphColumnWidth / 2,
                    y: numbers.menuTop + phone.menuVerticalPadding + phone.menuRowHeight / 2
                )
            case .widgetSearch:
                return CGPoint(x: numbers.resultNameLeading + 20, y: numbers.resultIconCentre.y)
            case .widgetSizes:
                return CGPoint(x: numbers.addWidgetButton.midX + 60, y: numbers.addWidgetButton.midY)
            case .widgetAdded:
                return CGPoint(x: numbers.checkmarkCentre.x - 9, y: numbers.checkmarkCentre.y)
            }
        }

        /// One screen's numbers.
        struct Layout {
            let screen: CGSize

            let checkmarkCentre: CGPoint
            let paintbrushCentre: CGPoint

            /// The dock in jiggle mode and its app, folded; open, there is neither.
            let jiggleDock: CGRect?
            let dockIconCentre: CGPoint?

            let holdPoint: CGPoint

            /// The menu's trailing edge and its top.
            let menuTrailing: CGFloat
            let menuTop: CGFloat

            /// The sheets' sides, the list's top and its grabber's middle.
            let sheetX: CGFloat
            let sheetWidth: CGFloat
            let listSheetTop: CGFloat
            let listGrabberY: CGFloat

            /// The search field once something is typed, and the close button beside it.
            let searchField: CGRect
            let searchCloseCentreX: CGFloat

            /// The result's row, and where the hairlines under the rows end.
            let resultIconCentre: CGPoint
            let resultNameLeading: CGFloat
            let separatorTrailing: CGFloat

            /// Pixfin's sheet, over the list's pushed back behind it.
            let pushedBackSheetTop: CGFloat
            let pushedBackSheetWidth: CGFloat
            let widgetSheetTop: CGFloat
            let widgetSheetGrabberY: CGFloat
            let widgetSheetIconCentre: CGPoint
            let widgetSheetNameLeading: CGFloat
            let widgetSheetCloseCentre: CGPoint

            /// Where the sheet's content is centred across, its title and description.
            let sizesContentCentreX: CGFloat
            let widgetTitleCentreY: CGFloat
            let widgetDescriptionTop: CGFloat
            let widgetDescriptionWidth: CGFloat

            /// The sizes: the medium one at the gallery's scale, the small and large ones either
            /// side with only an edge on the screen.
            let mediumWidgetScale: CGFloat
            let mediumWidgetCentreY: CGFloat
            let smallWidget: CGSize
            let smallWidgetScale: CGFloat
            let smallWidgetCentre: CGPoint
            let largeWidget: CGSize
            let largeWidgetScale: CGFloat
            let largeWidgetCentre: CGPoint

            let sizeDotsCentreY: CGFloat
            let addWidgetButton: CGRect

            /// The medium widget once added, which is also its canvas, and its badge's middle from
            /// its corner.
            let placedWidgetFrame: CGRect
            let placedWidgetBadgeCentre: CGPoint

            var sheetMidX: CGFloat { sheetX + sheetWidth / 2 }

            /// The iPhone's widget corner, for a widget this tall.
            var widgetCornerRadius: CGFloat {
                HomeScreenMockup.Metrics.widgetCornerRadius * placedWidgetFrame.height / HomeScreenMockup.Metrics.mediumWidget.height
            }
        }

        /// **Folded**, on the 466 x 678 pt outer screen: the buttons under the camera, at its
        /// middle 418 pt in; the dock a 72 pt column 383 pt in, stretched in jiggle mode from
        /// 285 pt down to 484, its app 48 pt across; the menu's trailing edge 442 pt in, its top
        /// 175 pt down. The sheets run 8 pt in from each side; the list's from 90 pt down, its
        /// search field 44 pt tall from 126 pt and its rows 72 pt apart from 224, their names 130 pt
        /// in. Pixfin's sheet starts 100 pt down over the list's, pushed back to 430 pt across, its
        /// content centred 195 pt in, left of the column the camera's in: the medium widget, a
        /// 334 x 157 pt canvas, shown at 88.6%, the small one at 93% to its left and the large one
        /// at 58.5% to its right. Once added, the widget sits 22 pt in and 54.5 pt down.
        ///
        /// **Open**, on the 669 x 951 pt inner screen: the buttons 621 pt in, where the status
        /// cluster was, and no apps; the menu's trailing edge 649 pt in, its top 88 pt down. The
        /// sheets run 461 pt across, centred; the list's from 120 pt down, its rows from 257, their
        /// names 198 pt in. Pixfin's sheet starts 140 pt down, the medium widget a 401 x 188 pt
        /// canvas shown at 93.5%, its neighbours at 93%. Once added, it sits centred 77 pt down.
        static func layout(_ posture: DuoPosture) -> Layout {
            switch posture {
            case .folded: folded
            case .open:   open
            }
        }

        static let folded = Layout(
            screen: DuoMockupGeometry.screen(.folded),
            checkmarkCentre: CGPoint(x: 418.5, y: 106),
            paintbrushCentre: CGPoint(x: 418.5, y: 170),
            jiggleDock: CGRect(x: 383, y: 285, width: 72, height: 199),
            dockIconCentre: CGPoint(x: 419, y: 384),
            holdPoint: CGPoint(x: 190, y: 300),
            menuTrailing: 442,
            menuTop: 175,
            sheetX: 8,
            sheetWidth: 450,
            listSheetTop: 90,
            listGrabberY: 108,
            searchField: CGRect(x: 65, y: 126, width: 279, height: 44),
            searchCloseCentreX: 378,
            resultIconCentre: CGPoint(x: 89, y: 224),
            resultNameLeading: 130,
            separatorTrailing: 382,
            pushedBackSheetTop: 90,
            pushedBackSheetWidth: 430,
            widgetSheetTop: 100,
            widgetSheetGrabberY: 118,
            widgetSheetIconCentre: CGPoint(x: 44, y: 136),
            widgetSheetNameLeading: 67,
            widgetSheetCloseCentre: CGPoint(x: 426, y: 132),
            sizesContentCentreX: 195,
            widgetTitleCentreY: 210,
            widgetDescriptionTop: 231,
            widgetDescriptionWidth: 330,
            mediumWidgetScale: 0.886,
            mediumWidgetCentreY: 404,
            smallWidget: CGSize(width: 157, height: 157),
            smallWidgetScale: 0.93,
            smallWidgetCentre: CGPoint(x: 23 - 157 * 0.93 / 2, y: 403),
            largeWidget: CGSize(width: 334, height: 349),
            largeWidgetScale: 0.585,
            largeWidgetCentre: CGPoint(x: 370 + 334 * 0.585 / 2, y: 404),
            sizeDotsCentreY: 552,
            addWidgetButton: CGRect(x: 32, y: 569, width: 326, height: 51),
            placedWidgetFrame: CGRect(x: 22, y: 54.5, width: 334, height: 157),
            placedWidgetBadgeCentre: CGPoint(x: 6, y: 5.5)
        )

        static let open = Layout(
            screen: DuoMockupGeometry.screen(.open),
            checkmarkCentre: CGPoint(x: 621, y: 52),
            paintbrushCentre: CGPoint(x: 621, y: 116),
            jiggleDock: nil,
            dockIconCentre: nil,
            holdPoint: CGPoint(x: 300, y: 360),
            menuTrailing: 649,
            menuTop: 88,
            sheetX: 104,
            sheetWidth: 461,
            listSheetTop: 120,
            listGrabberY: 133.5,
            searchField: CGRect(x: 133, y: 153, width: 347, height: 44),
            searchCloseCentreX: 514,
            resultIconCentre: CGPoint(x: 157, y: 257),
            resultNameLeading: 198,
            separatorTrailing: 565,
            pushedBackSheetTop: 120,
            pushedBackSheetWidth: 425,
            widgetSheetTop: 140,
            widgetSheetGrabberY: 153.5,
            widgetSheetIconCentre: CGPoint(x: 140, y: 176),
            widgetSheetNameLeading: 163,
            widgetSheetCloseCentre: CGPoint(x: 533, y: 171),
            sizesContentCentreX: 334.5,
            widgetTitleCentreY: 250,
            widgetDescriptionTop: 271,
            widgetDescriptionWidth: 420,
            mediumWidgetScale: 0.935,
            mediumWidgetCentreY: 551,
            smallWidget: CGSize(width: 188, height: 188),
            smallWidgetScale: 0.93,
            smallWidgetCentre: CGPoint(x: 117 - 188 * 0.93 / 2, y: 551),
            largeWidget: CGSize(width: 401, height: 419),
            largeWidgetScale: 0.93,
            largeWidgetCentre: CGPoint(x: 548 + 401 * 0.93 / 2, y: 541),
            sizeDotsCentreY: 825,
            addWidgetButton: CGRect(x: 127, y: 843, width: 415, height: 50),
            placedWidgetFrame: CGRect(x: 134, y: 77, width: 401, height: 188),
            placedWidgetBadgeCentre: CGPoint(x: 7, y: 6)
        )
    }
}
