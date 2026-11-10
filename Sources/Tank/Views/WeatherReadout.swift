import Foundation
import Models
import SharedUI
import SwiftUI
import UIKit

/// Localized only at the rendering boundary, in the Tank catalog.
enum WeatherCopy {
    static func condition(_ condition: SkyCondition, night: Bool = false) -> String {
        let suffix = condition == .clear && night ? "clearNight" : condition.rawValue
        let key = "Tank.Weather.Condition.\(suffix)"
        return String(localized: String.LocalizationValue(key), bundle: .module)
    }

    static func forecastTime(_ date: Date, relativeTo now: Date, calendar: Calendar = .current) -> String {
        // Keep readable clock times such as 01:00 while using whole-hour precision.
        let roundedDate = calendar.dateInterval(of: .hour, for: date)?.start ?? date
        var format = Date.FormatStyle().hour().minute()
        format.calendar = calendar
        format.timeZone = calendar.timeZone
        if !calendar.isDate(roundedDate, inSameDayAs: now) {
            format = format.weekday(.abbreviated)
        }
        return roundedDate.formatted(format)
    }

    static func outlook(_ outlook: TankForecast.DryOutlook?, now: Date = .now, calendar: Calendar = .current) -> String? {
        switch outlook {
        case let .until(date):
            if calendar.startOfDay(for: date) == date {
                return String(localized: "Tank.Weather.DryUntilMidnight", bundle: .module)
            }
            return String(localized: "Tank.Weather.DryUntil \(forecastTime(date, relativeTo: now, calendar: calendar))", bundle: .module)
        case let .from(date):
            return String(localized: "Tank.Weather.DryFrom \(forecastTime(date, relativeTo: now, calendar: calendar))", bundle: .module)
        case nil: return nil
        }
    }

    static func summary(_ forecast: TankForecast, now: Date, spoken: Bool = false) -> String {
        let now = forecast.previewDate ?? now
        let condition = condition(forecast.condition, night: forecast.daylight(at: now) == .night)
        guard let outlook = outlook(forecast.dryOutlook(at: now), now: now) else { return condition }
        if spoken { return String(localized: "Tank.Weather.SpokenSummary \(condition) \(outlook)", bundle: .module) }
        return String(localized: "Tank.Weather.Summary \(condition) \(outlook)", bundle: .module)
    }

    static func temperature(_ temperature: Measurement<UnitTemperature>, spoken: Bool = false) -> String {
        temperature.formatted(.measurement(width: spoken ? .wide : .narrow, usage: .weather,
                                           hidesScaleName: !spoken,
                                           numberFormatStyle: .number.precision(.fractionLength(0))))
    }
}

struct WeatherReadout: View {
    let forecast: TankForecast
    let onTap: () -> Void
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let bright = forecast.daylight(at: forecast.previewDate ?? context.date) != .night && forecast.condition != .thunderstorm
            VStack(alignment: .trailing, spacing: 2) {
                Button(action: onTap) {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(verbatim: WeatherCopy.temperature(forecast.temperature))
                            .font(.system(size: 34, weight: .medium, design: .rounded))
                            .monospacedDigit()
                        Text(verbatim: WeatherCopy.summary(forecast, now: context.date))
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: String(
                    localized: "Tank.Weather.Accessibility \(WeatherCopy.temperature(forecast.temperature, spoken: true)) \(WeatherCopy.summary(forecast, now: context.date, spoken: true))", bundle: .module)))
                .accessibilityHint(Text("Tank.Weather.ForecastHint", bundle: .module))
                .accessibilityIdentifier(AccessibilityID.Tank.weatherReadout)
                WeatherAttributionView(attribution: forecast.attribution, bright: bright, compact: true)
            }
            .foregroundStyle(bright ? Color("Weather.Sky.Ink", bundle: .module) : .white)
        }
        // A suspended timeline can retain its last date. Start it again on return
        // so an expired dry window is not drawn while waiting for the next tick.
        .id(scenePhase == .active)
    }
}

/// The readout's place after a failed fetch: two lines and one button, the size of the
/// normal readout, so nothing around it moves. No Apple Weather mark, because no Apple
/// data is shown.
struct WeatherUnavailableReadout: View {
    let updating: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .trailing, spacing: 3) {
                Text("Tank.Weather.Unavailable", bundle: .sharedUI)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if updating {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                            .tint(Color("Weather.Sky.Ink", bundle: .module))
                        Text("Tank.Weather.Updating", bundle: .module)
                    }
                    .font(.subheadline.weight(.medium))
                } else {
                    Text("Tank.Weather.TapToRetry", bundle: .module)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            // The normal readout's height: a 34pt temperature, its summary and the mark.
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .bottomTrailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Taps are ignored while a retry runs; the reducer guards it too.
        .allowsHitTesting(!updating)
        .foregroundStyle(Color("Weather.Sky.Ink", bundle: .module))
        .accessibilityLabel(Text(verbatim: String(localized: "Tank.Weather.Unavailable", bundle: .sharedUI)))
        .accessibilityHint(updating
            ? Text(verbatim: "")
            : Text(verbatim: String(localized: "Tank.Weather.RetryHint", bundle: .module)))
        .accessibilityValue(updating
            ? Text(verbatim: String(localized: "Tank.Weather.Updating", bundle: .module))
            : Text(verbatim: ""))
        .accessibilityIdentifier(AccessibilityID.Tank.weatherUnavailable)
    }
}

struct WeatherAttributionView: View {
    let attribution: TankForecast.Attribution
    let bright: Bool
    var compact = false

    var body: some View {
        Link(destination: attribution.legalURL) {
            // Apple's variants name the background appearance, not the ink color.
            if let data = bright ? attribution.lightMark : attribution.darkMark,
               let mark = UIImage(data: data) {
                Image(uiImage: mark)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: compact ? 62 : 98, height: compact ? 12 : 20)
            } else {
                // DEBUG fixture: live forecasts always carry the marks supplied by Apple.
                HStack(spacing: 2) {
                    Image(systemName: "apple.logo")
                    Text(verbatim: "Weather")
                }
                .font(compact ? .system(size: 10) : .footnote)
            }
        }
        .accessibilityLabel(Text("Tank.Weather.Attribution", bundle: .module))
        .accessibilityIdentifier(AccessibilityID.Tank.weatherAttribution)
    }
}

struct TankForecastSheet: View {
    let forecast: TankForecast
    let onClose: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let now = forecast.previewDate ?? context.date
                List {
                    Section {
                        if let window = forecast.bestWalkingWindow(at: now) {
                            Label {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Tank.Weather.WalkingWindow", bundle: .module)
                                        .font(.headline)
                                    Text(verbatim: String(localized: "Tank.Weather.Window \(WeatherCopy.forecastTime(window.start, relativeTo: now)) \(WeatherCopy.forecastTime(window.end, relativeTo: now))", bundle: .module))
                                }
                            } icon: {
                                Image(systemName: "figure.walk").accessibilityHidden(true)
                            }
                        } else {
                            Text("Tank.Weather.NoDryWindow", bundle: .module)
                        }
                    }
                    Section {
                        ForEach(forecast.upcomingHours(at: now)) { hour in
                            let isNight = hour.isDaylight.map { !$0 } ?? (forecast.daylight(at: hour.date) == .night)
                            HStack(spacing: 12) {
                                Text(verbatim: WeatherCopy.forecastTime(hour.date, relativeTo: now))
                                    .frame(minWidth: 44, alignment: .leading)
                                Image(systemName: hour.condition == .clear && isNight ? "moon.fill" : hour.condition.symbol)
                                    .symbolRenderingMode(.multicolor)
                                    .accessibilityHidden(true)
                                Text(verbatim: WeatherCopy.condition(hour.condition, night: isNight))
                                Spacer()
                                Text(verbatim: WeatherCopy.temperature(hour.temperature))
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(verbatim: String(localized: "Tank.Weather.HourAccessibility \(WeatherCopy.forecastTime(hour.date, relativeTo: now)) \(WeatherCopy.condition(hour.condition, night: isNight)) \(WeatherCopy.temperature(hour.temperature, spoken: true))", bundle: .module)))
                        }
                    } header: {
                        Text("Tank.Weather.NextHours", bundle: .module)
                    }
                }
            }
            .id(scenePhase == .active)
            .safeAreaInset(edge: .bottom) {
                WeatherAttributionView(attribution: forecast.attribution, bright: colorScheme == .light)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .background(.background)
            }
            .navigationTitle(Text("Tank.Weather.ForecastTitle", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        onClose()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(Text("Tank.Weather.Close", bundle: .module))
                    .accessibilityIdentifier(AccessibilityID.Tank.forecastClose)
                }
            }
        }
        .accessibilityIdentifier(AccessibilityID.Tank.forecastSheet)
    }
}
