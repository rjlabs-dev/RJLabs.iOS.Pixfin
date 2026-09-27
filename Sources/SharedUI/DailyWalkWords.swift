import Models
import SwiftUI

/// Today's walk in words: "Today 2,900 / 4,800", and the same for VoiceOver.
///
/// **One sentence for it, on every surface that draws it.** The tank says it under the steps
/// bar, and the glance surfaces - the widget, the Lock Screen, the watch face and the watch
/// glance - say it from the snapshot the phone writes. In SharedUI, and not gated to iOS, because
/// the watch says it too, and a sentence written once per surface is a sentence free to drift.
///
/// **The numbers in full**, grouped by the environment's locale, as the tank has always drawn
/// them. No font and no ink of its own - each caller sets them for the canvas it draws on.
public enum DailyWalkWords {

    /// "Today 2,900 / 4,800": the steps walked since midnight over the day's goal.
    public static func today(_ walk: DailyWalk) -> Text {
        Text("DailyWalk.Today \(walk.steps, format: .number) \(walk.goal, format: .number)", bundle: .module)
    }

    /// "2,900 / 4,800": `today(_:)` without its word, for a line with no room for it. The Lock
    /// Screen's inline widget and the watch face's inline complication cut the word before the
    /// numbers, so the count survives where the sentence would not.
    public static func todayShort(_ walk: DailyWalk) -> Text {
        Text("DailyWalk.Today.Short \(walk.steps, format: .number) \(walk.goal, format: .number)", bundle: .module)
    }

    /// "Today, 2,900 of 4,800 steps": `today(_:)` for VoiceOver, which would otherwise read the
    /// slash aloud.
    public static func todayAccessibility(_ walk: DailyWalk) -> Text {
        Text(
            "DailyWalk.Today.Accessibility \(walk.steps, format: .number) \(walk.goal, format: .number)",
            bundle: .module
        )
    }
}

extension View {

    /// Today's walk as one element to VoiceOver, wherever a surface draws it in fewer words than it
    /// reads: "Today, 2,900 of 4,800 steps", then "about 20 minutes left" or "Goal met" as its
    /// value. So the time left is read even where there was no room to draw it: the home-screen
    /// widget's small tile, a medium tile's short column, and the Lock Screen's and the watch
    /// face's ring and lines.
    public func dailyWalkAccessibility(_ walk: DailyWalk) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(DailyWalkWords.todayAccessibility(walk))
            .accessibilityValue(DailyWalkStatusText.spokenText(isMet: walk.isMet, minutesLeft: walk.minutesLeft))
    }
}
