import AppDependencies
import Foundation
import Models

/// Health answering one day's steps: `dailySteps(from:to:)` gives `steps` on the window's first
/// day, or throws when `steps` is `nil`, as a store that cannot be read does. For a reducer that
/// reads a single day, as sharing a memory reads the steps of the day it was kept; it records
/// each window asked for, so a test can check which day that was.
public actor DayStepsHealthKitService: HealthKitService {

    private let steps: Int?
    public private(set) var windows: [ClosedRange<Date>] = []

    public init(steps: Int?) {
        self.steps = steps
    }

    public nonisolated func requestAuthorization() async throws -> Bool { true }

    public nonisolated func cumulativeSteps(since startDate: Date) async throws -> Int {
        throw StubError.boom
    }

    public func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        windows.append(from...to)
        guard let steps else { throw StubError.boom }
        return [DayCount(day: DayKey(from, calendar: Calendar(identifier: .gregorian)), count: steps)]
    }

    public nonisolated func stepUpdates(since startDate: Date) -> AsyncStream<Int> {
        AsyncStream { $0.finish() }
    }
}
