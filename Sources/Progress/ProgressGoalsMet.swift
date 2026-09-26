import Foundation
import Models
import Progression

/// Goals met, as the Progress tab's first card draws it: how many days since the plan started met
/// their goal, and this week, a day at a time.
///
/// **A count that only goes up.** It counts the days that met their goal and nothing else - no run
/// of days in a row, which a day short of its goal could break - because the tour promised the
/// reader there is no streak to lose. A day short of its goal adds nothing and takes nothing away.
///
/// **Every day is measured against its own goal**, the one the tank set that day
/// (`WalkPlanHistory`), never against today's. Nothing here is stored and nothing leaves the
/// device: the count is worked out again from the steps whenever the tab draws it.
struct ProgressGoalsMet: Equatable {

    /// One day of this week, as its ring draws it.
    struct Day: Equatable, Identifiable {

        enum Status: Equatable {
            /// The day's steps reached its goal: the check.
            case met
            /// Part of the way to its goal, `0..<1` of it: a day short of it, or today as far as it
            /// has got. Never called missed.
            case partway(Double)
            /// A day still to come: an empty track.
            case toCome
            /// A day before the plan started, which had no goal of the plan's to meet: an empty
            /// track.
            case beforePlan
        }

        let day: DayKey
        let status: Status
        let isToday: Bool

        var id: DayKey { day }

        /// How much of its ring the day fills: all of it for a day that met its goal, the way to its
        /// goal for one short of it, and nothing for a day to come or before the plan. The card's
        /// ring and the share card's are drawn from this one reading.
        var fraction: Double {
            switch status {
            case .met: 1
            case let .partway(fraction): fraction
            case .toCome, .beforePlan: 0
            }
        }

        /// The day met its goal: the check.
        var isMet: Bool { status == .met }
    }

    /// Days from the plan's first day through today that met their goal, today among them once it
    /// is met.
    let count: Int
    /// The week `today` falls in, seven days in the reader's calendar, its first weekday first.
    let week: [Day]

    /// `startedOn` is the plan's first day (`@Shared(.planStartedOn)`). A first day after `today` -
    /// a clock put back, or a flight west - is taken as today, as the plan cards take it.
    init(history: WalkPlanHistory, today: DayKey, startedOn: DayKey) {
        let first = min(startedOn, today)
        self.count = history.goalsMet(from: first, through: today)

        let days = Self.week(of: today, calendar: history.calendar)
        // The goals of the week's days from the plan's first day through today, in one pass.
        let goals = Dictionary(
            history.goals(from: max(days.first ?? today, first), through: today).map { ($0.day, $0.count) },
            uniquingKeysWith: { _, latest in latest }
        )
        self.week = days.map { day in
            let status: Day.Status
            if day > today {
                status = .toCome
            } else if day < first {
                status = .beforePlan
            } else {
                let goal = goals[day] ?? history.goal(on: day)
                let steps = history.steps(on: day)
                // Every goal is at least `DailyWalkGoal.minimumSteps`; the guard is for the maths.
                status = steps >= goal ? .met : .partway(goal > 0 ? Double(steps) / Double(goal) : 0)
            }
            return Day(day: day, status: status, isToday: day == today)
        }
    }

    private init(count: Int, week: [Day]) {
        self.count = count
        self.week = week
    }

    /// What the card draws, dimmed under a spinner, while the read or the plan's first day is on
    /// its way: this week's seven days as empty tracks, and no count. Laid out as the card will be,
    /// so it does not grow when the numbers land.
    static func placeholder(today: DayKey, calendar: Calendar) -> ProgressGoalsMet {
        ProgressGoalsMet(
            count: 0,
            week: week(of: today, calendar: calendar).map {
                Day(day: $0, status: .toCome, isToday: $0 == today)
            }
        )
    }

    /// The seven days of the week `today` falls in, in `calendar`: from its first weekday
    /// (`Calendar.firstWeekday` - Monday in most of the world, Sunday in the US), oldest first.
    static func week(of today: DayKey, calendar: Calendar) -> [DayKey] {
        guard let todayStart = today.start(in: calendar) else { return [] }
        let weekday = calendar.component(.weekday, from: todayStart)
        let daysIntoWeek = (weekday - calendar.firstWeekday + 7) % 7
        guard let weekStart = calendar.date(byAdding: .day, value: -daysIntoWeek, to: todayStart) else {
            return []
        }
        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: weekStart).map { DayKey($0, calendar: calendar) }
        }
    }
}
