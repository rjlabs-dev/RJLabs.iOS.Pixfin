import Foundation
import SharedUI
import SwiftUI

/// Fixed clear-weather examples for onboarding and the paywall's seasonal photographs.
/// They don't request location or change with the reader's current hour.
public enum CompanionTankWeather: Equatable, Sendable {
    case clearDay
    case clearDusk
    case clearNight

    var palettePrefix: String {
        switch self {
        case .clearDay: "Day"
        case .clearDusk: "Dusk"
        case .clearNight: "Night"
        }
    }
}

/// The sample sky, drawn to the tank's weather measurements.
struct OnboardingConceptWeatherSky: View {
    // Pure geometry shared with layout helpers outside the view's main-actor context.
    nonisolated static let skyHeight: CGFloat = 150

    /// The sky's height on `chrome`'s screen: 196 pt on an open iPhone Duo held upright,
    /// the tank's own `WeatherSkyMetrics`, restated because Onboarding cannot import Tank.
    /// The Duo's status bar is a cluster in the top-right corner reaching about 70 pt
    /// down, and at 150 pt the readout drew its temperature under the ring.
    nonisolated static func skyHeight(in chrome: OnboardingConceptChrome) -> CGFloat {
        if chrome.statusBar == .duo(.open), chrome.screen.height > chrome.screen.width {
            return 196
        }
        return skyHeight
    }

    /// Where the water starts, under the waterline's middle.
    nonisolated static func waterTop(in chrome: OnboardingConceptChrome) -> CGFloat {
        skyHeight(in: chrome) - 6
    }

    /// The band the sky and its waterline are drawn in.
    nonisolated static func height(in chrome: OnboardingConceptChrome) -> CGFloat {
        waterTop(in: chrome) + OnboardingConceptWaterline.height
    }

    let weather: CompanionTankWeather
    let reduceMotion: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.pixfinTankParticlesEnabled) private var particlesEnabled

    private var animates: Bool {
        !reduceMotion && particlesEnabled && scenePhase == .active
    }

    nonisolated static func orbFrame(in size: CGSize) -> CGRect {
        CGRect(x: 40, y: max(42, size.height * 0.43), width: 46, height: 46)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animates)) { context in
            let phase = animates ? -WeatherClock.elapsed(at: context.date) * .pi * 2 / 4 : 0
            ZStack {
                LinearGradient(
                    colors: [color("\(weather.palettePrefix)Top"), color("\(weather.palettePrefix)Bottom")],
                    startPoint: .top,
                    endPoint: .bottom
                )
                Canvas { context, size in
                    let orb = Self.orbFrame(in: size)
                    if weather == .clearNight {
                        context.fill(
                            Path(ellipseIn: orb.insetBy(dx: -22, dy: -22)),
                            with: .radialGradient(
                                Gradient(stops: [
                                    .init(color: .white.opacity(0.12), location: 0),
                                    .init(color: .white.opacity(0.04), location: 0.55),
                                    .init(color: .clear, location: 1),
                                ]),
                                center: CGPoint(x: orb.midX, y: orb.midY), startRadius: 0, endRadius: 45
                            )
                        )
                        context.drawLayer { moon in
                            moon.clip(to: Path(ellipseIn: orb))
                            var crescent = Path(ellipseIn: orb)
                            crescent.addEllipse(in: orb.offsetBy(dx: 14, dy: -9))
                            moon.fill(crescent, with: .color(.white.opacity(0.92)), style: FillStyle(eoFill: true))
                        }
                        for index in 0..<18 {
                            let x = CGFloat((index * 71 + 14) % 307) / 307 * size.width
                            let y = CGFloat((index * 43 + 9) % 101) / 101 * size.height
                            context.fill(
                                Path(ellipseIn: CGRect(x: x, y: y, width: 1.6, height: 1.6)),
                                with: .color(.white.opacity(0.55))
                            )
                        }
                    } else {
                        context.fill(
                            Path(ellipseIn: orb.insetBy(dx: -16, dy: -16)),
                            with: .color(color("Sun").opacity(0.18))
                        )
                        context.fill(Path(ellipseIn: orb), with: .color(color("Sun")))
                    }
                }
            }
            .mask(OnboardingConceptSkyClip(phase: phase))
            .overlay(alignment: .bottom) {
                OnboardingConceptWaterline(phase: phase)
                    .stroke(.white.opacity(weather == .clearNight ? 0.28 : 0.65),
                            lineWidth: weather == .clearNight ? 1 : 2)
                    .frame(height: OnboardingConceptWaterline.height)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func color(_ name: String) -> Color {
        Color("Onboarding.Concept.Sky.\(name)", bundle: .module)
    }
}

private struct OnboardingConceptWaterline: Shape {
    nonisolated static let height: CGFloat = 10
    var phase: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for step in 0...100 {
            let fraction = CGFloat(step) / 100
            let point = CGPoint(
                x: rect.minX + fraction * rect.width,
                y: rect.midY + CGFloat(sin(Double(fraction) * .pi * 8 + phase)) * 3
            )
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

private struct OnboardingConceptSkyClip: Shape {
    let phase: Double

    func path(in rect: CGRect) -> Path {
        let surface = CGRect(
            x: rect.minX,
            y: rect.maxY - OnboardingConceptWaterline.height,
            width: rect.width,
            height: OnboardingConceptWaterline.height
        )
        var path = OnboardingConceptWaterline(phase: phase).path(in: surface)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

/// A sample forecast, localized and formatted like the tank's readout.
struct OnboardingConceptWeatherReadout: View {
    let weather: CompanionTankWeather
    let now: Date
    let calendar: Calendar

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            VStack(alignment: .trailing, spacing: 1) {
                Text(verbatim: temperature)
                    .font(.system(size: 34, weight: .medium, design: .rounded))
                    .monospacedDigit()
                summary
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            HStack(spacing: 2) {
                Image(systemName: "apple.logo")
                Text(verbatim: "Weather")
            }
            .font(.system(size: 10))
        }
        .foregroundStyle(weather == .clearNight ? .white : Color("Onboarding.Concept.Sky.Ink", bundle: .module))
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var summary: Text {
        if weather == .clearNight {
            return Text("Onboarding.Concept.Phone.Weather.ClearUntil \(dryUntil)", bundle: .module)
        }
        return Text("Onboarding.Concept.Phone.Weather.SunnyUntil \(dryUntil)", bundle: .module)
    }

    private var temperature: String {
        Measurement(value: 18, unit: UnitTemperature.celsius).formatted(
            .measurement(
                width: .narrow,
                usage: .weather,
                hidesScaleName: true,
                numberFormatStyle: .number.precision(.fractionLength(0))
            )
        )
    }

    private var dryUntil: String {
        let day = weather == .clearNight ? calendar.date(byAdding: .day, value: 1, to: now) ?? now : now
        let hour = weather == .clearDusk ? 20 : 12
        let date = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
        var format = Date.FormatStyle().hour().minute()
        format.calendar = calendar
        format.timeZone = calendar.timeZone
        if weather == .clearNight {
            format = format.weekday(.abbreviated)
        }
        return date.formatted(format)
    }
}

/// The same five shafts as the tank's sunny weather, below the surface and behind the creature.
struct OnboardingConceptSunRays: View {
    private let rays: [(start: CGFloat, width: CGFloat, end: CGFloat, reach: CGFloat, opacity: Double)] = [
        (0.025, 0.025, 0.26, 0.56, 0.11),
        (0.085, 0.068, 0.43, 0.84, 0.29),
        (0.177, 0.018, 0.46, 0.64, 0.13),
        (0.260, 0.052, 0.66, 0.88, 0.28),
        (0.338, 0.021, 0.72, 0.70, 0.10),
    ]

    var body: some View {
        Canvas { context, size in
            let tint = Color("Onboarding.Concept.Sky.Rays", bundle: .module)
            for ray in rays {
                let depth = size.height * ray.reach
                let lowerWidth = ray.width * 1.4
                var shaft = Path()
                shaft.move(to: CGPoint(x: size.width * ray.start, y: 0))
                shaft.addLine(to: CGPoint(x: size.width * (ray.start + ray.width), y: 0))
                shaft.addLine(to: CGPoint(x: size.width * ray.end, y: depth))
                shaft.addLine(to: CGPoint(x: size.width * (ray.end - lowerWidth), y: depth))
                shaft.closeSubpath()
                context.fill(shaft, with: .linearGradient(
                    Gradient(stops: [
                        .init(color: tint.opacity(ray.opacity), location: 0),
                        .init(color: tint.opacity(ray.opacity * 0.78), location: 0.35),
                        .init(color: tint.opacity(ray.opacity * 0.20), location: 0.75),
                        .init(color: .clear, location: 1),
                    ]),
                    startPoint: CGPoint(x: size.width * (ray.start + ray.width / 2), y: 0),
                    endPoint: CGPoint(x: size.width * (ray.end - lowerWidth / 2), y: depth)
                ))
            }
        }
        .blur(radius: 3)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// The tank's soft moonbeam, aligned with the moon above the surface.
struct OnboardingConceptMoonbeam: View {
    /// How tall the sky above it is, so the beam leaves the moon wherever it hangs.
    var skyHeight: CGFloat = OnboardingConceptWeatherSky.skyHeight

    var body: some View {
        Canvas { context, size in
            let orb = OnboardingConceptWeatherSky.orbFrame(
                in: CGSize(width: size.width, height: skyHeight)
            )
            let slant: CGFloat = 0.32
            let entryX = orb.midX + (skyHeight - 6 - orb.midY) * slant
            let depth = size.height * 0.52
            let endX = entryX + depth * slant
            let lowerHalfWidth = min(60, size.width * 0.12)
            let tint = Color("Onboarding.Concept.Sky.Moonbeam", bundle: .module)
            let opacity = 0.14
            var shaft = Path()
            shaft.move(to: CGPoint(x: entryX - 12, y: 0))
            shaft.addLine(to: CGPoint(x: entryX + 12, y: 0))
            shaft.addLine(to: CGPoint(x: endX + lowerHalfWidth, y: depth))
            shaft.addLine(to: CGPoint(x: endX - lowerHalfWidth, y: depth))
            shaft.closeSubpath()
            context.fill(shaft, with: .linearGradient(
                Gradient(stops: [
                    .init(color: tint.opacity(opacity), location: 0),
                    .init(color: tint.opacity(opacity * 0.65), location: 0.28),
                    .init(color: tint.opacity(opacity * 0.18), location: 0.65),
                    .init(color: .clear, location: 1),
                ]),
                startPoint: CGPoint(x: entryX, y: 0),
                endPoint: CGPoint(x: endX, y: depth)
            ))
        }
        .blur(radius: 8)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
