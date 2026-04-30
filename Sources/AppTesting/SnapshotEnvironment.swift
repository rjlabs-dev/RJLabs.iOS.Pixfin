#if os(iOS)
import SnapshotTesting
import SwiftUI
import UIKit

/// Light / dark color-scheme axis for snapshot test parameterization.
public enum Theme: String, CaseIterable, Sendable {
    case light, dark
    public var colorScheme: ColorScheme { self == .light ? .light : .dark }
    public var uiStyle: UIUserInterfaceStyle { self == .light ? .light : .dark }
    public var label: String { rawValue }
}

/// iPhone / iPad axis for snapshot test parameterization.
///
/// Exposes both `config: ViewImageConfig` (for `.image(on: device.config, ...)`)
/// and `width: CGFloat` (for `.frame(width: device.width).image(layout: .sizeThatFits, ...)`).
/// Pick whichever the snapshot strategy needs — TCA.md §13.2 covers viewport snapshots,
/// §13.2.1 covers `.sizeThatFits` snapshots for scrollable content.
public enum DeviceConfig: String, CaseIterable, Sendable {
    case iPhone, iPad

    public var config: ViewImageConfig {
        switch self {
        case .iPhone: return .iPhone13Pro
        case .iPad:   return .iPadPro12_9
        }
    }

    public var width: CGFloat {
        switch self {
        case .iPhone: return 390   // iPhone 13 Pro portrait
        case .iPad:   return 1024  // iPad Pro 12.9 portrait
        }
    }

    public var label: String { rawValue }
}
#endif
