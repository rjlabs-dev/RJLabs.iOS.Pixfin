import Models
import SwiftUI

/// The goal page's question, `goal`: what the reader wants from walking. The tour's first
/// question, asked straight after the reader meets the companion they named, and handed
/// back to them on the plan page at the end, a row each with the symbol it was ticked
/// beside.
///
/// **Several answers, none of which leaves the device.** A weight goal is health data, so
/// the page reports that it was answered, never which goals or how many: a count of all
/// six would name the weight goal (`OnboardingFeature.questionAnswered`).
///
/// **The habit row wears `repeat`, not a check.** A check in a circle is what a page taking
/// several answers puts at the end of a ticked row (`OnboardingQuestionRowMark`), so a habit
/// row that led with one would read as ticked before anyone had ticked it.
extension OnboardingProfile.Goal: OnboardingQuestion {

    static let questionID = "goal"
    static let mode = OnboardingQuestionMode.multiple
    static let answersLeaveTheDevice = false

    var symbol: String {
        switch self {
        case .energy:  "bolt.fill"
        case .mood:    "sun.max.fill"
        case .weight:  "scalemass.fill"
        case .fitness: "figure.walk"
        case .habit:   "repeat"
        case .outside: "leaf.fill"
        }
    }

    @MainActor var label: Text {
        switch self {
        case .energy:  Text("Onboarding.Goal.Option.Energy", bundle: .module)
        case .mood:    Text("Onboarding.Goal.Option.Mood", bundle: .module)
        case .weight:  Text("Onboarding.Goal.Option.Weight", bundle: .module)
        case .fitness: Text("Onboarding.Goal.Option.Fitness", bundle: .module)
        case .habit:   Text("Onboarding.Goal.Option.Habit", bundle: .module)
        case .outside: Text("Onboarding.Goal.Option.Outside", bundle: .module)
        }
    }
}
