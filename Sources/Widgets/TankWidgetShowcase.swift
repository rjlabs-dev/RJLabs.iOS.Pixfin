import Models
import SwiftUI
import WidgetKit

/// The tank widget composed for rendering **outside** WidgetKit - onboarding's
/// home-screen page, the widgets at the top of Settings, the widget how-to's
/// pictures and the App Store screenshot deck's widget mock.
///
/// `TankWidgetView.body` hands its background to `.containerBackground(for: .widget)`,
/// which only draws inside a real widget container, so a plain mount of the view
/// renders content over nothing. This composes the two halves the container
/// would have stacked — `widgetBackground(for:)` under `content(for:)` — using
/// the *same* functions the shipped widget uses, so neither mount can ever show
/// a widget the app doesn't actually render. The family is passed
/// explicitly because `\.widgetFamily` is read-only and can't be injected.
///
/// It also applies the content margins WidgetKit adds for you: without them the
/// name and bars sit flush against the widget's rounded corner, which reads as a
/// layout bug in a listing image. `TankWidgetSnapshotTests` deliberately does
/// *not* route through here — it composes the same two halves at zero margin,
/// which is what its committed baselines were recorded against.
public struct TankWidgetShowcase: View {

    /// The margin WidgetKit inserts between a system family's container and its
    /// content on iOS. Not readable at runtime outside a widget, so it is named
    /// here rather than guessed at each call site.
    public static let systemContentMargin: CGFloat = 16

    /// The extra-large family's canvas on a 13-inch iPad (1024 × 1366 pt), measured
    /// off a real home screen: 73% of the screen's width. iPadOS offers the family and
    /// iOS does not, so both mounts draw it where a page is wide enough to hold it,
    /// at this size and never scaled. Named for the reason the margin above is.
    ///
    /// `nonisolated` because both read it from layout constants outside any view, and
    /// a `View`'s statics are otherwise the main actor's.
    nonisolated public static let extraLargeCanvas = CGSize(width: 752, height: 364)

    /// The large and extra-large portrait canvases on an iPhone, as the widget's snapshot
    /// suite draws them. The portrait tile's is the large tile's width at visionOS's portrait
    /// proportions until it is measured on a device.
    nonisolated public static let largeCanvas = CGSize(width: 354, height: 382)
    nonisolated public static let extraLargePortraitCanvas = CGSize(width: 354, height: 472)

    /// Today's walk as both mounts draw it, on `day`: 4,800 steps of a 6,400-step goal.
    ///
    /// **Three quarters of the way, not met.** An open ring is the point of a ring you can
    /// close, so the picture shows one partway round, with the time left beside it; a
    /// closed one would show a check and nothing left to do. 6,400 is the goal the App Store
    /// deck's other frames walk against (the curated week `MockHealthKitService` reads for
    /// them), so the listing agrees with itself.
    ///
    /// Illustrative, as the tank beside it is. Built for the day the mount is drawn on, so
    /// it is that day's walk: the snapshot carries it through unchanged
    /// (`WatchTankSnapshot.make`).
    nonisolated public static func illustrativeWalk(on day: DayKey) -> DailyWalk {
        DailyWalk(day: day, steps: 4_800, goal: 6_400)
    }

    private let entry: TankWidgetEntry
    private let family: WidgetFamily
    private let contentMargin: CGFloat

    public init(
        entry: TankWidgetEntry,
        family: WidgetFamily,
        contentMargin: CGFloat = TankWidgetShowcase.systemContentMargin
    ) {
        self.entry = entry
        self.family = family
        self.contentMargin = contentMargin
    }

    public var body: some View {
        let widget = TankWidgetView(entry: entry)
        ZStack {
            widget.widgetBackground(for: family)
            widget.content(
                for: family,
                particleInsets: EdgeInsets(
                    top: contentMargin, leading: contentMargin,
                    bottom: contentMargin, trailing: contentMargin
                )
            )
                .padding(contentMargin)
        }
    }
}
