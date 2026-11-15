import Foundation
import SharedUI
import SwiftUI

/// The sunny sample sky, drawn to the tank's weather measurements.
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

    let reduceMotion: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.pixfinTankParticlesEnabled) private var particlesEnabled

    private var animates: Bool {
        !reduceMotion && particlesEnabled && scenePhase == .active
    }

    private nonisolated static func orbFrame(in size: CGSize) -> CGRect {
        CGRect(x: 40, y: max(42, size.height * 0.43), width: 46, height: 46)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animates)) { context in
            let phase = animates ? -WeatherClock.elapsed(at: context.date) * .pi * 2 / 4 : 0
            ZStack {
                LinearGradient(
                    colors: [color("DayTop"), color("DayBottom")],
                    startPoint: .top,
                    endPoint: .bottom
                )
                Canvas { context, size in
                    let orb = Self.orbFrame(in: size)
                    context.fill(
                        Path(ellipseIn: orb.insetBy(dx: -16, dy: -16)),
                        with: .color(color("Sun").opacity(0.18))
                    )
                    context.fill(Path(ellipseIn: orb), with: .color(color("Sun")))
                }
            }
            .mask(OnboardingConceptSkyClip(phase: phase))
            .overlay(alignment: .bottom) {
                OnboardingConceptWaterline(phase: phase)
                    .stroke(.white.opacity(0.65), lineWidth: 2)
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
    let now: Date
    let calendar: Calendar

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            VStack(alignment: .trailing, spacing: 1) {
                Text(verbatim: temperature)
                    .font(.system(size: 34, weight: .medium, design: .rounded))
                    .monospacedDigit()
                Text("Onboarding.Concept.Phone.Weather.SunnyUntil \(dryUntil)", bundle: .module)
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
        .foregroundStyle(Color("Onboarding.Concept.Sky.Ink", bundle: .module))
        .accessibilityHidden(true)
        .allowsHitTesting(false)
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
        let date = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: now) ?? now
        var format = Date.FormatStyle().hour().minute()
        format.calendar = calendar
        format.timeZone = calendar.timeZone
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
