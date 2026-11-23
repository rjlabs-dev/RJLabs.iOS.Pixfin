import AppDependencies
import Foundation
import Models

/// The forecast the widget last fetched: the conditions at the time of the fetch and the
/// hours after it, saved to the App Group so it outlives the extension process.
///
/// WidgetKit ends the extension between reloads, so a reading held only in memory was gone
/// by the next one, and every reload fetched afresh: a new location fix and a WeatherKit
/// call each time, from a process with seconds to live. Any one of those failing put
/// "Weather unavailable" over the tile until a later reload happened to succeed, which on
/// a spent reload budget could be hours. Saved, one fetch draws a timeline for the next
/// hours (`TankWidgetProvider` makes an entry an hour from it), a reload inside the hour
/// reuses it, and a failed fetch keeps drawing it.
///
/// It is the forecast for each hour, not an old reading: an entry at 15:00 draws what
/// WeatherKit forecast for 15:00. Past `coverageEnd` it keeps drawing its last hour for up
/// to `overrun` while the reload it asked for is on its way: when that reload comes is
/// WidgetKit's call, and the tile reading "Weather unavailable" while it waited said the
/// weather had failed when nothing had. Past that, the tile does say unavailable rather than
/// hold a reading that old.
///
/// Only the widget reads and writes it. It holds no location: the coordinates the fetch
/// used are not kept.
struct TankWidgetForecast: Codable, Equatable, Sendable {

    /// One stretch of weather: the conditions at the fetch, or one forecast hour.
    struct Reading: Codable, Equatable, Sendable {
        /// When the stretch starts: the fetch for `current`, the top of the hour for an hour.
        var date: Date
        var celsius: Double
        /// WeatherKit's own localized description, in the language of the fetch.
        var condition: String
        var symbolName: String
        /// `SkyCondition`'s raw value, as mapped from WeatherKit at the fetch.
        var sky: String
        var isDaylight: Bool
    }

    /// One day's sun, so an entry after midnight draws the next morning's sunrise rather
    /// than today's.
    struct SunDay: Codable, Equatable, Sendable {
        /// Any instant in the day; matched to an entry by calendar day.
        var date: Date
        var sunrise: Date?
        var sunset: Date?
    }

    var fetchedAt: Date
    var current: Reading
    /// Forecast hours from the one after the fetch's, in time order.
    var hours: [Reading]
    var days: [SunDay]
    var attributionURL: URL
    /// Apple's mark for dark grounds.
    var attributionMark: Data
    /// Apple's mark for light grounds.
    var attributionMarkLight: Data

    /// How far past a fetch its forecast is drawn. Twelve hours is a day's waking stretch,
    /// which is about as long as a widget can go without a reload; a forecast further out
    /// than that is worth fetching again rather than drawing.
    static let horizon: TimeInterval = 12 * 3600

    /// How old a saved forecast may be before a reload fetches again. A reload inside the
    /// hour, which the app's step updates make often, draws the saved one instead of
    /// spending a location fix and a WeatherKit call on the same forecast.
    static let refetchAge: TimeInterval = 3600

    /// How long past `coverageEnd` the last hour stays up, waiting on the reload asked for
    /// there, before the tile reads "Weather unavailable".
    static let overrun: TimeInterval = 3 * 3600

    /// Whether a reload at `now` should fetch rather than draw this.
    func needsRefetch(at now: Date) -> Bool {
        now < fetchedAt || now.timeIntervalSince(fetchedAt) >= Self.refetchAge
    }

    /// The first instant this forecast has nothing to say about: the end of its last hour,
    /// at most `horizon` past the fetch. A forecast with no hours covers the hour it was
    /// fetched in.
    func coverageEnd(calendar: Calendar = .current) -> Date {
        let fetchHourEnd = Self.hourEnd(of: fetchedAt, calendar: calendar)
        let lastHourEnd = hours.last.map { $0.date.addingTimeInterval(3600) } ?? fetchHourEnd
        return min(fetchedAt.addingTimeInterval(Self.horizon), max(fetchHourEnd, lastHourEnd))
    }

    /// The stretch of weather that describes `date`: the fetched conditions up to the end
    /// of the fetch's hour (a clock turned back included), then the latest forecast hour
    /// that has started by `date`. So an hour the forecast left out draws the one before
    /// it, and past `coverageEnd` the last one stays up for `overrun`. `nil` after that.
    func reading(at date: Date, calendar: Calendar = .current) -> Reading? {
        guard date < overrunEnd(calendar: calendar) else { return nil }
        if date < Self.hourEnd(of: fetchedAt, calendar: calendar) { return current }
        return hours.last { $0.date <= date } ?? current
    }

    /// The first instant this forecast is no longer drawn at all: `overrun` past `coverageEnd`.
    func overrunEnd(calendar: Calendar = .current) -> Date {
        coverageEnd(calendar: calendar).addingTimeInterval(Self.overrun)
    }

    /// What the tile draws at `date`, or `nil` once this forecast is too old to draw.
    func weather(at date: Date, calendar: Calendar = .current) -> TankWidgetWeather? {
        guard let reading = reading(at: date, calendar: calendar) else { return nil }
        let sun = days.first { calendar.isDate($0.date, inSameDayAs: date) }
        return TankWidgetWeather(
            temperature: Measurement(value: reading.celsius, unit: .celsius),
            condition: reading.condition,
            symbolName: reading.symbolName,
            attributionURL: attributionURL,
            attributionMark: attributionMark,
            attributionMarkLight: attributionMarkLight,
            sky: SkyCondition(rawValue: reading.sky) ?? .cloudy,
            isDaylight: reading.isDaylight,
            sunrise: sun?.sunrise,
            sunset: sun?.sunset
        )
    }

    private static func hourEnd(of date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .hour, for: date)?.end ?? date.addingTimeInterval(3600)
    }
}

/// The widget's saved forecast, one file in the App Group container. The widget's alone:
/// the app neither reads nor writes it.
enum TankWidgetForecastStore {

    static let url = AppGroup.containerURL.appending(path: "widget-forecast.json")

    static func load() -> TankWidgetForecast? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(TankWidgetForecast.self, from: data)
    }

    static func save(_ forecast: TankWidgetForecast) {
        guard let data = try? JSONEncoder().encode(forecast) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
