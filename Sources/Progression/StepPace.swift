import Foundation
import Models

/// The reader's own walking over the last week, and what it would mean for the
/// creature they are about to raise.
///
/// **Two surfaces show it, and they show the same numbers on purpose.** Onboarding's
/// plan page opens on it, a moment after the loader reads the reader's week, and the
/// paywall's walk page draws it again, the week beside the plan it sets. Both read it the
/// same way and project it onto the same tank, so the page a reader has just seen and the
/// plan before the price cannot disagree.
///
/// **It exists because the paywall used to sell a pet and nothing else.** Every
/// line on it was about the creature - who is waiting, which world, what it knows -
/// and none said what the reader gets out of it. A hard paywall is the worst place
/// for that gap, because nobody sees the app work before deciding. So the reader is
/// shown the one practical fact the app can state without a claim: this is how much
/// you walk now, and this is how long that would take to raise a companion.
///
/// **Here rather than in either feature**, because both need it and neither may
/// import the other. `Progression` already owns the step budgets it projects onto.
///
/// **Read from the week before today**, because today is still partway through
/// and would drag the average down whenever the page opens in the morning.
///
/// **Averaged over the days that recorded any steps**, not over seven. A day with
/// nothing recorded is usually a day the phone stayed on a desk rather than a
/// day of no walking, and counting it as zero would understate the person
/// reading.
///
/// **Nothing at all rather than a shaky number.** Fewer than three recorded days,
/// Health declined (a denied read returns zeros, so it lands here too) or a read
/// that failed all leave the numbers off the page.
///
/// **It never leaves the device.** A step average is a HealthKit-derived measurement
/// of the user, so it rides no analytics event, not even bucketed.
///
/// **It carries a plan, not only a description.** The average alone told the reader
/// what they already do; the tank now sets a daily goal from that same average
/// (`DailyWalkGoal`), so both surfaces lead with the goal - "your plan: 4,800 steps a
/// day" - and project the creature onto walking *that*. It is honest because it is the
/// goal the tank will actually set, read from the same week.
public struct StepPace: Hashable, Sendable {

    /// Steps per recorded day, rounded to the nearest hundred - a round number reads
    /// as a pace, where an exact one reads as surveillance.
    public let dailyAverage: Int
    /// The daily goal that average sets (`DailyWalkGoal.steps(forAverage:)`): the plan
    /// both surfaces lead with, and the goal the tank draws under its steps bar.
    public let dailyGoal: Int
    /// How many days the next tank would take walking `dailyGoal` every day, or `nil`
    /// when that is more than `longestPromisedDays`. The surfaces say something
    /// encouraging instead, because "about 27 days" tells someone who walks very
    /// little to give up.
    public let daysToGrowUp: Int?

    /// Days read, all before today.
    public static let windowDays = 7
    /// Days with any steps needed before anything is said.
    public static let minimumRecordedDays = 3
    /// The longest projection stated as a number of days.
    public static let longestPromisedDays = 14

    /// `dailyGoal` defaults to the goal `dailyAverage` sets, so a fixture only has to
    /// name the average - and cannot name a goal the app would never set by accident.
    public init(dailyAverage: Int, dailyGoal: Int? = nil, daysToGrowUp: Int?) {
        self.dailyAverage = dailyAverage
        self.dailyGoal = dailyGoal ?? DailyWalkGoal.steps(forAverage: dailyAverage)
        self.daysToGrowUp = daysToGrowUp
    }

    /// `nil` when there is nothing honest to say - see the type's doc.
    ///
    /// `stepsBudget` is the next tank's, so a projection shown to someone about to
    /// start their third tank uses that tank's budget rather than a first tank's.
    /// The days come from the goal, which comes from the rounded average, so the
    /// numbers on the page agree with each other.
    public init?(dailyCounts: [DayCount], stepsBudget: Int) {
        guard stepsBudget > 0, let average = Self.averageSteps(dailyCounts: dailyCounts) else {
            return nil
        }
        let goal = DailyWalkGoal.steps(forAverage: average)
        self.init(
            dailyAverage: average,
            dailyGoal: goal,
            daysToGrowUp: Self.daysToGrowUp(steps: stepsBudget, goal: goal)
        )
    }

    /// How many days of walking `goal` a day it takes to walk `steps`: rounded, at least one,
    /// and `nil` past `longestPromisedDays` - or for no goal at all.
    ///
    /// The one rule for a number of days a creature takes to grow up, so every surface that
    /// states one states it the same way: this type's own projection, and onboarding's plan
    /// page, which also projects a plan set from the reader's answers, and a tank already
    /// partway walked.
    public static func daysToGrowUp(steps: Int, goal: Int) -> Int? {
        guard goal > 0 else { return nil }
        let days = max(1, Int((Double(max(0, steps)) / Double(goal)).rounded()))
        return days <= longestPromisedDays ? days : nil
    }

    /// The reader's rounded daily average over the days that recorded any steps, or `nil`
    /// with fewer than `minimumRecordedDays` of them - the one reading of a week that the
    /// pace and the tank's daily goal both use.
    public static func averageSteps(dailyCounts: [DayCount]) -> Int? {
        averageSteps(dailyCounts: dailyCounts, atLeast: minimumRecordedDays)
    }

    /// The same reading with a different floor: the rounded daily average over the days that
    /// recorded any steps, or `nil` with fewer than `minimumDays` of them (never fewer than one).
    ///
    /// For a number that describes days already walked rather than sets a plan from them: the
    /// Progress tab's week of steps states its average from the first finished day on, because
    /// an average of the days so far is simply what they were, where a goal set from one day
    /// would be a guess. The rounding is this reading's, so the two cannot drift apart.
    public static func averageSteps(dailyCounts: [DayCount], atLeast minimumDays: Int) -> Int? {
        let recorded = dailyCounts.map(\.count).filter { $0 > 0 }
        guard recorded.count >= max(1, minimumDays) else { return nil }
        let mean = Double(recorded.reduce(0, +)) / Double(recorded.count)
        let average = Int((mean / 100).rounded()) * 100
        return average > 0 ? average : nil
    }

    /// The `windowDays` whole days before `now`, as the half-open window
    /// `HealthKitService.dailySteps(from:to:)` reads. Both ends are day starts, which
    /// that read requires of `from`.
    public static func window(endingBefore now: Date, calendar: Calendar) -> (from: Date, to: Date) {
        let today = calendar.startOfDay(for: now)
        let from = calendar.date(byAdding: .day, value: -windowDays, to: today) ?? today
        return (from, today)
    }
}
