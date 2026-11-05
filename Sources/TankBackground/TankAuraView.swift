import SwiftUI

/// Sustained aquatic celebration layered **over** the creature (foreground) so a
/// tank reads unmistakably as a celebration rather than a mid-game scene. The
/// reusable, store-less generalization of the tank's completion aura — it takes
/// a resolved `palette` (top→bottom gradient stops) instead of a theme, so any
/// screen can compose it. Three jobs:
///
/// 1. **Stage lighting** — deepens the surround and vignettes the edges so the
///    centered creature reads as the bright hero in a spotlight (the very center
///    stays clear so the sprite is never fogged).
/// 2. **Caustic light** — soft drifting god-ray shafts from the "surface" plus
///    twinkling glints, the calm-but-rich beauty of a sunlit tank.
/// 3. **Aquatic celebration** — a livelier rising bubble stream + a tinted rim
///    halo. The one aquatic celebration vocabulary, never paper confetti.
///
/// This is a **foreground overlay**, not a background: it renders over the
/// creature (screen/vignette layers assume something bright beneath). Compose it
/// as `ZStack { TankBackgroundView(...); creature; TankAuraView(...) }`.
///
/// Reduce Motion: the pulse / drift / rise / twinkle are coherent optical flow,
/// so under RM every animated layer collapses to an equally rich *static*
/// composition — RM users still get the full sunlit-sparkling-bubbly "this is a
/// celebration" read, just frozen. All colors are system (`.white`/`.black`/
/// `.clear`) or the caller-supplied palette stops — no raw RGB/hex literals.
/// Decorative, so it's `.accessibilityHidden` and never hit-testable.
///
/// **It can be drawn round a creature rather than over a screen** (`fillsScreen: false`): the
/// tour's commit page puts it round its companion as the hold completes, in a square of its own
/// rather than over the whole page. That leaves out the two layers that assume they are the
/// screen - the deepening wash and the edge vignette - since either would draw a dark box with
/// edges in the middle of the page. The rings, the rays, the bubbles and the glints stay.
public struct TankAuraView: View {

    let palette: [Color]
    let reduceMotion: Bool
    /// Whether the aura is the whole screen, as the completed tank draws it, or a square round a
    /// creature somewhere on a page, which draws no wash and no vignette.
    let fillsScreen: Bool

    public init(palette: [Color], reduceMotion: Bool = false, fillsScreen: Bool = true) {
        self.palette = palette
        self.reduceMotion = reduceMotion
        self.fillsScreen = fillsScreen
    }

    @State private var animating = false
    @State private var burst = false

    /// Theme flavor from the caller-supplied gradient stops (asset-catalog
    /// colors with Light + Dark variants — no RGB literals in code).
    private var stops: [Color] { palette }
    private var lightTint: Color { stops.first ?? .white }
    private var deepTint: Color { stops.last ?? .black }

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let dim = min(w, h)
            ZStack {
                // 1a. Deepen toward the palette's dark stop so the pale
                //     in-progress palette becomes richer "celebration water".
                if fillsScreen {
                    LinearGradient(
                        colors: [.clear, deepTint.opacity(0.42)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }

                // 2a. Caustic god-rays slanting down from the surface.
                godRays(width: w, height: h)

                // 1b. Edge vignette — clear at the centered creature,
                //     darkening to the corners → spotlight.
                if fillsScreen {
                    RadialGradient(
                        colors: [
                            .clear,
                            .black.opacity(0.04),
                            .black.opacity(0.52),
                        ],
                        center: .center,
                        startRadius: dim * 0.16,
                        endRadius: dim * 0.92
                    )
                }

                // 3a. Soft tinted rim halo framing the creature (a ring, not
                //     a fill — never covers the sprite center).
                Circle()
                    .stroke(lightTint.opacity(0.9), lineWidth: 6)
                    .frame(width: dim * 0.78, height: dim * 0.78)
                    .blur(radius: 12)
                    .scaleEffect(reduceMotion ? 1.0 : (animating ? 1.05 : 0.93))
                    .opacity(reduceMotion ? 0.85 : (animating ? 0.95 : 0.6))
                    .blendMode(.screen)

                // 3b. Rising bubble stream — diagonal drift + glassy
                //     highlight, bright rims pop against the deepened edges.
                bubbles(width: w, height: h)

                // 2b. Twinkling glints on top — light catching the water.
                sparkles(width: w, height: h)

                // 4. One-shot arrival burst: an expanding ring + central
                //    flash that plays once each time the aura appears, then
                //    fades into the sustained aura. Pure transient flourish —
                //    under Reduce Motion it's absent entirely (the static aura
                //    already carries the "celebration" read), so it lives
                //    behind the gate.
                if !reduceMotion {
                    RadialGradient(
                        colors: [.white.opacity(0.75), .white.opacity(0.12), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: dim * 0.62
                    )
                    .scaleEffect(burst ? 1.5 : 0.25)
                    .opacity(burst ? 0 : 0.9)
                    .blendMode(.screen)

                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white, lightTint],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 5
                        )
                        .frame(width: dim * 0.9, height: dim * 0.9)
                        .scaleEffect(burst ? 1.7 : 0.12)
                        .opacity(burst ? 0 : 0.95)
                        .blendMode(.screen)
                }
            }
            .allowsHitTesting(false)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(
                    .easeInOut(duration: 1.9).repeatForever(autoreverses: true)
                ) {
                    animating = true
                }
                // Re-seed then fire the one-shot so it replays on every
                // appearance (tab return, pop-back, relaunch).
                burst = false
                withAnimation(.easeOut(duration: 0.9)) {
                    burst = true
                }
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: God-rays

    private func godRays(width w: CGFloat, height h: CGFloat) -> some View {
        ForEach(Self.rays) { ray in
            Capsule(style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [.white.opacity(0.18), .white.opacity(0.03), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: ray.width, height: h * 1.6)
                .rotationEffect(.degrees(ray.angle))
                .blur(radius: 24)
                .position(x: w * ray.x, y: h * 0.08)
                .offset(x: reduceMotion ? 0 : (animating ? ray.drift : -ray.drift))
                .opacity(
                    reduceMotion
                        ? ray.baseOpacity
                        : (animating ? ray.baseOpacity * 1.45 : ray.baseOpacity * 0.55)
                )
                .blendMode(.screen)
                .animation(
                    reduceMotion
                        ? nil
                        : .easeInOut(duration: ray.period)
                            .repeatForever(autoreverses: true)
                            .delay(ray.delay),
                    value: animating
                )
        }
    }

    // MARK: Sparkles

    private func sparkles(width w: CGFloat, height h: CGFloat) -> some View {
        ForEach(Self.sparkleSpots) { spot in
            SparkleGlyph(size: spot.size)
                .position(x: w * spot.x, y: h * spot.y)
                .scaleEffect(reduceMotion ? 0.8 : (animating ? 1.0 : 0.35))
                .opacity(reduceMotion ? 0.45 : (animating ? spot.peak : 0.0))
                .animation(
                    reduceMotion
                        ? nil
                        : .easeInOut(duration: spot.period)
                            .repeatForever(autoreverses: true)
                            .delay(spot.delay),
                    value: animating
                )
        }
    }

    // MARK: Bubbles

    private func bubbles(width w: CGFloat, height h: CGFloat) -> some View {
        ForEach(Self.bubbles) { bubble in
            Circle()
                .fill(.white.opacity(bubble.opacity))
                .frame(width: bubble.size, height: bubble.size)
                .overlay(
                    Circle().strokeBorder(.white.opacity(0.85), lineWidth: 1)
                )
                .overlay(alignment: .topLeading) {
                    Circle()
                        .fill(.white.opacity(0.9))
                        .frame(width: bubble.size * 0.26, height: bubble.size * 0.26)
                        .padding(bubble.size * 0.17)
                }
                .position(
                    x: w * xPosition(for: bubble),
                    y: h * yPosition(for: bubble)
                )
                .opacity(opacity(for: bubble))
                .animation(
                    reduceMotion
                        ? nil
                        : .easeIn(duration: bubble.duration)
                            .repeatForever(autoreverses: false)
                            .delay(bubble.delay),
                    value: animating
                )
        }
    }

    private func xPosition(for bubble: Bubble) -> CGFloat {
        guard !reduceMotion else { return bubble.x }
        return animating ? bubble.x + bubble.drift : bubble.x
    }

    private func yPosition(for bubble: Bubble) -> CGFloat {
        guard !reduceMotion else { return bubble.restY }
        return animating ? -0.08 : bubble.startY
    }

    private func opacity(for bubble: Bubble) -> Double {
        guard !reduceMotion else { return bubble.opacity }
        return animating ? 0 : bubble.opacity
    }

    // MARK: Layout data (fixed — deterministic)

    private struct Ray: Identifiable {
        let id: Int
        let x: CGFloat
        let width: CGFloat
        let angle: Double
        let baseOpacity: Double
        let drift: CGFloat
        let period: Double
        let delay: Double
    }

    private static let rays: [Ray] = [
        .init(id: 0, x: 0.32, width: 46, angle: -12, baseOpacity: 0.12, drift: 8, period: 6.5, delay: 0.0),
        .init(id: 1, x: 0.54, width: 64, angle:  -4, baseOpacity: 0.14, drift: 6, period: 7.8, delay: 1.3),
        .init(id: 2, x: 0.78, width: 40, angle:   9, baseOpacity: 0.10, drift: 9, period: 6.0, delay: 0.6),
    ]

    private struct SparkleSpot: Identifiable {
        let id: Int
        let x: CGFloat
        let y: CGFloat
        let size: CGFloat
        let peak: Double
        let period: Double
        let delay: Double
    }

    // Kept off the dead-center where the creature sits (~0.5, 0.5).
    private static let sparkleSpots: [SparkleSpot] = [
        .init(id: 0, x: 0.22, y: 0.30, size: 16, peak: 0.85, period: 1.7, delay: 0.0),
        .init(id: 1, x: 0.78, y: 0.26, size: 12, peak: 0.75, period: 2.1, delay: 0.6),
        .init(id: 2, x: 0.66, y: 0.70, size: 18, peak: 0.80, period: 1.9, delay: 1.1),
        .init(id: 3, x: 0.30, y: 0.66, size: 11, peak: 0.70, period: 2.4, delay: 0.3),
        .init(id: 4, x: 0.86, y: 0.54, size: 10, peak: 0.65, period: 1.6, delay: 1.5),
        .init(id: 5, x: 0.14, y: 0.48, size: 13, peak: 0.70, period: 2.2, delay: 0.9),
        .init(id: 6, x: 0.50, y: 0.16, size: 14, peak: 0.78, period: 2.0, delay: 1.8),
    ]

    private struct Bubble: Identifiable {
        let id: Int
        let x: CGFloat
        let size: CGFloat
        let opacity: Double
        let startY: CGFloat
        let restY: CGFloat
        let drift: CGFloat
        let duration: Double
        let delay: Double
    }

    // Clustered as a rising burst; `drift` slants the rise so it reads as
    // natural water movement rather than dead-straight columns.
    private static let bubbles: [Bubble] = [
        .init(id: 0, x: 0.18, size: 16, opacity: 0.70, startY: 1.05, restY: 0.74, drift:  0.05, duration: 3.4, delay: 0.0),
        .init(id: 1, x: 0.30, size: 10, opacity: 0.60, startY: 1.10, restY: 0.42, drift: -0.04, duration: 4.0, delay: 0.7),
        .init(id: 2, x: 0.72, size: 22, opacity: 0.65, startY: 1.05, restY: 0.66, drift: -0.06, duration: 3.0, delay: 0.3),
        .init(id: 3, x: 0.83, size: 13, opacity: 0.55, startY: 1.12, restY: 0.32, drift:  0.04, duration: 4.4, delay: 1.1),
        .init(id: 4, x: 0.54, size:  9, opacity: 0.55, startY: 1.08, restY: 0.20, drift:  0.07, duration: 4.8, delay: 0.5),
        .init(id: 5, x: 0.66, size: 15, opacity: 0.60, startY: 1.06, restY: 0.84, drift: -0.05, duration: 3.2, delay: 0.9),
        .init(id: 6, x: 0.42, size:  7, opacity: 0.50, startY: 1.10, restY: 0.58, drift:  0.06, duration: 5.0, delay: 1.4),
        .init(id: 7, x: 0.12, size: 11, opacity: 0.55, startY: 1.07, restY: 0.46, drift:  0.05, duration: 3.8, delay: 0.2),
    ]
}

/// A small 4-point light glint — two crossed soft arms + a bright core, all
/// system `.white`. Self-sizes to `size`; the parent applies the twinkle
/// scale/opacity. `compositingGroup` so opacity is uniform.
private struct SparkleGlyph: View {

    let size: CGFloat

    var body: some View {
        ZStack {
            Capsule(style: .continuous)
                .fill(.white)
                .frame(width: size * 0.14, height: size)
            Capsule(style: .continuous)
                .fill(.white)
                .frame(width: size, height: size * 0.14)
            Circle()
                .fill(.white)
                .frame(width: size * 0.36, height: size * 0.36)
        }
        .compositingGroup()
        .shadow(color: .white.opacity(0.6), radius: size * 0.22)
        .blendMode(.screen)
    }
}
