import Models
import SwiftUI

/// The obstacles page's question, `obstacles`: what gets in the way of the reader walking
/// more. Asked after the activity question, so the reader names their own problem, and the
/// page after it hands each one back with the thing Pixfin does about it.
///
/// **Several answers, and the first question in the tour whose answers may leave the device.**
/// What gets in the way of walking is not health or fitness data about the reader, so the
/// page reports which obstacles were ticked, in the page's own order, as well as how many
/// (`OnboardingFeature.questionAnswered`): which obstacle is most common is worth knowing.
///
/// **Every row is the reader speaking**, "I forget" rather than "Forgetting", so ticking one
/// reads as saying it. In the languages whose adjectives agree with the speaker, none of them
/// describes the reader: "I'm too busy" is "I have no time" there.
extension OnboardingProfile.Obstacle: OnboardingQuestion {

    static let questionID = "obstacles"
    static let mode = OnboardingQuestionMode.multiple
    static let answersLeaveTheDevice = true

    var symbol: String {
        switch self {
        case .forget:     "bell.slash.fill"
        case .busy:       "calendar"
        case .scrolling:  "iphone"
        case .weather:    "cloud.rain.fill"
        case .boring:     "zzz"
        case .motivation: "battery.25percent"
        case .start:      "questionmark.circle.fill"
        }
    }

    @MainActor var label: Text {
        switch self {
        case .forget:     Text("Onboarding.Obstacles.Option.Forget", bundle: .module)
        case .busy:       Text("Onboarding.Obstacles.Option.Busy", bundle: .module)
        case .scrolling:  Text("Onboarding.Obstacles.Option.Scrolling", bundle: .module)
        case .weather:    Text("Onboarding.Obstacles.Option.Weather", bundle: .module)
        case .boring:     Text("Onboarding.Obstacles.Option.Boring", bundle: .module)
        case .motivation: Text("Onboarding.Obstacles.Option.Motivation", bundle: .module)
        case .start:      Text("Onboarding.Obstacles.Option.Start", bundle: .module)
        }
    }
}
