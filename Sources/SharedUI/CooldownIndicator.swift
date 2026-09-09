import SwiftUI

/// A `TimelineSchedule` that ticks at animation rate and then **stops** at
/// `endsAt`.
///
/// This is the whole reason the countdown needs a custom schedule rather than
/// `.animation`. A `TimelineView(.animation)` never stops asking for frames, so
/// a ring that has finished counting keeps the display link running for as long
/// as its screen is mounted - which on the watch is a real battery cost for a
/// view that has nothing left to draw. Terminating the sequence lets SwiftUI
/// stop on its own, with no timer, no extra state, and nothing to cancel.
///
/// A start date already past `endsAt` yields a single entry, so an expired
/// cooldown renders one static frame at zero progress and is done.
public struct CooldownSchedule: TimelineSchedule, Sendable {

    private let endsAt: Date

    public init(endsAt: Date) { self.endsAt = endsAt }

    public func entries(from startDate: Date, mode: Mode) -> AnySequence<Date> {
        // `.lowFrequency` is what SwiftUI asks for when the view is not the
        // user's focus (Low Power Mode, an inactive watch face). A once-a-second
        // ring is still a legible countdown.
        let step: TimeInterval = mode == .lowFrequency ? 1 : 1.0 / 30.0
        let endsAt = self.endsAt
        return AnySequence(sequence(first: startDate) { last in
            guard last < endsAt else { return nil }
            return min(last.addingTimeInterval(step), endsAt)
        })
    }
}

/// Drives `content` with the seconds remaining on a cooldown, counting down to
/// zero and then stopping.
///
/// Mounted only while `endsAt` is set, so a surface with no cooldown pending
/// pays nothing at all. `remaining` is `0` once the window has closed, which is
/// also what a `nil` `endsAt` renders - so a caller writes one branch, not two.
public struct CooldownTimeline<Content: View>: View {

    private let endsAt: Date?
    private let content: (TimeInterval) -> Content

    public init(
        endsAt: Date?,
        @ViewBuilder content: @escaping (TimeInterval) -> Content
    ) {
        self.endsAt = endsAt
        self.content = content
    }

    public var body: some View {
        if let endsAt {
            TimelineView(CooldownSchedule(endsAt: endsAt)) { context in
                content(max(0, endsAt.timeIntervalSince(context.date)))
            }
        } else {
            content(0)
        }
    }
}

/// The countdown itself — an arc that empties along **the button's own edge**,
/// over a faint full outline so it reads as a border draining rather than as a
/// stray crescent.
///
/// Shape-generic because the three logging surfaces are not the same shape: the
/// tank's quick-add FAB is a 56pt circle, the log sheet's CTA and the watch's
/// are capsules. Tracing the control's real outline is what makes this read as
/// *that button* counting down, rather than as a spinner parked next to it.
///
/// Two things it must never do. It must not be drawn inside a `.disabled`
/// subtree — SwiftUI dims a disabled button's whole label, which greys out the
/// countdown during the only seconds it is worth looking at. And it must never
/// be what decides whether the button works: this is decoration driven by an
/// animation clock, and a clock that stops a frame early would leave a control
/// permanently inert. Enforcement belongs to the reducer's `WaterLogCooldown`
/// guard, which reads timestamps and cannot get stuck.
public struct CooldownBorder<S: Shape>: View {

    private let shape: S
    private let progress: Double
    private let lineWidth: CGFloat
    private let tint: Color
    private let rotation: Angle

    /// - Parameters:
    ///   - shape: the control's own shape, so the arc traces its edge.
    ///   - progress: `1` at the moment the window opened, `0` as it closes.
    ///   - rotation: where the arc starts. A circle is rotated -90° so it begins
    ///     at twelve o'clock, the convention every system countdown uses; a
    ///     capsule's path already starts on its trailing edge, so it takes none.
    public init(
        shape: S,
        progress: Double,
        lineWidth: CGFloat = 4,
        tint: Color = .blue,
        rotation: Angle = .zero
    ) {
        self.shape = shape
        self.progress = progress
        self.lineWidth = lineWidth
        self.tint = tint
        self.rotation = rotation
    }

    public var body: some View {
        ZStack {
            shape
                .stroke(tint.opacity(0.25), style: StrokeStyle(lineWidth: lineWidth))
            shape
                .trim(from: 0, to: min(1, max(0, progress)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(rotation)
        }
        .accessibilityHidden(true)
    }
}

extension CooldownBorder where S == Circle {

    /// The circular case, pre-rotated to start at twelve o'clock.
    public init(progress: Double, lineWidth: CGFloat = 4, tint: Color = .blue) {
        self.init(
            shape: Circle(),
            progress: progress,
            lineWidth: lineWidth,
            tint: tint,
            rotation: .degrees(-90)
        )
    }
}
