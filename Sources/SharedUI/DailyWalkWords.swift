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

    /// "Today, 2,900 of 4,800 steps": `today(_:)` for VoiceOver, which would otherwise read the
    /// slash aloud.
    public static func todayAccessibility(_ walk: DailyWalk) -> Text {
        Text(
            "DailyWalk.Today.Accessibility \(walk.steps, format: .number) \(walk.goal, format: .number)",
            bundle: .module
        )
    }
}
