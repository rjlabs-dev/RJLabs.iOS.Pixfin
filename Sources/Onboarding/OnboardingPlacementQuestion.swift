import Models
import SwiftUI

/// The placement page's question, `placement`: where the reader wants their companion to live.
/// Asked after the source page, under the picture the tour's widget page drew - the companion
/// on the real home-screen widget - and answered where the reader chooses, not where the app
/// points: on the tank the tour hands over to, the diving buddy offers the widget how-to for the
/// places ticked here.
///
/// **Several answers, which may leave the device.** Where somebody wants a companion to live is
/// not data about their body, so the page reports which places were ticked, in its own order,
/// and how many (`OnboardingFeature.questionAnswered`); against widget adoption later, that is
/// what says whether the how-to works.
///
/// **"Just in the app" stands only on its own** (`isExclusive`): it contradicts every other
/// row, so ticking it clears them and ticking another clears it.
///
/// **The Apple Watch's row needs a watch**, which is the page's business rather than the
/// question's: it draws the row only while one is paired (`OnboardingFeature.State.placementOptions`).
///
/// **Every row is the reader speaking**, "On my Home Screen", so ticking one reads as saying it,
/// as on the obstacles page.
extension OnboardingProfile.Placement: OnboardingQuestion {

    static let questionID = "placement"
    static let mode = OnboardingQuestionMode.multiple
    static let answersLeaveTheDevice = true

    var symbol: String {
        switch self {
        case .homeScreen: "apps.iphone"
        case .lockScreen: "lock.fill"
        case .watch:      "applewatch"
        case .appOnly:    "iphone"
        }
    }

    var isExclusive: Bool {
        self == .appOnly
    }

    @MainActor var label: Text {
        switch self {
        case .homeScreen: Text("Onboarding.Placement.Option.HomeScreen", bundle: .module)
        case .lockScreen: Text("Onboarding.Placement.Option.LockScreen", bundle: .module)
        case .watch:      Text("Onboarding.Placement.Option.Watch", bundle: .module)
        case .appOnly:    Text("Onboarding.Placement.Option.AppOnly", bundle: .module)
        }
    }
}
