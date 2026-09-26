#if os(iOS)
import SwiftUI

/// How far into a day's walking goal the steps have come: a thin green ring filling as they come
/// in, and a check once the goal is met. Drawn under the tank's steps bar, beside today's walk, and
/// on the Progress tab's Goals met card, once for each day of the week - so a day looks the same in
/// both places, and today's ring on the tab is the tank's.
///
/// **Decorative.** Each caller says the same thing in words beside it and hides the ring from
/// VoiceOver.
///
/// **An empty track is a day with nothing walked**: no steps yet, a day still to come, a day before
/// the plan started. A day with some steps gets at least a sliver, so a morning's first few hundred
/// steps still show as something - and, like the steps bar's first sliver, only once there is
/// something to show.
///
/// **Never red, and never a cross.** A day short of its goal is drawn as part of the way there,
/// which is all it is.
public struct DailyWalkRing: View {

    /// What the ring is drawn on, which decides its empty track.
    public enum Ground: Equatable, Sendable {
        /// Over a live water scene, as the tank draws it: the rule the steps bar's empty segments
        /// follow - a dark track only over a scene bright in Light mode, a light one everywhere else.
        case overWater(isBright: Bool)
        /// On a plain card: the system's own fill.
        case plain
    }

    private let fraction: Double
    private let isMet: Bool
    private let ground: Ground
    private let diameter: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    /// - Parameters:
    ///   - fraction: How much of the day's goal is walked, `0...1`.
    ///   - isMet: The goal is met, which draws the check whatever `fraction` says.
    ///   - ground: What the ring is drawn on.
    ///   - diameter: Its size, 16 pt under the tank's steps bar; the stroke thickens with it.
    public init(fraction: Double, isMet: Bool, ground: Ground, diameter: CGFloat = 16) {
        self.fraction = fraction
        self.isMet = isMet
        self.ground = ground
        self.diameter = diameter
    }

    public var body: some View {
        Group {
            if isMet {
                Image(systemName: "checkmark.circle.fill")
                    .resizable()
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Color.white, Color.green)
            } else {
                ZStack {
                    Circle()
                        .stroke(trackColor, lineWidth: lineWidth)
                    let filled = Self.drawnFraction(fraction)
                    if filled > 0 {
                        Circle()
                            .trim(from: 0, to: filled)
                            .stroke(Color.green, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                }
                // Half the stroke falls outside the circle's path, so the ring is inset by it to
                // stay inside its frame.
                .padding(lineWidth / 2)
            }
        }
        .frame(width: diameter, height: diameter)
    }

    /// How much of the ring the green arc covers: nothing for nothing walked, never less than a
    /// sliver for something, and never more than the whole ring.
    ///
    /// The floor used to apply to nothing walked as well, so the tank drew a sliver at midnight -
    /// a claim of steps nobody had taken, which the steps bar has never made.
    static func drawnFraction(_ fraction: Double) -> Double {
        guard fraction > 0 else { return 0 }
        return min(1, max(minimumFraction, fraction))
    }

    /// The least of the ring a walk under way draws: a sliver that reads as a start.
    static let minimumFraction = 0.03

    /// The stroke, thicker as the ring grows: 3 pt at the tank's 16.
    private var lineWidth: CGFloat { max(3, diameter / 8) }

    private var trackColor: Color {
        switch ground {
        case let .overWater(isBright):
            (colorScheme == .light && isBright)
                ? Color.secondary.opacity(0.18)
                : Color.white.opacity(0.25)
        case .plain:
            Color(.secondarySystemFill)
        }
    }
}
#endif
