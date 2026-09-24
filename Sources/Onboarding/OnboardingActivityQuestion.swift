import Models
import SwiftUI

/// The activity page's question, `activity`: how active the reader's days are. Asked after
/// the goal question, and the answer is where the plan starts when Apple Health cannot say:
/// until Health has three days of the reader's last week, the tank's daily goal is set from
/// it (`DailyWalkGoal.starterSteps(for:)`), from 3,500 steps for mostly sitting to 10,000 for
/// very active. A week of real steps always wins over it.
///
/// **One answer, which never leaves the device.** An activity level is fitness data, so the
/// page reports that it was answered and nothing more - not even a count, which on a page
/// taking one answer would always be 1 (`OnboardingFeature.questionAnswered`).
///
/// **Every row carries a caption**, a few things a day like that holds ("Desk, car, sofa"),
/// so the reader picks the row that looks like their day rather than weighing four
/// adjectives against each other.
extension OnboardingProfile.Activity: OnboardingQuestion {

    static let questionID = "activity"
    static let mode = OnboardingQuestionMode.single
    static let answersLeaveTheDevice = false

    var symbol: String {
        switch self {
        case .sitting:     "chair.fill"
        case .someWalking: "figure.walk"
        case .onFeet:      "figure.walk.motion"
        case .very:        "figure.run"
        }
    }

    @MainActor var label: Text {
        switch self {
        case .sitting:     Text("Onboarding.Activity.Option.Sitting", bundle: .module)
        case .someWalking: Text("Onboarding.Activity.Option.SomeWalking", bundle: .module)
        case .onFeet:      Text("Onboarding.Activity.Option.OnFeet", bundle: .module)
        case .very:        Text("Onboarding.Activity.Option.Very", bundle: .module)
        }
    }

    @MainActor var caption: Text? {
        switch self {
        case .sitting:     Text("Onboarding.Activity.Option.Sitting.Caption", bundle: .module)
        case .someWalking: Text("Onboarding.Activity.Option.SomeWalking.Caption", bundle: .module)
        case .onFeet:      Text("Onboarding.Activity.Option.OnFeet.Caption", bundle: .module)
        case .very:        Text("Onboarding.Activity.Option.Very.Caption", bundle: .module)
        }
    }
}
