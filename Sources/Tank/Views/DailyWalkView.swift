import Models
import Progression
import SharedUI
import SwiftUI

/// Today's walk, under the steps bar: today's steps against the day's goal, the time
/// left, and what keeping it up buys the creature.
///
///     (ring) Today 2,900 / 4,800                about 20 min left
///            Keep it up and Sunny reaches the next stage by Thursday.
///
/// **The steps bar answers "how is the tank doing"; this answers "what should I do
/// today".** A stage is ten to twenty thousand steps and a tank a week or two, so the bar
/// on its own is a goal too far away to change anyone's afternoon.
///
/// **Time, not steps, for what is left.** People plan a walk in minutes, so the remainder
/// is converted at roughly a hundred steps a minute and formatted by the system, which
/// localizes the unit and its plural for every language.
///
/// **Nothing is drawn when a day falls short.** No streak, no missed days: at midnight the
/// line simply starts again from nothing.
///
/// Inside the bars' glass panel, with the same adaptive ink as the bar above it.
struct DailyWalkView: View {

    let walk: DailyWalk
    let projection: DailyWalkProjection?
    let creatureName: String
    /// The clock the day line reads, so "by Thursday" counts from the same day the rest of
    /// the chrome is drawn for.
    let now: Date
    /// Whether the scene is bright in Light mode, for the ring's empty track - the same
    /// rule `SegmentedBarView` follows for the bar's.
    let backdropIsBright: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            DailyWalkRing(
                fraction: walk.fraction,
                isMet: walk.isMet,
                backdropIsBright: backdropIsBright
            )
            // Level with the first line of text rather than the block's top edge.
            .padding(.top, 1)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                // Side by side where they fit, the status under the count where they do
                // not - a long unit ("noch etwa 1 Std., 5 Min.") beside a five-digit
                // count can outrun the narrowest phone.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        todayText
                        Spacer(minLength: 8)
                        statusText
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        todayText
                        statusText
                    }
                }

                if let projection {
                    projectionText(projection)
                        .font(.caption)
                        .sceneOverlayForegroundStyle(secondary: true)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // One statement to VoiceOver: the count, the time left or "Goal met", and the
        // projection, in reading order.
        .accessibilityElement(children: .combine)
    }

    // MARK: - Lines

    /// "Today 2,900 / 4,800" - formatted by the environment's locale, so the grouping
    /// separator follows the language the rest of the tank is drawn in. VoiceOver reads it
    /// as words, since "slash" is how it would otherwise say the separator.
    private var todayText: some View {
        Text("Tank.Walk.Today \(walk.steps, format: .number) \(walk.goal, format: .number)", bundle: .module)
            .font(.footnote.weight(.semibold).monospacedDigit())
            .sceneOverlayForegroundStyle()
            .accessibilityLabel(Text(
                "Tank.Walk.Today.Accessibility \(walk.steps, format: .number) \(walk.goal, format: .number)",
                bundle: .module
            ))
    }

    @ViewBuilder
    private var statusText: some View {
        if walk.isMet {
            Text("Tank.Walk.GoalMet", bundle: .module)
                .font(.footnote.weight(.semibold))
                .sceneOverlayForegroundStyle()
        } else {
            let left = Duration.seconds(walk.minutesLeft * 60)
            Text("Tank.Walk.TimeLeft \(left, format: Self.timeLeftFormat(width: .abbreviated))", bundle: .module)
                .font(.footnote)
                .sceneOverlayForegroundStyle(secondary: true)
                // The abbreviated unit is for the eye; VoiceOver gets the whole word.
                .accessibilityLabel(Text(
                    "Tank.Walk.TimeLeft \(left, format: Self.timeLeftFormat(width: .wide))",
                    bundle: .module
                ))
        }
    }

    /// Hours and minutes, never seconds: a remainder is at least a minute by construction,
    /// and a long one reads better as "1 hr, 5 min" than as sixty-five minutes.
    private static func timeLeftFormat(
        width: Duration.UnitsFormatStyle.UnitWidth
    ) -> Duration.UnitsFormatStyle {
        .units(allowed: [.hours, .minutes], width: width)
    }

    private func projectionText(_ projection: DailyWalkProjection) -> Text {
        let when = whenText(daysFromToday: projection.daysFromToday)
        switch projection.milestone {
        case .nextStage:
            return Text("Tank.Walk.Projection.NextStage \(creatureName) \(when)", bundle: .module)
        case .growsUp:
            return Text("Tank.Walk.Projection.GrowsUp \(creatureName) \(when)", bundle: .module)
        }
    }

    /// "today", "tomorrow", or "by Thursday". Each is a whole phrase in the catalog, the
    /// preposition included, because languages disagree about which of the three takes one.
    private func whenText(daysFromToday days: Int) -> Text {
        switch days {
        case ...0:
            return Text("Tank.Walk.When.Today", bundle: .module)
        case 1:
            return Text("Tank.Walk.When.Tomorrow", bundle: .module)
        default:
            let date = Calendar.current.date(byAdding: .day, value: days, to: now) ?? now
            return Text("Tank.Walk.When.Weekday \(date, format: .dateTime.weekday(.wide))", bundle: .module)
        }
    }
}

/// How far into today's goal the walk is: a thin ring filling as the steps come in, and a
/// check once the goal is met. Decorative - the line beside it says the same in words.
private struct DailyWalkRing: View {

    let fraction: Double
    let isMet: Bool
    let backdropIsBright: Bool

    @Environment(\.colorScheme) private var colorScheme

    /// The ring's empty track, on the rule the steps bar's empty segments follow: dark
    /// only over a bright scene in Light mode, light everywhere else.
    private var trackColor: Color {
        (colorScheme == .light && backdropIsBright)
            ? Color.secondary.opacity(0.18)
            : Color.white.opacity(0.25)
    }

    var body: some View {
        Group {
            if isMet {
                Image(systemName: "checkmark.circle.fill")
                    .resizable()
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Color.white, Color.green)
            } else {
                ZStack {
                    Circle()
                        .stroke(trackColor, lineWidth: 3)
                    Circle()
                        // A floor so a morning's first few hundred steps still show as
                        // something, the way the bar's first sliver does.
                        .trim(from: 0, to: max(0.03, fraction))
                        .stroke(Color.green, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .padding(1.5)
            }
        }
        .frame(width: 16, height: 16)
    }
}
