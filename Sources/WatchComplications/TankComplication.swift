import SwiftUI
import WidgetKit

/// The watch-face tank complication - today's walk as a ring (circular); the
/// creature's name, the day, the tank's steps bar and today's walk (rectangular);
/// and today's count (inline). Each falls back to the tank's steps with no walk to
/// draw. The thin watch widget-extension target mounts this in its `@main
/// WidgetBundle`.
public struct TankComplication: Widget {

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: TankComplicationProvider()) { entry in
            TankComplicationView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName(Text("Complication.DisplayName", bundle: .module))
        .description(Text("Complication.Description", bundle: .module))
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }

    /// Stable kind identifier (not user-facing). Frozen once shipped.
    public static let kind = "PixfinTankComplication"
}
