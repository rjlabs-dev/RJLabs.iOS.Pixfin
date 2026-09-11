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
/// Four cues across the two impact axes, and the split is by *kind of event*
/// rather than by importance: a discrete thing landing gets crispness
/// (`.rigid`), a mass arriving gets weight (`.heavy`). So the water log tap is
/// a sharp click and the growth stage it can trigger is a heavy thud - a
/// crossing log reads as snap-then-thump.
///
/// `cooldownFinished()` tracks the tap it closes, so the two water cues are
/// one `.rigid` pair; `celebrate()` carries `stageAdvanced()`'s `.heavy` with
/// the `.success` pattern on top, so the two milestones are one `.heavy` pair
/// and completion is the bigger of them by ceremony rather than by weight.
/// Nothing sits off the pattern - keep it that way: a cue's style should be
/// derivable from which of the two pairs it belongs to.
///
/// `celebrate()` is the tank-completion payoff buzz - a success notification
/// pattern paired with a rigid impact so it reads as a distinct "you did it"
/// moment, and it happens once per five-to-ten-day tank. `stageAdvanced()` is
/// the `.rigid` milestone hit for when a creature reaches its next growth
/// stage: firm, but a single hit rather than a pattern, which is what keeps it
/// under the completion buzz on a tank whose last water segment is both events
/// at once. `waterLogged()` is the plain confirmation tap under both, on the
/// weight axis rather than the sharpness one, because it is the most frequent
/// of the three by an order of magnitude - up to four counted logs a day, plus
/// every uncounted one past the allowance.
///
/// All three now fire on both devices, and the two devices stack them
/// differently. On the **watch** they cannot collide at all: the tap's buzz is
/// immediate and optimistic, while the two milestones are driven by a snapshot
/// the phone pushes back, so they land a round trip later - and the milestone
/// switch there is exclusive, so a completing advance buzzes once, as
/// `celebrate()`. On the **phone** the whole cascade is synchronous, so the
/// water log that matures a creature *and* completes a tank fires all three
/// inside a few reducer turns. That is left as a crescendo rather than
/// suppressed - see `waterLogged()` for why the alternative is worse - and the
/// ladder is what makes it read as one: each hit is firmer than the last.
public protocol HapticsService: Sendable {
    func celebrate() async
    func stageAdvanced() async
    func waterLogged() async
    func cooldownFinished() async
}

public struct HapticsServiceImpl: HapticsService {

    public init() {}

    /// The `.success` notification is what makes this read as a payoff rather
    /// than as a large stage advance - it is a *pattern* rather than a single
    /// hit, and it is the only thing distinguishing the two on a tank whose
    /// final water segment is both events at once.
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
        // success-notification + soft-impact celebration pairing.
        WKInterfaceDevice.current().play(.success)
        #endif
    }

    /// `.heavy` - the top of the weight axis, swapped in for the `.rigid` this
    /// carried. A growth stage is the thing the whole water loop is *for*, and
    /// it happens only two to six times across a tank, so it can afford to be
    /// the biggest single hit in the app; weight is what communicates that,
    /// where the crispness it gave up communicates precision instead. That
    /// crispness went to `waterLogged()`, where a discrete confirmation wants
    /// it.
    @MainActor
    public func stageAdvanced() async {
        #if os(iOS)
        let impact = UIImpactFeedbackGenerator(style: .heavy)
        impact.prepare()
        impact.impactOccurred()
        #elseif os(watchOS)
        // Unchanged by the iOS swap, and deliberately: the Taptic engine has no
        // weight/sharpness axes to swap along. `.directionUp` and the tap's
        // `.start` are both firm single taps, and `.directionUp` is the
        // semantically exact one for an advance, so exchanging them would be
        // churn rather than a re-tuning. Under the completion `.success`, which
        // is a multi-tap pattern.
        WKInterfaceDevice.current().play(.directionUp)
        #endif
    }

    /// The tap that confirms a water log landed.
    ///
    /// `.rigid` - the crisp end of the sharpness axis, swapped with the
    /// `.heavy` that `stageAdvanced()` now carries. The pairing is the point,
    /// and it is the right way round: a tap is a discrete thing landing, so it
    /// wants a sharp click, while a growth stage is a mass arriving, so it
    /// wants weight. A log that crosses a segment boundary fires both and reads
    /// as snap-then-thump, which is an escalation rather than a repetition.
    ///
    /// It took three escalations to get here from the `.light` this shipped as
    /// (`.light` → `.medium` → `.heavy` → `.rigid`), the first two on the weight
    /// axis and the last one across to sharpness. If it still reads faint, the
    /// remaining levers are a compound pattern or Core Haptics - `.rigid` is
    /// already the crispest single style, and `.heavy` is spoken for.
    @MainActor
    public func waterLogged() async {
        #if os(iOS)
        let impact = UIImpactFeedbackGenerator(style: .rigid)
        impact.prepare()
        impact.impactOccurred()
        #elseif os(watchOS)
        // `.start` - the step up from the `.click` this shipped as, taken to
        // keep the wrist's two water cues in the same relationship the phone's
        // are: there, the log tap and `cooldownFinished()` are the same
        // `.heavy`. Left at `.click` the wrist would announce *"you may log
        // again"* more firmly than it announces the log itself, which is the
        // wrong way round whatever the absolute levels are.
        WKInterfaceDevice.current().play(.start)
        #endif
    }

    /// The ten-second water cooldown has elapsed: the log button is live again.
    ///
    /// The one cue here that reports a *state change the user did not cause*,
    /// which is why it exists at all - the countdown ring says "not yet" while
    /// you are looking at it, and this says "now" when you are not.
    ///
    /// `.rigid`, matching the log it follows, so the two read as one
    /// interaction closing rather than as a new event opening. It briefly ran
    /// `.heavy` while the log did too, and did not follow when the log moved -
    /// which left the "you may log again" cue heavier than the thing it
    /// permits. Keep the two in step: whatever `waterLogged()` is, this is.
    ///
    /// Its own method rather than a call to `waterLogged()` despite being
    /// identical again, because this protocol models *events* rather than
    /// waveforms - which is what let the two diverge and re-converge across
    /// three retunings without a call site changing.
    @MainActor
    public func cooldownFinished() async {
        #if os(iOS)
        let impact = UIImpactFeedbackGenerator(style: .rigid)
        impact.prepare()
        impact.impactOccurred()
        #elseif os(watchOS)
        WKInterfaceDevice.current().play(.start)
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
