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
        .configurationDisplayName(Self.displayName)
        .description(Self.galleryDescription)
        .supportedFamilies(Self.supportedFamilies)
    }

    /// The widget's name in the system's widget gallery ("Pixfin Tank").
    ///
    /// Public so the app's widget how-to can draw its picture of that gallery with the words
    /// the gallery really shows, in the reader's language, rather than a copy of them.
    public static var displayName: Text {
        Text("Widget.DisplayName", bundle: .module)
    }

    /// The widget's description in the gallery, under its name. Public for the same reason as
    /// `displayName`.
    public static var galleryDescription: Text {
        Text("Widget.Description", bundle: .module)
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
    /// `systemExtraLargePortrait` is iOS 27's extra-large tile for iPhone: the
    /// large tile's width and taller, the one family that draws the tank's weather
    /// sky. Declared only where the system has it, so iOS 26 offers what it did.
    ///
    /// Hoisted out of the configuration so `TankWidgetSnapshotTests` can assert
    /// it has a baseline for every entry. That is the check this list needed:
    /// `TankWidgetView` had been handling `systemExtraLarge` in its background
    /// switch for a while, and nothing noticed the configuration never offered
    /// it - a family can only be *declared* here, so no compiler error follows
    /// from adding a layout and forgetting the declaration.
    public static var supportedFamilies: [WidgetFamily] {
        var families: [WidgetFamily] = [
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .systemExtraLarge,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline,
        ]
        if #available(iOS 27.0, *) {
            families.insert(.systemExtraLargePortrait, at: 4)
        }
        return families
    }
}

extension WidgetFamily {
    /// iOS 27's extra-large portrait tile. A property rather than a `case` in the
    /// layouts' switches, because the family does not exist on iOS 26, which the
    /// widget still runs on.
    var isExtraLargePortrait: Bool {
        if #available(iOS 27.0, *) {
            return self == .systemExtraLargePortrait
        }
        return false
    }
}
