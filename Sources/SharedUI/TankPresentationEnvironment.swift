import SwiftUI

extension EnvironmentValues {
    /// Root-level sheets, such as What's New, also cover the tank's on-screen celebrations.
    @Entry public var pixfinTankExternallyCovered = false

    /// The visible tank's forecast is at night. Shared by the water and creature scene.
    @Entry public var pixfinTankIsNight = false
}
