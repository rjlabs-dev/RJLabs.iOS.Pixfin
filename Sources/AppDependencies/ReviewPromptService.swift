import Dependencies
import Foundation

#if os(iOS)
import StoreKit
import UIKit
#endif

/// Wraps the App Store rating prompt. Apple rate-limits to 3 prompts per
/// rolling 365-day window automatically; the app just calls `requestReview()`
/// at appropriate moments (first tank completion + ≥3 active days, etc.) and
/// the system decides whether to actually show the sheet.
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

extension DependencyValues {

    public var reviewPromptService: any ReviewPromptService & Sendable {
        get { self[ReviewPromptServiceKey.self] }
        set { self[ReviewPromptServiceKey.self] = newValue }
    }

    public enum ReviewPromptServiceKey: DependencyKey {
        public static let liveValue: any ReviewPromptService & Sendable = ReviewPromptServiceImpl()
    }
}
