#if os(iOS)
@testable import AppDependencies
import Foundation
import Testing

/// Pins how a HealthKit step sum becomes the `Int` the app counts with.
///
/// The live service read each sum with a bare `Int(sum)`, which traps on a sum that is NaN,
/// infinite or past `Int.max`. A shipped build crashed inside the statistics query's result
/// handler on every launch for one user, so a sum like that can reach us from the Health store
/// (a third-party app can write any sample). Both reads - the tank's cumulative count and each
/// day's bucket - go through `stepCount(fromSum:)`, so these cases cover both.
///
/// The ceiling is far beyond any real walk and low enough that adding many of them (days of a
/// tank, weeks of history) cannot overflow `Int` further along.
struct StepCountConversionTests {

    @Test(arguments: [Double.nan, .signalingNaN, .infinity, -.infinity])
    func nonFiniteSumCountsAsNoSteps(sum: Double) {
        #expect(HealthKitServiceImpl.stepCount(fromSum: sum) == 0)
    }

    @Test(arguments: [-1.0, -0.5, -1e19, -.greatestFiniteMagnitude])
    func negativeSumCountsAsNoSteps(sum: Double) {
        #expect(HealthKitServiceImpl.stepCount(fromSum: sum) == 0)
    }

    /// `Double(Int.max)` rounds up to 2^63, one past `Int.max`, so it traps too.
    @Test(arguments: [1e19, Double(Int.max), .greatestFiniteMagnitude])
    func sumBeyondIntIsClampedToTheCeiling(sum: Double) {
        #expect(HealthKitServiceImpl.stepCount(fromSum: sum) == HealthKitServiceImpl.maxCountableSteps)
    }

    @Test
    func sumAboveTheCeilingIsClampedToIt() {
        let ceiling = HealthKitServiceImpl.maxCountableSteps
        #expect(HealthKitServiceImpl.stepCount(fromSum: Double(ceiling) * 2) == ceiling)
    }

    @Test
    func ceilingCannotOverflowWhenSummedOverYears() {
        // Ten years of days, each at the ceiling, still fits in an Int.
        let (_, overflow) = HealthKitServiceImpl.maxCountableSteps.multipliedReportingOverflow(by: 3_650)
        #expect(!overflow)
    }

    /// The everyday path keeps today's behaviour: fractions are truncated, not rounded.
    @Test(arguments: [
        (0.0, 0),
        (0.9, 0),
        (1.0, 1),
        (12_345.7, 12_345),
        (40_000.0, 40_000),
    ])
    func realSumIsTruncated(sum: Double, expected: Int) {
        #expect(HealthKitServiceImpl.stepCount(fromSum: sum) == expected)
    }
}

/// Pins the ceiling on a tank's step count: no more than anyone could have walked since it
/// started. A sample written with a huge count once finished a brand-new tank 39 seconds after
/// it started, and a completion cannot be undone.
struct PlausibleStepsTests {

    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test
    func aHugeCountSecondsAfterTheStartIsHeldToAWalk() {
        let held = HealthKitServiceImpl.plausibleSteps(40_000, since: start, now: start.addingTimeInterval(39))
        #expect(held == 195, "39 seconds at 300 steps a minute")
    }

    /// A real walk never reaches the ceiling, so its count passes untouched.
    @Test(arguments: [
        (0, 60.0),
        (180, 60.0),
        (12_000, 2 * 3_600.0),
        (40_000, 5 * 86_400.0),
    ])
    func aRealWalkPassesUntouched(count: Int, seconds: TimeInterval) {
        #expect(HealthKitServiceImpl.plausibleSteps(count, since: start, now: start.addingTimeInterval(seconds)) == count)
    }

    /// The ceiling rises with time, so a count held back is credited by a later read.
    @Test
    func theCeilingRisesWithTime() {
        let early = HealthKitServiceImpl.plausibleSteps(40_000, since: start, now: start.addingTimeInterval(600))
        let later = HealthKitServiceImpl.plausibleSteps(40_000, since: start, now: start.addingTimeInterval(4 * 3_600))
        #expect(early == 3_000)
        #expect(later == 40_000)
    }

    /// A start not yet reached (a clock set back) has had no time to walk in.
    @Test(arguments: [0.0, -60.0])
    func noTimeSinceTheStartIsNoSteps(seconds: TimeInterval) {
        #expect(HealthKitServiceImpl.plausibleSteps(500, since: start, now: start.addingTimeInterval(seconds)) == 0)
    }

    /// The access probe reads sixty days back; its ceiling is far beyond any real count.
    @Test
    func theAccessProbesWindowIsNeverHeldBack() {
        let sixtyDays: TimeInterval = 60 * 86_400
        #expect(HealthKitServiceImpl.plausibleSteps(2_000_000, since: start, now: start.addingTimeInterval(sixtyDays)) == 2_000_000)
    }

    /// Only samples that began inside the window are counted, never one straddling its start.
    @Test
    func samplesMustStartInsideTheWindow() {
        let predicate = HealthKitServiceImpl.samplePredicate(from: start, to: start.addingTimeInterval(60))
        #expect(predicate.predicateFormat.contains("startDate >= "), "\(predicate.predicateFormat)")
        #expect(predicate.predicateFormat.contains("startDate < "), "\(predicate.predicateFormat)")
    }
}
#endif
