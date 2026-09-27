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
/// Two milestone cues: `stageAdvanced()` when the creature reaches its next
/// growth stage, and `celebrate()` when a tank completes. They share one `.heavy`
/// impact, and `celebrate()` carries the `.success` pattern on top, so completion
/// is the bigger of the two by ceremony rather than by weight - the haptic form of
/// the in-scene bloom reusing the stage flourish at higher intensity.
///
/// A third, `dailyWalkMet()`, is derived from that pair rather than chosen fresh:
/// it is `celebrate()`'s `.success` pattern without the `.heavy` hit under it. A
/// day's goal met is a payoff, so it gets the payoff; it is not a milestone -
/// nothing grew because of it - so it does not get the milestone.
///
/// All three fire on both devices. On the **watch** they cannot collide: they
/// are derived from a single snapshot diff, one per delivery, and completion
/// outranks an advance, which outranks today's goal met, so a delivery that does
/// all three buzzes once, as `celebrate()`. On the **phone** a step delivery that
/// matures a creature *and* completes its tank fires the advance and then the
/// payoff a few reducer turns apart, which reads as one escalating event.
public protocol HapticsService: Sendable {
    func celebrate() async
    func stageAdvanced() async
    func dailyWalkMet() async
}

public struct HapticsServiceImpl: HapticsService {

    public init() {}

    /// The `.success` notification is what makes this read as a payoff rather
    /// than as a large stage advance - it is a *pattern* rather than a single
    /// hit, and it is the only thing distinguishing the two on a tank whose
    /// final steps segment is both events at once.
    ///
    /// Its paired impact is `.heavy` at full intensity, by way of a `.soft` at
    /// 0.85 and then a `.rigid`. Soft is a cushioned, diffuse hit, which
    /// blunted the one moment in the app that should land hardest; rigid was
    /// crisp but lighter than the milestone it supersedes, so completion's
    /// impact under-weighed the stage advance inside it.
    ///
    /// `.heavy` puts it back on top by matching `stageAdvanced()` and adding
    /// the pattern - completion is now literally the milestone hit *plus* a
    /// payoff, which is the same relationship the in-scene bloom has to the
    /// stage-transition flourish it reuses at higher intensity.
    @MainActor
    public func celebrate() async {
        #if os(iOS)
        let notification = UINotificationFeedbackGenerator()
        notification.prepare()
        notification.notificationOccurred(.success)

        let impact = UIImpactFeedbackGenerator(style: .heavy)
        impact.prepare()
        impact.impactOccurred()
        #elseif os(watchOS)
        // watchOS routes haptics through the Taptic engine, not UIKit feedback
        // generators. `.success` is the closest analogue to the iOS
        // success-notification + heavy-impact celebration pairing.
        WKInterfaceDevice.current().play(.success)
        #endif
    }

    /// `.heavy` - the top of the weight axis. A growth stage is the thing the
    /// whole loop is *for*, and it happens only two to six times across a
    /// tank, so it can afford to be the biggest single hit in the app.
    @MainActor
    public func stageAdvanced() async {
        #if os(iOS)
        let impact = UIImpactFeedbackGenerator(style: .heavy)
        impact.prepare()
        impact.impactOccurred()
        #elseif os(watchOS)
        // The Taptic engine has no weight axis to follow the iOS style along.
        // `.directionUp` is a firm single tap and the semantically exact one
        // for an advance. Under the completion `.success`, which is a
        // multi-tap pattern.
        WKInterfaceDevice.current().play(.directionUp)
        #endif
    }

    /// The day's walk goal met - on the phone the cue that plays with the creature's
    /// loop on the tank, first seen met; on the wrist the buzz as a delivery closes
    /// today's ring with the watch app open. The `.success` notification alone: the
    /// payoff half of `celebrate()`, without the `.heavy` milestone hit, which belongs
    /// to growth.
    @MainActor
    public func dailyWalkMet() async {
        #if os(iOS)
        let notification = UINotificationFeedbackGenerator()
        notification.prepare()
        notification.notificationOccurred(.success)
        #elseif os(watchOS)
        // Played as a delivery closes today's ring while the watch app is open;
        // watchOS plays nothing for it in the background. The same `.success`
        // `celebrate()` plays, because on the wrist that is all completion is: the
        // Taptic engine has no weight axis for the `.heavy` hit the phone adds. The
        // two never land together - a delivery buzzes once, and completion
        // outranks a met goal.
        WKInterfaceDevice.current().play(.success)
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
