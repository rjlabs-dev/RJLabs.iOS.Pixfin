import AppDependencies
import Foundation
import Models
import SharedUI
import SwiftUI
import WatchUI
import Widgets
import WidgetKit

/// The App Store deck's **06_Glance** frame, and the product page header's widget: the
/// home-screen widget and an Apple Watch, both showing the fixture's tank (Sunny the clownfish,
/// or Bubbles the moon jellyfish for the header), for the studio to cut out and lay on the frame.
///
/// The widget is whichever family the device really offers, at the canvas it really has
/// there: medium on a phone, extra-large on an iPad.
///
/// It exists because neither surface is reachable from inside the app - the widget runs in a
/// separate extension process and the watch is a separate device - so the test captures this
/// screen beside the frame's own, in the same run, and records where each surface sits on it.
///
/// **Both device surfaces are the real views**, not mock-ups of them: `TankWidgetShowcase`
/// wraps the shipped `TankWidgetView` and `WatchGlanceMockup` puts the shipped
/// `TankGlancePage` in the app's watch bezel. That is the whole point - a listing image is a
/// claim about the product, and a hand-drawn replica of a widget is a claim that can quietly
/// stop being true. What *is* fixture here is the creature state, not the chrome.
///
/// **What the studio needs from it decides how it is drawn**, now that this is a piece of a
/// screenshot rather than one:
///
/// - **On black, with no shadow.** The studio cuts each surface out by its own outline - the
///   widget by its rounded corners, the watch by its bezel artwork's alpha - and whatever is
///   behind them survives only in the antialiased edge pixels. Black there reads as the edge of
///   a dark widget or a dark watch case wherever the piece is laid; the water this used to float
///   over would leave a coloured fringe, and its live particles a different one every run.
/// - **The strap is not faded.** The watch carries its artwork's band flat to both cropped ends
///   (`WatchGlanceMockup`'s `fadesStrap`), so the cut has a band of its own to trim rather than
///   ends that fade into black.
/// - **Each surface is an element of its own**, carrying its id, so the capture records where
///   it sits. The screen's id is on the field behind them.
///
/// **Both are forced to Dark.** A widget and a watch face are dark-chrome surfaces, and they
/// draw the tank's water on its journey's dark palette under white type whatever the
/// appearance (`GlanceWaterBackdrop`).
///
/// Marketing-only: `RootView` swaps the whole app for this when
/// `UITestLaunchArgument.screenshotGlances` is set (DEBUG).
public struct GlanceShowcaseView: View {

    /// Held in `@State` so the fixture's `now` (and therefore the day counter) is
    /// resolved once, not on every re-render of the parent.
    @State private var snapshot: WatchTankSnapshot

    @Environment(\.displayScale) private var displayScale

    public init(subject: GlanceShowcaseFixture.Subject = .sunny) {
        _snapshot = State(initialValue: GlanceShowcaseFixture.snapshot(now: Date(), subject: subject))
    }

    public var body: some View {
        GeometryReader { geo in
            let size = geo.size
            // The status bar / Dynamic Island region. `.ignoresSafeArea` below
            // makes `size` the whole screen while leaving the insets readable,
            // which is what lets the widget sit under the bar rather than under
            // the screen edge.
            let navBottom = geo.safeAreaInsets.top
            let tile = Self.widgetTile(for: size)
            let watch = watchSize(in: size, navBottom: navBottom, widget: tile.canvas)
            let watchTop = size.height - size.height * Layout.bottomInsetFraction - watch.height

            ZStack {
                // The field behind the two surfaces, and the screen's anchor for the test:
                // an element of its own, so the id cannot leak onto either surface.
                Color.black
                    .accessibilityElement()
                    .accessibilityLabel(Text(verbatim: "06_Glance"))
                    .accessibilityIdentifier(AccessibilityID.GlanceShowcase.root)

                // Each surface's id goes on before its position, so the element's frame is the
                // surface's own rather than the screen it is positioned in.
                WatchGlanceMockup(snapshot: snapshot, width: watch.width, fadesStrap: false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: AccessibilityID.GlanceShowcase.watch))
                    .accessibilityIdentifier(AccessibilityID.GlanceShowcase.watch)
                    .position(x: size.width / 2, y: watchTop + watch.height / 2)

                // Centred in the band between the navigation bar and the watch, clear of both.
                widget(tile)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: AccessibilityID.GlanceShowcase.widget))
                    .accessibilityIdentifier(AccessibilityID.GlanceShowcase.widget)
                    .position(x: size.width / 2, y: (navBottom + watchTop) / 2)
            }
        }
        .ignoresSafeArea()
        // No status bar: this screen exists to be cut from, and on a folded iPhone Duo the clock
        // and its Wi-Fi ring stand down the right side, across the widget.
        .statusBarHidden()
    }

    // MARK: - Widget

    /// The largest family the device actually offers, at the canvas that family
    /// actually has there, never scaled.
    ///
    /// Both halves matter. A widget's canvas is a real, fixed size per device,
    /// so an enlarged one is a claim about the product that isn't true — and
    /// `scaleEffect` rasterises at the pre-transform size, so it would arrive
    /// soft as well as wrong. The watch below *is* scaled, and the difference is
    /// exactly that: a bezel mock has no true on-screen size, so scaling it
    /// misrepresents nothing.
    ///
    /// Which is why this is per-device rather than one medium tile everywhere.
    /// iPadOS offers the extra-large family and iOS does not, and an iPhone-sized
    /// medium tile on an iPad screenshot would misstate how the widget really sits on
    /// that home screen.
    private func widget(_ tile: WidgetTile) -> some View {
        TankWidgetShowcase(
            entry: TankWidgetEntry(date: snapshot.generatedAt, snapshot: snapshot),
            family: tile.family
        )
        .frame(width: tile.canvas.width, height: tile.canvas.height)
        .clipShape(RoundedRectangle(cornerRadius: Layout.widgetCornerRadius, style: .continuous))
        .environment(\.colorScheme, .dark)
    }

    /// A widget family paired with the canvas it occupies on this device.
    struct WidgetTile: Equatable {
        var family: WidgetFamily
        var canvas: CGSize
    }

    /// Picks the family and canvas for a screen, from the real widget dimensions
    /// of the two devices the deck captures.
    ///
    /// These are measured sizes, not guesses at a grid: a 6.9" iPhone
    /// (440 × 956 pt) puts a medium tile at **374 × 170**, and a 13" iPad
    /// (1024 × 1366 pt) puts an extra-large one at **752 × 364** — 73% of the
    /// screen's width, which is what the widget on a real iPad home screen
    /// measures.
    ///
    /// Extra-large is chosen by whether it *fits* rather than by a device check,
    /// which is the same thing iPadOS is really expressing: the family exists
    /// where there is room for it. Anything narrower falls back to medium, and
    /// the canvas is clamped to the screen so a device the deck never captures
    /// cannot overflow — at the cost of the tile's internal proportions there,
    /// since the fonts inside it do not scale with the clamp.
    static func widgetTile(for size: CGSize) -> WidgetTile {
        let margin = Layout.minimumWidgetMargin
        let nominal: (WidgetFamily, CGSize) =
            size.width >= Layout.extraLargeCanvas.width + 2 * margin
                ? (.systemExtraLarge, Layout.extraLargeCanvas)
                : (.systemMedium, Layout.mediumCanvas)
        let width = min(nominal.1.width, size.width - 2 * margin)
        let aspect = nominal.1.width / nominal.1.height
        return WidgetTile(
            family: nominal.0,
            canvas: CGSize(width: width, height: width / aspect)
        )
    }

    // MARK: - Layout

    /// A fixed share of the screen's height, bounded three ways.
    ///
    /// The **artwork** bound: the bezel is 1018 px, so it may be drawn at most
    /// `1018 / displayScale` points before it upscales — 339 pt on a 3× phone,
    /// 509 pt on a 2× iPad. Height-driven sizing lands at 334 pt on a 6.9" phone
    /// (so it never binds there) and 481 pt on the 13" iPad the deck captures
    /// (1032 × 1376 pt). Large on purpose: the studio draws the watch smaller than
    /// this, and a piece is only ever drawn at or under the pixels it was captured at.
    ///
    /// The **band** bound keeps the two from colliding. The widget centres between
    /// the navigation bar and the watch, so that band has to be able to hold it;
    /// this caps the watch at whatever leaves room for the tile plus a gap either
    /// side. It binds on neither capture device (566 pt available against 497
    /// needed on the phone, 753 against 711 on the iPad) - it is there so a shorter
    /// screen degrades by shrinking the watch instead of overlapping the widget,
    /// which the studio could not cut cleanly.
    ///
    /// The **width** bound is a backstop for a canvas far wider than it is tall.
    ///
    /// **None of the three is the glance's own size.** The watch is `WatchGlanceMockup`,
    /// which onboarding's home-screen page draws too, and that page stops at
    /// `WatchGlanceMockup.unmagnifiedHeight`. This screen grows past it, so the glance
    /// inside is resampled up: ~1.37× on a 6.9" phone and ~1.98× on a 13" iPad. The
    /// studio draws the watch at about half that size, which takes the softness back out.
    private func watchSize(in size: CGSize, navBottom: CGFloat, widget: CGSize) -> CGSize {
        let bottomInset = size.height * Layout.bottomInsetFraction
        let minGap = size.height * Layout.minGapFraction
        let bandCeiling = size.height - navBottom - bottomInset - widget.height - 2 * minGap
        let height = min(size.height * Layout.watchHeightFraction, max(0, bandCeiling))
        let width = min(
            height * WatchBezel.aspectRatio,
            WatchBezel.nativeWidth / max(1, displayScale),
            size.width * Layout.maxWatchWidthFraction
        )
        return CGSize(width: width, height: width / WatchBezel.aspectRatio)
    }

    private enum Layout {
        /// A medium tile on a 6.9" iPhone (440 x 956 pt), and an extra-large one
        /// on a 13" iPad (1024 x 1366 pt) — the deck's two capture devices, at
        /// the sizes those widgets really occupy there.
        static let mediumCanvas = CGSize(width: 374, height: 170)
        /// Shared with onboarding's home-screen page, which draws the same tile on an
        /// iPad.
        static let extraLargeCanvas = TankWidgetShowcase.extraLargeCanvas
        /// Breathing room a tile keeps from the screen edge, and the slack the
        /// extra-large family needs before it is considered to fit.
        static let minimumWidgetMargin: CGFloat = 24
        /// Roughly the iOS home-screen widget radius; `ContainerRelativeShape`
        /// only resolves inside a real widget, so it is named rather than read.
        /// The studio cuts the widget out on these corners.
        static let widgetCornerRadius: CGFloat = 24

        static let watchHeightFraction: CGFloat = 0.52
        /// Only binds on a canvas far wider than it is tall — a backstop, not a
        /// dial. Height is what sizes the watch.
        static let maxWatchWidthFraction: CGFloat = 0.86

        static let bottomInsetFraction: CGFloat = 0.045
        /// Half the room the widget keeps clear of the watch and the navigation
        /// bar. It sizes the watch only - where the widget actually sits comes out
        /// of centring it in the band between them.
        static let minGapFraction: CGFloat = 0.06
    }
}

// MARK: - Fixture

/// The tank the App Store deck's 06_Glance frame shows on all three of its surfaces - the
/// phone's Home tab, the widget and the watch - and the watch deck shows on its own.
///
/// **Sunny the clownfish**, on Day 10 of an experienced reader's fifteenth tank (the
/// 60,000-step steady-state budget), a sub-adult one walk from growing up: 53,600 steps is
/// the last of the clownfish's four growth segments, and today's goal from maturing. Not a
/// full bar, which would complete the tank. The clownfish because it reads at the sizes a
/// widget and a watch draw a creature at, where no other fish in the catalog is as quick to
/// name, and because its orange carries against the reef's dark teal water, the colour the
/// widget and the watch draw it over. "Sunny" is the clownfish's name in the dev roster and
/// in the 04_Collect frame's collection.
///
/// Today's walk is the showcases' own (`TankWidgetShowcase.illustrativeWalk`), three quarters
/// of the way to a 6,400-step goal: an open ring, which is what a glance is for.
///
/// **The widget and the watch draw one tank**, so the two cannot disagree. The watch deck draws
/// it too (`WatchShowcaseView`).
public enum GlanceShowcaseFixture {

    /// Whose tank the showcase draws: the same tank's numbers, with another creature in it.
    public enum Subject: String, Sendable {
        /// Sunny the clownfish, which 06_Glance shows.
        case sunny
        /// Bubbles the moon jellyfish, which the product page header's widget shows. At the
        /// fixture's steps the jellyfish is drawn at its sub-adult medusa.
        case bubbles

        public var speciesID: String {
            switch self {
            case .sunny: "clownfish"
            case .bubbles: "jellyfish"
            }
        }

        public var creatureName: String {
            switch self {
            case .sunny: "Sunny"
            case .bubbles: "Bubbles"
            }
        }
    }

    public static let speciesID = Subject.sunny.speciesID
    public static let creatureName = Subject.sunny.creatureName
    public static let tankOrdinal = 15
    /// Day 10.
    public static let startedDaysAgo = 9
    /// When on its first day the tank started: half past eight, as the deck's other tanks do.
    public static let startedAt = (hour: 8, minute: 30)
    /// The steps walked since the tank started: 6,400 short of tank #15's 60,000, which is
    /// one day's goal.
    public static let lifetimeSteps = 53_600
    public static let creaturesRaised = 32
    public static let daysActive = 340

    /// Today's walk, as every surface draws it on `day`.
    public static func dailyWalk(on day: DayKey) -> DailyWalk {
        TankWidgetShowcase.illustrativeWalk(on: day)
    }

    /// The tank, started `startedDaysAgo` days before `now` at `startedAt`, in Still Water,
    /// the teal the App Store screenshots draw every tank in.
    public static func tank(now: Date, calendar: Calendar = .current, subject: Subject = .sunny) -> Tank? {
        guard let species = BundledSpeciesRepository().species(id: subject.speciesID) else {
            assertionFailure("'\(subject.speciesID)' is missing from the bundled species catalog")
            return nil
        }
        let journeys = BundledJourneyRepository()
        let journey = journeys.journey(id: BundledJourneyRepository.JourneyID.stillWater)
            ?? journeys.defaultJourney(for: species.theme)
        let day = calendar.date(byAdding: .day, value: -startedDaysAgo, to: now) ?? now
        let started = calendar.date(
            bySettingHour: startedAt.hour, minute: startedAt.minute, second: 0, of: day
        ) ?? day
        return Tank(
            startedAt: started,
            tankStartStepsSnapshot: 0,
            tankOrdinal: tankOrdinal,
            companionSpecies: species,
            journeyID: journey.id,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: subject.creatureName
        )
    }

    /// The snapshot the widget and the watch draw, for `now`.
    public static func snapshot(now: Date, subject: Subject = .sunny) -> WatchTankSnapshot {
        guard let tank = tank(now: now, subject: subject) else { return .empty }
        return .make(
            tank: tank,
            currentLifetimeSteps: lifetimeSteps,
            dailyWalk: dailyWalk(on: DayKey(now)),
            creaturesRaised: creaturesRaised,
            daysActive: daysActive,
            now: now
        )
    }
}
