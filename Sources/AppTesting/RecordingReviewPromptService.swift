import AppDependencies
import Foundation

// MARK: - Recording review prompt service
//
// Counts every request for Apple's rating dialog, so a reducer test asserts exactly
// how many times a feature asked - onboarding's commit page once per run, the tank
// once at a first completion - without StoreKit or a window scene. An `actor`
// because `ReviewPromptService.requestReview()` is `async`.
//
// Returns immediately, unlike `InertReviewPromptService`, which suspends forever:
// both callers send an action once the request returns, and a suspend-forever stub
// would never let it arrive. `UnimplementedReviewPromptService` is the one for a test
// asserting nothing asks at all.
//
//     let reviewPrompt = RecordingReviewPromptService()
//     let store = TestStore(...) { OnboardingFeature() } withDependencies: {
//         $0.reviewPromptService = reviewPrompt
//     }
//     await clock.advance(by: OnboardingFeature.reviewPromptDelay)
//     await store.receive(\.reviewPromptRequested) { ... }
//     #expect(await reviewPrompt.requests == 1)

public actor RecordingReviewPromptService: ReviewPromptService {

    /// How many times the dialog was asked for.
    public private(set) var requests = 0

    public init() {}

    public func requestReview() async {
        requests += 1
    }
}
