import Foundation
import Models
import Testing

@testable import Progression

/// Covers `StepPace` - the reader's week of walking, read by onboarding's pace page and
/// by the paywall's walking card. Moved here with the type when onboarding started
/// reading it too; the reducers that load it test the loading.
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

    @Test("an ordinary week projects onto a first tank as about nine days")
    func ordinaryWeekProjectsOntoAFirstTank() {
        // 25,800 over the six recorded days is 4,300 a day; 40,000 / 4,300 = 9.3.
        #expect(StepPace(dailyCounts: Self.ordinaryWeek, stepsBudget: 40_000)
            == StepPace(dailyAverage: 4_300, daysToGrowUp: 9))
    }

    /// Two weeks is the longest stated as a number. Past it, "about 27 days" tells
    /// someone who walks very little to give up, so the surfaces keep their average and
    /// say something encouraging instead.
    @Test("days: at least one, and none named past two weeks")
    func daysAreBoundedBothWays() {
        // 60,000 a day finishes a first tank in two thirds of a day: still "about a day".
        #expect(StepPace(dailyCounts: stepWeek([60_000, 60_000, 60_000]), stepsBudget: 40_000)?
            .daysToGrowUp == 1)
        // 40,000 / 2,900 = 13.8, about 14: the last number either surface will say.
        #expect(StepPace(dailyCounts: stepWeek([2_900, 2_900, 2_900]), stepsBudget: 40_000)?
            .daysToGrowUp == 14)
        // 40,000 / 2,700 = 14.8, about 15: past it, so no number, but the pace stays.
        let slow = StepPace(dailyCounts: stepWeek([2_700, 2_700, 2_700]), stepsBudget: 40_000)
        #expect(slow?.dailyAverage == 2_700)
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
