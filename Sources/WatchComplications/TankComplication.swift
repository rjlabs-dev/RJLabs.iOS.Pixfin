import SwiftUI
import WidgetKit

/// The watch-face tank complication — water-progress ring (circular), creature +
/// water/steps bars + day (rectangular), and today's water count (inline). The
/// thin watch widget-extension target mounts this in its `@main WidgetBundle`.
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
