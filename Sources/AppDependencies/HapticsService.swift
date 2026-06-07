import Dependencies
import Foundation

#if os(iOS)
import UIKit
#elseif os(watchOS)
import WatchKit
#endif

/// Wraps UIKit haptic feedback. Kept as a `@Dependency` so reducers fire
/// haptics through an effect (never inline) and tests can suppress them
/// (Inert) or assert they should not fire (Unimplemented).
///
/// `celebrate()` is the tank-completion payoff buzz — a success notification
/// feedback paired with a soft impact so it reads as a distinct "you did it"
/// moment. `stageAdvanced()` is the lighter milestone tap for when a creature
/// reaches its next growth stage (the watch's foreground milestone feedback),
/// deliberately gentler so frequent stage-ups don't over-buzz.
public protocol HapticsService: Sendable {
    func celebrate() async
    func stageAdvanced() async
}

public struct HapticsServiceImpl: HapticsService {

    public init() {}

    @MainActor
    public func celebrate() async {
        #if os(iOS)
        let notification = UINotificationFeedbackGenerator()
        notification.prepare()
        notification.notificationOccurred(.success)

        let impact = UIImpactFeedbackGenerator(style: .soft)
        impact.prepare()
        impact.impactOccurred(intensity: 0.85)
        #elseif os(watchOS)
        // watchOS routes haptics through the Taptic engine, not UIKit feedback
        // generators. `.success` is the closest analogue to the iOS
        // success-notification + soft-impact celebration pairing.
        WKInterfaceDevice.current().play(.success)
        #endif
    }

    @MainActor
    public func stageAdvanced() async {
        #if os(iOS)
        let impact = UIImpactFeedbackGenerator(style: .rigid)
        impact.prepare()
        impact.impactOccurred()
        #elseif os(watchOS)
        // A single upward tap — lighter than the completion `.success`.
        WKInterfaceDevice.current().play(.directionUp)
        #endif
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
