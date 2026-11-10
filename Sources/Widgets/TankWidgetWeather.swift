import AppDependencies
import CoreLocation
import Foundation
import Models
import OSLog
import UIKit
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
    /// Apple's mark for dark grounds: the large tile's readout over the water, and
    /// the sky at night or in a storm.
    let attributionMark: Data
    /// Apple's mark for light grounds, for a readout over a day or dusk sky.
    let attributionMarkLight: Data
    /// What the sky draws, mapped as the tank maps it.
    let sky: SkyCondition
    let isDaylight: Bool
    let sunrise: Date?
    let sunset: Date?
    /// A made-up reading for a picture of the widget (the paywall's showcase), not Apple's
    /// data, so it draws its readout with no Apple Weather mark, which it has none of.
    var isIllustrative = false

    /// The tank's own forecast type, so the widget's sky is the tank's `WeatherSkyBand`.
    /// Held at `date`, the entry's instant: a widget is a still, and the sky has to
    /// be the one for the moment the entry stands for, not for when it was rendered.
    func forecast(at date: Date) -> TankForecast {
        TankForecast(
            fetchedAt: date,
            previewDate: date,
            condition: sky,
            temperature: temperature,
            sunrise: sunrise,
            sunset: sunset,
            isDaylight: isDaylight,
            hours: [],
            attribution: .init(legalURL: attributionURL, darkMark: attributionMark, lightMark: attributionMarkLight)
        )
    }
}

extension TankWidgetWeather {
    /// A clear, sunny day at `date`: the sun up three hours before it and setting six after,
    /// so the sky is a day's whatever the hour it is drawn at.
    static func illustrativeClearDay(at date: Date) -> TankWidgetWeather {
        TankWidgetWeather(
            temperature: Measurement(value: 22, unit: .celsius),
            condition: String(localized: "Widget.Weather.Illustrative.Clear", bundle: .module),
            symbolName: SkyCondition.clear.symbol,
            expiresAt: date.addingTimeInterval(TankForecast.cacheLifetime),
            attributionURL: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!,
            attributionMark: Data(),
            attributionMarkLight: Data(),
            sky: .clear,
            isDaylight: true,
            sunrise: date.addingTimeInterval(-3 * 3600),
            sunset: date.addingTimeInterval(6 * 3600),
            isIllustrative: true
        )
    }
}

extension TankWidgetEntry {
    /// The widget as a picture of it draws it, under a sunny sky: a made-up clear day rather
    /// than the reader's forecast, which a picture has no business fetching. The large tile
    /// shows it in its readout and the extra-large portrait tile as the tank's sky.
    public static func illustrativeSunny(date: Date, snapshot: WatchTankSnapshot, sprite: UIImage? = nil) -> TankWidgetEntry {
        TankWidgetEntry(
            date: date,
            snapshot: snapshot,
            sprite: sprite,
            weather: .current(.illustrativeClearDay(at: date))
        )
    }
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
            // Today's sunrise and sunset come with the daily forecast, so the sky can
            // turn to dusk as the tank's does rather than only day or night.
            async let conditions = service.weather(
                for: CLLocation(latitude: location.latitude, longitude: location.longitude),
                including: .current, .daily
            )
            let attribution = try await service.attribution
            async let mark = WeatherServiceImpl.attributionMark(at: attribution.combinedMarkDarkURL)
            async let lightMark = WeatherServiceImpl.attributionMark(at: attribution.combinedMarkLightURL)
            stage = "current conditions"
            let (current, daily) = try await conditions
            stage = "attribution mark"
            let (attributionMark, attributionMarkLight) = try await (mark, lightMark)
            let now = Date()
            let today = daily.first { Calendar.current.isDate($0.date, inSameDayAs: now) }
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
                attributionMark: attributionMark,
                attributionMarkLight: attributionMarkLight,
                sky: WeatherConditionMapper.sky(current.condition),
                isDaylight: current.isDaylight,
                sunrise: today?.sun.sunrise,
                sunset: today?.sun.sunset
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
