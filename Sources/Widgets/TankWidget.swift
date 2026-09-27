import SwiftUI
import WidgetKit

/// The home-screen tank widget - creature + steps progress + today's walk +
/// "Day N" across the system families, plus the lock-screen accessory families. The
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
        .supportedFamilies(Self.supportedFamilies)
    }

    /// Stable kind identifier (not user-facing). Frozen once shipped.
    public static let kind = "PixfinTankWidget"

    /// The families this widget ships.
    ///
    /// `systemExtraLarge` is iPad-only: declaring it costs iPhone nothing (the
    /// size is never offered there) and is the only thing that makes the largest
    /// tile selectable in iPadOS's resize picker - without it that option is
    /// dimmed on a device with room for it.
    ///
    /// Hoisted out of the configuration so `TankWidgetSnapshotTests` can assert
    /// it has a baseline for every entry. That is the check this list needed:
    /// `TankWidgetView` had been handling `systemExtraLarge` in its background
    /// switch for a while, and nothing noticed the configuration never offered
    /// it - a family can only be *declared* here, so no compiler error follows
    /// from adding a layout and forgetting the declaration.
    public static let supportedFamilies: [WidgetFamily] = [
        .systemSmall,
        .systemMedium,
        .systemLarge,
        .systemExtraLarge,
        .accessoryCircular,
        .accessoryRectangular,
        .accessoryInline,
    ]
}
