import CoreGraphics
import SharedUI

/// Where a system family of the widget draws its type, used to soften the
/// water's surface texture. Particle placement uses the measured creature,
/// text and progress bounds in `TankWidgetView` instead of these broad bands.
///
/// Written out rather than measured, as the watch measures its own, because
/// WidgetKit fixes each family's canvas: the layouts put their words in the same
/// place on every tile of a family.
enum TankWidgetTextZone: Equatable {

    /// Across the top and the bottom, with the creature between (small, large).
    case bands
    /// Down the trailing half, beside the creature (medium, extra-large).
    case trailingColumn
    /// Across the middle, where the empty state centres its line.
    case center
    /// Under a weather sky (the extra-large portrait tile): the name below the
    /// waterline and the bars at the foot. The sky covers the water above.
    case belowSky

    /// Read off the families' layouts at WidgetKit's 16 pt content margin. The
    /// small tile's name row sits at 10-20% of its height and its bar row at
    /// 81-90%; the large tile's title at 4-16% and its bars at 83-96%; the
    /// medium and extra-large column starts at 52% of the width; the extra-large
    /// portrait tile's name sits under a sky that ends at about a third of its
    /// height, its bars as low as the large tile's; and the empty
    /// state's line spans 23-77% of the shorter tiles. Each zone reaches a
    /// little past its type and fades over about a tenth of the tile, so the
    /// edge never reads as a line across the water.
    var zones: GlanceTextZones {
        switch self {
        case .bands:
            return GlanceTextZones(
                axis: .vertical,
                stops: [.init(0, 1), .init(0.22, 1), .init(0.34, 0), .init(0.68, 0), .init(0.80, 1), .init(1, 1)]
            )
        case .trailingColumn:
            return GlanceTextZones(
                axis: .horizontal,
                stops: [.init(0, 0), .init(0.40, 0), .init(0.52, 1), .init(1, 1)]
            )
        case .belowSky:
            return GlanceTextZones(
                axis: .vertical,
                stops: [.init(0, 1), .init(0.46, 1), .init(0.56, 0), .init(0.70, 0), .init(0.80, 1), .init(1, 1)]
            )
        case .center:
            return GlanceTextZones(
                axis: .vertical,
                stops: [.init(0, 0), .init(0.12, 0), .init(0.26, 1), .init(0.74, 1), .init(0.88, 0), .init(1, 0)]
            )
        }
    }
}
