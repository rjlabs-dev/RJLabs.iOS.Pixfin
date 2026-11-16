#if os(iOS)
import AppDependencies
import Foundation
import Models
import Testing
import WeatherKit

@testable import Tank

struct TankWeatherRulesTests {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }
    static let start = Date(timeIntervalSince1970: 1_777_766_400)
    static func at(_ hour: Double) -> Date { calendar.startOfDay(for: start).addingTimeInterval(hour * 3600) }

    @Test(arguments: WeatherCondition.allCases)
    func everyWeatherKitCondition(condition: WeatherCondition) {
        let mapping: [SkyCondition: [WeatherCondition]] = [
            .clear: [.clear, .mostlyClear],
            .partlyCloudy: [.partlyCloudy],
            .cloudy: [.cloudy, .mostlyCloudy, .hot, .frigid, .breezy, .windy],
            .rain: [.drizzle, .rain, .heavyRain, .freezingDrizzle, .freezingRain, .sunShowers],
            .snow: [.snow, .heavySnow, .flurries, .sunFlurries, .blizzard, .blowingSnow, .sleet, .wintryMix, .hail],
            .thunderstorm: [.isolatedThunderstorms, .scatteredThunderstorms, .strongStorms, .thunderstorms, .tropicalStorm, .hurricane],
            .fog: [.foggy, .haze, .smoky, .blowingDust],
        ]
        #expect(mapping[WeatherConditionMapper.sky(condition)]?.contains(condition) == true)
    }

    @Test(arguments: [(5.0, TankForecast.Daylight.night), (6, .day), (12, .day), (19.49, .day),
                      (19.5, .dusk), (20, .dusk), (20.49, .dusk), (20.5, .night), (23, .night)])
    func daylightUsesSunEvents(hour: Double, expected: TankForecast.Daylight) {
        let forecast = Self.forecast()
        #expect(forecast.daylight(at: Self.at(hour)) == expected)
    }

    /// The tank's readout and the widget's sky both take their ink from this: dark
    /// over a day or dusk sky, white at night and under a storm's dark sky.
    @Test(arguments: [(12.0, SkyCondition.clear, true), (20, .rain, true), (23, .clear, false),
                      (12, .thunderstorm, false)])
    func skyIsBrightByDay(hour: Double, condition: SkyCondition, expected: Bool) {
        var forecast = Self.forecast()
        forecast.condition = condition
        #expect(forecast.skyIsBright(at: Self.at(hour)) == expected)
    }

    @Test(arguments: [false, true])
    func polarDaylight(isDaylight: Bool) {
        var forecast = Self.forecast()
        forecast.sunrise = nil; forecast.sunset = nil; forecast.isDaylight = isDaylight
        #expect(forecast.daylight(at: Self.at(12)) == (isDaylight ? .day : .night))
    }

    @Test("Dry until ends at the first wet hour; the threshold itself is wet")
    func dryUntil() {
        let forecast = Self.forecast(chances: [(12, 0.1), (13, 0.29), (14, TankForecast.dryThreshold), (15, 1)])
        #expect(forecast.dryOutlook(at: Self.at(12.5), calendar: Self.calendar) == .until(Self.at(14)))
        #expect(forecast.bestWalkingWindow(at: Self.at(12.5), calendar: Self.calendar) == DateInterval(start: Self.at(12.5), end: Self.at(14)))
    }

    @Test("A wet condition ends the dry window even below the chance threshold",
          arguments: [SkyCondition.rain, .snow, .thunderstorm])
    func lowChancePrecipitationEndsDryWindow(condition: SkyCondition) {
        var forecast = Self.forecast(chances: [(19, 0.1), (20, 0.1), (21, 0.1), (22, 0.1)])
        forecast.hours[2].condition = condition
        let now = Self.at(19.5)
        let wetHour = Self.at(21)

        #expect(forecast.dryOutlook(at: now, calendar: Self.calendar) == .until(wetHour))
        #expect(forecast.bestWalkingWindow(at: now, calendar: Self.calendar) == DateInterval(start: now, end: wetHour))
    }

    @Test("Dry from chooses the longest upcoming run, earliest on a tie")
    func dryFrom() {
        let forecast = Self.forecast(chances: [(12, 0.9), (13, 0.1), (14, 0.1), (15, 0.9), (16, 0.1), (17, 0.1)])
        #expect(forecast.dryOutlook(at: Self.at(12.5), calendar: Self.calendar) == .from(Self.at(13)))
    }

    @Test("Missing hours and invalid probabilities cannot promise a dry window within 24 hours")
    func noWindow() {
        let cases: [[(Double, Double)]] = [[(12, 1.0), (13, 0.3)], [], [(36, 0.0)], [(12, Double.nan)], [(12, -0.1)]]
        for chances in cases {
            let forecast = Self.forecast(chances: chances)
            #expect(forecast.dryOutlook(at: Self.at(12), calendar: Self.calendar) == nil)
        }
        let afterMidnight = Self.forecast(chances: [(24, 0.0)])
        #expect(afterMidnight.dryOutlook(at: Self.at(12), calendar: Self.calendar) == .from(Self.at(24)))

        let gaps = Self.forecast(chances: [(12, 0), (14, 0), (15, 0)])
        #expect(gaps.bestWalkingWindow(at: Self.at(12), calendar: Self.calendar) == DateInterval(start: Self.at(14), end: Self.at(16)))
    }

    @Test("Dry wording is absent without a window and uses a complete localized phrase")
    @MainActor
    func dryWording() {
        #expect(WeatherCopy.outlook(nil) == nil)
        #expect(WeatherCopy.outlook(.until(Self.at(14)))?.contains(Self.at(14).formatted(date: .omitted, time: .shortened)) == true)
        #expect(WeatherCopy.outlook(.from(Self.at(17)))?.contains(Self.at(17).formatted(date: .omitted, time: .shortened)) == true)
        let forecast = Self.forecast(chances: [(12, 1)])
        #expect(WeatherCopy.summary(forecast, now: Self.at(12)) == WeatherCopy.condition(.clear))
    }

    @Test("A dry forecast reaching midnight names midnight instead of showing 0:00")
    @MainActor
    func midnightWording() {
        let midnight = Self.at(24)
        let copy = WeatherCopy.outlook(.until(midnight), calendar: Self.calendar)
        #expect(copy != nil)
        #expect(copy?.contains(midnight.formatted(date: .omitted, time: .shortened)) == false)
    }

    static func forecast(chances: [(Double, Double)] = []) -> TankForecast {
        .init(fetchedAt: at(12), condition: .clear, temperature: .init(value: 18, unit: .celsius),
              sunrise: at(6), sunset: at(20), isDaylight: true,
              hours: chances.map { .init(date: at($0.0), condition: .clear, temperature: .init(value: 18, unit: .celsius), precipitationChance: $0.1) },
              attribution: .init(legalURL: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!))
    }
}
#endif
