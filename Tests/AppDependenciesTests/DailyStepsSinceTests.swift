#if os(iOS)
import Foundation
import Models
import Testing

@testable import AppDependencies

/// Pins `dailySteps(since:to:)`, the read of a running tank's own days: every day from the one the
/// tank started on, the first holding only the steps taken after it started. What the Progress
/// tab's Your companion card dates its stages from, so a walk taken that morning, before the tank
/// existed, can never have reached a stage.
struct DailyStepsSinceTests {

    // MARK: - The DEBUG mock's curated history

    /// The curated history has no time of day, so a tank started at six in the evening sees the last
    /// quarter of its first day, and every day after it whole.
    @Test("the mock's curated history cuts the first day to the part after the tank started")
    func curatedHistoryCutsTheFirstDay() throws {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Date())
        let firstDay = try #require(calendar.date(byAdding: .day, value: -3, to: todayStart))
        let nextDay = try #require(calendar.date(byAdding: .day, value: 1, to: firstDay))
        let start = try #require(calendar.date(byAdding: .hour, value: 18, to: firstDay))
        let to = try #require(calendar.date(byAdding: .day, value: 1, to: todayStart))

        let whole = MockHealthKitService.curatedStepsSeries(from: firstDay, to: to, calendar: calendar)
        let cut = MockHealthKitService.curatedStepsSeries(since: start, to: to, calendar: calendar)

        #expect(whole.count == 4)
        #expect(cut.map(\.day) == whole.map(\.day))
        // A quarter of the day, or what is left after six o'clock on a day the clocks change.
        let share = nextDay.timeIntervalSince(start) / nextDay.timeIntervalSince(firstDay)
        #expect(cut.first?.count == Int((Double(whole[0].count) * share).rounded()))
        #expect(cut.first.map { $0.count < whole[0].count } == true)
        #expect(Array(cut.dropFirst()) == Array(whole.dropFirst()))
    }

    /// A tank started at midnight saw the whole of its first day.
    @Test("a tank started at midnight: the curated first day whole")
    func curatedHistoryFromMidnightCutsNothing() throws {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Date())
        let firstDay = try #require(calendar.date(byAdding: .day, value: -2, to: todayStart))
        let to = try #require(calendar.date(byAdding: .day, value: 1, to: todayStart))

        #expect(
            MockHealthKitService.curatedStepsSeries(since: firstDay, to: to, calendar: calendar)
                == MockHealthKitService.curatedStepsSeries(from: firstDay, to: to, calendar: calendar)
        )
    }

    // MARK: - The protocol's default

    /// A service that reads only whole days answers it from its other two reads: the first day's
    /// steps from the tank's start to now, less those from the next midnight to now.
    @Test("the default cuts the first day to the steps from the start on")
    func defaultCutsTheFirstDay() async throws {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Date())
        let dayBefore = try #require(calendar.date(byAdding: .day, value: -2, to: todayStart))
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: todayStart))
        let to = try #require(calendar.date(byAdding: .day, value: 1, to: todayStart))
        func at(_ hour: Int, on day: Date) -> Date {
            calendar.date(byAdding: .hour, value: hour, to: day) ?? day
        }
        let service = SampledStepsService(samples: [
            .init(date: at(8, on: dayBefore), count: 3_000),
            .init(date: at(14, on: dayBefore), count: 2_000),
            .init(date: at(20, on: dayBefore), count: 1_000),
            .init(date: at(10, on: yesterday), count: 4_000),
            .init(date: at(7, on: todayStart), count: 500),
        ])

        let days = try await service.dailySteps(since: at(12, on: dayBefore), to: to)

        #expect(days == [
            DayCount(day: DayKey(dayBefore, calendar: calendar), count: 3_000),
            DayCount(day: DayKey(yesterday, calendar: calendar), count: 4_000),
            DayCount(day: DayKey(todayStart, calendar: calendar), count: 500),
        ])

        // From midnight, the first day is the whole day.
        let fromMidnight = try await service.dailySteps(since: dayBefore, to: to)
        #expect(fromMidnight.first?.count == 6_000)
    }
}

/// Steps as a list of samples, read the way HealthKit sums them: every sample at or after a start,
/// and each calendar day's. Implements what the protocol requires without a default, so
/// `dailySteps(since:to:)` is the protocol's own implementation under test.
private struct SampledStepsService: HealthKitService {

    struct Sample: Sendable {
        let date: Date
        let count: Int
    }

    let samples: [Sample]

    func cumulativeSteps(since startDate: Date) async throws -> Int {
        samples.filter { $0.date >= startDate }.reduce(0) { $0 + $1.count }
    }

    func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        let calendar = Calendar.current
        var days: [DayCount] = []
        var cursor = from
        while cursor < to {
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            let count = samples.filter { cursor <= $0.date && $0.date < next }.reduce(0) { $0 + $1.count }
            days.append(DayCount(day: DayKey(cursor, calendar: calendar), count: count))
            cursor = next
        }
        return days
    }

    func requestAuthorization() async throws -> Bool {
        Issue.record("requestAuthorization should not be called")
        return false
    }

    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { $0.finish() } }
}
#endif
