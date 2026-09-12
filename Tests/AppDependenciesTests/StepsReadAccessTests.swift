#if os(iOS)
import AppDependencies
import Foundation
import HealthKit
import Models
import Testing

/// Pins what a steps read says about access - above all, that a read which could not open
/// Health's store answers nothing rather than "denied".
///
/// Built on real `HKError` values, bridged the way a throw from `HKStatisticsQuery` reaches the
/// service, because the classification keys on HealthKit's own error rather than a restated
/// number and that is the thing worth proving.
struct StepsReadAccessTests {

    // MARK: - Classifying a failed read

    @Test("a read that could not open the store is unknown, not denied")
    func databaseInaccessibleIsUnknown() {
        #expect(StepsReadAccess(readFailure: HKError(.errorDatabaseInaccessible)) == .unknown)
    }

    @Test("the same failure arriving as a plain NSError in HealthKit's domain is still unknown")
    func bridgedDatabaseInaccessibleIsUnknown() {
        // What a query's completion handler actually hands over: an `NSError`, which the
        // classification has to recognise through Swift's error bridging.
        let error = NSError(
            domain: HKError.errorDomain,
            code: HKError.Code.errorDatabaseInaccessible.rawValue
        )
        #expect(StepsReadAccess(readFailure: error) == .unknown)
    }

    /// Only the locked store is unknown. A denied read is indistinguishable from an empty one,
    /// so widening this to other codes would turn real denials into a question nobody answers.
    @Test("every other HealthKit failure still reads as no access")
    func otherHealthKitFailuresAreNotReadable() {
        let codes: [HKError.Code] = [
            .errorNoData,
            .errorAuthorizationNotDetermined,
            .errorAuthorizationDenied,
            .errorHealthDataUnavailable,
            .errorHealthDataRestricted,
            .errorInvalidArgument,
            .errorUserCanceled,
        ]
        for code in codes {
            #expect(
                StepsReadAccess(readFailure: HKError(code)) == .notReadable,
                "HKError code \(code.rawValue) should read as no access"
            )
        }
    }

    @Test("a failure from outside HealthKit still reads as no access")
    func nonHealthKitFailureIsNotReadable() {
        // Same numeric code as `errorDatabaseInaccessible`, in another domain: the domain is
        // half of the match, so this must not be mistaken for a locked store.
        let error = NSError(domain: NSCocoaErrorDomain, code: HKError.Code.errorDatabaseInaccessible.rawValue)
        #expect(StepsReadAccess(readFailure: error) == .notReadable)
    }

    // MARK: - The default probe

    @Test("the default probe: steps in the window are readable")
    func probeWithStepsIsReadable() async {
        let service = ScriptedStepsService(read: .steps(4_200))
        #expect(await service.stepsReadAccess() == .readable)
        #expect(await service.hasReadableSteps() == true)
    }

    @Test("the default probe: no steps in the window are not readable")
    func probeWithoutStepsIsNotReadable() async {
        let service = ScriptedStepsService(read: .steps(0))
        #expect(await service.stepsReadAccess() == .notReadable)
        #expect(await service.hasReadableSteps() == false)
    }

    @Test("the default probe: a locked store is unknown, and the Bool form reads it as not readable")
    func probeOnLockedStoreIsUnknown() async {
        let service = ScriptedStepsService(read: .locked)
        #expect(await service.stepsReadAccess() == .unknown)
        // The Bool form is for callers that only run on screen, where this cannot arise; it
        // keeps the old meaning rather than inventing one.
        #expect(await service.hasReadableSteps() == false)
    }

    @Test("the default probe: any other read failure is not readable")
    func probeOnOtherFailureIsNotReadable() async {
        let service = ScriptedStepsService(read: .failed)
        #expect(await service.stepsReadAccess() == .notReadable)
        #expect(await service.hasReadableSteps() == false)
    }
}

/// Implements only what the protocol requires without a default, so `stepsReadAccess()` and
/// `hasReadableSteps()` are the protocol's own implementations under test.
private struct ScriptedStepsService: HealthKitService {

    enum Read: Sendable {
        case steps(Int)
        case locked
        case failed
    }

    let read: Read

    func cumulativeSteps(since startDate: Date) async throws -> Int {
        switch read {
        case let .steps(count): return count
        case .locked:           throw HKError(.errorDatabaseInaccessible)
        case .failed:           throw HKError(.errorAuthorizationNotDetermined)
        }
    }

    func requestAuthorization() async throws -> Bool {
        Issue.record("requestAuthorization should not be called")
        return false
    }
    func isWaterWriteAuthorized() async -> Bool { false }
    func dailySteps(from: Date, to: Date) async throws -> [DayCount] { [] }
    func monthlyAverageSteps(from: Date, to: Date) async throws -> [MonthAverage] { [] }
    func writeWater(on date: Date) async throws {}
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { $0.finish() } }
}
#endif
