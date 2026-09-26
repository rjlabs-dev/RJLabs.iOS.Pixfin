import Foundation
import Models
import Testing

@testable import Progression

/// Covers the day a tank's creature reached each stage of its ladder: what the Progress tab's
/// Your companion card dates its stages from. The tab's own tests cover the read it is worked out
/// from; these cover the days.
///
/// A first tank's goldfish throughout, unless a case says otherwise: 40,000 steps over four growth
/// segments, so its lines are at 10,000, 20,000, 30,000 and 40,000 steps.
struct StageDaysTests {

    // MARK: - Dating the stages

    /// Stage one is the tank's first day, whatever was walked on it; every later stage is the
    /// first day the steps since the tank started reached its line.
    @Test("stage one is the first day, and each later stage the first day its line was reached")
    func eachStageIsDatedTheDayItsLineWasReached() {
        let tank = Self.tank(Self.goldfish, startedOn: -4)
        // 3,000 of the first day after the tank started, then 11,000 by the day after, 17,000,
        // 22,000 and 26,000.
        let days = StageDays(
            dailySteps: Self.series([3_000, 8_000, 6_000, 5_000, 4_000], from: -4),
            tank: tank,
            stepDelta: 26_000,
            today: Self.today,
            calendar: Self.calendar
        )

        #expect(days.currentIndex == 2)
        #expect(days.days == [Self.day(-4), Self.day(-3), Self.day(-1), nil, nil])
    }

    /// A line is reached the day the running total reaches it - the day the walk crossed it, not
    /// the day after - and not a step before.
    @Test("a line crossed partway through a day dates the stage that day")
    func aLineCrossedMidDayDatesThatDay() {
        let tank = Self.tank(Self.goldfish, startedOn: -2)

        // 9,999 by yesterday, and the one step that reaches 10,000 today.
        let onTheLine = StageDays(
            dailySteps: Self.series([6_000, 3_999, 1], from: -2),
            tank: tank,
            stepDelta: 10_000,
            today: Self.today,
            calendar: Self.calendar
        )
        #expect(onTheLine.days == [Self.day(-2), Self.today, nil, nil, nil])

        // A step short of the line is not the stage.
        let short = StageDays(
            dailySteps: Self.series([6_000, 3_999, 0], from: -2),
            tank: tank,
            stepDelta: 9_999,
            today: Self.today,
            calendar: Self.calendar
        )
        #expect(short.currentIndex == 0)
        #expect(short.days == [Self.day(-2), nil, nil, nil, nil])
    }

    /// One long walk can cross two lines, and both stages were reached that day.
    @Test("two lines crossed in one day put both stages on that day")
    func twoStagesOnOneDay() {
        let days = StageDays(
            dailySteps: Self.series([5_000, 21_000, 1_000], from: -2),
            tank: Self.tank(Self.goldfish, startedOn: -2),
            stepDelta: 27_000,
            today: Self.today,
            calendar: Self.calendar
        )

        #expect(days.currentIndex == 2)
        #expect(days.days == [Self.day(-2), Self.day(-1), Self.day(-1), nil, nil])
    }

    /// Nothing is remembered: a read after samples went from Health leaves every stage above the
    /// steps that are left undated, as the creature itself follows them back down - and the tank's
    /// live count, which the creature is drawn from, caps what the days can date.
    @Test("a count that came back down leaves the stages above it undated")
    func aCountThatCameBackDown() {
        let tank = Self.tank(Self.goldfish, startedOn: -3)

        // Read before the samples went: 19,000 steps by the second day, then 31,000 - the juvenile
        // and the sub-adult both reached yesterday.
        let before = StageDays(
            dailySteps: Self.series([8_000, 11_000, 12_000, 0], from: -3),
            tank: tank,
            stepDelta: 31_000,
            today: Self.today,
            calendar: Self.calendar
        )
        #expect(before.currentIndex == 3)
        #expect(before.days == [Self.day(-3), Self.day(-2), Self.day(-1), Self.day(-1), nil])

        // Read after: yesterday's walk is gone, and with it the two stages it bought.
        let after = StageDays(
            dailySteps: Self.series([8_000, 11_000, 0, 0], from: -3),
            tank: tank,
            stepDelta: 19_000,
            today: Self.today,
            calendar: Self.calendar
        )
        #expect(after.currentIndex == 1)
        #expect(after.days == [Self.day(-3), Self.day(-2), nil, nil, nil])

        // The days still reach the sub-adult, but the tank's count has come down to the juvenile:
        // the card never shows a creature a stage ahead of the tank.
        let ahead = StageDays(
            dailySteps: Self.series([8_000, 11_000, 12_000, 0], from: -3),
            tank: tank,
            stepDelta: 25_000,
            today: Self.today,
            calendar: Self.calendar
        )
        #expect(ahead.currentIndex == 2)
        #expect(ahead.days == [Self.day(-3), Self.day(-2), Self.day(-1), nil, nil])
    }

    /// A delivery after the days were read can cross a line they have not: the stage is reached,
    /// and today is the only day left it can have been reached on.
    @Test("a stage the count has reached and the days have not is dated today")
    func aStageAheadOfTheDaysIsDatedToday() {
        let days = StageDays(
            dailySteps: Self.series([9_000, 9_000], from: -1),
            tank: Self.tank(Self.goldfish, startedOn: -1),
            stepDelta: 21_000,
            today: Self.today,
            calendar: Self.calendar
        )

        #expect(days.currentIndex == 2)
        #expect(days.days == [Self.day(-1), Self.today, Self.today, nil, nil])
    }

    // MARK: - A completed tank

    /// A completed tank reached every stage its bar reaches, whatever its count says now, and
    /// the day after it completed dates nothing: the walk it went on to take is not its.
    @Test("a completed tank: every stage dated, and nothing after the day it completed")
    func aCompletedTankDatesEveryStage() {
        let tank = Self.tank(Self.goldfish, startedOn: -5, completedOn: -1)
        let days = StageDays(
            // 15,000, 25,000, 35,000 and 41,000 by the day it completed; then today's 8,000.
            dailySteps: Self.series([6_000, 9_000, 10_000, 10_000, 6_000, 8_000], from: -5),
            tank: tank,
            stepDelta: 3_000,
            today: Self.today,
            calendar: Self.calendar
        )

        #expect(days.currentIndex == 4)
        #expect(days.days == [Self.day(-5), Self.day(-4), Self.day(-3), Self.day(-2), Self.day(-1)])
    }

    /// Samples gone from Health since the tank completed can leave its last line unreached by the
    /// days read now. The creature grew up regardless, on the day the tank completed, which is the
    /// last day left for the stages the days cannot date.
    @Test("a completed tank whose days no longer reach its last lines dates them the day it completed")
    func aCompletedTankShortOfItsLines() {
        let days = StageDays(
            dailySteps: Self.series([6_000, 9_000, 10_000, 0, 0, 8_000], from: -5),
            tank: Self.tank(Self.goldfish, startedOn: -5, completedOn: -1),
            stepDelta: 0,
            today: Self.today,
            calendar: Self.calendar
        )

        #expect(days.days == [Self.day(-5), Self.day(-4), Self.day(-3), Self.day(-1), Self.day(-1)])
    }

    // MARK: - Ladders and budgets

    /// The lines are the tank's own: its budget, set by its ordinal, over its species' stage
    /// transitions. A third tank's octopus has two lines, at 30,000 and 60,000.
    @Test("the lines are the tank's own budget over its species' ladder")
    func theLinesFollowTheBudgetAndTheLadder() {
        let tank = Self.tank(Self.octopus, ordinal: 3, startedOn: -3)
        let days = StageDays(
            dailySteps: Self.series([9_000, 12_000, 10_000, 9_500], from: -3),
            tank: tank,
            stepDelta: 40_500,
            today: Self.today,
            calendar: Self.calendar
        )

        // 31,000 by the third day crosses the first line; 40,500 is short of the second.
        #expect(days.currentIndex == 1)
        #expect(days.days == [Self.day(-3), Self.day(-1), nil])
    }

    /// Only the tank's own days count: a day before it started is not its, and neither is a day
    /// the read ran past.
    @Test("days before the first day or after today date nothing")
    func daysOutsideTheTankAreLeftOut() {
        let days = StageDays(
            dailySteps: Self.series([30_000, 4_000, 3_000, 90_000], from: -3),
            tank: Self.tank(Self.goldfish, startedOn: -2),
            stepDelta: 7_000,
            today: Self.day(-1),
            calendar: Self.calendar
        )

        #expect(days.currentIndex == 0)
        #expect(days.days == [Self.day(-2), nil, nil, nil, nil])
    }

    /// A first day after today - a clock put back, or a flight west - is today, so the ladder
    /// never starts in the future.
    @Test("a first day after today is taken as today")
    func aFirstDayAfterTodayIsToday() {
        let days = StageDays(
            dailySteps: [],
            tank: Self.tank(Self.goldfish, startedOn: 2),
            stepDelta: 0,
            today: Self.today,
            calendar: Self.calendar
        )

        #expect(days.days == [Self.today, nil, nil, nil, nil])
    }
}

// MARK: - Fixtures

extension StageDaysTests {

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }()

    /// 2026-09-23 15:30 UTC.
    private static let now = Date(timeIntervalSince1970: 1_790_177_400)

    private static var today: DayKey { DayKey(now, calendar: calendar) }

    /// The day `offset` days from today.
    private static func day(_ offset: Int) -> DayKey {
        DayKey(dayStart(offset), calendar: calendar)
    }

    private static func dayStart(_ offset: Int) -> Date {
        let start = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: offset, to: start) ?? start
    }

    /// One entry a day, oldest first, the first on the day `firstOffset` days from today: the shape
    /// `HealthKitService.dailySteps(since:to:)` returns.
    private static func series(_ counts: [Int], from firstOffset: Int) -> [DayCount] {
        counts.enumerated().map { offset, count in
            DayCount(day: day(firstOffset + offset), count: count)
        }
    }

    /// A tank of `species`, started at nine in the morning `startedOn` days from today, and
    /// completed at six in the evening `completedOn` days from today when that is given.
    private static func tank(
        _ species: Species,
        ordinal: Int = 1,
        startedOn: Int,
        completedOn: Int? = nil
    ) -> Tank {
        let startedAt = calendar.date(byAdding: .hour, value: 9, to: dayStart(startedOn)) ?? dayStart(startedOn)
        let completedAt = completedOn.map { calendar.date(byAdding: .hour, value: 18, to: dayStart($0)) ?? dayStart($0) }
        return Tank(
            startedAt: startedAt,
            tankStartStepsSnapshot: 0,
            tankOrdinal: ordinal,
            companionSpecies: species,
            growthSegmentsPerBar: max(1, species.stageCount - 1),
            companionName: "Sunny",
            completedAt: completedAt
        )
    }

    private static let goldfish = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
            GrowthStage(id: "fry",       nameKey: "GrowthStage.Fry"),
            GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
            GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
        ],
        symbolPlaceholder: "fish"
    )

    private static let octopus = Species(
        id: "octopus",
        theme: .tropicalReef,
        scientificName: "Octopus vulgaris",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "paralarva", nameKey: "GrowthStage.Paralarva"),
            GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "adult",     nameKey: "GrowthStage.Adult"),
        ],
        symbolPlaceholder: "circle.hexagongrid.fill"
    )
}
