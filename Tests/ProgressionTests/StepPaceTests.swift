import Foundation
import Models
import Testing

@testable import Progression

/// Covers `StepPace` - the reader's week of walking and the plan it sets, read by
/// onboarding's plan page and by the paywall's prices page. Moved here with the type when
/// onboarding started reading it too; the reducers that load it test the loading.
struct StepPaceTests {

    /// Six recorded days averaging 4,300 and one with nothing on it.
    private static let ordinaryWeek = stepWeek([4_200, 4_400, 0, 4_300, 4_250, 4_350, 4_300])

    @Test("the average counts only days with steps on them, rounded to the nearest hundred")
    func averageCountsRecordedDaysAndRounds() {
        // 3,420 a day: a desk day with the phone on it is not a day of no walking.
        #expect(StepPace(dailyCounts: stepWeek([3_420, 0, 3_390, 0, 3_450, 0, 0]), stepsBudget: 40_000)?
            .dailyAverage == 3_400)
        // 3,456.7 rounds up.
        #expect(StepPace(dailyCounts: stepWeek([3_460, 3_440, 3_470]), stepsBudget: 40_000)?
            .dailyAverage == 3_500)
    }

    @Test("fewer than three recorded days, a tiny average or no budget says nothing")
    func tooLittleToSayAnything() {
        #expect(StepPace(dailyCounts: stepWeek([5_000, 5_000]), stepsBudget: 40_000) == nil)
        #expect(StepPace(dailyCounts: stepWeek([5_000, 5_000, 0, 0, 0, 0, 0]), stepsBudget: 40_000) == nil)
        // Thirty steps a day rounds to nothing, which is not a pace.
        #expect(StepPace(dailyCounts: stepWeek([20, 30, 40]), stepsBudget: 40_000) == nil)
        #expect(StepPace(dailyCounts: Self.ordinaryWeek, stepsBudget: 0) == nil)
    }

    /// The days are counted at the plan, not at the average: the page leads with a goal of
    /// 4,800 and promises the creature for walking that, so the arithmetic has to be the
    /// goal's too.
    @Test("an ordinary week plans 4,800 a day and projects that onto a first tank as about eight days")
    func ordinaryWeekProjectsOntoAFirstTank() {
        // 25,800 over the six recorded days is 4,300 a day; the goal is 4,800, and
        // 40,000 / 4,800 = 8.3.
        let pace = StepPace(dailyCounts: Self.ordinaryWeek, stepsBudget: 40_000)
        #expect(pace == StepPace(dailyAverage: 4_300, daysToGrowUp: 8))
        #expect(pace?.dailyGoal == 4_800)
    }

    /// Later tanks ask for more, so the same plan takes longer: the projection is always
    /// onto the tank a purchase would start next.
    @Test("the same plan projects further onto a later tank's budget")
    func laterTanksProjectFurther() {
        // 50,000 / 4,800 = 10.4, and 60,000 / 4,800 = 12.5, which rounds up.
        #expect(StepPace(dailyCounts: Self.ordinaryWeek, stepsBudget: 50_000)?.daysToGrowUp == 10)
        #expect(StepPace(dailyCounts: Self.ordinaryWeek, stepsBudget: 60_000)?.daysToGrowUp == 13)
    }

    /// A fixture names only the average; the goal it carries is the one the app would set,
    /// so no test can pin a plan the tank would never draw.
    @Test("the goal defaults to the one the average sets")
    func goalDefaultsToTheAveragesGoal() {
        #expect(StepPace(dailyAverage: 4_300, daysToGrowUp: 8).dailyGoal == 4_800)
        #expect(StepPace(dailyAverage: 300, daysToGrowUp: nil).dailyGoal == DailyWalkGoal.minimumSteps)
        #expect(StepPace(dailyAverage: 4_300, dailyGoal: 6_000, daysToGrowUp: 7).dailyGoal == 6_000)
    }

    @Test("the average alone: recorded days only, rounded, and nothing below three of them")
    func averageStepsReadsTheWeek() {
        #expect(StepPace.averageSteps(dailyCounts: Self.ordinaryWeek) == 4_300)
        #expect(StepPace.averageSteps(dailyCounts: stepWeek([5_000, 5_000, 0, 0])) == nil)
        #expect(StepPace.averageSteps(dailyCounts: stepWeek([20, 30, 40])) == nil)
        #expect(StepPace.averageSteps(dailyCounts: []) == nil)
    }

    /// The same reading with a lower floor, for a number that describes days already walked:
    /// one recorded day is its own average, rounded the same way, and nothing still says nothing.
    @Test("the average with a lower floor: the same reading from the first recorded day")
    func averageStepsWithALowerFloor() {
        #expect(StepPace.averageSteps(dailyCounts: stepWeek([7_910]), atLeast: 1) == 7_900)
        #expect(StepPace.averageSteps(dailyCounts: stepWeek([5_580, 0, 7_910]), atLeast: 1) == 6_700)
        #expect(StepPace.averageSteps(dailyCounts: stepWeek([0, 0]), atLeast: 1) == nil)
        #expect(StepPace.averageSteps(dailyCounts: stepWeek([30]), atLeast: 1) == nil)
        // A floor below one is one: an average of no days is not a number.
        #expect(StepPace.averageSteps(dailyCounts: [], atLeast: 0) == nil)
        // The default floor is the one the plan reads with.
        #expect(StepPace.averageSteps(dailyCounts: Self.ordinaryWeek, atLeast: StepPace.minimumRecordedDays)
            == StepPace.averageSteps(dailyCounts: Self.ordinaryWeek))
        #expect(StepPace.averageSteps(dailyCounts: stepWeek([5_000, 5_000]), atLeast: 3) == nil)
    }

    /// Two weeks is the longest stated as a number. Past it, "about 27 days" tells
    /// someone who walks very little to give up, so the surfaces keep their average and
    /// say something encouraging instead.
    @Test("days: at least one, and none named past two weeks")
    func daysAreBoundedBothWays() {
        // A 60,500 plan finishes a first tank in two thirds of a day: still "about a day".
        #expect(StepPace(dailyCounts: stepWeek([60_000, 60_000, 60_000]), stepsBudget: 40_000)?
            .daysToGrowUp == 1)
        // 2,400 a day plans 2,900; 40,000 / 2,900 = 13.8, about 14: the last number either
        // surface will say.
        #expect(StepPace(dailyCounts: stepWeek([2_400, 2_400, 2_400]), stepsBudget: 40_000)?
            .daysToGrowUp == 14)
        // 2,200 plans 2,700; 40,000 / 2,700 = 14.8, about 15: past it, so no number, but the
        // pace and the plan stay.
        let slow = StepPace(dailyCounts: stepWeek([2_200, 2_200, 2_200]), stepsBudget: 40_000)
        #expect(slow?.dailyAverage == 2_200)
        #expect(slow?.dailyGoal == 2_700)
        #expect(slow?.daysToGrowUp == nil)
    }

    @Test("the window is the seven whole days before today")
    func windowIsTheWeekBeforeToday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        // 2026-09-23 15:30 UTC.
        let now = Date(timeIntervalSince1970: 1_790_177_400)
        let window = StepPace.window(endingBefore: now, calendar: calendar)
        #expect(window.to == calendar.startOfDay(for: now))
        #expect(window.from == calendar.date(byAdding: .day, value: -7, to: window.to))
    }
}

/// A week of step counts, oldest first. Only the counts matter; the days are there
/// because `DayCount` carries one.
private func stepWeek(_ counts: [Int]) -> [DayCount] {
    let end = Date(timeIntervalSince1970: 1_789_000_000)
    return counts.enumerated().map { offset, count in
        let day = end.addingTimeInterval(Double(offset - counts.count) * 86_400)
        return DayCount(day: DayKey(day), count: count)
    }
}
