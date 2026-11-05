import Dependencies
import Foundation

#if os(iOS)
import StoreKit
import UIKit
#endif

/// Wraps the App Store rating prompt. Apple rate-limits to 3 prompts per
/// rolling 365-day window automatically; the app just calls `requestReview()`
/// at its two moments and the system decides whether to actually show the
/// sheet. The first is onboarding's commit page, a second after the reader's
/// hold there completes, before the reader has seen a price; the second is a first tank completing
/// after at least three active days.
///
/// It returns without saying whether anything showed - Apple never tells, the
/// reader can turn the requests off, and TestFlight ignores the call - so a
/// caller records that it *asked*, never that a dialog appeared.
///
/// Kept as a `@Dependency` so tests can suppress the prompt (Inert) or assert
/// it should not be called (Unimplemented).
public protocol ReviewPromptService: Sendable {
    func requestReview() async
}

public struct ReviewPromptServiceImpl: ReviewPromptService {

    public init() {}

    @MainActor
    public func requestReview() async {
        #if os(iOS)
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
        else { return }
        AppStore.requestReview(in: scene)
        #endif
        // watchOS has no in-app App Store review surface — no-op. The iOS app
        // owns the rating moment; the watch never drives the prompt.
    }
}

#if DEBUG
/// A rating prompt that shows nothing and returns at once, for UI-test launches.
///
/// A development build shows Apple's dialog on every request, with a Submit that posts
/// nothing - over the app, and over the taps XCUITest makes, which then land on the dialog
/// instead of the page under it. So `AppLaunch` swaps this in whenever a launch is a UI-test
/// run, and a normal development run keeps the real dialog. It lives here rather than beside
/// `InertReviewPromptService` because the app links this target and not the test helpers; and
/// it returns rather than suspending, so onboarding's commit page still reports the ask.
public struct MockReviewPromptService: ReviewPromptService {

    public init() {}

    public func requestReview() async {}
}
#endif

extension DependencyValues {

    public var reviewPromptService: any ReviewPromptService & Sendable {
        get { self[ReviewPromptServiceKey.self] }
        set { self[ReviewPromptServiceKey.self] = newValue }
    }

    public enum ReviewPromptServiceKey: DependencyKey {
        public static let liveValue: any ReviewPromptService & Sendable = ReviewPromptServiceImpl()
    }
}
