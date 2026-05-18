import Models
import SharedUI
import SwiftUI

/// Sustained aquatic celebration layered over the completed tank scene so
/// the screen reads unmistakably as a celebration rather than a mid-game
/// tank. Two jobs:
///
/// 1. **Stage lighting** — instead of a white screen-blend wash (which
///    *flattened* contrast and left the creature looking dim), it deepens
///    the surround and vignettes the edges so the centered creature reads
///    as the bright hero in a spotlight. The very center stays clear so the
///    sprite is never fogged.
/// 2. **Aquatic celebration** — a rising bubble stream + a soft tinted rim
///    halo, Pixfin's celebration vocabulary (never paper confetti, per the
///    §3.7.2 one-visual-language rule).
///
/// Reduce Motion: the pulse + bubble rise are coherent optical flow, so
/// under RM they're replaced by an equally rich *static* composition — RM
/// users still get the full "this is a celebration" read without motion.
/// All colors are system (`.white`/`.black`) or asset-catalog gradient
/// stops — no raw RGB/hex literals.
struct CompletionAuraView: View {

    let theme: SpeciesTheme
    let reduceMotion: Bool

    @State private var animating = false

    /// Theme flavor from the gallery-gradient stops (asset-catalog colors
    /// with Light + Dark variants — no RGB literals in code).
    private var stops: [Color] { theme.galleryGradientColors }
    private var lightTint: Color { stops.first ?? .white }
    private var deepTint: Color { stops.last ?? .black }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let dim = min(w, h)
            ZStack {
                // 1a. Deepen toward the theme's dark stop so the pale
                //     in-progress palette becomes richer "celebration water"
                //     — normal-blend alpha composite (reliable over the
                //     hosted SpriteView, unlike multiply).
                LinearGradient(
                    colors: [.clear, deepTint.opacity(0.42)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // 1b. Edge vignette — clear at the centered creature,
                //     darkening to the corners → spotlight.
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

                // 2a. Soft tinted rim halo framing the creature (a ring, not
                //     a fill — never covers the sprite center). Gently
                //     breathes; static under RM.
                Circle()
                    .stroke(lightTint.opacity(0.9), lineWidth: 6)
                    .frame(width: dim * 0.78, height: dim * 0.78)
                    .blur(radius: 12)
                    .scaleEffect(reduceMotion ? 1.0 : (animating ? 1.05 : 0.93))
                    .opacity(reduceMotion ? 0.85 : (animating ? 0.95 : 0.6))
                    .blendMode(.screen)

                // 2b. Rising bubble stream — bright rims pop against the
                //     now-deepened edges.
                bubbles(width: w, height: h)
            }
            .allowsHitTesting(false)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(
                    .easeInOut(duration: 1.9).repeatForever(autoreverses: true)
                ) {
                    animating = true
                }
            }
        }
    }

    private func bubbles(width w: CGFloat, height h: CGFloat) -> some View {
        ForEach(Self.bubbles) { bubble in
            Circle()
                .fill(.white.opacity(bubble.opacity))
                .overlay(
                    Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1)
                )
                .frame(width: bubble.size, height: bubble.size)
                .position(
                    x: w * bubble.x,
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

    private func yPosition(for bubble: Bubble) -> CGFloat {
        guard !reduceMotion else { return bubble.restY }
        return animating ? -0.08 : bubble.startY
    }

    private func opacity(for bubble: Bubble) -> Double {
        guard !reduceMotion else { return bubble.opacity }
        return animating ? 0 : bubble.opacity
    }

    private struct Bubble: Identifiable {
        let id: Int
        let x: CGFloat
        let size: CGFloat
        let opacity: Double
        let startY: CGFloat
        let restY: CGFloat
        let duration: Double
        let delay: Double
    }

    // Fixed layout — deterministic, clustered as a rising burst.
    private static let bubbles: [Bubble] = [
        .init(id: 0, x: 0.18, size: 16, opacity: 0.70, startY: 1.05, restY: 0.74, duration: 3.4, delay: 0.0),
        .init(id: 1, x: 0.30, size: 10, opacity: 0.60, startY: 1.10, restY: 0.42, duration: 4.0, delay: 0.7),
        .init(id: 2, x: 0.72, size: 22, opacity: 0.65, startY: 1.05, restY: 0.66, duration: 3.0, delay: 0.3),
        .init(id: 3, x: 0.83, size: 13, opacity: 0.55, startY: 1.12, restY: 0.32, duration: 4.4, delay: 1.1),
        .init(id: 4, x: 0.54, size:  9, opacity: 0.55, startY: 1.08, restY: 0.20, duration: 4.8, delay: 0.5),
        .init(id: 5, x: 0.66, size: 15, opacity: 0.60, startY: 1.06, restY: 0.84, duration: 3.2, delay: 0.9),
        .init(id: 6, x: 0.42, size:  7, opacity: 0.50, startY: 1.10, restY: 0.58, duration: 5.0, delay: 1.4),
        .init(id: 7, x: 0.12, size: 11, opacity: 0.55, startY: 1.07, restY: 0.46, duration: 3.8, delay: 0.2),
    ]
}
