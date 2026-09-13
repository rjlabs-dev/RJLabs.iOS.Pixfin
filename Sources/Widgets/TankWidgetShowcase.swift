import SwiftUI
import WidgetKit

/// The tank widget composed for rendering **outside** WidgetKit - onboarding's
/// home-screen page and the App Store screenshot deck's widget mock.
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
            widget.content(for: family)
                .padding(contentMargin)
        }
    }
}
