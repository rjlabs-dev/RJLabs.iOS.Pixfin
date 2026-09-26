import Foundation
import Models
import Progression

/// Changes, as the Progress tab draws it: how the reader's walking has moved - the average a day
/// over the last 7, 30 and 90 days against the same number of days before them, and since the plan
/// started - the reference's Weight Changes, for steps.
///
/// **Every average is `StepPace`'s** (`WalkPlanHistory.averageSteps(from:through:)`): the days that
/// recorded any steps, at least three of them, rounded to the nearest hundred - so a change is a
/// multiple of a hundred, and two averages that round alike are no change. **Whole days only**:
/// today is still going, so every period ends yesterday.
///
/// **A period with fewer than three days with steps hides its row**, on either side of the
/// comparison: a change against a guess is not a change. The card hides when no row is left.
///
/// **Since your plan started** compares the last seven whole days with the seven days before the
/// plan's first day - the week the plan was set from - once the plan is seven days old, so every
/// one of the seven is the plan's.
///
/// **A drop is stated plainly**, in the card's secondary ink, never red: the tour promised nothing
/// is lost for a day short of its goal. Nothing here is stored and nothing leaves the device.
struct ProgressChanges: Equatable {

    /// The periods a row compares.
    enum Period: Hashable {
        /// The last `n` whole days, against the `n` days before them.
        case days(Int)
        /// The last seven whole days, against the seven days before the plan's first day.
        case sincePlanStarted
    }

    /// Which way a period's average moved.
    enum Direction: Equatable {
        case up
        case down
        case noChange
    }

    /// One period's change.
    struct Row: Equatable, Identifiable {
        let period: Period
        /// The average a day over the period, rounded to the nearest hundred.
        let recentAverage: Int
        /// The average a day over the days it is compared with.
        let earlierAverage: Int

        var id: Period { period }

        /// How far the average moved, in steps a day: a multiple of a hundred.
        var difference: Int { recentAverage - earlierAverage }

        var direction: Direction {
            if difference > 0 { return .up }
            if difference < 0 { return .down }
            return .noChange
        }
    }

    /// The periods compared, in whole days: the reference's 7, 30 and 90.
    static let periodDays = [7, 30, 90]

    /// The plan's first week: how old the plan must be before it is compared with the week before
    /// it, and how many of its last days are compared - the goal's own week (`StepPace.windowDays`).
    static let planWeek = StepPace.windowDays

    /// Every period with enough days on both sides to compare, in `periodDays` order and then since
    /// the plan started.
    let rows: [Row]

    /// Since the plan started, when that row is shown: what a share card can say about the plan.
    var sincePlanStarted: Row? {
        rows.first { $0.period == .sincePlanStarted }
    }

    /// `startedOn` is the plan's first day (`@Shared(.planStartedOn)`), or `nil` until it is known,
    /// when there is no since-start row. A first day after `today` is taken as today.
    init(history: WalkPlanHistory, today: DayKey, startedOn: DayKey?) {
        let calendar = history.calendar
        func shifted(_ offset: Int, from day: DayKey) -> DayKey? {
            day.adding(days: offset, in: calendar)
        }
        guard let yesterday = shifted(-1, from: today) else {
            self.rows = []
            return
        }

        var rows: [Row] = []
        for count in Self.periodDays {
            guard let recentStart = shifted(-count, from: today),
                  let earlierStart = shifted(-2 * count, from: today),
                  let earlierEnd = shifted(-count - 1, from: today),
                  let recent = history.averageSteps(from: recentStart, through: yesterday),
                  let earlier = history.averageSteps(from: earlierStart, through: earlierEnd)
            else { continue }
            rows.append(Row(period: .days(count), recentAverage: recent, earlierAverage: earlier))
        }

        if let startedOn {
            let first = min(startedOn, today)
            if let weekOld = shifted(Self.planWeek, from: first), today >= weekOld,
               let recentStart = shifted(-Self.planWeek, from: today),
               let beforeStart = shifted(-Self.planWeek, from: first),
               let beforeEnd = shifted(-1, from: first),
               let recent = history.averageSteps(from: recentStart, through: yesterday),
               let before = history.averageSteps(from: beforeStart, through: beforeEnd) {
                rows.append(Row(period: .sincePlanStarted, recentAverage: recent, earlierAverage: before))
            }
        }
        self.rows = rows
    }
}
