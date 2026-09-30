import SharedUI
import SwiftUI

// MARK: - The device

/// How Pixfin lays out a tab on the screen of a device page one draws: which of the app's two
/// layouts it takes, where a tab's content starts and ends, and whose status bar is drawn over it.
///
/// **The one place a device joins page one** (`MockupDevice.conceptChrome`). Every screen in the
/// device reads its positions from here and switches on `layout`, never on the device, so a
/// device added to `MockupDevice` needs only its measurements here and the layout the app gives
/// it. The iPhone Duo is next: folded, it is a phone in the compact layout, and open, its screen
/// is wider than it is tall, which the regular layout's capped Progress column and adaptive
/// Gallery grid already size themselves to.
///
/// **Measured off the app, not assumed**: the phone's off a recording of a 6.7-inch iPhone, the
/// iPad's off screenshots of the Simulator's iPad Pro 13-inch (M5).
struct OnboardingConceptChrome: Equatable, Sendable {

    /// The app's two layouts, as iOS picks them by the width a tab has.
    enum Layout: Equatable, Sendable {
        /// A phone's: the tab bar floating over the foot of the screen, its tabs as icons over
        /// their names, and a tab scrolled far enough that its title has gone up into the
        /// navigation bar.
        case compact
        /// An iPad's: the tab bar a capsule of the tabs' names across the top, the tab's buttons
        /// at the right end of the same row, and a tab at its top, under its large title.
        case regular
    }

    /// Whose status bar is drawn over the screen.
    enum StatusBar: Equatable, Sendable {
        /// The time left of the Dynamic Island, and the signal, the Wi-Fi and the battery right of
        /// it (`StatusBarMockup`).
        case phone
        /// The time, the date and the app's name, and the Wi-Fi and the battery with its charge
        /// written in it (`PadStatusBarMockup`).
        case pad
    }

    let screen: CGSize
    let layout: Layout
    let statusBar: StatusBar
    /// How far down a tab's content starts: under the status bar, and on an iPad under the tab
    /// bar's row as well.
    let safeAreaTop: CGFloat
    /// How far up it ends: above the tab bar on a phone, and the home indicator on an iPad.
    let safeAreaBottom: CGFloat
    /// The margin every screen's content keeps from the screen's sides, the tank's included.
    let margin: CGFloat
    /// The home indicator along the foot of the screen, where the drawing shows one: an iPad's,
    /// under a tab that runs down to it. `nil` for the phone, whose drawing has always left it out.
    let homeIndicator: CGSize?

    /// A 6.7-inch iPhone, its tab bar floating over the foot of the screen.
    static let phone = OnboardingConceptChrome(
        screen: PhoneMockupGeometry.screen,
        layout: .compact,
        statusBar: .phone,
        safeAreaTop: 62,
        safeAreaBottom: BottomTabBar.height + BottomTabBar.bottomGap,
        margin: 20,
        homeIndicator: nil
    )

    /// A 13-inch iPad Pro, its tab bar across the top. A tab's content starts 86 pt down, under
    /// the tab bar's row, and ends 20 pt up, over the home indicator, as the tank's panel does;
    /// a tab that scrolls runs on under it.
    static let pad = OnboardingConceptChrome(
        screen: PadMockupGeometry.screen,
        layout: .regular,
        statusBar: .pad,
        safeAreaTop: 86,
        safeAreaBottom: 20,
        margin: 20,
        homeIndicator: CGSize(width: 322, height: 5)
    )

    // MARK: The compact layout

    /// The tab bar as iOS 26 floats it over a phone's screen: 62 pt tall, 22 pt in from the
    /// screen's sides and 21 pt up from its foot.
    enum BottomTabBar {
        static let margin: CGFloat = 22
        static let height: CGFloat = 62
        static let bottomGap: CGFloat = 21
    }

    /// The floating tab bar's size on this screen.
    var bottomTabBarSize: CGSize {
        CGSize(width: screen.width - 2 * BottomTabBar.margin, height: BottomTabBar.height)
    }

    /// Where the floating tab bar's middle is on this screen.
    var bottomTabBarCentre: CGPoint {
        CGPoint(x: screen.width / 2, y: screen.height - BottomTabBar.bottomGap - BottomTabBar.height / 2)
    }

    // MARK: The regular layout

    /// The row across the top of a tab in the regular layout: the tab bar, a 44 pt capsule whose
    /// middle is 54 pt down, and the tab's buttons at the row's right end
    /// (`OnboardingConceptToolbarButtons`), the last 10 pt in from the screen's edge.
    enum TopRow {
        static let centreY: CGFloat = 54
        static let tabBarHeight: CGFloat = 44
        static let buttonInset: CGFloat = 10
    }

    /// A tab's large title in the regular layout: the 51.5 pt band from the top of the tab's
    /// content to the foot of its navigation bar, the title's line 3.5 pt down it, which stands
    /// the title on a line 122.4 pt down the screen, as the app's does.
    enum LargeTitle {
        static let height: CGFloat = 51.5
        static let topPadding: CGFloat = 3.5
    }

    /// How far above the foot of the screen the home indicator's foot is.
    static let homeIndicatorBottomGap: CGFloat = 8.3
}

extension MockupDevice {

    /// How Pixfin lays out a tab on this device's screen, for page one's pictures of it.
    var conceptChrome: OnboardingConceptChrome {
        switch self {
        case .iPhone: .phone
        case .iPad:   .pad
        }
    }
}

// MARK: - The screen for a slide

/// The screen inside page one's device for `slide`: Pixfin's own tank, Progress tab and Gallery,
/// drawn from the example reader in `sample` in the layout the app takes on that device
/// (`chrome`), each under the app's tab bar with its own tab selected.
///
/// **Drawn rather than pictured.** Like the widget how-to's pictures of iOS, the screens are
/// views, so they follow the reader's language and appearance where a screenshot is one of each.
///
/// **The tank and the Gallery move as the app's do, the Progress tab is still.** The tank is the
/// app's front door and the thing the reader will open every day, so it moves as it will: its water
/// drifts and its betta swims (`OnboardingConceptTankScreen`). The Gallery's bubbles rise through
/// its water as they do in the app (`OnboardingConceptGalleryWater`). The Progress tab is still, as
/// it is between a reader's taps.
///
/// **Its glass is drawn, not real** (`OnboardingConceptGlass`), since real Liquid Glass does not
/// turn with the wheel. It falls back where the app's glass does, so under Reduce Transparency and
/// in a snapshot the pills, the morph button, the panel and the tab bar are the opaque surfaces the
/// app's own are.
struct OnboardingConceptDeviceScreen: View {

    let slide: OnboardingConceptSlide
    /// The example reader, dated from the moment the device is drawn.
    let sample: OnboardingConceptSample
    /// The page's Reduce Motion, which the tank's water and creature, and the Gallery's bubbles, take
    /// as the app's do.
    let reduceMotion: Bool
    let chrome: OnboardingConceptChrome

    var body: some View {
        switch slide {
        case .tank:
            OnboardingConceptTankScreen(sample: sample, reduceMotion: reduceMotion, chrome: chrome)
        case .plan:
            OnboardingConceptProgressScreen(sample: sample, chrome: chrome)
        case .collection:
            OnboardingConceptGalleryScreen(
                gallery: OnboardingConceptSample.gallery,
                now: sample.now,
                reduceMotion: reduceMotion,
                chrome: chrome
            )
        }
    }
}

// MARK: - The frame every screen shares

/// A tab of the app on the device's screen: its background under everything, its content inside
/// the safe areas, the tab bar with `tab` selected - floating over the foot of a phone's screen, or
/// across the top of an iPad's with the tab's buttons beside it - the status bar, and on an iPad
/// the home indicator.
///
/// **Nothing of a tab is drawn under a phone's tab bar.** The frame stops the content at the bar's
/// top edge, and a screen taller than that cuts itself above it, as the Progress tab and the
/// Gallery do. On an iPad a tab that scrolls runs on down to the foot of the screen, under the home
/// indicator, as the app's do.
struct OnboardingConceptScreenFrame<Background: View, Content: View>: View {

    let chrome: OnboardingConceptChrome
    let tab: OnboardingConceptTabBar.Tab
    /// How far the content keeps from the screen's sides: the device's margin, or none for a
    /// screen that sets its own.
    let margin: CGFloat
    /// The symbols of the tab's buttons, which the regular layout draws at the right end of the tab
    /// bar's row. The compact layout ignores them: there the buttons are in the tab's own
    /// navigation bar, which the screen draws (`OnboardingConceptNavigationBar`).
    let toolbarSymbols: [String]
    /// The day an iPad's status bar shows.
    let now: Date
    let background: Background
    let content: Content

    init(
        chrome: OnboardingConceptChrome,
        tab: OnboardingConceptTabBar.Tab,
        margin: CGFloat? = nil,
        toolbarSymbols: [String] = [],
        now: Date,
        @ViewBuilder background: () -> Background,
        @ViewBuilder content: () -> Content
    ) {
        self.chrome = chrome
        self.tab = tab
        self.margin = margin ?? chrome.margin
        self.toolbarSymbols = toolbarSymbols
        self.now = now
        self.background = background()
        self.content = content()
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            page
            tabBar
            statusBar
            if let indicator = chrome.homeIndicator {
                OnboardingConceptHomeIndicator()
                    .frame(width: indicator.width, height: indicator.height)
                    .position(
                        x: chrome.screen.width / 2,
                        y: chrome.screen.height - OnboardingConceptChrome.homeIndicatorBottomGap - indicator.height / 2
                    )
            }
        }
        .frame(width: chrome.screen.width, height: chrome.screen.height)
    }

    /// The background, and the content over it inside the safe areas.
    private var page: some View {
        let screen = chrome.screen
        return ZStack(alignment: .topLeading) {
            background
                .frame(width: screen.width, height: screen.height)
            content
                .padding(.horizontal, margin)
                .padding(.top, chrome.safeAreaTop)
                .padding(.bottom, chrome.safeAreaBottom)
                .frame(width: screen.width, height: screen.height, alignment: .top)
        }
        .frame(width: screen.width, height: screen.height)
    }

    /// The tab bar where the layout puts it, and in the regular layout the tab's buttons at the
    /// right end of its row.
    @ViewBuilder
    private var tabBar: some View {
        switch chrome.layout {
        case .compact:
            OnboardingConceptTabBar(selected: tab)
                .frame(width: chrome.bottomTabBarSize.width, height: chrome.bottomTabBarSize.height)
                .position(chrome.bottomTabBarCentre)
        case .regular:
            OnboardingConceptTopTabBar(selected: tab)
                .position(x: chrome.screen.width / 2, y: OnboardingConceptChrome.TopRow.centreY)
            if !toolbarSymbols.isEmpty {
                OnboardingConceptToolbarButtons(symbols: toolbarSymbols)
                    .position(x: toolbarCentreX, y: OnboardingConceptChrome.TopRow.centreY)
            }
        }
    }

    /// Where the middle of the tab's buttons is: the row of them ending `TopRow.buttonInset` in from
    /// the screen's right edge.
    private var toolbarCentreX: CGFloat {
        let width = OnboardingConceptToolbarButtons.width(count: toolbarSymbols.count)
        return chrome.screen.width - OnboardingConceptChrome.TopRow.buttonInset - width / 2
    }

    /// The status bar, in the colour the system gives it over an app: black in Light mode, white
    /// in Dark.
    @ViewBuilder
    private var statusBar: some View {
        switch chrome.statusBar {
        case .phone:
            StatusBarMockup(leading: .time, ink: .primary)
        case .pad:
            // The app's name as the iPad's status bar writes it, which is the brand's in every
            // language.
            PadStatusBarMockup(date: now, appName: Text(verbatim: "Pixfin"), ink: .primary)
        }
    }
}

// MARK: - Tab bars

/// The app's tab bar as iOS 26 floats it over the foot of a phone's screen: a glass capsule, the
/// four tabs with their icons filled as a tab bar draws them, and the tab on screen in the accent
/// colour on a pill of its own, the others in the label colour. The tabs are the app's own
/// (`AppView`), with its symbols, in its order.
struct OnboardingConceptTabBar: View {

    enum Tab: CaseIterable, Hashable {
        case tank, progress, gallery, settings

        /// The app's own symbol for the tab, which the bar fills as the system's does.
        var symbol: String {
            switch self {
            case .tank:     "fish"
            case .progress: "chart.bar"
            case .gallery:  "square.grid.2x2"
            case .settings: "gearshape"
            }
        }

        var labelKey: LocalizedStringKey {
            switch self {
            case .tank:     "Onboarding.Concept.Phone.Tab.Tank"
            case .progress: "Onboarding.Concept.Phone.Tab.Progress"
            case .gallery:  "Onboarding.Concept.Phone.Tab.Gallery"
            case .settings: "Onboarding.Concept.Phone.Tab.Settings"
            }
        }
    }

    /// The bar's insides, measured off the same recording as `OnboardingConceptChrome.phone`: the
    /// tabs share the bar 8 pt in from its ends, and the selected tab's pill sits 6 pt in from its
    /// top and foot and reaches 3.5 pt past its tab's share on each side, 4 pt from the bar's end.
    private enum Metrics {
        static let horizontalInset: CGFloat = 8
        static let verticalInset: CGFloat = 6
        static let selectionOverhang: CGFloat = 3.5
        /// A 23 pt symbol, which draws the grid 21 pt square and the gear 24, as the bar does.
        static let iconSize: CGFloat = 23
        static let iconHeight: CGFloat = 26
        static let labelSize: CGFloat = 10
    }

    let selected: Tab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { tab in
                item(tab)
            }
        }
        .padding(.horizontal, Metrics.horizontalInset)
        .padding(.vertical, Metrics.verticalInset)
        .onboardingConceptGlass(in: Capsule(), .regular)
    }

    private func item(_ tab: Tab) -> some View {
        VStack(spacing: 2) {
            Image(systemName: tab.symbol)
                .symbolVariant(.fill)
                .font(.system(size: Metrics.iconSize, weight: .medium))
                .frame(height: Metrics.iconHeight)
            Text(tab.labelKey, bundle: .module)
                .font(.system(size: Metrics.labelSize, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(
            tab == selected
                ? AnyShapeStyle(Color.accentColor)
                : AnyShapeStyle(HierarchicalShapeStyle.primary)
        )
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if tab == selected {
                selection
                    .padding(.horizontal, -Metrics.selectionOverhang)
            }
        }
    }

    /// The selected tab's pill: the bar's glass a shade deeper and bluer, which over the tank's
    /// water is the pill in the recording, and in Dark mode a shade lighter.
    private var selection: some View {
        Capsule()
            .fill(Color.accentColor.opacity(0.14))
            .overlay {
                Capsule()
                    .fill(Color.primary.opacity(0.06))
            }
    }
}

/// The app's tab bar as iPadOS floats it across the top of a tab: a glass capsule of the four tabs'
/// names, the tab on screen in the accent colour on a grey pill of its own, the others in the label
/// colour, in the app's order.
///
/// **Measured off screenshots of the app on the Simulator's iPad Pro 13-inch (M5)**: 17 pt medium
/// names, 16 pt either side of each inside its pill, and the pills 4 pt inside the 44 pt capsule.
/// The pill darkens what is under it, the capsule's glass or the water, by the same amount in
/// every channel, as a faint wash of the label colour does, which in Dark mode lightens it instead.
struct OnboardingConceptTopTabBar: View {

    let selected: OnboardingConceptTabBar.Tab

    private enum Metrics {
        static let labelSize: CGFloat = 17
        static let itemPadding: CGFloat = 16
        static let inset: CGFloat = 4
        static var itemHeight: CGFloat { OnboardingConceptChrome.TopRow.tabBarHeight - 2 * inset }
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(OnboardingConceptTabBar.Tab.allCases, id: \.self) { tab in
                item(tab)
            }
        }
        .padding(Metrics.inset)
        .onboardingConceptGlass(in: Capsule(), .regular)
        .fixedSize()
    }

    private func item(_ tab: OnboardingConceptTabBar.Tab) -> some View {
        Text(tab.labelKey, bundle: .module)
            .font(.system(size: Metrics.labelSize, weight: .medium))
            .lineLimit(1)
            .foregroundStyle(
                tab == selected
                    ? AnyShapeStyle(Color.accentColor)
                    : AnyShapeStyle(HierarchicalShapeStyle.primary)
            )
            .padding(.horizontal, Metrics.itemPadding)
            .frame(height: Metrics.itemHeight)
            .background {
                if tab == selected {
                    Capsule()
                        .fill(Color.primary.opacity(0.09))
                }
            }
    }
}

// MARK: - Navigation bars

/// The navigation bar of a tab whose content has scrolled under it, in the compact layout: the
/// title in the middle, the tab's buttons in glass at the trailing end, and a hairline under the
/// bar. Measured off recordings of the app's Progress tab and Gallery: the bar is 54 pt tall under
/// the status bar, its items centred in its top 44 pt, and each button 44 pt across, the last 20 pt
/// in from the screen's edge and the Gallery's two 12 pt apart.
struct OnboardingConceptNavigationBar: View {

    let title: Text
    /// The buttons' symbols, leading to trailing: the Progress tab's share button, or the
    /// Gallery's encyclopedia and share buttons.
    var symbols: [String] = ["square.and.arrow.up"]

    private enum Metrics {
        static let height: CGFloat = 54
        static let itemsHeight: CGFloat = 44
        static let buttonInset: CGFloat = 20
        static let hairline: CGFloat = 0.5
    }

    /// The bar's height under the status bar. `nonisolated` because a view's statics are on the main
    /// actor and the Gallery's layout metrics, which read this one, are not.
    nonisolated static var height: CGFloat { Metrics.height }

    var body: some View {
        ZStack {
            title
                .font(.headline)
                .lineLimit(1)
                // Clear of the buttons on either side, as a bar keeps its title centred.
                .padding(.horizontal, titleClearance)
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                OnboardingConceptToolbarButtons(symbols: symbols)
            }
            .padding(.trailing, Metrics.buttonInset)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Metrics.itemsHeight)
        .frame(height: Metrics.height, alignment: .top)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color(.separator))
                .frame(height: Metrics.hairline)
        }
    }

    /// How far in from each side the title keeps: past the buttons at the trailing end, and as far
    /// at the leading end, which keeps it in the middle of the screen.
    private var titleClearance: CGFloat {
        Metrics.buttonInset + OnboardingConceptToolbarButtons.width(count: symbols.count) + 8
    }
}

/// A tab's buttons as the app's navigation bar draws them: a glass circle each, 44 pt across and
/// 12 pt apart, the symbol in the label colour. Adjacent bar buttons share one glass background
/// unless the app splits them, and the Gallery's two are split, so every button is a circle of its
/// own.
struct OnboardingConceptToolbarButtons: View {

    let symbols: [String]

    private enum Metrics {
        static let diameter: CGFloat = 44
        static let spacing: CGFloat = 12
        static let glyphSize: CGFloat = 19
    }

    /// How wide `count` buttons are, side by side. `nonisolated` because a view's statics are on
    /// the main actor and the navigation bar's title clearance, which reads this one, is not.
    nonisolated static func width(count: Int) -> CGFloat {
        let count = CGFloat(count)
        return count * Metrics.diameter + max(0, count - 1) * Metrics.spacing
    }

    var body: some View {
        HStack(spacing: Metrics.spacing) {
            ForEach(symbols, id: \.self) { symbol in
                Image(systemName: symbol)
                    .font(.system(size: Metrics.glyphSize, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: Metrics.diameter, height: Metrics.diameter)
                    .onboardingConceptGlass(in: Circle(), .regular)
            }
        }
    }
}

/// A tab's large title in the regular layout, as the app's navigation bar draws it over a tab that
/// has not scrolled: 34 pt bold at the screen's margin, in the band between the top of the tab's
/// content and its first card (`OnboardingConceptChrome.LargeTitle`).
struct OnboardingConceptLargeTitle: View {

    let title: Text
    /// Over water, where the title takes the scene's ink as the Gallery's does; on a plain ground,
    /// in the label colour.
    let overWater: Bool
    let margin: CGFloat

    var body: some View {
        inked
            .lineLimit(1)
            .padding(.top, OnboardingConceptChrome.LargeTitle.topPadding)
            .padding(.horizontal, margin)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: OnboardingConceptChrome.LargeTitle.height, alignment: .top)
    }

    @ViewBuilder
    private var inked: some View {
        let text = title.font(.largeTitle.bold())
        if overWater {
            text.sceneOverlayForegroundStyle()
        } else {
            text.foregroundStyle(.primary)
        }
    }
}

/// The home indicator along the foot of an iPad's screen: a capsule in the label colour, a little
/// faint, as the system draws it over an app.
struct OnboardingConceptHomeIndicator: View {

    var body: some View {
        Capsule()
            .fill(Color.primary.opacity(0.6))
    }
}

// MARK: - Glass

/// Liquid Glass as the drawn device shows it: a fill and a rim brighter at the top, the way the
/// widget how-to draws the Home Screen's glass (`MockGlass`).
///
/// **Not `glassSurface`.** Real Liquid Glass is drawn upright whatever turns the view it sits in,
/// so on the wheel every glass surface in the device - the tab bar, the pills, the morph button,
/// the steps panel - swelled into a blob the size of its tilted bounds and shrank back as the
/// device settled. A fill and a rim turn with the device.
///
/// **The fills are measured off a recording of the app's own tank** in Light mode. Its glass
/// brightens the water by the same amount in every channel, about a quarter of white under the
/// tab bar and a tenth under the pills and the panel, so the water keeps its blue: a light added
/// (`plusLighter`), not a white wash, which would grey it. The fill is translucent white, so
/// where the blend cannot reach what is under it, it draws a faint white wash instead. The tab
/// bar in Dark mode dims what is under it, as the system's does.
///
/// **It falls back where `glassSurface` does**, to the same opaque panel under Reduce
/// Transparency and in a snapshot, so the text over it, which `sceneOverlayForegroundStyle`
/// colours on the same switch, keeps the contrast it has in the app.
struct OnboardingConceptGlass<S: InsettableShape>: ViewModifier {

    /// The tab bar's frosted glass, or the clear glass the tank's controls float in.
    enum Kind { case regular, clear }

    let shape: S
    let kind: Kind

    @Environment(\.pixfinGlassEnabled) private var glassEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.background {
            if glassEnabled && !reduceTransparency {
                surface
                    .overlay { rim }
            } else {
                shape.fill(Color(.secondarySystemBackground))
            }
        }
    }

    @ViewBuilder
    private var surface: some View {
        switch (kind, colorScheme) {
        case (.regular, .dark):
            shape.fill(Color(white: 0.22).opacity(0.65))
        case (.regular, _):
            shape.fill(Color.white.opacity(0.245)).blendMode(.plusLighter)
        case (.clear, _):
            shape.fill(Color.white.opacity(0.1)).blendMode(.plusLighter)
        }
    }

    /// The edge, brighter at the top where the light catches it, and around the tab bar a
    /// hairline: over a plain white screen, the Progress tab's, a light fill has nothing to
    /// brighten, and the hairline is all that keeps the bar apart from it.
    private var rim: some View {
        ZStack {
            shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0.55), .white.opacity(0.14)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1
            )
            if kind == .regular {
                shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
            }
        }
    }
}

extension View {

    func onboardingConceptGlass<S: InsettableShape>(
        in shape: S,
        _ kind: OnboardingConceptGlass<S>.Kind
    ) -> some View {
        modifier(OnboardingConceptGlass(shape: shape, kind: kind))
    }

    /// A card on the Progress tab: the tab's padding and corner, on a plain fill where the tab
    /// uses a material, which renders as a grey panel offscreen.
    func onboardingConceptCard() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
            }
    }
}
