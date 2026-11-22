#if os(iOS)
import CoreLocation
import Dependencies
import Foundation
import Models
import UIKit
import WeatherKit

public protocol WeatherService: Sendable {
    func forecast(at location: ApproximateLocation) async throws -> TankForecast
}

public struct WeatherServiceImpl: WeatherService {
    public init() {}

    public func forecast(at location: ApproximateLocation) async throws -> TankForecast {
        let service = WeatherKit.WeatherService.shared
        let point = CLLocation(latitude: location.latitude, longitude: location.longitude)
        async let weatherRequest = service.weather(for: point, including: .current, .hourly, .daily)
        let attribution = try await service.attribution
        // Keep the supplied marks in memory with the data. If attribution cannot load,
        // do not display unattributed weather. Nothing is written to a Pixfin store.
        async let darkRequest = Self.attributionMark(at: attribution.combinedMarkDarkURL)
        async let lightRequest = Self.attributionMark(at: attribution.combinedMarkLightURL)
        let (current, hourly, daily) = try await weatherRequest
        let (dark, light) = try await (darkRequest, lightRequest)
        let now = Date()
        let today = daily.first { Calendar.current.isDate($0.date, inSameDayAs: now) }
        return TankForecast(
            fetchedAt: now,
            condition: WeatherConditionMapper.sky(current.condition),
            temperature: current.temperature,
            windSpeed: current.wind.speed,
            sunrise: today?.sun.sunrise,
            sunset: today?.sun.sunset,
            isDaylight: current.isDaylight,
            // Retain the following days too; the model selects the next 24 hours at
            // display time instead of discarding tomorrow at a midnight boundary.
            hours: hourly.map {
                .init(date: $0.date, condition: WeatherConditionMapper.sky($0.condition),
                      temperature: $0.temperature, precipitationChance: $0.precipitationChance,
                      isDaylight: $0.isDaylight)
            },
            attribution: .init(legalURL: attribution.legalPageURL, darkMark: dark, lightMark: light)
        )
    }

    package static func attributionMark(at url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200, UIImage(data: data) != nil else {
            throw WeatherServiceError.unavailable
        }
        return data
    }
}

/// The only WeatherKit condition mapping, pure and independent of location or UI.
public enum WeatherConditionMapper {
    public static func sky(_ condition: WeatherKit.WeatherCondition) -> SkyCondition {
        switch condition {
        case .clear, .mostlyClear: .clear
        case .partlyCloudy: .partlyCloudy
        case .cloudy, .mostlyCloudy, .hot, .frigid, .breezy, .windy: .cloudy
        case .drizzle, .rain, .heavyRain, .freezingDrizzle, .freezingRain, .sunShowers: .rain
        case .flurries, .snow, .heavySnow, .blizzard, .blowingSnow, .sleet, .wintryMix, .sunFlurries, .hail: .snow
        case .isolatedThunderstorms, .scatteredThunderstorms, .strongStorms, .thunderstorms, .tropicalStorm, .hurricane: .thunderstorm
        case .foggy, .haze, .smoky, .blowingDust: .fog
        @unknown default: .cloudy
        }
    }
}

public enum WeatherServiceError: Error, Equatable, Sendable { case unavailable }

#if DEBUG
public struct MockWeatherService: WeatherService {
    public init() {}

    public func forecast(at location: ApproximateLocation) async throws -> TankForecast {
        let settings = DebugWeatherSettings.load()
        if DebugWeatherSettings.simulatesFailure {
            throw WeatherServiceError.unavailable
        }
        return Self.forecast(condition: settings.condition, daylight: settings.daylight)
    }

    public static func forecast(condition: SkyCondition, daylight: TankForecast.Daylight, now: Date = Date(), calendar: Calendar = .current) -> TankForecast {
        let start = calendar.startOfDay(for: now)
        let sunrise = calendar.date(byAdding: .hour, value: 6, to: start)!
        let sunset = calendar.date(byAdding: .hour, value: 20, to: start)!
        let preview = calendar.date(byAdding: .minute, value: daylight == .day ? 12 * 60 : daylight == .dusk ? 20 * 60 : 22 * 60, to: start)!
        return TankForecast(
            fetchedAt: now, previewDate: preview, condition: condition,
            temperature: .init(value: 18, unit: .celsius), sunrise: sunrise, sunset: sunset,
            isDaylight: daylight != .night,
            hours: (0..<48).map { offset in
                let hour = offset % 24
                let wet = condition.hasPrecipitation && hour < 17
                return .init(date: calendar.date(byAdding: .hour, value: offset, to: start)!,
                             condition: wet ? condition : .clear,
                             temperature: .init(value: Double(18 - abs(14 - hour) / 2), unit: .celsius),
                             precipitationChance: wet ? 0.8 : 0.1, isDaylight: (6..<20).contains(hour))
            },
            attribution: .init(legalURL: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!)
        )
    }
}
#endif

extension DependencyValues {
    public var weatherService: any WeatherService {
        get { self[WeatherServiceKey.self] }
        set { self[WeatherServiceKey.self] = newValue }
    }

    public enum WeatherServiceKey: DependencyKey {
        // Match LocationService: simulator development uses fixtures; real devices
        // use WeatherKit, including development builds.
        #if DEBUG && targetEnvironment(simulator)
        public static let liveValue: any WeatherService = MockWeatherService()
        #else
        public static let liveValue: any WeatherService = WeatherServiceImpl()
        #endif
    }
}
#endif
