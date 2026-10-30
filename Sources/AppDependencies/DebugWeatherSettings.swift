#if DEBUG && os(iOS)
import Dependencies
import Foundation
import Models
import Sharing

/// Device-local weather preview choices. `isEnabled` is the simulator's simulated
/// location access, read only by `MockLocationService`; until it is set, authorization
/// follows the usual location mock. Launch arguments remain the fixture defaults.
public struct DebugWeatherSettings: Equatable, Sendable {
    public var isEnabled: Bool?
    public var daylight: TankForecast.Daylight
    public var condition: SkyCondition

    private static let enabledKey = "debug.weather.enabled"
    private static let daylightKey = "debug.weather.daylight"
    private static let conditionKey = "debug.weather.condition"

    public static func load() -> Self {
        @Dependency(\.defaultAppStorage) var defaults
        return Self(
            isEnabled: defaults.object(forKey: enabledKey) as? Bool,
            daylight: TankForecast.Daylight(rawValue:
                defaults.string(forKey: daylightKey)
                    ?? defaults.string(forKey: "uitest-weather-time") ?? "night") ?? .night,
            condition: SkyCondition(rawValue:
                defaults.string(forKey: conditionKey)
                    ?? defaults.string(forKey: "uitest-weather-condition") ?? "clear") ?? .clear
        )
    }

    public func save() {
        @Dependency(\.defaultAppStorage) var defaults
        if let isEnabled {
            defaults.set(isEnabled, forKey: Self.enabledKey)
        } else {
            defaults.removeObject(forKey: Self.enabledKey)
        }
        defaults.set(daylight.rawValue, forKey: Self.daylightKey)
        defaults.set(condition.rawValue, forKey: Self.conditionKey)
    }

    /// Keep the existing failure fixture until a Debug weather choice replaces it.
    static var simulatesFailure: Bool {
        @Dependency(\.defaultAppStorage) var defaults
        return defaults.string(forKey: conditionKey) == nil
            && defaults.string(forKey: "uitest-weather-condition") == "failed"
    }
}
#endif
