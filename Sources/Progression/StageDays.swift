import Foundation
import Models

/// The day a tank's creature reached each stage of its ladder: what the Progress tab's Your
/// companion card dates its row of stages from.
///
/// **Stage one is the tank's first day.** Every later stage is the first day on which the steps the
/// tank has seen since it started reached that stage's line - the lines the steps bar crosses, at
/// the tank's own budget and segment count (`ProgressionBudgets.stepsSegment`), clamped to the
/// species' ladder the way the tank draws its creature (`Tank.displayedStageIndex`). A line crossed
/// partway through a day dates the stage that day, and a walk that crosses two lines puts both
/// stages on the same day.
///
/// **The tank's live count decides which stages are reached; the days only date them.** Today's
/// stage is the one the tank, the widget and the watch draw, so the card can never show a creature
/// a stage ahead of the tank or behind it. The two can disagree for a moment - a delivery that
/// crossed a line after the days were read - and a stage the count has reached that the days have
/// not is dated the last day, the only day left it can have been reached on.
///
/// **Nothing is remembered.** A count that came back down - samples deleted in Health, a source
/// revising its history - leaves every stage above it undated, exactly as the creature itself
/// follows the steps back down.
///
/// **A completed tank has reached every stage its bar reaches**, whatever its count says now, and
/// its last day is the day it completed: nothing after that day dates a stage.
///
/// Worked out from Health whenever it is asked, and never stored: the days are the tank's own steps,
/// read again, and nothing here leaves the device.
public struct StageDays: Equatable, Sendable {

    /// One entry for each stage of the species' ladder, its first stage first: the day the
    /// creature reached it, or `nil` for a stage it has not reached.
    public let days: [DayKey?]
    /// The stage the creature is at now, an index into its ladder: the one the tank draws, from its
    /// live count, or the last its bar reaches once the tank has completed.
    public let currentIndex: Int

    /// - Parameters:
    ///   - dailySteps: One entry a day from the tank's first day, oldest first, the first holding
    ///     only the steps the tank saw (`HealthKitService.dailySteps(since:to:)`). Days before the
    ///     first day or after the last are left out.
    ///   - tank: The tank: its first day, its budget, its segment count, its ladder, and whether
    ///     and when it completed.
    ///   - stepDelta: The tank's live count, the steps behind the stage it is drawn at.
    ///   - today: The day a running tank's stages can be dated up to.
    ///   - calendar: The calendar the days were counted in.
    public init(dailySteps: [DayCount], tank: Tank, stepDelta: Int, today: DayKey, calendar: Calendar) {
        let stageCount = tank.companionSpecies.growthStages.count
        guard stageCount > 0 else {
            self.days = []
            self.currentIndex = 0
            return
        }

        let currentIndex = tank.isCompleted
            ? tank.displayedStageIndex(forGrowthSegment: tank.growthSegmentsPerBar)
            : Self.stageIndex(for: stepDelta, tank: tank)
        // The last day a stage can be dated, and the first, which is never after it: a clock put
        // back, or a flight west, would otherwise start the ladder in the future.
        let lastDay = tank.completedAt.map { DayKey($0, calendar: calendar) } ?? today
        let firstDay = min(DayKey(tank.startedAt, calendar: calendar), lastDay)

        var days = [DayKey?](repeating: nil, count: stageCount)
        days[0] = firstDay
        var dated = 0
        var total = 0
        for entry in dailySteps where firstDay <= entry.day && entry.day <= lastDay {
            guard dated < currentIndex else { break }
            total += max(0, entry.count)
            let reached = min(currentIndex, Self.stageIndex(for: total, tank: tank))
            while dated < reached {
                dated += 1
                days[dated] = entry.day
            }
        }
        // Reached by the count and not yet by the days read: the last day.
        while dated < currentIndex {
            dated += 1
            days[dated] = lastDay
        }

        self.days = days
        self.currentIndex = currentIndex
    }

    /// The stage `steps` since the tank started buy it: the growth segments they light, clamped to
    /// the species' ladder, as the tank draws its creature.
    private static func stageIndex(for steps: Int, tank: Tank) -> Int {
        tank.displayedStageIndex(forGrowthSegment: ProgressionBudgets.stepsSegment(
            stepDelta: steps,
            tankOrdinal: tank.tankOrdinal,
            segmentsPerBar: tank.growthSegmentsPerBar
        ))
    }
}
