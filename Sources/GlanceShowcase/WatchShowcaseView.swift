import Foundation
import Models
import SharedUI
import SwiftUI
import WatchUI

/// The App Store **watch deck** - the two watchOS screenshots, rendered on the
/// iPhone and cropped out of the capture by `fastlane screenshots`.
///
/// watchOS has no XCUITest and no `snapshot(_:)`, so the watch frames were
/// hand-captured off a booted watch simulator and re-added after every run (the
/// `screenshotWatch` flag still supports that path). This renders the same two
/// real pages - `TankGlancePage` and `WaterLogPage`, via `WatchUI`'s two
/// store-seeding showcase wrappers - inside a real watch canvas on a phone
/// screen, which makes them ordinary members of `ScreenshotUITests`: captured on
/// every device × language pass, cropped to the exact watch pixel size, never
/// re-added by hand.
///
/// **Both pages are the real views**, not replicas - the same claim
/// `GlanceShowcaseView` makes about the widget and the glance. What is fixture
/// here is the creature state; what is *drawn* is the two pieces of watchOS
/// chrome that can't come along for the ride (the status-bar time and the
/// `TabView` page dots), because neither exists on a phone.
///
/// ### Geometry - read this before changing `canvas`
///
/// The canvas is a real Apple Watch point canvas and the crop depends on it. The
/// view fills the screen with **black** and centres the canvas in it, so
/// `sips --cropToHeightWidth` (a centred crop) lands on the page with no shared
/// origin to keep in sync - and the half-pixel a centred crop can be off by on
/// an odd-width canvas falls on black-over-black, where it is invisible.
///
/// `canvas` and `outputPixelSize` (below) are mirrored in the Fastfile's
/// `WATCH_CANVAS_PT` / `WATCH_OUTPUT_PX`. Keep the two in sync - the crop is
/// arithmetic over those numbers, so a change here silently mis-crops there.
public struct WatchShowcaseView: View {

    /// Which of the watch app's two pages this frame shows. The raw values are
    /// the `-uitest-screenshot-watch-page` argument's vocabulary.
    public enum Page: String, CaseIterable, Sendable {
        /// The tank glance - creature, rings, "Day N · stage". The deck's lead:
        /// the creature is what the watch app is *for*, the logging is how.
        case glance
        /// One-tap water logging - today's count and the Log Water button.
        case water

        /// Index of this page in the watch app's vertical `TabView`
        /// (`WaterLogPage` on top, `TankGlancePage` below), which is what the
        /// drawn page dots have to agree with.
        var tabIndex: Int {
            switch self {
            case .water:  return 0
            case .glance: return 1
            }
        }
    }

    /// Held in `@State` so the fixture's `now` (and therefore the day counter) is
    /// resolved once, not on every re-render of the parent - same as
    /// `GlanceShowcaseView`.
    @State private var snapshot = GlanceShowcaseFixture.snapshot(now: Date())

    private let page: Page

    public init(page: Page) {
        self.page = page
    }

    public var body: some View {
        ZStack {
            // The field the crop cuts out of. Black rather than a marker colour
            // precisely because it matches the watch's own background: a centred
            // crop of an odd-width canvas can only land half a pixel off, and on
            // black-over-black that is nothing at all.
            Color.black

            watchCanvas
                .frame(width: Self.canvas.width, height: Self.canvas.height)
                .clipped()
        }
        .ignoresSafeArea()
        // A watch face is a dark-chrome surface and both pages are authored for
        // one - the same reason `GlanceShowcaseView` pins its two devices dark.
        // Here it is also load-bearing for the capture: the phone honours the
        // simulator's appearance, and a Light-mode render would put dark text on
        // the black field.
        .environment(\.colorScheme, .dark)
        // One element for the whole screen, for the same reason the glance
        // showcase collapses: nothing here is tappable or worth navigating, and
        // with no descendants left the id cannot leak onto the page's own leaves.
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.WatchShowcase.root)
    }

    // MARK: - Canvas

    private var watchCanvas: some View {
        ZStack {
            Color.black

            VStack(spacing: 0) {
                statusBar
                pageContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                pageDots
            }
        }
    }

    @ViewBuilder
    private var pageContent: some View {
        switch page {
        case .glance: TankGlanceShowcase(snapshot: snapshot)
        case .water:  WaterLogShowcase(snapshot: snapshot)
        }
    }

    // MARK: - Geometry

    /// The watch canvas this renders into.
    ///
    /// **Apple Watch Ultra 3 (49 mm)** - the largest watch display, and the one
    /// App Store Connect's watch screenshot slot is sized for. `422 × 514` px at
    /// 2×, so `211 × 257` pt. (Read straight off the simulator's own device
    /// profile: `/Library/Developer/CoreSimulator/Profiles/DeviceTypes/Apple
    /// Watch Ultra 3 (49mm).simdevicetype` → `mainScreenWidth` /
    /// `mainScreenHeight` are in pixels, `mainScreenScale` is 2.)
    ///
    /// Mirrored in the Fastfile as `WATCH_CANVAS_PT`.
    public static let canvas = CGSize(width: 211, height: 257)

    /// The exact size App Store Connect wants a watch screenshot at. Mirrored in
    /// the Fastfile as `WATCH_OUTPUT_PX`.
    ///
    /// The capture device renders `canvas` at its own scale, so the crop the lane
    /// takes is `canvas × displayScale`. It crops the **2× iPad** pass for that
    /// reason: there the canvas is 422 × 514 px, already this, so nothing is
    /// resampled and the centred crop lands on an integer origin. The 3× iPhone
    /// would give 633 × 771 px centred at a half pixel - workable (the field and
    /// the canvas are both black, so the seam is invisible) but rounded, and a
    /// native 2× render is what a real watch produces anyway. See the Fastfile's
    /// `WATCH_SOURCE_DEVICE`.
    public static let outputPixelSize = CGSize(width: 422, height: 514)

    // MARK: - Drawn watchOS chrome

    /// The time, top-trailing, the way watchOS draws it. Drawn rather than
    /// captured - there is no watch status bar on a phone screen - and pinned to
    /// **9:41** for the same reason `override_status_bar` pins the iPhone's:
    /// a capture should not date itself to the minute it was taken.
    ///
    /// Rendered through `Text(_:format:)` so it follows the environment locale,
    /// which is what makes it read "9:41 AM" in en-US and "09:41" in the
    /// 24-hour catalogs rather than freezing one market's convention into all
    /// nine.
    private var statusBar: some View {
        HStack {
            Spacer(minLength: 0)
            Text(Self.statusBarTime, format: .dateTime.hour().minute())
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
        }
        .padding(.horizontal, Layout.statusBarInset)
        .padding(.top, Layout.statusBarTopInset)
        .accessibilityHidden(true)
    }

    /// The vertical `TabView`'s page indicator. Drawn for the same reason as the
    /// time: `TabView` pagination doesn't survive being mounted one page at a
    /// time, and the dots are the only thing on either frame that says the watch
    /// app has a second screen - which is exactly what a two-frame deck wants a
    /// viewer to notice.
    private var pageDots: some View {
        HStack(spacing: Layout.pageDotSpacing) {
            ForEach(0..<Page.allCases.count, id: \.self) { index in
                Circle()
                    .fill(.white.opacity(index == page.tabIndex ? 1 : 0.3))
                    .frame(width: Layout.pageDotDiameter, height: Layout.pageDotDiameter)
            }
        }
        .padding(.bottom, Layout.pageDotBottomInset)
        .accessibilityHidden(true)
    }

    /// Apple's canonical marketing time. Only the hour and minute are rendered,
    /// so the date around them is arbitrary - but it is built from components
    /// rather than a literal so the value can't drift with the calendar.
    private static let statusBarTime: Date = {
        var components = DateComponents()
        components.year = 2026
        components.month = 1
        components.day = 1
        components.hour = 9
        components.minute = 41
        return Calendar(identifier: .gregorian).date(from: components) ?? Date()
    }()

    private enum Layout {
        static let statusBarInset: CGFloat = 18
        static let statusBarTopInset: CGFloat = 8
        static let pageDotDiameter: CGFloat = 5
        static let pageDotSpacing: CGFloat = 5
        static let pageDotBottomInset: CGFloat = 8
    }
}
