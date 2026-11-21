import SwiftUI

/// A curtain of bubbles rising through whatever it is laid over: in from below until it covers
/// everything (`coverTime`), where the screen under it can swap what it shows, then streaming on
/// for as long as it is held - bubbles leaving over the top come back in from below - and, once
/// released, rising clear over the top with nothing following them (`clearTime`).
///
/// Nothing but bubbles: no wash under them, so the screen never turns pale.
///
/// The hand-off from the onboarding tour's last page to the companion's tank, laid over the whole
/// app by Root, held until the tank is on screen with its sky settled. It draws from `run`'s dates
/// alone, so a view rebuilt mid-curtain carries on where it was instead of starting over.
///
/// Never under Reduce Motion: it draws nothing there, and a caller cross-fades instead.
/// Decorative, and takes no taps.
public struct BubbleCurtain: View {

    /// One curtain: when it started rising, and when it was let go.
    public struct Run: Equatable, Sendable {
        public var startedAt: Date
        public var releasedAt: Date?

        public init(startedAt: Date, releasedAt: Date? = nil) {
            self.startedAt = startedAt
            self.releasedAt = releasedAt
        }

        /// Seconds after `startedAt` the curtain lets go: never before it has covered.
        public var releasedAfter: Double? {
            releasedAt.map { max(BubbleCurtain.coverTime, $0.timeIntervalSince(startedAt)) }
        }
    }

    /// How long the bubbles take to come in from below and cover everything.
    public nonisolated static let coverTime = 0.6
    /// How long, once released, the last of them takes to rise clear over the top.
    public nonisolated static let clearTime = coverTime

    let run: Run?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(run: Run?) {
        self.run = run
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: run == nil || reduceMotion)) { timeline in
            Canvas { context, size in
                guard let run, !reduceMotion, size.height > 0 else { return }
                let elapsed = timeline.date.timeIntervalSince(run.startedAt)
                let releasedAfter = run.releasedAfter
                if let releasedAfter, elapsed > releasedAfter + Self.clearTime { return }
                let aspect = size.width / size.height
                for bubble in Self.bubbles {
                    Self.draw(bubble, at: max(0, elapsed), releasedAfter: releasedAfter, aspect: aspect,
                              in: &context, size: size)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// One bubble of the curtain, in shares of the screen: where it stands across it, where in the
    /// loop below the screen it starts (0 just under the bottom edge, 1 a whole loop further
    /// down), its size against the screen's width, and the phase of its sway.
    struct Bubble: Sendable {
        let x: Double
        let start: Double
        let radius: Double
        let phase: Double
    }

    /// The curtain, the same every time: a fixed run of a small linear congruential generator.
    /// Dense enough, and the bubbles milky enough, that the screen behind them is only glimpsed:
    /// they cover a whole phone screen several deep with no wash under them.
    nonisolated static let bubbles: [Bubble] = {
        var seed: UInt64 = 0x5EED_B0B1
        func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 11) / Double(1 << 53)
        }
        return (0..<520).map { _ in
            Bubble(x: next(), start: next(), radius: minRadius + next() * (maxRadius - minRadius),
                   phase: next() * .pi * 2)
        }
    }()

    /// The smallest and largest bubble, against the screen's width.
    nonisolated static let minRadius = 0.05
    nonisolated static let maxRadius = 0.13

    /// The largest bubble's reach past its centre, sway included, in screen heights: how far
    /// outside the screen a bubble has to be to be out of sight.
    nonisolated static func margin(aspect: Double) -> Double {
        maxRadius * 1.3 * aspect
    }

    /// The loop a held bubble travels, in screen heights: the screen and a margin either side,
    /// so one leaving over the top comes back in out of sight below.
    nonisolated static func loop(aspect: Double) -> Double {
        1 + 2 * margin(aspect: aspect)
    }

    /// Where a bubble's centre is at `elapsed`, in screen heights from the top. Every bubble rises
    /// at one steady pace, a whole loop in `coverTime`, so at `coverTime` they span the screen.
    /// While held, a bubble past the top wraps back below the bottom; from `releasedAfter` on, no
    /// bubble wraps again, so the bottom clears first and the last is over the top `clearTime`
    /// later.
    nonisolated static func position(of bubble: Bubble, at elapsed: Double, releasedAfter: Double?,
                                     aspect: Double) -> Double {
        let margin = margin(aspect: aspect)
        let loop = loop(aspect: aspect)
        let speed = loop / coverTime
        let origin = 1 + margin + bubble.start * loop
        func laps(at time: Double) -> Double {
            let unwrapped = origin - speed * time
            return unwrapped >= -margin ? 0 : ((-margin - unwrapped) / loop).rounded(.up)
        }
        let wraps = laps(at: min(elapsed, releasedAfter ?? elapsed))
        return origin - speed * elapsed + wraps * loop
    }

    nonisolated private static func draw(
        _ bubble: Bubble,
        at elapsed: Double,
        releasedAfter: Double?,
        aspect: Double,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        let radius = bubble.radius * size.width
        let y = position(of: bubble, at: elapsed, releasedAfter: releasedAfter, aspect: aspect) * size.height
        guard y > -radius * 1.3, y < size.height + radius * 1.3 else { return }
        let sway = sin(elapsed * 9 + bubble.phase) * radius * 0.3
        let center = CGPoint(x: bubble.x * size.width + sway, y: y)
        let circle = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        context.fill(circle, with: .color(.white.opacity(0.45)))
        context.stroke(circle, with: .color(.white.opacity(0.75)), lineWidth: max(1, radius * 0.08))
        let glint = radius * 0.28
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - radius * 0.5, y: center.y - radius * 0.55, width: glint, height: glint)),
            with: .color(.white.opacity(0.85))
        )
    }
}
