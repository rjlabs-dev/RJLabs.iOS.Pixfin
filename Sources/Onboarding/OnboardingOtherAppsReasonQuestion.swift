import Models
import SwiftUI

/// The other-apps-reason page's question, `other_apps_reason`: what made the reader stop
/// using the other step or habit apps they tried. Asked only after a yes on the other-apps
/// page (`OnboardingFlow.isOnPath`), so the page after it can answer their reason with how
/// Pixfin works differently.
///
/// **Several answers, which may leave the device.** People give up an app for more than one
/// reason, so the page takes every one that fits. Why somebody gave up an app is not data about
/// their body, so the page reports which reasons were ticked, in the page's own order, as well
/// as how many (`OnboardingFeature.questionAnswered`): which reason is most common is worth
/// knowing.
///
/// **Every row is the reader speaking**, as the obstacles page's rows are, and none describes
/// the reader with a word that agrees with them: in the languages where "bored" would, the
/// boring row says the app bored them instead.
///
/// **Two symbols are the obstacles page's own**: forgetting and boredom wear the same bell and
/// the same `zzz` there, since they mean the same thing.
extension OnboardingProfile.OtherAppsReason: OnboardingQuestion {

    static let questionID = "other_apps_reason"
    static let mode = OnboardingQuestionMode.multiple
    static let answersLeaveTheDevice = true

    var symbol: String {
        switch self {
        case .streak:  "flame.fill"
        case .meaning: "number"
        case .forgot:  "bell.slash.fill"
        case .effort:  "list.bullet.clipboard.fill"
        case .boring:  "zzz"
        }
    }

    @MainActor var label: Text {
        switch self {
        case .streak:  Text("Onboarding.OtherAppsReason.Option.Streak", bundle: .module)
        case .meaning: Text("Onboarding.OtherAppsReason.Option.Meaning", bundle: .module)
        case .forgot:  Text("Onboarding.OtherAppsReason.Option.Forgot", bundle: .module)
        case .effort:  Text("Onboarding.OtherAppsReason.Option.Effort", bundle: .module)
        case .boring:  Text("Onboarding.OtherAppsReason.Option.Boring", bundle: .module)
        }
    }
}
