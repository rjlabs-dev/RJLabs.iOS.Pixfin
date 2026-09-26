import Foundation
import Models
import Progression

/// Your steps, as the Progress tab draws it: one week's walking a day at a time, each day against
/// the goal it had, and the week's average a day - the reference's Daily Average card, for steps.
///
/// **The week is the locale's**, its first weekday first, the week Goals met draws
/// (`ProgressGoalsMet.week(of:calendar:)`): this week, or one of the three before it.
///
/// **Every day is measured against its own goal**, the one the tank set that day
/// (`WalkPlanHistory`), and only from the plan's first day on: a day before the plan had no goal of
/// the plan's to meet, and a day to come has none yet.
///
/// **The average is `StepPace`'s reading**: the days that recorded any steps, rounded to the nearest
/// hundred - leaving out today while it is still going, which would drag the week down every
/// morning. It starts from the week's first finished day rather than waiting for three, because an
/// average of the days walked so far is simply what they were. **Until one of this week's days has
/// finished with steps in it** - which on its first day is always - the number is today's steps so
/// far, and says so.
///
/// Nothing here is stored and nothing leaves the device: the week is cut from the tab's one read
/// whenever it is drawn.
struct ProgressSteps: Equatable {

    /// One day of the week, as its bar draws it.
    struct Day: Equatable, Identifiable {

        let day: DayKey
        /// Steps walked that day: today's so far, and `0` for a day still to come.
        let steps: Int
        /// The day's goal, from the plan's first day through today, or `nil`: a day before the plan
        /// started, a day to come, and every day while the plan's first day is not known yet.
        let goal: Int?
        let isToday: Bool
        /// A day after today: no bar, no goal, nothing to say about it yet.
        let isToCome: Bool

        var id: DayKey { day }

        /// The day's steps reached its goal - today from the moment it is met. A day with no goal is
        /// never met, and never short of one either.
        var isMet: Bool {
            goal.map { steps >= $0 } ?? false
        }
    }

    /// The number over the week.
    enum Headline: Equatable {
        /// The average a day over the week's finished days that recorded steps, rounded to the
        /// nearest hundred.
        case dailyAverage(Int)
        /// Today's steps so far: this week, until one of its finished days has recorded any.
        case todaySoFar(Int)
        /// A past week with no day that recorded any steps.
        case noSteps
    }

    /// How many weeks back the week is: `0` this week, up to `weeksShown - 1`.
    let weeksAgo: Int
    /// The week's seven days, its first weekday first.
    let days: [Day]
    let headline: Headline

    /// The weeks the tab offers, this one first: the reference's four.
    static let weeksShown = 4

    /// `weeksAgo` held to the weeks the tab offers.
    static func clamped(weeksAgo: Int) -> Int {
        min(max(weeksAgo, 0), weeksShown - 1)
    }

    /// `startedOn` is the plan's first day (`@Shared(.planStartedOn)`), or `nil` until it is known. A
    /// first day after `today` - a clock put back, or a flight west - is taken as today, as the plan
    /// cards take it.
    init(history: WalkPlanHistory, today: DayKey, startedOn: DayKey?, weeksAgo: Int) {
        let calendar = history.calendar
        let weeksAgo = Self.clamped(weeksAgo: weeksAgo)
        let anchor = today.adding(days: -7 * weeksAgo, in: calendar) ?? today
        let week = ProgressGoalsMet.week(of: anchor, calendar: calendar)

        // The goals of the week's days from the plan's first day through today, in one pass.
        var goals: [DayKey: Int] = [:]
        if let startedOn, let weekStart = week.first, let weekEnd = week.last {
            let from = max(weekStart, min(startedOn, today))
            let through = min(weekEnd, today)
            if from <= through {
                goals = Dictionary(
                    history.goals(from: from, through: through).map { ($0.day, $0.count) },
                    uniquingKeysWith: { _, latest in latest }
                )
            }
        }

        let days = week.map { day in
            Day(
                day: day,
                steps: day > today ? 0 : history.steps(on: day),
                goal: goals[day],
                isToday: day == today,
                isToCome: day > today
            )
        }
        self.weeksAgo = weeksAgo
        self.days = days

        let finished = days.filter { $0.day < today }.map { DayCount(day: $0.day, count: $0.steps) }
        if let average = StepPace.averageSteps(dailyCounts: finished, atLeast: 1) {
            self.headline = .dailyAverage(average)
        } else if weeksAgo == 0 {
            self.headline = .todaySoFar(history.steps(on: today))
        } else {
            self.headline = .noSteps
        }
    }
}
