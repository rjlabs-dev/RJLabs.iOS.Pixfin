import Dependencies
import Foundation
import UIKit

/// Wraps UIKit haptic feedback. Kept as a `@Dependency` so reducers fire
/// haptics through an effect (never inline) and tests can suppress them
/// (Inert) or assert they should not fire (Unimplemented).
///
/// `celebrate()` is the tank-completion payoff buzz — a success
/// notification feedback paired with a soft impact so it reads as a
/// distinct "you did it" moment rather than a generic tap.
public protocol HapticsService: Sendable {
    func celebrate() async
}

public struct HapticsServiceImpl: HapticsService {

    public init() {}

    @MainActor
    public func celebrate() async {
        let notification = UINotificationFeedbackGenerator()
        notification.prepare()
        notification.notificationOccurred(.success)

        let impact = UIImpactFeedbackGenerator(style: .soft)
        impact.prepare()
        impact.impactOccurred(intensity: 0.85)
    }
}

extension DependencyValues {

    public var hapticsService: any HapticsService & Sendable {
        get { self[HapticsServiceKey.self] }
        set { self[HapticsServiceKey.self] = newValue }
    }

    public enum HapticsServiceKey: DependencyKey {
        public static let liveValue: any HapticsService & Sendable = HapticsServiceImpl()
    }
}
