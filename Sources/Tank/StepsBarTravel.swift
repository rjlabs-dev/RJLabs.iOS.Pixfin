import Foundation

/// The steps bar's journey from the count it is drawn at to the count the tank has
/// actually walked - made one leg at a time, stopping at every growth line that bought
/// the creature a stage so the stage-up plays before the bar moves on.
///
/// A step delivery is a lump. HealthKit writes step samples in batches rather than per
/// step, background delivery is capped at hourly, and a walk taken away from the app
/// arrives all at once when the user comes back to it - so the number the bar is handed
/// moves by hundreds or thousands at a time. Drawn straight, that lands as a cut.
///
/// **The stops are the point.** A line the bar crosses is a stage the creature earned,
/// and the creature changing is the payoff of the whole walk - so the bar does not run
/// through it. It fills to the line, stops, and waits there while the creature
/// transforms; only when the transformation has finished does it set off for the next
/// line. A long walk read at the moment the app opens therefore plays as a climb, a
/// stage-up, a climb, a stage-up, each given its own moment.
///
/// It used to be one fill with the stage-ups timed along it, capped at 3.5 seconds for
/// the whole bar. On a walk that crossed several lines the cap squeezed each segment
/// into under a second, the flourishes raced along behind the fill, and the creature -
/// drawn from the live count rather than the drawn one - had already changed into its
/// last stage before the bar had crossed the first line.
///
/// It also stops, without waiting, at every line of the journey's own scenery, so the
/// water shifts as the bar passes the point that bought it rather than the instant the
/// delivery landed.
///
/// `TankFeature` runs the journey as a small state machine - a leg is an effect that
/// animates the bar to its next stop and reports back, a hold is the creature's own
/// transformation window - and this type is what that machine is built on: where it is
/// in that cycle, how fast the bar moves, and where it stops next.
public struct StepsBarTravel: Equatable, Sendable {

    /// Where the travel is in its cycle of moving and waiting.
    public enum Phase: Equatable, Sendable {

        /// A leg is animating the bar toward its next stop, and reports back when the
        /// animation has had time to finish.
        case moving

        /// The bar is stopped while the creature transforms, and moves on when the
        /// transformation's own window closes.
        ///
        /// `revealing` is the growth segment the transformation brings the creature to.
        /// The creature is drawn at it from the moment the transformation starts - in
        /// the same turn the transformation is raised, so the scene never sees the new
        /// stage without the flourish that is meant to reveal it. `nil` when the travel
        /// is only waiting out a transformation that was already playing when it
        /// arrived: a parked one resuming as the tank comes back on screen.
        case holding(revealing: Int?)
    }

    public var phase: Phase

    /// The pace of this travel, fixed when it set off: `secondsPerStep(distance:...)`.
    ///
    /// Fixed rather than re-derived per leg, so a travel keeps one speed from line to
    /// line. A delivery landing mid-travel extends the journey at the pace it already
    /// had, which is the pace of a walk, and a walk does not speed up because more of it
    /// arrived.
    public let secondsPerStep: Double

    public init(phase: Phase = .moving, secondsPerStep: Double) {
        self.phase = phase
        self.secondsPerStep = secondsPerStep
    }

    /// Whether the travel is waiting on a transformation rather than moving the bar.
    public var isHolding: Bool {
        if case .holding = phase { return true }
        return false
    }

    // MARK: - Pace

    /// Seconds the bar takes to cross one whole growth segment, so a delivery is paced
    /// against the creature's own ladder rather than against a flat duration: a 3-stage
    /// octopus and a 7-stage moray both take this long per stage, on the same
    /// per-ordinal step budget.
    ///
    /// Onboarding's first page climbed faster, 1.75 seconds a line, while it drew a betta
    /// growing on this bar: that page was paced for a reader who is gone within seconds,
    /// where the tank is paced for someone who has come to see what their walk grew. What
    /// onboarding keeps from the tank is the stop: the meet page's companion holds a stage
    /// for exactly as long as this bar waits at its line.
    public static let segmentSeconds: Double = 2.0

    /// The least time a whole travel spends moving the bar, so a delivery of a couple of
    /// hundred steps reads as the bar gliding rather than a flicker. A travel that short
    /// moves the bar about a point, which is barely anything - but a point that slides is
    /// legible where a point that cuts is not.
    ///
    /// Spent across the whole travel rather than per leg, by slowing the pace: a floor per
    /// leg would crawl across the few steps left before a line and then snap back to speed
    /// after it.
    public static let minimumSeconds: Double = 0.5

    /// The pace for a travel setting off across `distance` steps, in seconds per step.
    ///
    /// Distance is measured in *segments* rather than steps so the pace means the same
    /// thing on every tank: a tank #3's 60,000-step budget is walked no faster than a
    /// tank #1's 40,000, and a dense ladder is not hurried past its own milestones.
    ///
    /// **There is no ceiling on the whole travel, and that is a reversal.** There used to
    /// be one, so a catch-up could not hold the screen, and it was what made a long walk
    /// unwatchable: it kept the total under 3.5 seconds by running every segment faster,
    /// so the more a walk had earned, the less of it anyone could see. A travel now takes
    /// as long as its segments do, plus a transformation at every stage it crosses. The
    /// longest one there is - a whole budget arriving at once - is the rarest, and it is
    /// the one that has the most to show.
    public static func secondsPerStep(
        distance: Double,
        stepBudget: Int,
        segmentsPerBar: Int
    ) -> Double {
        guard stepBudget > 0 else { return 0 }
        let stepsPerSegment = Double(stepBudget) / Double(max(1, segmentsPerBar))
        let pace = segmentSeconds / stepsPerSegment
        guard distance > 0 else { return pace }
        return max(pace, minimumSeconds / distance)
    }

    /// How long a leg from `from` to `to` takes at this travel's pace.
    public func legDuration(from: Double, to: Double) -> Double {
        abs(to - from) * secondsPerStep
    }

    // MARK: - Stops

    /// The count the bar travels to next: the first line strictly past `from` on the way
    /// to `to`, or `to` itself when no line lies between them.
    ///
    /// Lines come from both bars the tank is paced against - the creature's growth
    /// segments, where a stage-up may be owed, and the journey's scenery, which only
    /// needs the bar to have got there. The travel decides at each stop which kind it
    /// reached, so this only has to say where the next one is.
    ///
    /// **A backwards travel makes no stops.** HealthKit counts can come down - samples
    /// deleted in the Health app, or a source revising its history - and the creature
    /// follows its bar down, but nothing is owed on the way: a stage lost emits no
    /// advance. So the bar goes straight to the lower count, and the creature and the
    /// scenery drop with it when it arrives.
    public static func nextStop(
        from: Double,
        toward to: Double,
        stepBudget: Int,
        growthSegments: Int,
        sceneSegments: Int
    ) -> Double {
        guard to > from, stepBudget > 0 else { return to }
        let lines = [growthSegments, sceneSegments].compactMap {
            line(after: from, stepBudget: stepBudget, segments: $0)
        }
        return min(to, lines.min() ?? to)
    }

    /// The first line of a `segments`-segment bar strictly past `steps`, or `nil` when the
    /// bar has no line left past it.
    static func line(after steps: Double, stepBudget: Int, segments: Int) -> Double? {
        let segments = max(1, segments)
        for segment in 1...segments {
            let line = Double(lineSteps(segment, stepBudget: stepBudget, segments: segments))
            if line > steps { return line }
        }
        return nil
    }

    /// The step count at which `segment` is first complete: `segment` segments of the
    /// budget, rounded UP to a whole step.
    ///
    /// Rounded up because it has to be the exact inverse of
    /// `ProgressionBudgets.stepsSegment`, which divides with integer arithmetic and so
    /// credits a segment only once the count has fully reached it. A stop one step short
    /// of that - 13,333 on a guppy's first line, where the segment lights at 13,334 -
    /// would park the bar a hair before the line and hold the creature back a whole leg.
    static func lineSteps(_ segment: Int, stepBudget: Int, segments: Int) -> Int {
        let segments = max(1, segments)
        return (segment * stepBudget + segments - 1) / segments
    }
}
