import Dependencies
import Foundation
import WidgetKit

/// Reads which of the app's widgets the user currently has installed, so the
/// app can emit a `widget_active` adoption event on launch. Queried from the
/// **app** process (not the widget extension), where analytics is reliable —
/// `WidgetCenter.getCurrentConfigurations` returns the placed widgets and their
/// families.
public protocol WidgetInfoService: Sendable {
    /// The families of every currently-installed widget for this app (empty
    /// when none are placed). Duplicates are possible — a user can place two
    /// small widgets — and are preserved so `count` reflects placements.
    func installedFamilies() async -> [WidgetFamilyKind]
}

// MARK: - Implementation

struct WidgetInfoServiceImpl: WidgetInfoService {
    static let shared = WidgetInfoServiceImpl()

    func installedFamilies() async -> [WidgetFamilyKind] {
        await withCheckedContinuation { continuation in
            WidgetCenter.shared.getCurrentConfigurations { result in
                let kinds = (try? result.get())?.compactMap { WidgetFamilyKind($0.family) } ?? []
                continuation.resume(returning: kinds)
            }
        }
    }
}

// MARK: - DependencyValues

extension DependencyValues {
    public var widgetInfoService: any WidgetInfoService {
        get { self[WidgetInfoServiceKey.self] }
        set { self[WidgetInfoServiceKey.self] = newValue }
    }

    public enum WidgetInfoServiceKey: DependencyKey {
        public static let liveValue: any WidgetInfoService = WidgetInfoServiceImpl.shared
    }
}
