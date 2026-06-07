import SwiftUI
import WidgetKit

/// The home-screen tank widget — creature + water/steps progress + "Day N"
/// across the system families, plus the lock-screen accessory families. The
/// thin iOS widget-extension target mounts this in its `@main WidgetBundle`,
/// mirroring how `WatchWidget` mounts `TankComplication`.
public struct TankWidget: Widget {

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: TankWidgetProvider()) { entry in
            TankWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("Widget.DisplayName", bundle: .module))
        .description(Text("Widget.Description", bundle: .module))
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline,
        ])
    }

    /// Stable kind identifier (not user-facing). Frozen once shipped.
    public static let kind = "PixfinTankWidget"
}
