import Foundation
import Models
import Progression

/// Activity level, as the Progress tab draws it: where the reader's walking sits on a scale of
/// steps a day that researchers use, and where their plan takes them on it - the reference's Your
/// BMI card, for steps.
///
/// **The bands are Tudor-Locke and Bassett's** ("How many steps/day are enough?", Sports Medicine,
/// 2004): under 5,000, 5,000 to 7,499, 7,500 to 9,999, 10,000 to 12,499, and 12,500 and over. The
/// card's info sheet names the paper. **The names are Pixfin's**, gentler than the paper's
/// sedentary, low active, somewhat active, active and highly active - and each names the activity
/// rather than the reader, since an adjective about the reader would have to agree with them in
/// half the app's languages, and their gender is not known.
///
/// **The reader's number is their last 30 whole days**, in `StepPace`'s reading - the days that
/// recorded any steps, at least three of them, rounded to the nearest hundred - which is how Changes
/// reads its 30 days. Today is still going, so it is not one of them. With fewer than three days
/// there is no card: a band from two days is a guess.
///
/// **The plan's number is 8,000 a day, or today's goal when that is higher**: where walking the
/// plan leads (`WalkPlanProjection.targetSteps`), or where the reader's goal already is. So the
/// plan's band is never below moderate activity, which 8,000 is in.
///
/// **The headline leads with the plan**, and never names a band below the reader's own: the plan
/// takes them to its band when that is higher than theirs, keeps them at it when the two are the
/// same, and when the plan's band is lower - a slow week after a month walked high, since the goal
/// is set from the week - it says they are ahead of their plan. Neither of the other two is true
/// there: keeping them at their own band names one the plan's number is not in, and keeping them at
/// the plan's names one they are not in.
///
/// Nothing here is stored and nothing leaves the device: the band is a measurement of the reader,
/// read from Health, so it rides no analytics event.
struct ProgressActivityLevel: Equatable {

    /// A band of steps a day, from the paper, lowest first.
    enum Band: Int, CaseIterable, Comparable, Identifiable, Sendable {
        case gettingStarted = 1
        case light
        case moderate
        case high
        case veryHigh

        /// Where each band after the first begins, in steps a day: the paper's 5,000, 7,500, 10,000
        /// and 12,500. The one table the bands, their ranges and the scale are all read from.
        static let thresholds = [5_000, 7_500, 10_000, 12_500]

        /// How many steps a day the last band's segment of the scale spans. The band has no top, so
        /// it is given the width of the three below it, and a number past its end sits at the
        /// scale's right end.
        static let openBandSpan = 2_500

        /// The band `steps` a day falls in. Each threshold opens its band, so 5,000 is light
        /// activity and 4,999 is not yet.
        init(steps: Int) {
            let crossed = Self.thresholds.filter { steps >= $0 }.count
            self = Band(rawValue: crossed + 1) ?? .veryHigh
        }

        /// The fewest steps a day in the band: `0` for the first.
        var lowerBound: Int {
            rawValue == 1 ? 0 : Self.thresholds[rawValue - 2]
        }

        /// The most steps a day in the band - 4,999 for the first - or `nil` for the last, which
        /// has no top.
        var upperBound: Int? {
            rawValue <= Self.thresholds.count ? Self.thresholds[rawValue - 1] - 1 : nil
        }

        var id: Int { rawValue }

        static func < (lhs: Band, rhs: Band) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    /// What the card says first: where the plan takes the reader.
    enum Headline: Equatable {
        /// The plan's band is higher than the reader's: walking it takes them there.
        case takesYouTo(Band)
        /// The plan's band and the reader's are the same one: walking it keeps them there.
        case keepsYouAt(Band)
        /// The reader's band is higher than the plan's: they are ahead of it.
        case aheadOfYourPlan
    }

    /// A number's place on the scale: its band's segment, and how far across that segment it sits.
    struct ScalePoint: Equatable {
        let band: Band
        /// `0` at the segment's left end, `1` at its right.
        let fraction: Double
    }

    /// The days the reader's number is averaged over: the last 30 whole days, the period Changes'
    /// 30-day row reads.
    static let periodDays = 30

    /// The reader's average steps a day over the last 30 whole days, rounded to the nearest hundred.
    let yourSteps: Int
    /// Where the plan leads: 8,000 a day, or today's goal when that is higher.
    let planSteps: Int

    init(yourSteps: Int, planSteps: Int) {
        self.yourSteps = yourSteps
        self.planSteps = planSteps
    }

    /// From the tab's one read: the last 30 whole days before `today`, and today's goal, which is
    /// set from the week before it exactly as the tank sets it. `nil` - no card - while those 30
    /// days hold fewer than three with steps.
    init?(history: WalkPlanHistory, today: DayKey) {
        let calendar = history.calendar
        guard let first = today.adding(days: -Self.periodDays, in: calendar),
              let yesterday = today.adding(days: -1, in: calendar),
              let average = history.averageSteps(from: first, through: yesterday)
        else { return nil }
        self.init(
            yourSteps: average,
            planSteps: max(WalkPlanProjection.targetSteps, history.goal(on: today))
        )
    }

    /// The band the reader's walking is in.
    var yourBand: Band { Band(steps: yourSteps) }

    /// The band the plan leads to: moderate activity at least, since the plan leads to 8,000.
    var planBand: Band { Band(steps: planSteps) }

    var headline: Headline {
        if planBand > yourBand { return .takesYouTo(planBand) }
        if planBand == yourBand { return .keepsYouAt(yourBand) }
        return .aheadOfYourPlan
    }

    /// Where the You marker points.
    var yourPoint: ScalePoint { Self.scalePoint(of: yourSteps) }

    /// Where the Your plan marker points.
    var planPoint: ScalePoint { Self.scalePoint(of: planSteps) }

    /// Where `steps` a day sits on the scale: five equal segments, one a band, with the steps
    /// spread evenly across each - the first band's 5,000 across its segment, and every other
    /// band's 2,500 across its own. A number past the last band's first 2,500 sits at its end.
    static func scalePoint(of steps: Int) -> ScalePoint {
        let band = Band(steps: steps)
        let span = band.upperBound.map { $0 + 1 - band.lowerBound } ?? Band.openBandSpan
        let fraction = Double(steps - band.lowerBound) / Double(span)
        return ScalePoint(band: band, fraction: min(1, max(0, fraction)))
    }

    /// The same place as a share of the scale's whole length, from `0` at its left end to `1` at
    /// its right, ignoring the gaps between segments.
    static func scalePosition(of steps: Int) -> Double {
        let point = scalePoint(of: steps)
        return (Double(point.band.rawValue - 1) + point.fraction) / Double(Band.allCases.count)
    }

    /// How far from the scale's left end `point` is, on a scale `width` wide whose segments stand
    /// `spacing` apart: the start of its band's segment, and its share of that segment. Counted on
    /// the segments rather than on the whole width, so a number that opens a band points at the
    /// start of its segment, never into the gap before it.
    static func offset(of point: ScalePoint, width: CGFloat, spacing: CGFloat) -> CGFloat {
        let count = CGFloat(Band.allCases.count)
        let segment = max(0, (width - spacing * (count - 1)) / count)
        let index = CGFloat(point.band.rawValue - 1)
        return index * (segment + spacing) + CGFloat(point.fraction) * segment
    }
}
