import SwiftUI

/// A curtain of bubbles rising through whatever it is laid over: below it at the start, covering it
/// at the middle - where the screen under it swaps what it shows, faded out under it - and gone over
/// the top at the end. Built for the tour's showcase, where it cut between scenes, and kept when the
/// showcase went (2026-11-20) to reveal the paywall: nothing presents it yet.
///
/// Played each time `trigger` changes past zero, over `duration`. Never under Reduce Motion: a
/// caller cross-fades there and hands this no trigger. Its sound is `PaywallSound.bubbleCurtain`,
/// sent with every trigger. Decorative, and takes no taps.
struct PaywallBubbleCurtain: View {

    let trigger: Int

    /// How long the curtain takes to rise through what it covers.
    nonisolated static let duration = 0.6
    /// When it covers everything: where a caller swaps what is under it.
    nonisolated static let cover = duration / 2

    @State private var startedAt: Date?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: startedAt == nil)) { timeline in
            Canvas { context, size in
                guard let startedAt else { return }
                let elapsed = timeline.date.timeIntervalSince(startedAt)
                guard elapsed >= 0, elapsed < Self.duration else { return }
                for bubble in Self.bubbles {
                    Self.draw(bubble, at: elapsed, in: &context, size: size)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: trigger) {
            guard trigger > 0 else { return }
            startedAt = .now
            try? await Task.sleep(for: .seconds(Self.duration))
            if !Task.isCancelled { startedAt = nil }
        }
    }

    /// One bubble of the curtain, in shares of the stage: where it stands across it, how far below
    /// the stage it starts (from one stage height to two), its size against the stage's width,
    /// and the phase of its sway.
    struct Bubble: Sendable {
        let x: Double
        let start: Double
        let radius: Double
        let phase: Double
    }

    /// The curtain, the same every time: a fixed run of a small linear congruential generator.
    nonisolated static let bubbles: [Bubble] = {
        var seed: UInt64 = 0x5EED_B0B1
        func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 11) / Double(1 << 53)
        }
        return (0..<90).map { _ in
            Bubble(x: next(), start: 1 + next(), radius: 0.025 + next() * 0.06, phase: next() * .pi * 2)
        }
    }()

    /// How far up the curtain has risen at `elapsed`, in stage heights: eased, so it sweeps fast
    /// through the middle, where the cut is.
    nonisolated static func rise(at elapsed: Double) -> Double {
        let progress = min(1, max(0, elapsed / duration))
        let eased = progress < 0.5
            ? 2 * progress * progress
            : 1 - pow(-2 * progress + 2, 2) / 2
        return eased * 2.2
    }

    nonisolated private static func draw(_ bubble: Bubble, at elapsed: Double, in context: inout GraphicsContext, size: CGSize) {
        let radius = bubble.radius * size.width
        let y = (bubble.start - rise(at: elapsed)) * size.height
        guard y > -radius, y < size.height + radius else { return }
        let sway = sin(elapsed * 9 + bubble.phase) * radius * 0.3
        let center = CGPoint(x: bubble.x * size.width + sway, y: y)
        let circle = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        context.fill(circle, with: .color(.white.opacity(0.32)))
        context.stroke(circle, with: .color(.white.opacity(0.75)), lineWidth: max(1, radius * 0.08))
        let glint = radius * 0.28
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - radius * 0.5, y: center.y - radius * 0.55, width: glint, height: glint)),
            with: .color(.white.opacity(0.85))
        )
    }
}
