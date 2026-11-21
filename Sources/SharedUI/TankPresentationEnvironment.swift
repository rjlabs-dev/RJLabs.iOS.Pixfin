import SwiftUI

extension EnvironmentValues {
    /// Root-level sheets, such as What's New, also cover the tank's on-screen celebrations.
    @Entry public var pixfinTankExternallyCovered = false

    /// The visible tank's forecast is at night. Shared by the water and creature scene.
    @Entry public var pixfinTankIsNight = false

    /// The tour's hand-off curtain of bubbles is over the app, set by the root while it is up.
    /// It covers the tank like a sheet, and the diving buddy keeps quiet a moment after it.
    @Entry public var pixfinHandOffCurtainUp = false
}

/// Raised by the tank while it is on screen under a night sky. The status bar
/// follows only the window's color-scheme preference, so the root reads this and
/// asks for dark (light status bar) while it holds, and the user's own setting
/// otherwise; leaving the tab clears it.
public struct TankNightPreferenceKey: PreferenceKey {
    public static let defaultValue = false
    public static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

/// Raised by the tank once it is on screen with its sky settled: the forecast in, failed, or
/// not wanted. The root holds the tour's hand-off curtain over the tank until then, so the
/// reader never sees it change its sky or its light and dark after the bubbles clear.
public struct TankSettledPreferenceKey: PreferenceKey {
    public static let defaultValue = false
    public static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}
