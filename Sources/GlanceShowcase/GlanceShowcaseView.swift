import AppDependencies
import Foundation
import Models
import SharedUI
import SwiftUI
import TankBackground
import WatchUI
import Widgets
import WidgetKit

/// The App Store deck's **07_WidgetAndWatch** frame: a medium home-screen widget
/// above an Apple Watch, both showing the same mature guppy, floating over the
/// empty tank's Still Water scene.
///
/// It exists because neither surface is reachable from inside the app — the
/// widget runs in a separate extension process and the watch is a separate
/// device — so the deck used to need two hand-captured frames (one from a booted
/// watch sim, one from the iOS home screen) that had to be re-added by hand after
/// every `fastlane screenshots` run. This renders both from one XCUITest pass.
///
/// **Both device surfaces are the real views**, not mock-ups of them:
/// `TankWidgetShowcase` wraps the shipped `TankWidgetView` and
/// `TankGlanceShowcase` wraps the shipped `TankGlancePage`. That is the whole
/// point — a listing image is a claim about the product, and a hand-drawn
/// replica of a widget is a claim that can quietly stop being true. What *is*
/// fixture here is the creature state, not the chrome.
///
/// **Both are forced to Dark.** A widget and a watch face are dark-chrome
/// surfaces, and rendering them dark against the bright water is what makes them
/// read as devices rather than as cards. It is also a correctness fix rather than
/// a styling choice on the widget side: the medium family draws white text, and
/// the Freshwater gradient's Light stops run from RGB (200, 230, 240) down to
/// (74, 141, 173) — white on that is roughly 2:1, i.e. unreadable. The Dark stops
/// start at (26, 46, 63) and the same text clears 8:1.
///
/// Marketing-only and DEBUG-only: `RootView` swaps the whole app for this when
/// `UITestLaunchArgument.screenshotGlances` is set. Like every other frame in the
/// deck it emits a bare device screen — no captions, no framing, no copy. Those
/// are composed downstream.
public struct GlanceShowcaseView: View {

    /// Held in `@State` so the fixture's `now` (and therefore the day counter) is
    /// resolved once, not on every re-render of the parent.
    @State private var snapshot = GlanceShowcaseFixture.snapshot(now: Date())

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    public init() {}

    public var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let watchWidth = watchWidth(in: size)

            ZStack {
                // The empty tank's own scene, at the same fixed progress and the
                // same trimmed speed: this frame is not a tank either, and a full
                // tank's pace behind static content reads as restless.
                TankBackgroundView(
                    palette: SceneGradients.stillWater,
                    particle: ParticleConfig(kind: .driftingCreatures, speed: 0.2),
                    progress: Layout.sceneProgress,
                    reduceMotion: reduceMotion
                )

                VStack(spacing: 0) {
                    widget
                    Spacer(minLength: size.height * Layout.minGapFraction)
                    watch(width: watchWidth)
                }
                .padding(.top, size.height * Layout.topInsetFraction)
                .padding(.bottom, size.height * Layout.bottomInsetFraction)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .ignoresSafeArea()
        // One element for the whole screen. Nothing here is tappable or worth
        // navigating, so collapsing it is both honest and the safest way to
        // anchor the test: with no descendants left in the tree, the id cannot
        // leak onto the widget's or the glance's own leaves. `.combine` rather
        // than `.ignore` so the element carries the merged labels and is
        // guaranteed to surface to XCUITest — the same shape the water/steps
        // bars use for their own anchors.
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.GlanceShowcase.root)
    }

    // MARK: - Widget

    /// The medium family at its true 338 × 158 pt canvas on every device, never
    /// scaled.
    ///
    /// Scaling it would be wrong twice over: `scaleEffect` rasterises at the
    /// pre-transform size, so a bigger widget arrives soft — and 338 × 158 pt is
    /// what a medium widget *is*, so an enlarged one would also be a claim about
    /// the product that isn't true. The watch below is scaled, and the difference
    /// is exactly that: a bezel mock has no true on-screen size, so scaling it
    /// misrepresents nothing.
    private var widget: some View {
        TankWidgetShowcase(
            entry: TankWidgetEntry(date: snapshot.generatedAt, snapshot: snapshot),
            family: .systemMedium
        )
        .frame(width: Layout.widgetSize.width, height: Layout.widgetSize.height)
        .clipShape(RoundedRectangle(cornerRadius: Layout.widgetCornerRadius, style: .continuous))
        .shadow(color: .black.opacity(0.28), radius: 20, y: 10)
        .environment(\.colorScheme, .dark)
    }

    // MARK: - Watch

    /// The bezel with the live glance composited into its display.
    ///
    /// The glance is pinned to the watch canvas it was authored for and then
    /// scaled to fill the display, rather than handed the display's size
    /// directly — laying a watch page out in a 275 pt-wide box would keep the
    /// iOS font sizes and shrink every proportion around them, so it would stop
    /// looking like a watch.
    ///
    /// The scale is above 1, so the glance is resampled up: ~1.37× on a 6.9"
    /// phone (a 3× screen, so still ~2.2 device px per point — sharper than any
    /// 2× display renders anything) and ~1.98× on a 13" iPad. The iPad case is
    /// the real cost, and it is the deliberate half of the trade: holding the
    /// glance at 1:1 would cap the watch near 243 pt, which strands the iPad
    /// frame in dead water and makes the watch narrower than the widget on both.
    /// A slightly soft watch screen reads as a photographed watch; a third of a
    /// frame of empty water reads as a mistake.
    ///
    /// `min` on the two axes keeps it undistorted, so it can never overflow —
    /// the clip is there for the display's rounded corners, and for the ~1 pt of
    /// letterbox the axis that didn't win leaves behind.
    private func watch(width: CGFloat) -> some View {
        let height = width / WatchBezel.aspectRatio
        let display = CGSize(
            width: width * WatchBezel.displayWidthFraction,
            height: height * WatchBezel.displayHeightFraction
        )
        let glanceScale = min(
            display.width / TankGlanceShowcase.canvas.width,
            display.height / TankGlanceShowcase.canvas.height
        )

        return ZStack {
            if let bezel = WatchBezel.image {
                bezel
                    .resizable()
                    .scaledToFit()
            }

            TankGlanceShowcase(snapshot: snapshot)
                .frame(width: TankGlanceShowcase.canvas.width, height: TankGlanceShowcase.canvas.height)
                .scaleEffect(glanceScale)
                .frame(width: display.width, height: display.height)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: display.width * WatchBezel.displayCornerRadiusFraction,
                        style: .continuous
                    )
                )
                .environment(\.colorScheme, .dark)
                .offset(
                    x: width * WatchBezel.displayOffsetXFraction,
                    y: height * WatchBezel.displayOffsetYFraction
                )
        }
        .frame(width: width, height: height)
        .mask { strapFade }
    }

    /// Fades the flat crop at each end of the strap into the water. Applied to
    /// the whole watch composite rather than the bezel alone because the display
    /// sits at 19.7%…86.5% of the height, far inside both bands.
    private var strapFade: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: WatchBezel.strapFadeFraction),
                .init(color: .black, location: 1 - WatchBezel.strapFadeFraction),
                .init(color: .clear, location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    // MARK: - Layout

    /// A fixed share of the canvas height, bounded by the artwork and by the
    /// canvas width.
    ///
    /// The artwork bound is the interesting one: the bezel is 1018 px, so it may
    /// be drawn at most `1018 / displayScale` points before it upscales — 339 pt
    /// on a 3× phone, 509 pt on a 2× iPad. Height-driven sizing lands at 334 pt
    /// on a 6.9" phone (so the bound never binds there) and 481 pt on a 13" iPad,
    /// which is what lets the watch grow into the taller canvas. An arbitrary
    /// fixed cap does the opposite: it strands the widget above ~450 pt of dead
    /// water on iPad, which is a third of that frame.
    private func watchWidth(in size: CGSize) -> CGFloat {
        min(
            size.height * Layout.watchHeightFraction * WatchBezel.aspectRatio,
            WatchBezel.nativeWidth / max(1, displayScale),
            size.width * Layout.maxWatchWidthFraction
        )
    }

    private enum Layout {
        static let widgetSize = CGSize(width: 338, height: 158)
        /// Roughly the iOS home-screen widget radius; `ContainerRelativeShape`
        /// only resolves inside a real widget, so it is named rather than read.
        static let widgetCornerRadius: CGFloat = 24

        static let watchHeightFraction: CGFloat = 0.52
        /// Only binds on a canvas far wider than it is tall — a backstop, not a
        /// dial. Height is what sizes the watch.
        static let maxWatchWidthFraction: CGFloat = 0.86

        static let topInsetFraction: CGFloat = 0.10
        static let bottomInsetFraction: CGFloat = 0.045
        /// Floor on the water between the two devices — the deck's caption lands
        /// here, so the gap is content, not slack.
        static let minGapFraction: CGFloat = 0.06

        /// The empty tank's own fixed particle progress.
        static let sceneProgress: Double = 0.45
    }
}

// MARK: - Fixture

/// The creature state both devices render.
///
/// A fixture rather than a seed of the live `@Shared` slices, which is what every
/// other frame in the deck uses. Those frames capture real app screens and so
/// have to be driven by real state; this one composites two surfaces that belong
/// to other processes, so there is no screen whose state could be wrong — only
/// numbers to choose. Choosing them here keeps the whole frame in one file.
///
/// The numbers are 01_Hero's, on a mature guppy: an experienced user (tank #15 →
/// the 30-log / 60k-step steady-state budgets), water bar full so the creature
/// has reached its terminal stage, steps at 4/5 — the "creature grown, walk to
/// finish" state, and deliberately *not* both bars full, which would trip the
/// completion gate. "Pip" is the guppy's name in the dev gallery roster, so the
/// frame agrees with every other fixture in the app.
enum GlanceShowcaseFixture {

    static let speciesID = "guppy"
    static let creatureName = "Pip"
    static let tankOrdinal = 15
    static let startedDaysAgo = 9
    /// The tank-#15 water budget exactly → the bar fills and the 4-stage guppy
    /// lands on `mature`.
    static let waterLogCount = 30
    /// 4/5 of the tank-#15 steps budget.
    static let lifetimeSteps = 48_000
    static let todayWaterCount = 3
    static let creaturesRaised = 32
    static let daysActive = 340

    static func snapshot(now: Date) -> WatchTankSnapshot {
        guard let guppy = BundledSpeciesRepository().species(id: speciesID) else {
            assertionFailure("'\(speciesID)' is missing from the bundled species catalog")
            return .empty
        }
        let journey = BundledJourneyRepository().defaultJourney(for: guppy.theme)
        let startedAt = Calendar.current
            .date(byAdding: .day, value: -startedDaysAgo, to: now) ?? now
        let tank = Tank(
            startedAt: startedAt,
            tankStartStepsSnapshot: 0,
            tankOrdinal: tankOrdinal,
            companionSpecies: guppy,
            journeyID: journey.id,
            waterSegmentsPerBar: max(1, guppy.stageCount - 1),
            stepsSegmentsPerBar: journey.segmentsPerBar,
            companionName: creatureName
        )
        return .make(
            tank: tank,
            currentLifetimeSteps: lifetimeSteps,
            tankWaterLogCount: waterLogCount,
            todayWaterCount: todayWaterCount,
            creaturesRaised: creaturesRaised,
            daysActive: daysActive,
            now: now
        )
    }
}
