import SwiftUI

/// A curtain of bubbles rising through whatever it is laid over: below it at the start, covering it
/// at the middle - where the screen under it swaps what it shows - and gone over the top at the end.
/// A soft wash swells under the bubbles toward the middle and clears with them, so the swap is never
/// seen between them.
///
/// Built for the tour's showcase in the paywall, where it cut between scenes; since 2026-11-21 it is
/// the hand-off from the onboarding tour's last page to the companion's tank, laid over the whole
/// app by Root, so it carries on rising over the tank after the swap.
///
/// Played each time `trigger` changes past zero, over `duration`. Never under Reduce Motion: it
/// draws nothing there, and a caller cross-fades instead. Decorative, and takes no taps.
public struct BubbleCurtain: View {

    let trigger: Int
    let duration: Double

    /// How long the curtain takes to rise through what it covers, unless the caller says.
    public nonisolated static let defaultDuration = 0.6

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt: Date?

    /// - Parameters:
    ///   - trigger: Plays the curtain each time it changes past zero.
    ///   - duration: How long the rise takes; it covers everything at half of it.
    public init(trigger: Int, duration: Double = BubbleCurtain.defaultDuration) {
        self.trigger = trigger
        self.duration = duration
    }

    /// When a curtain of `duration` covers everything: where a caller swaps what is under it.
    public nonisolated static func cover(duration: Double) -> Double {
        duration / 2
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: startedAt == nil)) { timeline in
            Canvas { context, size in
                guard let startedAt else { return }
                let elapsed = timeline.date.timeIntervalSince(startedAt)
                guard elapsed >= 0, elapsed < duration else { return }
                let wash = Self.wash(at: elapsed, duration: duration)
                if wash > 0 {
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(wash)))
                }
                for bubble in Self.bubbles {
                    Self.draw(bubble, at: elapsed, duration: duration, in: &context, size: size)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: trigger) {
            guard trigger > 0, !reduceMotion else { return }
            startedAt = .now
            try? await Task.sleep(for: .seconds(duration))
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
    /// Dense enough to cover a whole phone screen, taller than it is wide, at the middle.
    nonisolated static let bubbles: [Bubble] = {
        var seed: UInt64 = 0x5EED_B0B1
        func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 11) / Double(1 << 53)
        }
        return (0..<240).map { _ in
            Bubble(x: next(), start: 1 + next(), radius: 0.04 + next() * 0.08, phase: next() * .pi * 2)
        }
    }()

    /// How far up the curtain has risen at `elapsed`, in stage heights: eased, so it sweeps fast
    /// through the middle, where the cut is.
    nonisolated static func rise(at elapsed: Double, duration: Double) -> Double {
        let progress = min(1, max(0, elapsed / duration))
        let eased = progress < 0.5
            ? 2 * progress * progress
            : 1 - pow(-2 * progress + 2, 2) / 2
        return eased * 2.2
    }

    /// The wash under the bubbles at `elapsed`: nothing at either end, swelling to its most at the
    /// middle, where the swap is.
    nonisolated static func wash(at elapsed: Double, duration: Double) -> Double {
        let progress = min(1, max(0, elapsed / duration))
        return 0.55 * sin(progress * .pi)
    }

    nonisolated private static func draw(
        _ bubble: Bubble,
        at elapsed: Double,
        duration: Double,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        let radius = bubble.radius * size.width
        let y = (bubble.start - rise(at: elapsed, duration: duration)) * size.height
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
