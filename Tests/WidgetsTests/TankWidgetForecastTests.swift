import Foundation
import Models
import Testing

@testable import Widgets

/// Covers the widget's saved forecast and the timeline drawn from it.
///
/// Regression: the widget held its reading only in the extension's memory, which WidgetKit
/// ends between reloads, so every reload fetched afresh, and one failed fetch put "Weather
/// unavailable" over the tile until a later reload happened to succeed, which on a spent
/// reload budget could be hours. Now one fetch is saved, draws an entry for every hour it
/// covers, and a failed fetch keeps drawing it.
///
/// Regression: past the forecast's last hour the tile read "Weather unavailable" until the
/// reload it asked for came, which WidgetKit can put off for hours. Now the last hour stays
/// up for `TankWidgetForecast.overrun` while that reload is on its way.
///
/// Everything here is pure: the forecast is built in the test and handed to `plan`, so no
/// case touches the App Group file the live source saves to. A UTC calendar pins the hours.
struct TankWidgetForecastTests {

    private static let utc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    /// 10:20 UTC on day 3.
    private static let fetchedAt = Date(timeIntervalSince1970: 3 * 86_400 + 10 * 3_600 + 20 * 60)
    private static func at(hour: Int, minute: Int = 0, day: Int = 3) -> Date {
        Date(timeIntervalSince1970: TimeInterval(day * 86_400 + hour * 3_600 + minute * 60))
    }

    /// Fetched at 10:20 at 15 °C, with forecast hours from 11:00 on, each one degree warmer
    /// than the last (11:00 is 16 °C), `hourCount` of them.
    private static func forecast(hourCount: Int = 5, skipping skipped: Set<Int> = []) -> TankWidgetForecast {
        TankWidgetForecast(
            fetchedAt: fetchedAt,
            current: reading(at: fetchedAt, celsius: 15),
            hours: (0..<hourCount).filter { !skipped.contains($0) }.map { index in
                reading(at: at(hour: 11 + index), celsius: Double(16 + index))
            },
            days: [
                .init(date: at(hour: 0), sunrise: at(hour: 6), sunset: at(hour: 18)),
                .init(date: at(hour: 0, day: 4), sunrise: at(hour: 6, minute: 5, day: 4), sunset: at(hour: 18, day: 4)),
            ],
            attributionURL: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!,
            attributionMark: Data(),
            attributionMarkLight: Data()
        )
    }

    private static func reading(at date: Date, celsius: Double) -> TankWidgetForecast.Reading {
        .init(date: date, celsius: celsius, condition: "Cloudy", symbolName: "cloud.fill", sky: "cloudy", isDaylight: true)
    }

    private static func celsius(_ state: TankWidgetWeatherState) -> Double? {
        guard case let .current(weather) = state else { return nil }
        return weather.temperature.converted(to: .celsius).value
    }

    private static func isUnavailable(_ state: TankWidgetWeatherState) -> Bool {
        if case .unavailable = state { return true }
        return false
    }

    private static func isHidden(_ state: TankWidgetWeatherState) -> Bool {
        if case .hidden = state { return true }
        return false
    }

    private static func entry(at date: Date) -> TankWidgetEntry {
        TankWidgetEntry(date: date, snapshot: .empty)
    }

    // MARK: - The saved forecast

    @Test("the fetched conditions describe the rest of the fetch's hour, each forecast hour its own")
    func readingsFollowTheHour() {
        let forecast = Self.forecast()
        #expect(forecast.reading(at: Self.at(hour: 10, minute: 59), calendar: Self.utc)?.celsius == 15.0)
        #expect(forecast.reading(at: Self.at(hour: 11), calendar: Self.utc)?.celsius == 16.0)
        #expect(forecast.reading(at: Self.at(hour: 13, minute: 30), calendar: Self.utc)?.celsius == 18.0)
    }

    @Test("an hour the forecast left out draws the one before it, and the last hour stays up three hours past the end")
    func readingsOutsideTheForecastHoldTheLastOne() {
        let forecast = Self.forecast(hourCount: 5, skipping: [2])
        // A clock turned back before the fetch draws the fetched conditions.
        #expect(forecast.reading(at: Self.at(hour: 10), calendar: Self.utc)?.celsius == 15.0)
        // 13:00 was left out: 12:00's reading holds.
        #expect(forecast.reading(at: Self.at(hour: 13, minute: 10), calendar: Self.utc)?.celsius == 17.0)
        // Five hours from 11:00 end at 16:00; 15:00's reading holds until 19:00.
        #expect(forecast.coverageEnd(calendar: Self.utc) == Self.at(hour: 16))
        #expect(forecast.reading(at: Self.at(hour: 16), calendar: Self.utc)?.celsius == 20.0)
        #expect(forecast.reading(at: Self.at(hour: 18, minute: 59), calendar: Self.utc)?.celsius == 20.0)
        #expect(forecast.reading(at: Self.at(hour: 19), calendar: Self.utc) == nil)
    }

    @Test("a forecast is drawn at most twelve hours past its fetch")
    func coverageIsCappedAtTheHorizon() {
        let forecast = Self.forecast(hourCount: 24)
        #expect(forecast.coverageEnd(calendar: Self.utc) == Self.fetchedAt.addingTimeInterval(12 * 3_600))
    }

    @Test("a forecast with no hours covers only the hour it was fetched in")
    func noHoursCoversTheFetchHour() {
        #expect(Self.forecast(hourCount: 0).coverageEnd(calendar: Self.utc) == Self.at(hour: 11))
    }

    @Test("a reload inside the hour draws the saved forecast; an hour on, or a clock turned back, fetches")
    func refetchAge() {
        let forecast = Self.forecast()
        #expect(!forecast.needsRefetch(at: Self.fetchedAt.addingTimeInterval(59 * 60)))
        #expect(forecast.needsRefetch(at: Self.fetchedAt.addingTimeInterval(60 * 60)))
        #expect(forecast.needsRefetch(at: Self.fetchedAt.addingTimeInterval(-60)))
    }

    @Test("an hour after midnight draws that day's sunrise, not the day of the fetch's")
    func sunFollowsTheEntrysDay() {
        let forecast = Self.forecast(hourCount: 12)
        let weather = forecast.weather(at: Self.at(hour: 21), calendar: Self.utc)
        #expect(weather?.sunrise == Self.at(hour: 6))
        let tomorrow = TankWidgetForecast(
            fetchedAt: Self.at(hour: 23, minute: 30),
            current: Self.reading(at: Self.at(hour: 23, minute: 30), celsius: 10),
            hours: [Self.reading(at: Self.at(hour: 0, day: 4), celsius: 9)],
            days: Self.forecast().days,
            attributionURL: Self.forecast().attributionURL,
            attributionMark: Data(),
            attributionMarkLight: Data()
        )
        #expect(tomorrow.weather(at: Self.at(hour: 0, minute: 30, day: 4), calendar: Self.utc)?.sunrise
                == Self.at(hour: 6, minute: 5, day: 4))
    }

    // MARK: - The timeline

    @Test("with weather, an entry every hour the forecast covers, each with its own hour's weather")
    func hourlyEntries() {
        let now = Self.at(hour: 10, minute: 40)
        let plan = TankWidgetProvider.plan(
            for: Self.entry(at: now), forecast: Self.forecast(), refreshesWeather: true,
            fallback: nil, calendar: Self.utc
        )
        let dates = plan.entries.map(\.date)
        #expect(dates == [now] + (11...15).map { Self.at(hour: $0) } + [Self.at(hour: 19), Self.at(hour: 0, day: 4)])
        #expect(plan.entries.prefix(6).map { Self.celsius($0.weather) } == [15.0, 16.0, 17.0, 18.0, 19.0, 20.0])
    }

    @Test("where the forecast runs out it asks for a reload, and holds its last hour three hours before saying unavailable")
    func forecastRunningOutHoldsTheLastHour() {
        let plan = TankWidgetProvider.plan(
            for: Self.entry(at: Self.at(hour: 10, minute: 40)), forecast: Self.forecast(),
            refreshesWeather: true, fallback: nil, calendar: Self.utc
        )
        #expect(plan.reloadAfter == Self.at(hour: 16))
        // No entry at 16:00: the 15:00 entry's 20 °C stays up while the reload is on its way.
        #expect(!plan.entries.contains { $0.date == Self.at(hour: 16) })
        let overrunEnd = plan.entries.first { $0.date == Self.at(hour: 19) }
        #expect(overrunEnd.map { Self.isUnavailable($0.weather) } == true)
        #expect(Self.isUnavailable(plan.entries.last!.weather))
    }

    @Test("a failed fetch just past the forecast's end draws its last hour, not unavailable")
    func failedFetchJustPastTheEndHoldsTheLastHour() {
        // The reload asked for at 16:00 came at 16:30, and its fetch failed.
        let now = Self.at(hour: 16, minute: 30)
        let plan = TankWidgetProvider.plan(
            for: Self.entry(at: now), forecast: Self.forecast(), refreshesWeather: true,
            fallback: nil, calendar: Self.utc
        )
        #expect(plan.entries.map(\.date) == [now, Self.at(hour: 19), Self.at(hour: 0, day: 4)])
        #expect(plan.entries.first.map { Self.celsius($0.weather) } == 20.0)
        #expect(Self.isUnavailable(plan.entries[1].weather))
    }

    @Test("a saved forecast from an earlier reload still draws the hours it covers")
    func olderForecastDrawsTheHoursLeft() {
        // A fetch that failed at 13:30 hands back the 10:20 forecast.
        let now = Self.at(hour: 13, minute: 30)
        let plan = TankWidgetProvider.plan(
            for: Self.entry(at: now), forecast: Self.forecast(), refreshesWeather: true,
            fallback: nil, calendar: Self.utc
        )
        #expect(plan.entries.first.map { Self.celsius($0.weather) } == 18.0)
        #expect(plan.entries.first { $0.date == Self.at(hour: 15) }.map { Self.celsius($0.weather) } == 20.0)
    }

    @Test("a forecast reaching past midnight draws the midnight entry and asks for a reload there")
    func forecastPastMidnight() {
        let late = TankWidgetForecast(
            fetchedAt: Self.at(hour: 22, minute: 10),
            current: Self.reading(at: Self.at(hour: 22, minute: 10), celsius: 12),
            hours: [23, 24, 25].map { Self.reading(at: Self.at(hour: $0), celsius: Double($0 - 12)) },
            days: Self.forecast().days,
            attributionURL: Self.forecast().attributionURL,
            attributionMark: Data(),
            attributionMarkLight: Data()
        )
        let plan = TankWidgetProvider.plan(
            for: Self.entry(at: Self.at(hour: 22, minute: 10)), forecast: late, refreshesWeather: true,
            fallback: nil, calendar: Self.utc
        )
        #expect(plan.entries.map(\.date) == [Self.at(hour: 22, minute: 10), Self.at(hour: 23), Self.at(hour: 0, day: 4)])
        #expect(plan.entries.last.map { Self.celsius($0.weather) } == 12.0)
        #expect(plan.reloadAfter == Self.at(hour: 0, day: 4))
    }

    @Test("with weather wanted and no forecast at all, unavailable, and a reload asked for an hour on")
    func noForecast() {
        let now = Self.at(hour: 10, minute: 40)
        let plan = TankWidgetProvider.plan(
            for: Self.entry(at: now), forecast: nil, refreshesWeather: true, fallback: nil, calendar: Self.utc
        )
        #expect(plan.entries.map(\.date) == [now, Self.at(hour: 0, day: 4)])
        #expect(plan.entries.allSatisfy { Self.isUnavailable($0.weather) })
        #expect(plan.reloadAfter == Self.at(hour: 11, minute: 40))
    }

    @Test("without weather, now and midnight, reloaded after midnight")
    func noWeather() {
        let now = Self.at(hour: 10, minute: 40)
        let plan = TankWidgetProvider.plan(
            for: Self.entry(at: now), forecast: nil, refreshesWeather: false, fallback: nil, calendar: Self.utc
        )
        #expect(plan.entries.map(\.date) == [now, Self.at(hour: 0, day: 4)])
        #expect(plan.entries.allSatisfy { Self.isHidden($0.weather) })
        #expect(plan.reloadAfter == Self.at(hour: 0, day: 4))
    }

    @Test("the portrait tile with no location access keeps its neutral sky to midnight")
    func noLocationAccessKeepsTheFallback() {
        let plan = TankWidgetProvider.plan(
            for: Self.entry(at: Self.at(hour: 10, minute: 40)), forecast: nil, refreshesWeather: false,
            fallback: .unavailable, calendar: Self.utc
        )
        #expect(plan.entries.allSatisfy { Self.isUnavailable($0.weather) })
        #expect(plan.reloadAfter == Self.at(hour: 0, day: 4))
    }
}
