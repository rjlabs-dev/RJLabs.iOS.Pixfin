import Foundation

/// Weather kept in memory on the phone. No location, persistence or analytics payload.
public struct TankForecast: Equatable, Sendable {
    public var fetchedAt: Date
    /// DEBUG previews hold their clock here; live forecasts always follow the real clock.
    public var previewDate: Date?
    public var condition: SkyCondition
    public var temperature: Measurement<UnitTemperature>
    public var sunrise: Date?
    public var sunset: Date?
    public var isDaylight: Bool
    public var hours: [Hour]
    public var attribution: Attribution

    public struct Hour: Equatable, Sendable, Identifiable {
        public var date: Date
        public var condition: SkyCondition
        public var temperature: Measurement<UnitTemperature>
        public var precipitationChance: Double
        public var id: Date { date }

        public init(date: Date, condition: SkyCondition, temperature: Measurement<UnitTemperature>, precipitationChance: Double) {
            self.date = date
            self.condition = condition
            self.temperature = temperature
            self.precipitationChance = precipitationChance
        }
    }

    public struct Attribution: Equatable, Sendable {
        public var legalURL: URL
        public var darkMark: Data?
        public var lightMark: Data?

        public init(legalURL: URL, darkMark: Data? = nil, lightMark: Data? = nil) {
            self.legalURL = legalURL
            self.darkMark = darkMark
            self.lightMark = lightMark
        }
    }

    public init(fetchedAt: Date, previewDate: Date? = nil, condition: SkyCondition,
                temperature: Measurement<UnitTemperature>, sunrise: Date?, sunset: Date?,
                isDaylight: Bool, hours: [Hour], attribution: Attribution) {
        self.fetchedAt = fetchedAt
        self.previewDate = previewDate
        self.condition = condition
        self.temperature = temperature
        self.sunrise = sunrise
        self.sunset = sunset
        self.isDaylight = isDaylight
        self.hours = hours
        self.attribution = attribution
    }

    public static let cacheLifetime: TimeInterval = 30 * 60
    /// A chance below 30% is the sole definition of a dry forecast hour.
    public static let dryThreshold = 0.30

    public func isStale(at now: Date) -> Bool {
        now.timeIntervalSince(fetchedAt) >= Self.cacheLifetime || now < fetchedAt
    }

    public enum Daylight: String, CaseIterable, Sendable { case day, dusk, night }

    public func daylight(at date: Date) -> Daylight {
        guard let sunrise, let sunset, sunrise < sunset else {
            // At polar latitudes a sun event may be absent. WeatherKit still says whether
            // it is daylight; inventing sunrise or sunset would be misleading.
            return isDaylight ? .day : .night
        }
        let twilight: TimeInterval = 30 * 60
        if date >= sunrise && date < sunset.addingTimeInterval(-twilight) { return .day }
        if date >= sunset.addingTimeInterval(-twilight) && date < sunset.addingTimeInterval(twilight) { return .dusk }
        return .night
    }

    /// The longest contiguous dry interval remaining today, earliest on a tie. Missing
    /// hours break a window; neither missing data nor tomorrow can promise a dry walk.
    public func bestWalkingWindow(at date: Date, calendar: Calendar = .current) -> DateInterval? {
        let now = previewDate ?? date
        guard let day = calendar.dateInterval(of: .day, for: now) else { return nil }
        var windows: [DateInterval] = []
        for hour in hours.sorted(by: { $0.date < $1.date }) {
            let end = min(hour.date.addingTimeInterval(3600), day.end)
            let start = max(hour.date, now)
            guard start < end, hour.date < day.end, end > day.start,
                  hour.precipitationChance.isFinite,
                  (0..<Self.dryThreshold).contains(hour.precipitationChance) else { continue }
            if let last = windows.last, last.end == start {
                windows[windows.count - 1] = DateInterval(start: last.start, end: end)
            } else {
                windows.append(DateInterval(start: start, end: end))
            }
        }
        return windows.max { left, right in
            left.duration == right.duration ? left.start > right.start : left.duration < right.duration
        }
    }

    public enum DryOutlook: Equatable, Sendable {
        case until(Date)
        case from(Date)
    }

    public func dryOutlook(at date: Date, calendar: Calendar = .current) -> DryOutlook? {
        let now = previewDate ?? date
        guard let window = bestWalkingWindow(at: now, calendar: calendar) else { return nil }
        return window.start <= now ? .until(window.end) : .from(window.start)
    }
}

public enum SkyCondition: String, CaseIterable, Sendable {
    case clear, partlyCloudy, cloudy, rain, snow, thunderstorm, fog

    public var symbol: String {
        switch self {
        case .clear: "sun.max.fill"
        case .partlyCloudy: "cloud.sun.fill"
        case .cloudy: "cloud.fill"
        case .rain: "cloud.rain.fill"
        case .snow: "cloud.snow.fill"
        case .thunderstorm: "cloud.bolt.rain.fill"
        case .fog: "cloud.fog.fill"
        }
    }
}
