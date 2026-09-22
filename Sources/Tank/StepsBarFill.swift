import Foundation

/// The steps bar's travel between two counts, and the clock the stage-ups along
/// it are paced against.
///
/// A step delivery is a lump. HealthKit writes step samples in batches rather
/// than per step, background delivery is capped at hourly, and a walk taken away
/// from the app arrives all at once when the user comes back to it - so the number
/// the bar is handed moves by hundreds or thousands at a time. Drawn straight, that
/// lands as a cut.
///
/// Two moments plan one: a delivery to a tank somebody is watching, and a **return**
/// to a tank whose drawn count was held back while nobody was (`TankFeature`'s
/// `moveStepsBar`). The second is the one the user notices, because it is the whole
/// of a walk rather than the tail of one.
///
/// **What makes it worth modelling rather than just animating** is the creature.
/// A delivery can cross a growth line, and the flourish for that crossing has to
/// play when the bar *visibly reaches* the line - not when the delivery arrived,
/// which is the whole of the travel earlier. So the fill is a plan the rest of
/// the tank can interrogate: `delay(reaching:)` says when the bar passes a step
/// count, and `remaining(at:)` says when it comes to rest. Onboarding's first
/// page makes the same point in a scripted form ("one clock drives both"); this
/// is that clock for a real walk.
///
/// The travel is **linear** - one steady pace, the way steps arrive - which is
/// also what makes `delay(reaching:)` an exact answer rather than an estimate.
///
/// A second delivery landing mid-travel simply plans afresh from the count the
/// first one was heading to, and SwiftUI retargets the animation from wherever it
/// had got to. The new plan's crossing times are then optimistic by however much
/// of the old travel was left, which is at most `maximumSeconds` and in practice a
/// fraction of a second - two deliveries that close together are a phone catching
/// up, not a walk.
public struct StepsBarFill: Equatable, Sendable {

    /// Seconds the bar takes to cross one whole growth segment, so a delivery is
    /// paced against the creature's own ladder rather than against a flat
    /// duration: a 3-stage octopus and a 7-stage moray both take this long per
    /// stage, on the same per-ordinal step budget.
    ///
    /// Matched to onboarding's beat, which is the one place the fill has been
    /// tuned against a creature growing over it.
    public static let segmentSeconds: Double = 1.75

    /// Floor, so a delivery of a couple of hundred steps still reads as movement
    /// rather than a flicker. It moves the bar about a point, which is barely
    /// anything - but a point that slides is legible where a point that cuts is
    /// not.
    public static let minimumSeconds: Double = 0.35

    /// Ceiling, so a catch-up cannot hold the screen. A history import or a
    /// first foreground read after a long walk can move the bar most of its
    /// length, and at the pace above that would run past ten seconds.
    ///
    /// Two segments' worth. A delivery that crosses several lines therefore
    /// paces its flourishes closer together than they would be on a real walk -
    /// which is the right trade: before this they all fired in the same instant,
    /// and only the last one was ever seen.
    public static let maximumSeconds: Double = 3.5

    /// Where the bar started, in per-tank steps.
    public let from: Double

    /// Where it is going, in per-tank steps.
    public let to: Double

    /// When the travel began, so a later action can ask how much of it is left
    /// without anything having to hold a timer.
    public let startedAt: Date

    public let duration: Double

    public init(from: Double, to: Double, startedAt: Date, duration: Double) {
        self.from = from
        self.to = to
        self.startedAt = startedAt
        self.duration = duration
    }

    /// The travel a delivery earns, or `nil` when there is none to make - a
    /// delivery that repeated the count the bar already showed, which is most of
    /// them on a phone sitting still.
    ///
    /// Distance is measured in *segments* rather than steps so the duration
    /// means the same thing on every tank: a tank #3's 60,000-step budget is
    /// walked no faster than a tank #1's 40,000, and a dense ladder is not
    /// hurried past its own milestones.
    ///
    /// A **backwards** fill is planned like any other. HealthKit counts can come
    /// down - samples deleted in the Health app, or a source revising its history
    /// - and the creature follows its bar in both directions, so the bar may as
    /// well travel down rather than cut. Nothing is paced against it: a stage
    /// lost emits no advance.
    public static func plan(
        from: Double,
        to: Double,
        stepBudget: Int,
        segmentsPerBar: Int,
        now: Date
    ) -> StepsBarFill? {
        guard to != from, stepBudget > 0 else { return nil }
        let segments = max(1, segmentsPerBar)
        let travelled = abs(to - from) / Double(stepBudget) * Double(segments)
        let duration = min(maximumSeconds, max(minimumSeconds, travelled * segmentSeconds))
        return StepsBarFill(from: from, to: to, startedAt: now, duration: duration)
    }

    /// When the travelling bar passes `stepCount`, in seconds from the fill's
    /// start - which is what a stage-up waits for before it plays.
    ///
    /// Clamped into the fill's own window on both ends. A line already behind
    /// `from` has been passed (0), and one past `to` lands at the end: neither
    /// should happen, since the advances a delivery emits are by construction
    /// the lines it crossed, but a flourish that never plays is a worse failure
    /// than one that plays a beat early.
    ///
    /// Zero for a backwards fill, which crosses no lines going forward.
    public func delay(reaching stepCount: Double) -> Double {
        guard to > from else { return 0 }
        let fraction = (stepCount - from) / (to - from)
        return min(duration, max(0, fraction * duration))
    }

    /// Seconds of travel left at `now` - what a completion waits out so the bar
    /// reaches full before the celebration takes the screen.
    public func remaining(at now: Date) -> Double {
        max(0, duration - now.timeIntervalSince(startedAt))
    }

    /// Whether the bar is still moving. The reconcile leaves a running fill alone
    /// and snaps the drawn value the moment it is not.
    public func isRunning(at now: Date) -> Bool {
        remaining(at: now) > 0
    }
}
