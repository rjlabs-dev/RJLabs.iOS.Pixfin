#if os(iOS)
@testable import AppDependencies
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
#endif
