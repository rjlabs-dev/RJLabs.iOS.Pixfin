import Foundation
import WidgetKit

/// Stable, analytics-friendly name for a widget family. WidgetKit's
/// `WidgetFamily` is a platform enum (and not `RawRepresentable` with snake
/// strings), so this is the value we persist into analytics events for both
/// widget adoption (`widget_active`) and tap-through (`widget_opened`). Frozen
/// raw values — they're emitted to analytics, so never rename one once shipped.
public enum WidgetFamilyKind: String, Sendable, CaseIterable {
    case systemSmall          = "system_small"
    case systemMedium         = "system_medium"
    case systemLarge          = "system_large"
    /// iPad only - iPhone never offers this size, so its share of
    /// `widget_active` doubles as an iPad-adoption read.
    case systemExtraLarge     = "system_extra_large"
    /// iOS 27's extra-large tile for iPhone, the one that draws the weather sky.
    case systemExtraLargePortrait = "system_extra_large_portrait"
    case accessoryCircular    = "accessory_circular"
    case accessoryRectangular = "accessory_rectangular"
    case accessoryInline      = "accessory_inline"

    /// Maps a WidgetKit family to our stable kind, or `nil` for families this
    /// widget doesn't ship. The
    /// system cases only exist on iOS, so they're guarded - accessory families
    /// resolve on both iOS and watchOS.
    public init?(_ family: WidgetFamily) {
        switch family {
        #if os(iOS)
        case .systemSmall:          self = .systemSmall
        case .systemMedium:         self = .systemMedium
        case .systemLarge:          self = .systemLarge
        case .systemExtraLarge:     self = .systemExtraLarge
        #endif
        case .accessoryCircular:    self = .accessoryCircular
        case .accessoryRectangular: self = .accessoryRectangular
        case .accessoryInline:      self = .accessoryInline
        default:
            #if os(iOS)
            // Only on iOS 27, so it cannot be a case of this switch.
            if #available(iOS 27.0, *), family == .systemExtraLargePortrait {
                self = .systemExtraLargePortrait
                return
            }
            #endif
            return nil
        }
    }
}
