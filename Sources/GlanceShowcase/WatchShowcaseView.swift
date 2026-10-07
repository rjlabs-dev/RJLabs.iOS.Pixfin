import Foundation
import Models
import SharedUI
import SwiftUI
import WatchUI

/// The App Store **watch deck** - the watchOS screenshot, rendered on the
/// iPhone and cropped out of the capture by `fastlane screenshots`.
///
/// watchOS has no XCUITest and no `snapshot(_:)`, so the watch frames were
/// hand-captured off a booted watch simulator and re-added after every run (the
/// `screenshotWatch` flag still supports that path). This renders the real
/// page - `TankGlancePage`, via `WatchUI`'s store-seeding showcase wrapper -
/// inside a real watch canvas on a phone screen, which makes it an ordinary
/// member of `ScreenshotUITests`: captured on every device × language pass,
/// cropped to the exact watch pixel size, never re-added by hand.
///
/// **The page is the real view**, not a replica - the same claim
/// `GlanceShowcaseView` makes about the widget and the glance. What is fixture
/// here is the creature state; what is *drawn* is the piece of watchOS chrome
/// that can't come along for the ride (the status-bar time), because it does
/// not exist on a phone.
///
/// The watch app is a single page, which is why no page dots are drawn.
///
/// ### Geometry - read this before changing `canvas`
///
/// The canvas is a real Apple Watch point canvas and the crop depends on it. The
/// view fills the screen with **black** and centres the canvas in it, so
/// `sips --cropToHeightWidth` (a centred crop) lands on the page with no shared
/// origin to keep in sync. The canvas draws the tank's water, so the crop has to
/// land on it exactly, which the 2× source it is taken from makes it do
/// (`outputPixelSize`): the half pixel a centred crop can be off by on another
/// scale would show as a black seam.
///
/// `canvas` and `outputPixelSize` (below) are mirrored in the Fastfile's
/// `WATCH_CANVAS_PT` and in the watch deck's store size in the studio's device
/// table (`marketing/studio/devices.json`), which the Fastfile reads. Keep them in
/// sync - the crop is arithmetic over those numbers, so a change here silently
/// mis-crops there.
public struct WatchShowcaseView: View {

    /// Which of the watch app's pages this frame shows. The raw values are the
    /// `-uitest-screenshot-watch-page` argument's vocabulary.
    ///
    /// One case now - the watch app is the glance alone - kept as an enum so the
    /// launch argument keeps its vocabulary and a second page has a place to go.
    public enum Page: String, CaseIterable, Sendable {
        /// The tank glance - creature, today's ring over the tank's bar, "Day N · stage".
        case glance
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
            // The field the crop cuts out of, black as the bezel around a watch
            // display is. The crop lands on the canvas exactly (see
            // `outputPixelSize`), which matters now that the canvas draws the
            // tank's water: a seam half a pixel wide would show against it.
            Color.black

            watchCanvas
                .frame(width: Self.canvas.width, height: Self.canvas.height)
                .clipped()
        }
        .ignoresSafeArea()
        // A watch face is a dark-chrome surface and the page is authored for
        // one - the same reason `GlanceShowcaseView` pins its two devices dark.
        // No longer load-bearing for the capture: the page pins itself dark over
        // its water, and the drawn time is white on any appearance.
        .environment(\.colorScheme, .dark)
        // One element for the whole screen, for the same reason the glance
        // showcase collapses: nothing here is tappable or worth navigating, and
        // with no descendants left the id cannot leak onto the page's own leaves.
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.WatchShowcase.root)
    }

    // MARK: - Canvas

    /// The page under the time, as the wrist lays them out: the time is an inset
    /// at the top of the page's safe area rather than a row above the page, so
    /// the glance sits below it while the page's water runs underneath it, full
    /// bleed. A row above would leave a black strip across the top of the watch.
    private var watchCanvas: some View {
        ZStack {
            Color.black

            pageContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .safeAreaInset(edge: .top, spacing: 0) {
                    statusBar
                }
        }
    }

    @ViewBuilder
    private var pageContent: some View {
        switch page {
        case .glance: TankGlanceShowcase(snapshot: snapshot)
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
    /// the studio's device table (`marketing/studio/devices.json`) as the watch
    /// deck's store size, which the Fastfile crops to.
    ///
    /// The capture device renders `canvas` at its own scale, so the crop the lane
    /// takes is `canvas × displayScale`. It crops the **2× iPad** pass for that
    /// reason: there the canvas is 422 × 514 px, already this, so nothing is
    /// resampled and the centred crop lands on an integer origin. The 3× iPhone
    /// would give 633 × 771 px centred at a half pixel, and now that the canvas
    /// draws the tank's water rather than black, the field would show along that
    /// half pixel. A native 2× render is what a real watch produces anyway. See
    /// the Fastfile's `WATCH_SOURCE_DEVICE`.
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
    }
}
