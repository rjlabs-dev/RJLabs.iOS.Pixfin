import SwiftUI

extension EnvironmentValues {
    /// Root-level sheets, such as What's New, also cover the tank's on-screen celebrations.
    @Entry public var pixfinTankExternallyCovered = false

    /// The visible tank's forecast is at night. Shared by the water and creature scene.
    @Entry public var pixfinTankIsNight = false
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
