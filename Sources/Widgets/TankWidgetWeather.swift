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


/// Hands the provider a forecast: the saved one while it is under an hour old, otherwise a
/// fresh fetch, saved for the reloads after it. A fetch that fails returns the saved
/// forecast, whatever its age, and the provider draws whatever of it still covers its
/// entries. Concurrent reloads in one extension process share one fetch.
actor TankWidgetWeatherSource {
    static let shared = TankWidgetWeatherSource()
    private static let logger = Logger(subsystem: "app.rjlabs.pixfin", category: "WidgetWeather")

    private var request: Task<TankWidgetForecast?, Never>?

    @MainActor
    static func isLocationAuthorized() -> Bool {
        CLLocationManager().isAuthorizedForWidgetUpdates
    }

    func forecast(now: Date = Date()) async -> TankWidgetForecast? {
        let saved = TankWidgetForecastStore.load()
        if let saved, !saved.needsRefetch(at: now) { return saved }

        let fetched: TankWidgetForecast?
        if let request {
            fetched = await request.value
        } else {
            let request = Task { await Self.fetchWithinDeadline() }
            self.request = request
            fetched = await request.value
            self.request = nil
            if let fetched { TankWidgetForecastStore.save(fetched) }
        }
        return fetched ?? saved
    }

    private static func fetchWithinDeadline() async -> TankWidgetForecast? {
        await withTaskGroup(of: TankWidgetForecast?.self) { group in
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

    private static func fetch() async -> TankWidgetForecast? {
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
            // The hours draw the timeline's later entries; the days carry each one's sunrise
            // and sunset, so the sky turns to dusk as the tank's does, tomorrow morning too.
            async let conditions = service.weather(
                for: CLLocation(latitude: location.latitude, longitude: location.longitude),
                including: .current, .hourly, .daily
            )
            let attribution = try await service.attribution
            async let mark = WeatherServiceImpl.attributionMark(at: attribution.combinedMarkDarkURL)
            async let lightMark = WeatherServiceImpl.attributionMark(at: attribution.combinedMarkLightURL)
            stage = "conditions"
            let (current, hourly, daily) = try await conditions
            stage = "attribution mark"
            let (attributionMark, attributionMarkLight) = try await (mark, lightMark)

            let now = Date()
            let calendar = Calendar.current
            let fetchHourEnd = calendar.dateInterval(of: .hour, for: now)?.end ?? now
            let horizonEnd = now.addingTimeInterval(TankWidgetForecast.horizon)
            return TankWidgetForecast(
                fetchedAt: now,
                current: .init(
                    date: now,
                    celsius: current.temperature.converted(to: .celsius).value,
                    condition: current.condition.description,
                    symbolName: current.symbolName,
                    sky: WeatherConditionMapper.sky(current.condition).rawValue,
                    isDaylight: current.isDaylight
                ),
                hours: hourly
                    .filter { $0.date >= fetchHourEnd && $0.date < horizonEnd }
                    .map { hour in
                        .init(
                            date: hour.date,
                            celsius: hour.temperature.converted(to: .celsius).value,
                            condition: hour.condition.description,
                            symbolName: hour.symbolName,
                            sky: WeatherConditionMapper.sky(hour.condition).rawValue,
                            isDaylight: hour.isDaylight
                        )
                    }
                    .sorted { $0.date < $1.date },
                days: daily.prefix(3).map { .init(date: $0.date, sunrise: $0.sun.sunrise, sunset: $0.sun.sunset) },
                attributionURL: attribution.legalPageURL,
                attributionMark: attributionMark,
                attributionMarkLight: attributionMarkLight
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
