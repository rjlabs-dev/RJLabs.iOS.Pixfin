import AppDependencies
import CoreLocation
import Foundation
import Models
import OSLog
import WeatherKit

enum TankWidgetWeatherState: Sendable {
    case hidden
    case unavailable
    case current(TankWidgetWeather)
}

struct TankWidgetWeather: Sendable {
    let temperature: Measurement<UnitTemperature>
    let condition: String
    let symbolName: String
    let expiresAt: Date
    let attributionURL: URL
    let attributionMark: Data
}

/// Coalesces reloads caused by step updates in the same extension process.
/// The display values are cached in memory and reused only while current.
actor TankWidgetWeatherSource {
    static let shared = TankWidgetWeatherSource()
    private static let logger = Logger(subsystem: "app.rjlabs.pixfin", category: "WidgetWeather")

    private var cached: TankWidgetWeather?
    private var request: Task<TankWidgetWeather?, Never>?

    @MainActor
    static func isLocationAuthorized() -> Bool {
        CLLocationManager().isAuthorizedForWidgetUpdates
    }

    func current() async -> TankWidgetWeather? {
        if let cached, cached.expiresAt > Date() { return cached }
        if let request { return await request.value }

        cached = nil
        let request = Task { await Self.fetchWithinDeadline() }
        self.request = request
        let weather = await request.value
        cached = weather
        self.request = nil
        return weather
    }

    private static func fetchWithinDeadline() async -> TankWidgetWeather? {
        await withTaskGroup(of: TankWidgetWeather?.self) { group in
            group.addTask { await Self.fetch() }
            group.addTask {
                do { try await Task.sleep(for: .seconds(15)) } catch { return nil }
                Self.logger.notice("Widget weather request timed out")
                return nil
            }
            let result = await group.next() ?? nil
            group.cancelAll()
            return result
        }
    }

    private static func fetch() async -> TankWidgetWeather? {
        let location: ApproximateLocation
        do {
            location = try await LocationServiceImpl().approximateWidgetLocation()
        } catch {
            if !Task.isCancelled {
                logger.notice("Widget location request failed (code \((error as NSError).code, privacy: .public))")
            }
            return nil
        }

        var stage = "attribution metadata"
        do {
            let service = WeatherKit.WeatherService.shared
            async let conditions = service.weather(
                for: CLLocation(latitude: location.latitude, longitude: location.longitude),
                including: .current
            )
            let attribution = try await service.attribution
            async let mark = WeatherServiceImpl.attributionMark(at: attribution.combinedMarkDarkURL)
            stage = "current conditions"
            let current = try await conditions
            stage = "attribution mark"
            let attributionMark = try await mark
            let now = Date()
            let expiresAt = min(current.metadata.expirationDate, now.addingTimeInterval(TankForecast.cacheLifetime))
            guard expiresAt > now else {
                logger.notice("WeatherKit returned expired conditions for the widget")
                return nil
            }

            return TankWidgetWeather(
                temperature: current.temperature,
                condition: current.condition.description,
                symbolName: current.symbolName,
                expiresAt: expiresAt,
                attributionURL: attribution.legalPageURL,
                attributionMark: attributionMark
            )
        } catch {
            if !Task.isCancelled {
                let failure = error as NSError
                logger.notice("Widget weather failed during \(stage, privacy: .public) (code \(failure.code, privacy: .public))")
            }
            return nil
        }
    }
}
