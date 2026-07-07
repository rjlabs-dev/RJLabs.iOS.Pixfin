import Foundation

/// The user's app-wide appearance preference, selected in Settings.
///
/// `.system` (the default) follows the device's Light/Dark Appearance setting;
/// `.light` and `.dark` force that scheme regardless of the system. The `String`
/// raw values are the stable persisted keys — `@Shared(.appStorage("appearanceMode"))`
/// round-trips them through UserDefaults — so, like a species id, they must never
/// be renamed once shipped.
///
/// The mapping to a SwiftUI `ColorScheme?` lives at the point of use (the app
/// root applies it via `.preferredColorScheme`), keeping this type UI-free so it
/// stays in the dependency-free `Models` layer.
public enum AppearanceMode: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {

    /// Follow the device's system Appearance setting (the default).
    case system
    /// Force Light regardless of the system setting.
    case light
    /// Force Dark regardless of the system setting.
    case dark

    public var id: String { rawValue }
}
