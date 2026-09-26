import Foundation
import Models
import Progression

/// The running tank's creature as the Progress tab's Your companion card draws it: its name, its
/// species and today's stage, and its ladder of stages - each one it has reached with the day it got
/// there, the next with the day walking the plan gets it there, and the rest still to come.
///
/// **What the walking bought, kept as a record.** The reference app's Progress Photos ask the reader
/// for a picture; the companion takes its own, one a stage, and the tour's "Nothing to log" holds.
///
/// **Every day is the tank's own arithmetic**: the stages' days are `StageDays`', from the tank's
/// steps since it started, and the next stage's is `DailyWalkProjection`'s, the day the tank's own
/// line under the steps bar names. Nothing here is stored and nothing leaves the device: the days
/// are read again from Health whenever the tab reads its steps.
struct ProgressCompanion: Equatable {

    /// One stage of the creature's ladder, as the card draws it.
    struct Stage: Equatable, Identifiable {

        enum Status: Equatable {
            /// Reached: in colour, with the day it was reached under it. `nil` while the tank's days
            /// are still being read.
            case reached(DayKey?)
            /// The stage after today's: faded, and under it the day walking the plan reaches it when
            /// today's walk can name one - `0` today, `1` tomorrow, up to a week out - or nothing.
            case next(daysFromToday: Int?)
            /// Further up the ladder: faded, with nothing under it.
            case later
        }

        let index: Int
        let stage: GrowthStage
        let status: Status
        /// Today's stage: the one the tank draws the creature at, marked on the ladder.
        let isCurrent: Bool

        var id: Int { index }

        var isReached: Bool {
            if case .reached = status { true } else { false }
        }
    }

    /// The creature's name, the reader's own text.
    let name: String
    let species: Species
    /// The colour morph the creature wears, which every stage's sprite is drawn in; `nil` for the
    /// species' own colouring.
    let variantID: String?
    /// Today's stage, an index into the species' ladder.
    let currentIndex: Int
    /// Every stage of the ladder, its first stage first.
    let stages: [Stage]
    /// How many days a completed tank's creature took to grow up: the completed screen's own number,
    /// "days to complete". `nil` while the tank is running.
    let daysToGrowUp: Int?
    /// The day the next stage's "by Thursday" is counted from.
    let today: DayKey

    /// - Parameters:
    ///   - dailySteps: The tank's days since it started (`HealthKitService.dailySteps(since:to:)`),
    ///     or `nil` while they are still being read, when the reached stages carry no day yet.
    ///   - stepDelta: The tank's live count, which decides today's stage.
    ///   - walk: Today's walk, which says when the next stage arrives.
    ///   - daysToComplete: The archived record's days to complete for a completed tank, when the
    ///     gallery holds it - the number the completed screen shows. Without it the days are counted
    ///     the way that screen counts them without one.
    init(
        tank: Tank,
        dailySteps: [DayCount]?,
        stepDelta: Int,
        walk: DailyWalk,
        today: DayKey,
        daysToComplete: Int?,
        calendar: Calendar
    ) {
        let growth = StageDays(
            dailySteps: dailySteps ?? [],
            tank: tank,
            stepDelta: stepDelta,
            today: today,
            calendar: calendar
        )
        // What walking the plan from here buys: the day the next line is crossed, if it is less than
        // a week out. A completed tank has no next stage to walk toward.
        let nextDay: Int? = tank.isCompleted ? nil : DailyWalkProjection(
            walk: walk,
            stepDelta: stepDelta,
            tankOrdinal: tank.tankOrdinal,
            growthSegmentsPerBar: tank.growthSegmentsPerBar
        )?.daysFromToday

        self.name = tank.companionName
        self.species = tank.companionSpecies
        self.variantID = tank.variantID
        self.currentIndex = growth.currentIndex
        self.stages = tank.companionSpecies.growthStages.enumerated().map { index, stage in
            let status: Stage.Status
            if index <= growth.currentIndex {
                status = .reached(dailySteps == nil ? nil : growth.days[index])
            } else if index == growth.currentIndex + 1, !tank.isCompleted {
                status = .next(daysFromToday: nextDay)
            } else {
                status = .later
            }
            return Stage(index: index, stage: stage, status: status, isCurrent: index == growth.currentIndex)
        }
        self.daysToGrowUp = tank.completedAt.map { completedAt in
            daysToComplete ?? TankDayCounter.dayNumber(startedAt: tank.startedAt, now: completedAt, calendar: calendar)
        }
        self.today = today
    }

    /// Today's stage, which the card names under the creature's name.
    var currentStage: GrowthStage { species.growthStage(at: currentIndex) }
}
