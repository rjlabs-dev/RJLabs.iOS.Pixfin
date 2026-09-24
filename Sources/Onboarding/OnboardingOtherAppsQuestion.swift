import Models
import SwiftUI

/// The other-apps page's question, `other_apps`: whether the reader has tried other step or
/// habit apps. Asked straight after the page answering their obstacles, to find the readers
/// who have quit one before: a yes is who the tour will ask what made them stop, and whose
/// reason the page after that answers.
///
/// **One answer, which may leave the device.** Whether somebody has used other apps is not
/// data about their body, so the page reports which answer was chosen, and no count, which
/// on a page taking one answer would always be 1 (`OnboardingFeature.questionAnswered`).
///
/// **The no is not a bare no.** The reference app puts a thumbs-down beside its "No", which
/// reads as a verdict on something; this one says what the answer means - "No, Pixfin is my
/// first" - beside a sparkle.
extension OnboardingProfile.OtherApps: OnboardingQuestion {

    static let questionID = "other_apps"
    static let mode = OnboardingQuestionMode.single
    static let answersLeaveTheDevice = true

    var symbol: String {
        switch self {
        case .yes: "hand.thumbsup.fill"
        case .no:  "sparkles"
        }
    }

    @MainActor var label: Text {
        switch self {
        case .yes: Text("Onboarding.OtherApps.Option.Yes", bundle: .module)
        case .no:  Text("Onboarding.OtherApps.Option.No", bundle: .module)
        }
    }
}
