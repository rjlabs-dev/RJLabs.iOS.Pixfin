#if os(iOS)
import Foundation
import Models
import SwiftUI

/// How tall the sky is on this screen. A value rather than a constant, because one
/// screen needs more than the standard 150 pt: an open iPhone Duo held upright.
///
/// **Its status bar is a cluster in the top-right corner**, the time beside a ring
/// reaching about 70 pt down, and the safe area's top inset does not clear it. The
/// weather readout stands in the same corner, bottom-aligned 34 pt above the sky's
/// foot, so at 150 pt its temperature drew under the ring. 196 pt puts the readout's
/// top (it is about 76 pt tall) some 16 pt below the ring. Moving the readout left of
/// the cluster instead was tried and looked crowded; a taller sky is what the wide
/// open screen has room for. On its side the cluster's place is unmeasured, so that
/// keeps the standard height.
///
/// `TankView` reads the hinge and the screen's shape and puts the answer in the
/// environment, so the sky, the water under it and the chrome over it agree.
///
/// Lives in SharedUI because the home-screen widget draws the same sky over its
/// own tank, and the widget cannot link the Tank target.
public struct WeatherSkyMetrics: Equatable, Sendable {
    public let skyHeight: CGFloat
    /// Where the journey's water starts, under the waterline's middle.
    public var waterTop: CGFloat { skyHeight - 6 }
    /// The band the sky and its waterline are drawn in.
    public var bandHeight: CGFloat { waterTop + WeatherWaterline.height }

    public init(skyHeight: CGFloat) {
        self.skyHeight = skyHeight
    }

    public static let standard = WeatherSkyMetrics(skyHeight: WeatherSkyView.height)
    public static let openDuoPortrait = WeatherSkyMetrics(skyHeight: 196)

    @MainActor
    public static func current(hinge: DuoPosture?, size: CGSize) -> WeatherSkyMetrics {
        hinge == .open && size.height > size.width ? .openDuoPortrait : .standard
    }
}

extension EnvironmentValues {
    @Entry public var weatherSkyMetrics: WeatherSkyMetrics = .standard
}

/// The sky is independent of journey, appearance and control visibility.
public struct WeatherSkyView: View {
    public nonisolated static let height: CGFloat = 150

    /// Shared with the underwater beam so its entry point follows the moon.
    public static func orbFrame(in size: CGSize) -> CGRect {
        CGRect(x: 40, y: max(42, size.height * 0.43), width: 46, height: 46)
    }

    /// Nil after a failed fetch: a flat neutral sky with no sun, moon, clouds, rays or
    /// precipitation, so nothing in it claims to be weather.
    let forecast: TankForecast?
    let reduceMotion: Bool
    let isActive: Bool
    @Environment(\.pixfinTankParticlesEnabled) private var particlesEnabled

    public init(forecast: TankForecast?, reduceMotion: Bool, isActive: Bool) {
        self.forecast = forecast
        self.reduceMotion = reduceMotion
        self.isActive = isActive
    }

    public var body: some View {
        Group {
            if let forecast {
                sky(forecast)
            } else {
                LinearGradient(colors: [color("UnavailableTop"), color("UnavailableBottom")],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .clipped()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func sky(_ forecast: TankForecast) -> some View {
        let snowCrystal = forecast.condition == .snow ? WeatherSnowflake.crystalImage : nil
        let moving = !reduceMotion && isActive && particlesEnabled
        return WeatherTimeline(interval: StormFlashView.tickInterval, moving: moving) { date in
            let time = moving ? WeatherClock.elapsed(at: date) : 0
            let daylight = forecast.daylight(at: forecast.previewDate ?? date)
            ZStack {
                LinearGradient(colors: colors(daylight, forecast: forecast), startPoint: .top, endPoint: .bottom)
                Canvas { context, size in
                    let night = daylight == .night
                    if forecast.condition == .clear || forecast.condition == .partlyCloudy {
                        let orb = Self.orbFrame(in: size)
                        if night {
                            let center = CGPoint(x: orb.midX, y: orb.midY)
                            context.fill(
                                Path(ellipseIn: orb.insetBy(dx: -22, dy: -22)),
                                with: .radialGradient(
                                    Gradient(stops: [
                                        .init(color: .white.opacity(0.12), location: 0),
                                        .init(color: .white.opacity(0.04), location: 0.55),
                                        .init(color: .clear, location: 1),
                                    ]),
                                    center: center, startRadius: 0, endRadius: 45
                                )
                            )
                            // Cut the crescent out transparently so the sky's actual
                            // gradient shows through, without a painted dark disc.
                            context.drawLayer { moon in
                                moon.clip(to: Path(ellipseIn: orb))
                                var crescent = Path(ellipseIn: orb)
                                crescent.addEllipse(in: orb.offsetBy(dx: 14, dy: -9))
                                moon.fill(crescent, with: .color(.white.opacity(0.92)),
                                          style: FillStyle(eoFill: true))
                            }
                        } else {
                            context.fill(Path(ellipseIn: orb.insetBy(dx: -16, dy: -16)), with: .color(color("Sun").opacity(0.18)))
                            context.fill(Path(ellipseIn: orb), with: .color(color("Sun")))
                        }
                    }
                    if night, forecast.condition != .snow {
                        for index in 0..<18 {
                            let x = CGFloat((index * 71 + 14) % 307) / 307 * size.width
                            let y = CGFloat((index * 43 + 9) % 101) / 101 * size.height
                            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.6, height: 1.6)), with: .color(.white.opacity(0.55)))
                        }
                    }
                    if forecast.condition != .clear {
                        let count = forecast.condition == .partlyCloudy ? 3 : 6
                        for index in 0..<count {
                            let drift = sin(time / 32 + Double(index)) * 12
                            let x = CGFloat(index) / CGFloat(count) * size.width + CGFloat(drift) - 24
                            let y = CGFloat(46 + (index * 23) % 65)
                            var cloud = Path()
                            cloud.addEllipse(in: CGRect(x: x, y: y, width: 80, height: 24))
                            cloud.addEllipse(in: CGRect(x: x + 24, y: y - 12, width: 42, height: 36))
                            context.fill(cloud, with: .color(color("Cloud").opacity(night ? 0.22 : 0.68)))
                        }
                    }
                    if let snowCrystal {
                        WeatherSnowflake.draw(in: context, size: size, time: time, crystal: snowCrystal,
                                              bandHeight: size.height)
                    } else if WeatherPrecipitation.falls(forecast.condition) {
                        for index in 0..<WeatherPrecipitation.count {
                            let x = WeatherPrecipitation.x(index, width: size.width)
                            let travel = WeatherPrecipitation.travel(index, time: time, skyHeight: size.height)
                            let point = CGPoint(x: x, y: CGFloat(travel) - 10)
                            var drop = Path()
                            drop.move(to: point)
                            drop.addLine(to: CGPoint(x: point.x - 3, y: point.y + 11))
                            context.stroke(drop, with: .color(.white.opacity(0.5)), lineWidth: 1)
                        }
                    }
                    if forecast.condition == .fog {
                        for index in 0..<4 {
                            let y = CGFloat(index) * 30 + 35
                            context.fill(Path(roundedRect: CGRect(x: -20, y: y, width: size.width + 40, height: 18), cornerRadius: 9), with: .color(.white.opacity(0.17)))
                        }
                    }
                }
                if forecast.condition == .thunderstorm {
                    // On the shared strike schedule, so each flash lands with its thunder.
                    WeatherSkyLightning(time: time)
                }
            }
        }
    }

    private func color(_ name: String) -> Color { Color("Weather.Sky.\(name)", bundle: .module) }
    private func colors(_ daylight: TankForecast.Daylight, forecast: TankForecast) -> [Color] {
        let prefix = daylight == .night ? "Night" : forecast.condition == .thunderstorm ? "Storm" : daylight == .dusk ? "Dusk" : "Day"
        return [color("\(prefix)Top"), color("\(prefix)Bottom")]
    }
}

/// Falling conditions and the rain schedule shared by the sky and water.
public enum WeatherPrecipitation {
    static let count = 42
    static let rainSpeed: Double = 105

    public static func falls(_ condition: SkyCondition) -> Bool {
        [.rain, .thunderstorm, .snow].contains(condition)
    }

    static func x(_ index: Int, width: CGFloat) -> CGFloat {
        CGFloat((index * 79 + 11) % 397) / 397 * width
    }

    /// The drop's head in sky coordinates, before its 10pt lead-in.
    static func travel(_ index: Int, time: Double, skyHeight: CGFloat) -> Double {
        (Double(index * 37) + time * rainSpeed)
            .truncatingRemainder(dividingBy: Double(skyHeight + 20))
    }

    /// Seconds since the drop crossed the surface line, on the sky's own cycle.
    static func ageInWater(_ index: Int, time: Double, bandHeight: CGFloat) -> Double {
        let cycle = Double(bandHeight + 20)
        // The surface sits midway down the waterline at the foot of the band.
        let entry = Double(bandHeight - WeatherWaterline.height / 2) + 10
        let past = travel(index, time: time, skyHeight: bandHeight) - entry
        let wrapped = (past.truncatingRemainder(dividingBy: cycle) + cycle).truncatingRemainder(dividingBy: cycle)
        return wrapped / rainSpeed
    }
}

/// Seeded once so snow stays scattered, including when Reduce Motion freezes it.
private struct WeatherSnowflake {
    @MainActor static let crystalImage = Image(uiImage: ParticleEmitterFactory.snowCrystalImage)
    private static let flakes = (1...60).map { WeatherSnowflake(index: $0) }
        .sorted { $0.diameter < $1.diameter }
    private static let minimumCrystalDiameter: CGFloat = 9
    private static let waterLife = 2.5

    private let xFraction: CGFloat
    private let fallPhase: Double
    private let flutterPhase: Double
    private let diameter: CGFloat
    private let speed: Double
    private let opacity: Double

    private init(index: Int) {
        func sample(_ offset: Int) -> Double { StormFlashView.hash(UInt64(index * 6 + offset)) }
        xFraction = CGFloat(sample(0))
        fallPhase = sample(1)
        flutterPhase = sample(2) * 2 * .pi
        let size = CGFloat(sample(3))
        diameter = index.isMultiple(of: 8) ? Self.minimumCrystalDiameter + 3 * size : 1.8 + 3.2 * size
        speed = 10 + Double(diameter) * 1.5 + 10 * sample(4)
        opacity = 0.45 + 0.47 * sample(5)
    }

    /// Negative in the air, zero at the surface and positive as the flake dissolves.
    private func ageFromSurface(at time: Double, surface: CGFloat) -> Double {
        let fallDuration = (Double(surface) + 12) / speed
        let cycle = fallDuration + Self.waterLife
        let age = (time + fallPhase * cycle).truncatingRemainder(dividingBy: cycle)
        return (age < 0 ? age + cycle : age) - fallDuration
    }

    /// Both canvases draw the same positions. The sky's mask lets each flake
    /// cross the moving waterline before slowing down and fading in the water.
    static func draw(in context: GraphicsContext, size: CGSize, time: Double, crystal: Image,
                     bandHeight: CGFloat, verticalOffset: CGFloat = 0) {
        let surface = bandHeight - WeatherWaterline.height / 2
        let wind = CGFloat(12 * sin(time * 0.3))
        let resolvedCrystal = context.resolve(crystal)
        let sideMargin: CGFloat = 16
        for flake in flakes {
            let age = flake.ageFromSurface(at: time, surface: surface)
            let travel = age < 0 ? age : (1 - exp(-2 * age)) / 2
            let y = surface + CGFloat(travel * flake.speed) - verticalOffset
            let radius = flake.diameter / 2
            guard y > -radius, y < size.height + radius else { continue }

            let flutter = CGFloat(sin(time * (0.5 + flake.fallPhase * 0.9) + flake.flutterPhase))
                * (5 + flake.diameter)
            let x = flake.xFraction * (size.width + 2 * sideMargin) - sideMargin + wind + flutter
            let alpha = flake.opacity * (1 - max(0, age) / waterLife)
            let bounds = CGRect(x: -radius, y: -radius, width: flake.diameter, height: flake.diameter)
            if flake.diameter >= minimumCrystalDiameter {
                var rotated = context
                rotated.opacity = alpha
                rotated.translateBy(x: x, y: y)
                rotated.rotate(by: .radians(flake.flutterPhase + time * 0.24))
                rotated.draw(resolvedCrystal, in: bounds)
            } else {
                context.fill(Path(ellipseIn: bounds.offsetBy(dx: x, dy: y)), with: .color(.white.opacity(alpha)))
            }
        }
    }
}

/// A thunderstorm's lightning in the sky, on `StormFlashView`'s strike schedule so
/// it lands with the thunder `TankFeature` plays for the same strike.
///
/// The shared flash alone is a swell tuned for light reaching through water; in a
/// 150pt sky it barely registered. So the sky lights up fully, and a bolt is
/// drawn for the strike's first half second. Still one flash per strike, about
/// every eight seconds: far under the 3 Hz flash threshold. Frozen time (Reduce
/// Motion, snapshots) is between strikes and draws nothing.
public struct WeatherSkyLightning: View {
    let time: Double

    public init(time: Double) {
        self.time = time
    }

    private static let washOpacity = 0.55
    private static let boltFade = 0.4

    public var body: some View {
        Canvas { context, size in
            guard let strike = StormFlashView.currentStrike(at: time),
                  size.width > 0, size.height > 0 else { return }
            let level = StormFlashView.envelope(strike.elapsed)
            context.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .color(StormFlashView.tint.opacity(Self.washOpacity * level)))

            let rise = StormFlashView.riseSeconds
            let bolt = strike.elapsed < rise
                ? level
                : max(0, 1 - (strike.elapsed - rise) / Self.boltFade)
            guard bolt > 0.01 else { return }
            let path = Self.bolt(slot: strike.slot, in: size)
            context.stroke(path, with: .color(StormFlashView.tint.opacity(0.35 * bolt)),
                           style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
            context.stroke(path, with: .color(.white.opacity(bolt)),
                           style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        }
        .blendMode(.plusLighter)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// A jagged bolt from the top of the sky to just above the water, with one
    /// fork, its shape and place seeded by the strike's slot.
    public static func bolt(slot: Double, in size: CGSize) -> Path {
        let seed = UInt64(max(0, slot)) &* 31
        func draw(_ k: UInt64) -> CGFloat { CGFloat(StormFlashView.hash(seed &+ k)) }
        let segments = 7
        let bottom = size.height - 14
        var point = CGPoint(x: size.width * (0.3 + 0.55 * draw(1)), y: 0)
        var path = Path()
        path.move(to: point)
        var fork: CGPoint?
        for index in 1...segments {
            let jitter = (draw(UInt64(10 + index)) - 0.5) * 30
            point = CGPoint(x: point.x + jitter, y: bottom * CGFloat(index) / CGFloat(segments))
            path.addLine(to: point)
            if index == 3 { fork = point }
        }
        if let fork {
            let side: CGFloat = draw(2) < 0.5 ? -1 : 1
            var branch = fork
            path.move(to: branch)
            for index in 1...3 {
                branch = CGPoint(x: branch.x + side * (10 + draw(UInt64(20 + index)) * 12),
                                 y: branch.y + bottom / CGFloat(segments) * 0.8)
                path.addLine(to: branch)
            }
        }
        return path
    }
}

/// The weather storm's strikes reaching the water below the sky: the shared
/// underwater flash, on the same clock as the sky's bolt and the thunder.
public struct WeatherWaterLightning: View {
    let reduceMotion: Bool
    let isActive: Bool
    @Environment(\.pixfinTankParticlesEnabled) private var particlesEnabled

    public init(reduceMotion: Bool, isActive: Bool) {
        self.reduceMotion = reduceMotion
        self.isActive = isActive
    }

    public var body: some View {
        let moving = !reduceMotion && isActive && particlesEnabled
        TimelineView(.animation(minimumInterval: StormFlashView.tickInterval, paused: !moving)) { context in
            StormFlashView(time: moving ? WeatherClock.elapsed(at: context.date) : 0)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// Precipitation continues below the surface. Rain makes ripples and snow dissolves.
/// Drawn in water coordinates, its origin at the band's water top.
public struct WeatherWaterPrecipitation: View {
    let condition: SkyCondition
    let reduceMotion: Bool
    let isActive: Bool
    @Environment(\.pixfinTankParticlesEnabled) private var particlesEnabled

    public init(condition: SkyCondition, reduceMotion: Bool, isActive: Bool) {
        self.condition = condition
        self.reduceMotion = reduceMotion
        self.isActive = isActive
    }

    private static let rainLife = 0.9
    private static let rainDepth: CGFloat = 70
    private static let rippleLife = 0.5
    @Environment(\.weatherSkyMetrics) private var metrics

    public var body: some View {
        let moving = !reduceMotion && isActive && particlesEnabled
        let snowCrystal = condition == .snow ? WeatherSnowflake.crystalImage : nil
        TimelineView(.animation(minimumInterval: StormFlashView.tickInterval, paused: !moving)) { context in
            let time = moving ? WeatherClock.elapsed(at: context.date) : 0
            Canvas { context, size in
                if let snowCrystal {
                    WeatherSnowflake.draw(in: context, size: size, time: time, crystal: snowCrystal,
                                          bandHeight: metrics.bandHeight, verticalOffset: metrics.waterTop)
                    return
                }
                let surface = WeatherSkyBand.height - WeatherSkyBand.waterTop - WeatherWaterline.height / 2
                for index in 0..<WeatherPrecipitation.count {
                    let age = WeatherPrecipitation.ageInWater(index, time: time, bandHeight: metrics.bandHeight)
                    let x = WeatherPrecipitation.x(index, width: size.width)
                    // The streak's foot, where the sky drew the drop's lower end.
                    let entryX = x - 3
                    if age < Self.rippleLife {
                        let progress = age / Self.rippleLife
                        let width = 4 + 16 * CGFloat(progress)
                        context.stroke(
                            Path(ellipseIn: CGRect(x: entryX - width / 2, y: surface - width * 0.14,
                                                   width: width, height: width * 0.28)),
                            with: .color(.white.opacity(0.55 * (1 - progress))),
                            lineWidth: 1
                        )
                    }
                    guard age < Self.rainLife else { continue }
                    // Braked like a drop entering water: fast in, crawling out.
                    let progress = age / Self.rainLife
                    let k = 3.0
                    let depth = Self.rainDepth * CGFloat((1 - exp(-k * progress)) / (1 - exp(-k)))
                    let speed = CGFloat(exp(-k * progress))
                    let head = CGPoint(x: entryX - depth * 3 / 11, y: surface + depth)
                    let length = 3 + 8 * speed
                    var drop = Path()
                    drop.move(to: CGPoint(x: head.x + length * 3 / 11, y: head.y - length))
                    drop.addLine(to: head)
                    context.stroke(drop, with: .color(.white.opacity(0.45 * (1 - progress))), lineWidth: 1)
                }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// The sky covers the water above the moving surface. Only SwiftUI drawing is
/// masked: SpriteKit stays below it in its stable, rectangular scene view.
public struct WeatherSkyBand: View {
    public nonisolated static let waterTop = WeatherSkyView.height - 6
    public nonisolated static let height = waterTop + WeatherWaterline.height

    /// Nil draws the neutral sky of a failed fetch; the waterline stays either way.
    let forecast: TankForecast?
    let reduceMotion: Bool
    let isActive: Bool
    @Environment(\.pixfinTankParticlesEnabled) private var particlesEnabled

    public init(forecast: TankForecast?, reduceMotion: Bool, isActive: Bool) {
        self.forecast = forecast
        self.reduceMotion = reduceMotion
        self.isActive = isActive
    }

    private var animatesSurface: Bool {
        isActive && !reduceMotion && particlesEnabled
    }

    public var body: some View {
        WeatherTimeline(interval: 1.0 / 30, moving: animatesSurface) { date in
            let isNight = forecast.map { $0.daylight(at: $0.previewDate ?? date) == .night } ?? false
            let phase = animatesSurface
                ? -WeatherClock.elapsed(at: date) * .pi * 2 / 4
                : 0
            WeatherSkyView(forecast: forecast, reduceMotion: reduceMotion, isActive: isActive)
                .mask(WeatherSkyClip(phase: phase))
                .overlay(alignment: .bottom) {
                    WeatherWaterline(phase: phase)
                        .stroke(.white.opacity(isNight ? 0.28 : 0.65), lineWidth: isNight ? 1 : 2)
                        .frame(height: WeatherWaterline.height)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
        }
        .allowsHitTesting(false)
    }
}

/// One surface path shared by the sky's mask and the bright waterline.
public struct WeatherWaterline: Shape {
    public static let height: CGFloat = 10
    var phase: Double = 0

    public init(phase: Double = 0) {
        self.phase = phase
    }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        for step in 0...100 {
            let fraction = CGFloat(step) / 100
            let point = CGPoint(
                x: rect.minX + fraction * rect.width,
                y: rect.minY + Self.height / 2 + CGFloat(sin(Double(fraction) * .pi * 8 + phase)) * 3
            )
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

private struct WeatherSkyClip: Shape {
    let phase: Double

    func path(in rect: CGRect) -> Path {
        let surface = CGRect(x: rect.minX, y: rect.maxY - WeatherWaterline.height,
                             width: rect.width, height: WeatherWaterline.height)
        var path = WeatherWaterline(phase: phase).path(in: surface)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

/// A single still shaft, softer than sunlight, fading around the creature's depth.
public struct WeatherMoonbeam: View {
    let isPartlyCloudy: Bool
    @Environment(\.weatherSkyMetrics) private var metrics

    public init(isPartlyCloudy: Bool) {
        self.isPartlyCloudy = isPartlyCloudy
    }

    public var body: some View {
        Canvas { context, size in
            let orb = WeatherSkyView.orbFrame(in: CGSize(width: size.width, height: metrics.skyHeight))
            let slant: CGFloat = 0.32
            let entryX = orb.midX + (metrics.waterTop - orb.midY) * slant
            let depth = size.height * 0.52
            let endX = entryX + depth * slant
            let lowerHalfWidth = min(60, size.width * 0.12)
            let tint = Color("Weather.Sky.Moonbeam", bundle: .module)
            let opacity = isPartlyCloudy ? 0.075 : 0.14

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

public struct WeatherSunRays: View {
    private let rays: [(start: CGFloat, width: CGFloat, end: CGFloat, reach: CGFloat, opacity: Double)] = [
        (0.025, 0.025, 0.26, 0.56, 0.11),
        (0.085, 0.068, 0.43, 0.84, 0.29),
        (0.177, 0.018, 0.46, 0.64, 0.13),
        (0.260, 0.052, 0.66, 0.88, 0.28),
        (0.338, 0.021, 0.72, 0.70, 0.10),
    ]

    public init() {}

    public var body: some View {
        Canvas { context, size in
            let tint = Color("Weather.Sky.Rays", bundle: .module)
            // Two stronger shafts and three lighter rays sit at uneven intervals.
            // Their surface origins stay left of the pills, fanning right below them.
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
                    endPoint: CGPoint(x: size.width * (ray.end - lowerWidth / 2), y: depth)))
            }
        }
        .blur(radius: 3)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// A `TimelineView` only while the weather moves. A still sky - Reduce Motion, a
/// snapshot, or the home-screen widget, which WidgetKit renders once for its
/// timeline entry - is drawn straight, at the instant it is asked for, rather than
/// through a paused animation timeline that a widget's renderer gives no clock.
struct WeatherTimeline<Content: View>: View {
    let interval: TimeInterval
    let moving: Bool
    @ViewBuilder let content: (Date) -> Content

    var body: some View {
        if moving {
            TimelineView(.animation(minimumInterval: interval)) { context in
                content(context.date)
            }
        } else {
            content(Date())
        }
    }
}
#endif
