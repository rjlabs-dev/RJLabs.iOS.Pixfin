import Foundation

/// Weather kept in memory on the phone. No location, persistence or analytics payload.
public struct TankForecast: Equatable, Sendable {
    public var fetchedAt: Date
    /// DEBUG previews hold their clock here, and so does the home-screen widget, which
    /// draws one still for each timeline entry's instant. The tank's live forecasts
    /// always follow the real clock.
    public var previewDate: Date?
    public var condition: SkyCondition
    public var temperature: Measurement<UnitTemperature>
    /// The sustained wind now, where the source supplies one (WeatherKit does; the widget's
    /// still and the previews have none).
    public var windSpeed: Measurement<UnitSpeed>?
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
        /// Supplied per hour so tomorrow's sky does not reuse today's sun events.
        public var isDaylight: Bool?
        public var id: Date { date }

        public init(date: Date, condition: SkyCondition, temperature: Measurement<UnitTemperature>, precipitationChance: Double, isDaylight: Bool? = nil) {
            self.date = date
            self.condition = condition
            self.temperature = temperature
            self.precipitationChance = precipitationChance
            self.isDaylight = isDaylight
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
                temperature: Measurement<UnitTemperature>, windSpeed: Measurement<UnitSpeed>? = nil,
                sunrise: Date?, sunset: Date?,
                isDaylight: Bool, hours: [Hour], attribution: Attribution) {
        self.fetchedAt = fetchedAt
        self.previewDate = previewDate
        self.condition = condition
        self.temperature = temperature
        self.windSpeed = windSpeed
        self.sunrise = sunrise
        self.sunset = sunset
        self.isDaylight = isDaylight
        self.hours = hours
        self.attribution = attribution
    }

    public static let cacheLifetime: TimeInterval = 30 * 60
    public static let lookaheadHours = 24
    /// A dry forecast hour must have a chance below 30% and a dry condition.
    public static let dryThreshold = 0.30

    public func isStale(at now: Date, calendar: Calendar = .current) -> Bool {
        now.timeIntervalSince(fetchedAt) >= Self.cacheLifetime || now < fetchedAt
            || !calendar.isDate(fetchedAt, inSameDayAs: now)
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

    /// Whether the sky drawn for `date` is light enough to take dark ink: a day or
    /// dusk sky, unless a thunderstorm darkens it. The tank's readout and the
    /// widget's both read it, so the type over the sky changes at the same moment.
    public func skyIsBright(at date: Date) -> Bool {
        daylight(at: date) != .night && condition != .thunderstorm
    }

    /// Only the current hour and the next 24 hours can describe an upcoming walk.
    /// Keep tomorrow's hours so a forecast fetched before midnight remains useful after it.
    public func upcomingHours(at date: Date, calendar: Calendar = .current) -> [Hour] {
        let now = previewDate ?? date
        guard let end = forecastEnd(at: now, calendar: calendar) else { return [] }
        return hours.filter { $0.date.addingTimeInterval(3600) > now && $0.date < end }
            .sorted { $0.date < $1.date }
    }

    private func forecastEnd(at now: Date, calendar: Calendar) -> Date? {
        // End on a forecast-hour boundary rather than carrying the current minute
        // into tomorrow's dry-until time or including a tiny final partial hour.
        guard let hour = calendar.dateInterval(of: .hour, for: now) else { return nil }
        return calendar.date(byAdding: .hour, value: Self.lookaheadHours, to: hour.start)
    }

    /// Remaining contiguous dry intervals, in time order. Past hours and gaps in the
    /// forecast cannot extend a window, including when it crosses midnight.
    private func dryWindows(at date: Date, calendar: Calendar) -> [DateInterval] {
        let now = previewDate ?? date
        guard let horizon = forecastEnd(at: now, calendar: calendar) else { return [] }
        var windows: [DateInterval] = []
        for hour in upcomingHours(at: now, calendar: calendar) {
            let end = min(hour.date.addingTimeInterval(3600), horizon)
            let start = max(hour.date, now)
            guard start < end, !hour.condition.hasPrecipitation, hour.precipitationChance.isFinite,
                  (0..<Self.dryThreshold).contains(hour.precipitationChance) else { continue }
            if let last = windows.last, last.end == start {
                windows[windows.count - 1] = DateInterval(start: last.start, end: end)
            } else {
                windows.append(DateInterval(start: start, end: end))
            }
        }
        return windows
    }

    /// The longest dry interval in the upcoming forecast, earliest on a tie.
    public func bestWalkingWindow(at date: Date, calendar: Calendar = .current) -> DateInterval? {
        dryWindows(at: date, calendar: calendar).max { left, right in
            left.duration == right.duration ? left.start > right.start : left.duration < right.duration
        }
    }

    public enum DryOutlook: Equatable, Sendable {
        case until(Date)
        case from(Date)
    }

    public func dryOutlook(at date: Date, calendar: Calendar = .current) -> DryOutlook? {
        let now = previewDate ?? date
        // The summary describes the current or next dry spell, even if a longer one
        // exists later. Clipping to now above also rules out an expired "until" time.
        guard let window = dryWindows(at: now, calendar: calendar).first else { return nil }
        return window.start <= now ? .until(window.end) : .from(window.start)
    }
}

public enum SkyCondition: String, CaseIterable, Sendable {
    case clear, partlyCloudy, cloudy, rain, snow, thunderstorm, fog

    package var hasPrecipitation: Bool {
        switch self {
        case .rain, .snow, .thunderstorm: true
        case .clear, .partlyCloudy, .cloudy, .fog: false
        }
    }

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
