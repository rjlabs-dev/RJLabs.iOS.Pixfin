import Models
import SwiftUI

/// The source page's question, `source`: where the reader heard about Pixfin. Asked after the
/// page on how Pixfin works differently, and the one question in the tour that feeds Pixfin
/// rather than the reader: nothing on a later page hands it back. It is the only per-reader
/// channel data the app can have - there is no attribution SDK, and analytics keeps no person
/// profiles - so the answer rides `onboarding_completed` and every `paywall_*` event as
/// `acquisition_source`, which is what lets a channel's conversion rate be read at all. That is
/// why it costs the reader one tap and nothing more.
///
/// **One answer, which may leave the device.** Where somebody heard about an app is not data
/// about their body, so the page reports which source was chosen, and no count, which on a page
/// taking one answer would always be 1 (`OnboardingFeature.questionAnswered`).
///
/// **Neutral symbols, never the brands' logos.** The logos are trademarks, and SF Symbols
/// carries none of them.
///
/// **The four platforms are named verbatim**, the different page's rule for Pixfin's own name:
/// X, Facebook, Instagram and TikTok are the same words in every language the app speaks, so
/// there is nothing for a translator to do with them. The other rows are catalog strings,
/// with Google as an example of web search and ChatGPT and Gemini as examples of AI.
extension OnboardingProfile.Source: OnboardingQuestion {

    static let questionID = "source"
    static let mode = OnboardingQuestionMode.single
    static let answersLeaveTheDevice = true

    var symbol: String {
        switch self {
        case .appStore:  "magnifyingglass"
        case .webSearch: "globe"
        case .x:         "at"
        case .facebook:  "person.3.fill"
        case .instagram: "camera.fill"
        case .tiktok:    "music.note"
        case .ai:        "wand.and.sparkles"
        case .friend:    "person.2.fill"
        case .other:     "ellipsis.circle.fill"
        }
    }

    @MainActor var label: Text {
        switch self {
        case .appStore:  Text("Onboarding.Source.Option.AppStore", bundle: .module)
        case .webSearch: Text("Onboarding.Source.Option.WebSearch", bundle: .module)
        case .x:         Text(verbatim: "X")
        case .facebook:  Text(verbatim: "Facebook")
        case .instagram: Text(verbatim: "Instagram")
        case .tiktok:    Text(verbatim: "TikTok")
        case .ai:        Text("Onboarding.Source.Option.AI", bundle: .module)
        case .friend:    Text("Onboarding.Source.Option.Friend", bundle: .module)
        case .other:     Text("Onboarding.Source.Option.Other", bundle: .module)
        }
    }
}
