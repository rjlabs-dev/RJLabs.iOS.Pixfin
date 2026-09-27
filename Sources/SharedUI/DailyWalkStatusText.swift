#if os(iOS)
import SwiftUI

/// What is left of today's walk, in words: "about 20 min left" until the day's goal is met, then
/// "Goal met". Said under the tank's steps bar, beside today's count, in the pill on the Progress
/// tab's Your plan card, and under the home-screen widget's bar, so they all say it one way.
///
/// **Time, not steps, for what is left.** People plan a walk in minutes, so the remainder comes in
/// as minutes (`DailyWalk.minutesLeft`, at about a hundred steps a minute) and is formatted by the
/// system, which localizes the unit and its plural for every language. The abbreviated unit is for
/// the eye; VoiceOver gets the whole word.
///
/// **No font and no ink of its own**: the tank draws it over the water, the tab on a plain card,
/// and each sets them for the state it draws.
public struct DailyWalkStatusText: View {

    private let isMet: Bool
    private let minutesLeft: Int

    public init(isMet: Bool, minutesLeft: Int) {
        self.isMet = isMet
        self.minutesLeft = minutesLeft
    }

    public var body: some View {
        if isMet {
            Text("DailyWalk.GoalMet", bundle: .module)
        } else {
            let left = Duration.seconds(minutesLeft * 60)
            Text("DailyWalk.TimeLeft \(left, format: Self.timeLeftFormat(width: .abbreviated))", bundle: .module)
                .accessibilityLabel(Self.spokenText(isMet: false, minutesLeft: minutesLeft))
        }
    }

    /// What this says, in the words VoiceOver reads: "about 20 minutes left", the unit spelled
    /// out, or "Goal met". For a surface that says today's walk to VoiceOver in full where it has
    /// no room to draw the time left: the home-screen widget's small tile, which draws only the
    /// ring, and a row the widget has had to drop it from.
    ///
    /// `nonisolated`, as the two below are, because it only builds a `Text`: a caller need not
    /// be on the main actor to say it, such as a modifier written as a `View` extension.
    nonisolated public static func spokenText(isMet: Bool, minutesLeft: Int) -> Text {
        guard !isMet else { return goalMetText }
        let left = Duration.seconds(minutesLeft * 60)
        return Text("DailyWalk.TimeLeft \(left, format: timeLeftFormat(width: .wide))", bundle: .module)
    }

    /// Hours and minutes, never seconds: a remainder is at least a minute by construction, and a
    /// long one reads better as "1 hr, 5 min" than as sixty-five minutes.
    nonisolated private static func timeLeftFormat(
        width: Duration.UnitsFormatStyle.UnitWidth
    ) -> Duration.UnitsFormatStyle {
        .units(allowed: [.hours, .minutes], width: width)
    }

    /// "Goal met" on its own, for a surface that needs the words without a walk to state: the
    /// Progress tab's activity calendar, whose legend names the check a day that met its goal
    /// wears. The same string, so the tab and the tank never say it two ways.
    nonisolated public static var goalMetText: Text {
        Text("DailyWalk.GoalMet", bundle: .module)
    }

    /// `goalMetText`'s words as a string, for a VoiceOver label assembled from parts - the
    /// calendar's days read out.
    public static var goalMetWords: String {
        String(localized: "DailyWalk.GoalMet", bundle: .module)
    }
}
#endif
