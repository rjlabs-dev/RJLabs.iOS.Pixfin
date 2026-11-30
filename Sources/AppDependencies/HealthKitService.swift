// `#if os(iOS)`, not `#if canImport(HealthKit)` - the same trap
// `ParticleEmitterFactory` records for SpriteKit, and for the same reason.
// HealthKit *is* available on watchOS, so a capability check compiles this file
// into the watch app, and App Store validation rejects the upload with
// ITMS-90683: the `NSHealth*UsageDescription` strings are demanded on any
// bundle whose binary *references* the API, whether or not it ever calls it.
//
// The watch never does. The phone is the source of truth and the wrist renders
// a `WatchTankSnapshot` delivered over `WCSession`, so it holds no HealthKit
// entitlement and can never present the permission sheet. It compiled this in
// only because it links `AppDependencies` whole. Nothing in `WatchUI` or
// `WatchComplications` names `healthKitService`, so compiling the file out
// costs the watch nothing and removes the reference the validator trips on.
//
// The alternative - restoring the usage strings to the watch target - would
// ship a permission prompt for a sheet that cannot exist, which is what moving
// them onto the app target set out to remove. Matches the existing
// `SharingService` / `ParticleEmitterFactory` guards.
#if os(iOS)
import Dependencies
import Foundation
import HealthKit
import Models
import Synchronization

/// Wraps a non-`Sendable` value so a `Task`'s sending closure can capture it.
/// Used to carry HealthKit's observer `completionHandler` (a non-`Sendable`
/// `() -> Void`) into the async step-read `Task` in `stepUpdates`, so the handler
/// is called *after* the read rather than synchronously. Safe here: the handler
/// is invoked exactly once and HealthKit permits calling it from any context.
private struct UncheckedSendableBox<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}

/// Whether the system would present the HealthKit authorization sheet for Pixfin's
/// read/write set. Mirrors `HKAuthorizationRequestStatus`: `.shouldRequest` (something is
/// still undecided — the sheet will show), `.unnecessary` (all decided — calling
/// `requestAuthorization()` is a silent no-op, so a user who wants to change a denial must
/// be routed to the Health app), `.unknown` (couldn't determine / HealthKit unavailable).
public enum HealthAuthorizationRequestStatus: Sendable, Hashable {
    case shouldRequest
    case unnecessary
    case unknown
}

/// What a steps read says about Pixfin's access - with "Health could not be read at all"
/// kept apart from "no access".
///
/// Apple hides read-authorization status for a read-only type, so the only positive signal
/// is a read that returns steps, and a read that returns nothing looks exactly like a denial.
/// That much is unavoidable. What is avoidable is folding a read that *failed to open the
/// store* in with them: HealthKit's store is encrypted while the device is locked, and a read
/// made then fails with `errorDatabaseInaccessible` whatever the permission is.
///
/// A background launch is where that bites. HealthKit's own delivery does not relaunch an app
/// while the device is locked, but a message from the watch can - the likely route - and a
/// probe made from a launch like that used to report `granted: false` for users whose access
/// was fine: 48 of 421 background probes over 30 days, on 12 devices that all read `true` at
/// other times. It also left the step observer unarmed for the rest of that process, and put
/// the connect prompt in front of people who then tapped it with Steps already on.
public enum StepsReadAccess: Sendable, Hashable {
    /// A read returned steps.
    case readable
    /// A read returned no steps, or failed for a reason that says nothing better than a denial
    /// would. The two cannot be told apart, which is Apple's privacy design rather than a gap.
    case notReadable
    /// The store could not be opened, so the read answered nothing either way. Callers keep the
    /// answer they last had and ask again once the device is unlocked.
    case unknown

    /// Classifies a steps read that threw.
    ///
    /// Only `errorDatabaseInaccessible` is unknown. `errorNoData`,
    /// `errorAuthorizationNotDetermined` and every other failure keep the meaning they always
    /// had, because a denied read is indistinguishable from an empty one and widening this
    /// would turn real denials into a question nobody ever answers.
    public init(readFailure error: any Error) {
        if let error = error as? HKError, error.code == .errorDatabaseInaccessible {
            self = .unknown
        } else {
            self = .notReadable
        }
    }
}

public protocol HealthKitService: Sendable {

    /// Requests read access to steps - the only HealthKit type Pixfin uses.
    /// Idempotent — iOS won't re-show the system sheet for an already-decided
    /// type. Returns `true` once the request has completed; Apple hides the
    /// answer for a read-only type, so whether steps are actually readable is
    /// `stepsReadAccess()`'s question, not this one's.
    ///
    /// Nothing is requested for writing: Pixfin saves nothing to Health.
    func requestAuthorization() async throws -> Bool

    /// Whether requesting authorization would actually present the system sheet. Because
    /// Apple hides read-auth status, this is the only way to tell "never asked" (the sheet
    /// will show) from "already decided" (it won't — `requestAuthorization()` no-ops). The
    /// onboarding Connect screen uses it to route an already-decided-but-not-readable user
    /// to the Health app instead of a silently-failing prompt.
    func requestStatusForAuthorization() async -> HealthAuthorizationRequestStatus

    /// Whether steps can be read right now, told apart from "Health's store could not be
    /// opened". A requirement with a default below, so the live service and most stubs derive
    /// it from `cumulativeSteps` while a test can answer it directly.
    func stepsReadAccess() async -> StepsReadAccess

    /// Cumulative step count from `startDate` to now. Returns 0 if HealthKit
    /// is unavailable on this device (iPad without paired iPhone) or if the
    /// user has not granted read access.
    func cumulativeSteps(since startDate: Date) async throws -> Int

    /// Per-day step counts over the half-open `[from, to)` window. Returns
    /// one `DayCount` per calendar day in the window — including zero-count
    /// days — so callers can render a fixed-length bar series without
    /// gap-filling. `from` MUST be `startOfDay`-aligned (callers compute
    /// it via `Calendar.startOfDay(for:)`); the live impl uses `from` as
    /// the anchor of an `HKStatisticsCollectionQuery` at `.day` granularity,
    /// and unaligned anchors straddle midnight and produce off-by-one
    /// bucket boundaries. Returns an empty array if HealthKit is
    /// unavailable on this device.
    ///
    /// The only history read there is. The Progress tab reads ten years of it once and slices
    /// every card from that one series - the week, the months, the calendar, the bests - so
    /// a monthly read it used to make beside this one went, rather than two reads of the same
    /// steps being free to disagree.
    func dailySteps(from: Date, to: Date) async throws -> [DayCount]

    /// Per-day step counts from the day `start` falls on up to `to`, the first day holding only
    /// the steps taken from `start` on: one `DayCount` per calendar day, zero-count days included.
    ///
    /// The running tank's own days, which the Progress tab's Your companion card dates the
    /// creature's stages from (`StageDays`). `dailySteps(from:to:)` cannot give them, because its
    /// first bucket is the whole of the tank's first day: a tank started at eight in the evening,
    /// on a day already twelve thousand steps in, would have reached a stage the morning before it
    /// existed. Counted from `start` the way `cumulativeSteps(since:)` counts the tank's steps, so
    /// the days add up to the count the tank is drawn from.
    ///
    /// Buckets are calendar days anchored at the start of `start`'s day; `to` is a day start, the
    /// end of the last one. Returns an empty array if HealthKit is unavailable on this device.
    ///
    /// A requirement with a default below, worked out from the two reads above, so most stubs
    /// answer it without a line of their own while the live service and the DEBUG mock read it
    /// directly.
    func dailySteps(since start: Date, to: Date) async throws -> [DayCount]

    /// Streams cumulative-step updates whenever HealthKit notifies of new step
    /// data. Each yielded Int is the latest cumulative count since `startDate`.
    /// Termination of the stream stops the underlying `HKObserverQuery`.
    func stepUpdates(since startDate: Date) -> AsyncStream<Int>
}

public extension HealthKitService {

    /// The steps walked on the calendar day `date` falls on: the whole day for a past one, so
    /// far for today. `nil` for a day with none, and when Health cannot be read (no access reads
    /// as no steps), so a caller never shows a zero. A memory's share card leads with it.
    func steps(onDayOf date: Date, calendar: Calendar) async -> Int? {
        let start = calendar.startOfDay(for: date)
        guard
            let end = calendar.date(byAdding: .day, value: 1, to: start),
            let steps = try? await dailySteps(from: start, to: end).reduce(0, { $0 + $1.count }),
            steps > 0
        else { return nil }
        return steps
    }

    /// Default for conformances that don't model the request status (most test stubs):
    /// `.shouldRequest`, i.e. the fresh-prompt path. The live impl and the DEBUG mock
    /// override this. Onboarding advances without a prompt for unreadable steps only on
    /// `.unnecessary`, so unaware stubs keep the original request behavior.
    func requestStatusForAuthorization() async -> HealthAuthorizationRequestStatus {
        .shouldRequest
    }

    /// Whether Pixfin can actually *read* steps from Health - the signal HealthSync, the
    /// Settings Apple Health row and the Progress tab's steps cards gate on. Apple doesn't expose
    /// read-authorization status for a read-only type (privacy), so the only positive signal
    /// is a successful read: any steps in a recent window prove access.
    ///
    /// A read that could not open the store is `.unknown` rather than `.notReadable`; see
    /// `StepsReadAccess(readFailure:)` for why only that one failure is.
    func stepsReadAccess() async -> StepsReadAccess {
        // Probe a recent window, not all of history: a `.distantPast` sum scans
        // every step sample ever recorded (seconds on a long history), while
        // any steps in the last 60 days prove read access just as well.
        let since = Date(timeIntervalSinceNow: -60 * 24 * 60 * 60)
        do {
            return try await cumulativeSteps(since: since) > 0 ? .readable : .notReadable
        } catch {
            return StepsReadAccess(readFailure: error)
        }
    }

    /// `stepsReadAccess()` collapsed to a Bool, for a caller that only ever runs with the app on
    /// screen - where the device is unlocked, so the store opens and `.unknown` does not arise.
    /// Onboarding is that caller. Anything that can run from a background launch asks the
    /// three-valued question instead, because there the store may well be locked.
    func hasReadableSteps() async -> Bool {
        await stepsReadAccess() == .readable
    }

    /// The days from `start`'s day, with the first cut to the steps from `start` on: the whole
    /// days `dailySteps(from:to:)` reads, and for the first day the steps from `start` to now less
    /// those from the next day's start to now, which leaves the part of that day after `start`.
    ///
    /// Three reads rather than one, which is why the live service answers it with a single query
    /// of its own; this is for the stubs, and for any service whose steps are only ever whole days.
    func dailySteps(since start: Date, to: Date) async throws -> [DayCount] {
        let calendar = Calendar.current
        let firstDay = calendar.startOfDay(for: start)
        var days = try await dailySteps(from: firstDay, to: to)
        guard start > firstDay,
              let first = days.first,
              let nextDay = calendar.date(byAdding: .day, value: 1, to: firstDay)
        else { return days }
        let sinceStart = try await cumulativeSteps(since: start)
        let sinceNextDay = try await cumulativeSteps(since: nextDay)
        days[0] = DayCount(day: first.day, count: max(0, sinceStart - sinceNextDay))
        return days
    }
}

// MARK: - Live implementation

public final class HealthKitServiceImpl: HealthKitService, @unchecked Sendable {

    private let store = HKHealthStore()

    public init() {}

    private var stepsType: HKQuantityType { HKQuantityType(.stepCount) }

    /// The most steps a single read can report. Far beyond any real walk, and low enough that
    /// adding many reads together (a tank's days, years of history) cannot overflow `Int`.
    static let maxCountableSteps = 1_000_000_000

    /// A HealthKit step sum as the count the app works with. Any app can write a step sample,
    /// so the sum is not guaranteed to be a sane number: a bare `Int(sum)` traps on NaN,
    /// infinity or anything past `Int.max`, and that trap crashed a shipped build on every
    /// launch. A sum that cannot be a count reads as no steps; a huge one is clamped; a real
    /// one is truncated as before.
    static func stepCount(fromSum sum: Double) -> Int {
        guard sum.isFinite, sum > 0 else { return 0 }
        guard sum < Double(maxCountableSteps) else { return maxCountableSteps }
        return Int(sum)
    }

    /// The fastest a person keeps walking or running, in steps a minute: a sprint's cadence,
    /// well past any jog. No real count since a moment can be more than this times the minutes
    /// since it.
    static let maxStepsPerMinute = 300

    /// `count`, the steps HealthKit reports since `start`, held to what anyone could have walked
    /// between `start` and `now` (`maxStepsPerMinute`). Any app can write a step sample, and one
    /// carrying a huge count once finished a new tank 39 seconds after it started; a tank's
    /// completion is permanent, so the count it grows from has to be one a person could have
    /// walked. A real walk never comes near the ceiling, and the ceiling rises every second, so a
    /// read held to it is never short for long: the next read credits the rest.
    static func plausibleSteps(_ count: Int, since start: Date, now: Date) -> Int {
        let seconds = now.timeIntervalSince(start)
        guard seconds > 0 else { return 0 }
        let ceiling = (seconds * Double(maxStepsPerMinute) / 60).rounded(.up)
        guard ceiling < Double(count) else { return count }
        return Int(ceiling)
    }

    /// The samples a read counts: those that began at `start` or later and before `end`. Without
    /// `.strictStartDate` HealthKit matches every sample that overlaps the window, so a sample
    /// that began before it (a tracker's app writing a day's or a week's total as one sample)
    /// was counted whole, steps from before the tank started included; and a read with no end
    /// counted samples dated in the future.
    static func samplePredicate(from start: Date, to end: Date) -> NSPredicate {
        HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
    }

    public func requestAuthorization() async throws -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        // Steps is the only type, and it is read-only. Nothing is shared, so
        // the sheet a new user sees asks for exactly one thing.
        try await store.requestAuthorization(
            toShare: [],
            read: [stepsType]
        )
        // Read perms aren't readable (Apple privacy), so the only thing this
        // can report is that the request itself completed.
        return true
    }

    public func requestStatusForAuthorization() async -> HealthAuthorizationRequestStatus {
        guard HKHealthStore.isHealthDataAvailable() else { return .unknown }
        let store = self.store
        let stepsType = self.stepsType
        return await withCheckedContinuation { continuation in
            store.getRequestStatusForAuthorization(
                toShare: [],
                read: [stepsType]
            ) { status, _ in
                switch status {
                case .shouldRequest: continuation.resume(returning: .shouldRequest)
                case .unnecessary:   continuation.resume(returning: .unnecessary)
                case .unknown:       continuation.resume(returning: .unknown)
                @unknown default:    continuation.resume(returning: .unknown)
                }
            }
        }
    }

    public func cumulativeSteps(since startDate: Date) async throws -> Int {
        guard HKHealthStore.isHealthDataAvailable() else { return 0 }
        let now = Date()
        let predicate = Self.samplePredicate(from: startDate, to: now)
        let store = self.store
        let stepsType = self.stepsType
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: stepsType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, statistics, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let sum = statistics?.sumQuantity()?.doubleValue(for: .count()) ?? 0
                let count = Self.plausibleSteps(Self.stepCount(fromSum: sum), since: startDate, now: now)
                continuation.resume(returning: count)
            }
            store.execute(query)
        }
    }

    public func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        // `from` is `startOfDay`-aligned - see the protocol doc - so the samples counted and the
        // first bucket start at the same moment.
        try await dailyStepCounts(samplesFrom: from, firstDay: from, to: to)
    }

    public func dailySteps(since start: Date, to: Date) async throws -> [DayCount] {
        // Buckets on the midnights of `start`'s calendar, samples from `start` itself: the first
        // day holds only what came after it. One query, where the protocol's default takes three.
        try await dailyStepCounts(
            samplesFrom: start,
            firstDay: Calendar.current.startOfDay(for: start),
            to: to
        )
    }

    /// Steps summed per calendar day from `firstDay` up to `to`, counting only samples from
    /// `samplesFrom` on - the two differ for `dailySteps(since:to:)`, whose first day starts at
    /// midnight while its steps start when the tank did.
    ///
    /// The predicate is `cumulativeSteps(since:)`'s, so the days a read returns add up to the count
    /// that read would have given over the same span: a sample that straddles `samplesFrom` is
    /// left out, in both. (The days are not held to `plausibleSteps`; only the tank's count is,
    /// so they can exceed it only where a sample no one could have walked was written.)
    private func dailyStepCounts(samplesFrom: Date, firstDay: Date, to: Date) async throws -> [DayCount] {
        guard HKHealthStore.isHealthDataAvailable(), firstDay < to else { return [] }
        let calendar = Calendar.current
        let predicate = Self.samplePredicate(from: samplesFrom, to: to)
        let store = self.store
        let stepsType = self.stepsType
        // `anchorDate: firstDay` requires it to be `startOfDay`-aligned: an
        // unaligned anchor straddles midnight and produces off-by-one bucket
        // boundaries. `intervalComponents: .day` yields one bucket per calendar
        // day, zero-summed where no samples landed. The `guard` in the
        // enumeration below drops the bucket anchored at `to`, so the result is
        // the half-open [firstDay, to) window - one DayCount per day in range.
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsCollectionQuery(
                quantityType: stepsType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: firstDay,
                intervalComponents: DateComponents(day: 1)
            )
            query.initialResultsHandler = { _, collection, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let collection else {
                    continuation.resume(returning: [])
                    return
                }
                var counts: [DayCount] = []
                collection.enumerateStatistics(from: firstDay, to: to) { statistics, _ in
                    // `enumerateStatistics(from:to:)` is INCLUSIVE of `to`, so the
                    // bucket anchored exactly at `to` (start of tomorrow, a day
                    // boundary) is enumerated too - a spurious extra trailing day.
                    // Skip it to honor the half-open [firstDay, to) window.
                    guard statistics.startDate < to else { return }
                    let sum = statistics.sumQuantity()?.doubleValue(for: .count()) ?? 0
                    counts.append(DayCount(
                        day: DayKey(statistics.startDate, calendar: calendar),
                        count: Self.stepCount(fromSum: sum)
                    ))
                }
                continuation.resume(returning: counts)
            }
            store.execute(query)
        }
    }

    public func stepUpdates(since startDate: Date) -> AsyncStream<Int> {
        let store = self.store
        let stepsType = self.stepsType
        return AsyncStream { continuation in
            let observer = HKObserverQuery(
                sampleType: stepsType,
                predicate: nil
            ) { [weak self] _, completionHandler, error in
                // Call HealthKit's completion handler only after the step read
                // finishes, not synchronously. On a background-delivery launch of
                // a terminated app, iOS keeps the process alive until the handler
                // is called — deferring it past the read gives the reducer chain a
                // window to consume the yielded count (complete a tank, fire the
                // milestone push) before suspension. Always called exactly once.
                guard let self, error == nil else {
                    completionHandler()
                    return
                }
                // Box the non-Sendable completion handler so the read Task can
                // capture it (Swift 6 sending-closure rule); called once, after
                // the read.
                let completion = UncheckedSendableBox(completionHandler)
                Task {
                    defer { completion.value() }
                    if let count = try? await self.cumulativeSteps(since: startDate) {
                        continuation.yield(count)
                    }
                }
            }
            store.execute(observer)
            store.enableBackgroundDelivery(for: stepsType, frequency: .hourly) { _, _ in }

            continuation.onTermination = { @Sendable _ in
                store.stop(observer)
            }
        }
    }
}

// MARK: - Mock (memory-based, no HealthKit / no storage)

/// In-memory `HealthKitService` for development and tests. Holds the steps it
/// has "walked" behind a `Mutex` (no `HKHealthStore`) and never presents a
/// system permission sheet — `requestAuthorization()` simply returns `true`.
/// The steps it generates are still written through
/// `@Shared(.currentLifetimeSteps)`, so in a DEBUG build they persist across
/// relaunch like in any other build. Seed the steps bar in dev via
/// `setSteps(_:)`, and move a running tank via `setSteps(_:since:)`.
public final class MockHealthKitService: HealthKitService, Sendable {

    // Process-wide mock state (formerly instance state behind a `static let
    // shared`). Static so a fresh `MockHealthKitService()` — the DEBUG liveValue
    // — and the launch-time `setSteps(_:)` seed reach the same store with no
    // singleton.
    private static let walked = Mutex<[WalkedSteps]>([])
    private static let stepsRamp = Mutex<StepsRamp?>(nil)
    private static let curatedHistoryRequested = Mutex<Bool>(false)

    /// A batch of steps the mock has walked, dated when it was written.
    ///
    /// Dated so that a read from a start date counts only what was walked after it, which is
    /// what HealthKit's samples do. The mock used to keep one total and give it back for any
    /// start at all, so a tank started after a walk - a new tank after a finished one - read the
    /// whole of a walk it had never seen, and opened with its bar most of the way full.
    private struct WalkedSteps: Sendable {
        let date: Date
        let count: Int
    }

    /// A climb of the step count on a fixed schedule, armed by a UI-test seed so the steps
    /// bar fills while a test watches. Scheduled against the clock rather than started by a stream, so an
    /// observer that is cancelled and re-armed mid-climb picks the count up where it should be.
    private struct StepsRamp: Sendable {
        let from: Int
        let target: Int
        let start: ContinuousClock.Instant
        let duration: Duration
        /// What had been walked when the climb was scheduled. The climb walks on top of it, as
        /// one batch dated as it goes, so the days a seed dated keep their dates: a take whose
        /// week before today sets its goal (`setWalks(_:)`) still has that week mid-climb.
        let walkedBefore: [WalkedSteps]

        var end: ContinuousClock.Instant { start + duration }

        /// Eased at both ends, the way a real count settles.
        func count(at now: ContinuousClock.Instant) -> Int {
            let t = min(max((now - start) / duration, 0), 1)
            return from + Int((Double(target - from) * MockHealthKitService.eased(t)).rounded())
        }
    }

    /// A climb's curve: how much of it has been walked a fraction `t` of the way through its
    /// time, eased at both ends.
    static func eased(_ t: Double) -> Double {
        t * t * (3 - 2 * t)
    }

    #if DEBUG
    /// How much of a climb (`rampSteps(to:after:over:)`) has been walked `fraction` of the way
    /// through its time, for a seed that places a crossing at a moment of the climb.
    public static func climbProgress(atTimeFraction fraction: Double) -> Double {
        eased(min(max(fraction, 0), 1))
    }
    #endif

    public init() {}

    /// Dev/test seed - makes `count` the whole of what the mock has walked, dated now. The next
    /// `cumulativeSteps` / `stepUpdates` reflects it for any tank that started before now, which
    /// every seed's does: they back-date their tanks.
    public static func setSteps(_ count: Int) {
        walked.withLock { $0 = [WalkedSteps(date: Date(), count: count)] }
    }

    /// Makes the steps walked since `start` come to `count`, keeping what was walked before it -
    /// an earlier tank's walk, which still counts toward the day. For Settings' DEBUG section,
    /// which moves the running tank: `start` is when that tank started.
    public static func setSteps(_ count: Int, since start: Date) {
        let now = Date()
        walked.withLock { batches in
            batches.removeAll { $0.date >= start }
            batches.append(WalkedSteps(date: max(now, start), count: count))
        }
    }

    #if DEBUG
    /// Dev seed - makes `walks` the whole of what the mock has walked, each batch dated when it
    /// was walked: days of walking rather than one count dated now, for an App Store capture
    /// whose screen dates what the steps bought - the Progress tab's Your companion card, which
    /// dates each stage on the day the tank's steps reached its line.
    public static func setWalks(_ walks: [(date: Date, count: Int)]) {
        walked.withLock { $0 = walks.map { WalkedSteps(date: $0.date, count: $0.count) } }
    }
    #endif

    /// Everything the mock has walked since `start`.
    private static func walkedSteps(since start: Date) -> Int {
        walked.withLock { batches in
            batches.lazy.filter { $0.date >= start }.reduce(0) { $0 + $1.count }
        }
    }

    /// Dev seed - reads the curated history for the rest of the process (`usesCuratedHistory`),
    /// for a capture whose flag this target doesn't read: 01_Walk's seed asks for it, so the history
    /// follows the seed rather than a second raw key kept in step here.
    public static func useCuratedHistory() {
        curatedHistoryRequested.withLock { $0 = true }
    }

    /// Delivers `count` as a SINGLE update `delay` from now - the way a walk taken while the app
    /// was closed arrives: one observer tick carrying the whole cumulative total, not a climb.
    ///
    /// Built on `rampSteps` because the stream only stays open while a ramp is pending, with a
    /// duration short enough that the climb's first sample is already past the end - so it yields
    /// the target once and finishes. Deliberately not `.zero`: `StepsRamp.count(at:)` divides by
    /// its duration, and at exactly `start` that is 0/0.
    public static func deliverSteps(_ count: Int, after delay: Duration) {
        rampSteps(to: count, after: delay, over: .milliseconds(1))
    }

    /// UI-test seed — schedules a climb from the stored count to `target`, starting `delay`
    /// from now and lasting `duration`. Every `stepUpdates` stream opened before it ends follows it.
    ///
    /// `target` is the whole of what will have been walked, every dated batch included.
    public static func rampSteps(to target: Int, after delay: Duration, over duration: Duration) {
        let before = walked.withLock { $0 }
        stepsRamp.withLock {
            $0 = StepsRamp(
                from: before.reduce(0) { $0 + $1.count },
                target: target,
                start: .now + delay,
                duration: duration,
                walkedBefore: before
            )
        }
    }

    /// Makes what the mock has walked `ramp`'s climb as far as `count`: what was walked before
    /// it, and the climb so far as one batch dated now.
    private static func walk(_ count: Int, along ramp: StepsRamp) {
        walked.withLock { $0 = ramp.walkedBefore + [WalkedSteps(date: Date(), count: count - ramp.from)] }
    }

    /// Throws when the UI-test `healthRequestFails` flag is set, reproducing the failure App
    /// Review hit twice on 2.1.0: Apple's Health sheet is hosted out of process, and this domain
    /// is that host session dying rather than HealthKit reporting anything of its own. The sheet
    /// never appears, so there is nothing on screen to decline and every retry throws again -
    /// which is what made the no-skip Health screen a dead end until the failure branch started
    /// advancing. Raw key mirrors `UITestLaunchArgument.healthRequestFails` (this target can't
    /// import `SharedUI`, so keep the string in sync).
    public func requestAuthorization() async throws -> Bool {
        guard !UserDefaults.standard.bool(forKey: "uitest-health-request-fails") else {
            throw NSError(domain: "_UIViewServiceHostSessionErrorDomain", code: 0)
        }
        return true
    }

    /// `.unnecessary` when the UI-test `denyPermissions` flag is set — simulates "already
    /// decided", so Continue advances through onboarding without another request.
    /// `.shouldRequest` otherwise (the normal prompt path). Raw key
    /// mirrors `UITestLaunchArgument.denyPermissions` (this target can't import `SharedUI`).
    public func requestStatusForAuthorization() async -> HealthAuthorizationRequestStatus {
        UserDefaults.standard.bool(forKey: "uitest-deny-permissions") ? .unnecessary : .shouldRequest
    }

    public func cumulativeSteps(since startDate: Date) async throws -> Int {
        // The UI-test `denyPermissions` flag makes steps unreadable, so
        // `stepsReadAccess()` reads `.notReadable` and the denied-steps UI
        // becomes reachable (the Progress tab's "Connect Apple Health" prompt, the Settings
        // "Not connected" row). The raw key mirrors
        // `UITestLaunchArgument.denyPermissions` — this target can't import
        // `SharedUI`, so keep the string in sync.
        //
        // That inference - no steps means no access - is load-bearing beyond the flag:
        // onboarding's Health page offers Connect or Continue off `hasReadableSteps()`,
        // and its grant-path tests launch with no seed and expect Connect. So do NOT
        // override `stepsReadAccess()` here to answer from the flag alone; a seed that
        // wants an essentially-unwalked tank leaves one step rather than none, for
        // exactly this reason (`AppLaunch`'s whole-walk seed says so at its call site).
        guard !UserDefaults.standard.bool(forKey: "uitest-deny-permissions") else { return 0 }
        return Self.walkedSteps(since: startDate)
    }

    /// Mock semantics: each day carries the steps walked on it, which in practice is all of them
    /// on today - the mock only walks when something writes to it, and only a screenshot seed's
    /// `setWalks(_:)` dates a write on another day. So the bar series is honest about what the
    /// mock knows: every day in the window is zero except today and the days a seed walked.
    /// Walks the calendar day-by-day so the returned array length matches `(to - from) / 1 day`
    /// exactly, mirroring the live impl's contract.
    public func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        let calendar = Calendar.current
        // App Store screenshot mode.
        if Self.usesCuratedHistory {
            return Self.curatedStepsSeries(from: from, to: to, calendar: calendar)
        }
        return Self.walkedSeries(since: .distantPast, from: from, to: to, calendar: calendar)
    }

    /// The running tank's days, as the mock knows them: each day's steps walked since `start`,
    /// so a walk from before the tank - an earlier tank's - is not counted as this one's. The
    /// curated history is whole days, so there the first day is cut to the part of it after
    /// `start` (`curatedStepsSeries(since:to:calendar:now:)`).
    public func dailySteps(since start: Date, to: Date) async throws -> [DayCount] {
        let calendar = Calendar.current
        if Self.usesCuratedHistory {
            return Self.curatedStepsSeries(since: start, to: to, calendar: calendar)
        }
        return Self.walkedSeries(
            since: start,
            from: calendar.startOfDay(for: start),
            to: to,
            calendar: calendar
        )
    }

    /// Each day from `from` to `to`, carrying the steps walked on it since `start`. The deny flag
    /// zeroes the series too (see `cumulativeSteps`).
    private static func walkedSeries(
        since start: Date,
        from: Date,
        to: Date,
        calendar: Calendar
    ) -> [DayCount] {
        let batches: [WalkedSteps] = UserDefaults.standard.bool(forKey: "uitest-deny-permissions")
            ? []
            : walked.withLock { all in all.filter { $0.date >= start } }
        var counts: [DayCount] = []
        var cursor = from
        while cursor < to {
            let steps = batches.lazy
                .filter { calendar.isDate($0.date, inSameDayAs: cursor) }
                .reduce(0) { $0 + $1.count }
            counts.append(DayCount(day: DayKey(cursor, calendar: calendar), count: steps))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return counts
    }

    /// Yields the steps walked since `startDate` once and finishes - unless a seed scheduled
    /// a climb that has not ended yet, in which case the stream stays open and follows it. The
    /// walked steps move with the climb, so `cumulativeSteps`, today's walk and the Progress tab's
    /// reads agree with the bar mid-take.
    public func stepUpdates(since startDate: Date) -> AsyncStream<Int> {
        let current = Self.walkedSteps(since: startDate)
        guard let ramp = Self.stepsRamp.withLock({ $0 }), ContinuousClock.now < ramp.end else {
            return AsyncStream { continuation in
                continuation.yield(current)
                continuation.finish()
            }
        }
        // Twenty updates a second: smooth enough for the count label, light on the reducer.
        let interval = Duration.milliseconds(50)
        return AsyncStream { continuation in
            continuation.yield(current)
            let climb = Task {
                let clock = ContinuousClock()
                if ramp.start > clock.now { try? await clock.sleep(until: ramp.start) }
                // The climb's own count is everything walked; what the stream yields is the part
                // since `startDate`, which leaves out days a seed dated before the tank started.
                var last = ramp.from
                while !Task.isCancelled {
                    let now = clock.now
                    let count = ramp.count(at: now)
                    if count != last {
                        Self.walk(count, along: ramp)
                        continuation.yield(Self.walkedSteps(since: startDate))
                        last = count
                    }
                    if now >= ramp.end { break }
                    try? await clock.sleep(for: interval)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in climb.cancel() }
        }
    }

    /// Whether a marketing capture is running, which reads the curated history below rather
    /// than the mock's honest one-day series.
    ///
    /// The Progress frame was the only reader once. Today's walk on the tank is the second, and
    /// it reads the same weeks: without this a capture that seats a tank tens of thousands of
    /// steps in would put that whole count on *today* against a starter goal - "Today 34,420 /
    /// 5,000" under the listing's lead creature. So the captures that draw a running tank read the history the Progress frame draws, and
    /// today's walk reads as a real day of a real week.
    ///
    /// Raw keys mirror `UITestLaunchArgument` and `UITestLaunchValue`; this target can't
    /// import `SharedUI`, so keep the strings in sync. 01_Walk's capture has no key here: its seed
    /// asks for the history instead (`useCuratedHistory()`).
    static var usesCuratedHistory: Bool {
        usesCuratedHistory(requested: curatedHistoryRequested.withLock { $0 }, defaults: .standard)
    }

    /// The rule behind `usesCuratedHistory`, split out so it can be tested against a defaults suite
    /// of its own rather than the process's, and without asking for the history process-wide.
    static func usesCuratedHistory(requested: Bool, defaults: UserDefaults) -> Bool {
        requested || defaults.bool(forKey: "uitest-screenshot-progress")
    }

    /// Whether today in the curated history is part walked rather than met: 03_Plan's capture
    /// sets `UITestLaunchArgument.screenshotTodayPartWalked`, read here by its raw key, since
    /// `AppDependencies` can't import that enum - keep the key in sync.
    static var curatedTodayPartWalked: Bool {
        UserDefaults.standard.bool(forKey: "uitest-screenshot-today-part-walked")
    }

    #if DEBUG
    /// What the curated history's week before today averages a day: 5,900, which sets today's
    /// goal on a capture that reads it, for a seed that places a walk against that goal.
    public static var curatedWeekAverage: Int {
        CuratedHistory.startLevel + CuratedHistory.planRise
    }
    #endif

    /// The shape of the curated history (`curatedStepsSeries(from:to:calendar:now:)`), by days
    /// before today: `0` is today, `1` yesterday.
    enum CuratedHistory {

        /// Days of history before today. Comfortably past Changes' 90 days against the 90 before
        /// them, and nothing is returned before it: a real history is finite, and the empty
        /// prefix keeps every record inside the last year and a bit however far back the caller
        /// asks.
        static let days = 400

        /// The plan's first day, six weeks before today: where the walking starts to rise, and the
        /// day the 02_Plan seed seats as the plan's start (`curatedPlanStart(calendar:now:)`).
        static let planAgeDays = 42

        /// Steps a day before the plan, on average. The week before its first day averages exactly
        /// this, so the plan's first goal is this plus `DailyWalkGoal.stretchSteps`: 4,800.
        static let startLevel = 4_300

        /// How much more a day the week before today averages than the week before the plan:
        /// 5,900, so today's goal is 6,400 - half the way from 4,800 to 8,000.
        static let planRise = 1_600

        /// Each day's steps against the level, by days before today modulo seven: five days over
        /// the goal and two short of it in any seven in a row. Keyed on days ago rather than on
        /// weekdays, so today is always met and the last week is always five goals met and two
        /// days partway, whatever day a capture runs on. Sums to zero, so any seven days in a row
        /// average the level.
        static let weekShape = [900, 700, 1_100, -2_600, 800, 1_500, -2_400]

        /// A scatter, so the weeks do not repeat: one of these on every day before today, in an
        /// order that changes from block to block of seven days counted back from yesterday
        /// (`scatter(daysAgo:)`). Sums to zero over each block, and the plan's first week and the
        /// week before today are two of those blocks, so the scatter never moves either goal off
        /// its round number.
        static let scatterSteps = [-163, -112, -57, 0, 57, 112, 163]

        /// Days out, all before the plan's first goal was set, so none of them moves the plan:
        /// Personal bests' best day, and a few more over the year for the calendar to find.
        static let outings: [Int: Int] = [58: 8_600, 121: 6_300, 187: 7_200, 263: 5_900, 340: 6_800]

        /// Steps walked `daysAgo` days before today: none before the history begins or after
        /// today.
        static func steps(daysAgo: Int, todayPartWalked: Bool = false) -> Int {
            guard (0...days).contains(daysAgo) else { return 0 }
            if daysAgo == 0, todayPartWalked { return todayPartWalkedSteps }
            let extra = weekShape[daysAgo % 7] + scatter(daysAgo: daysAgo) + (outings[daysAgo] ?? 0)
            return Int((level(daysAgo: daysAgo) + Double(extra)).rounded())
        }

        /// Today's steps when the capture asks for today part walked: three quarters of today's
        /// 6,400-step goal, so its ring is caught mid-walk.
        static let todayPartWalkedSteps = 4_800

        /// The level walked `daysAgo` days before today: flat before the plan, then rising a little
        /// every day from its first, so the week before today - whose middle is four days ago -
        /// averages exactly `startLevel + planRise`.
        static func level(daysAgo: Int) -> Double {
            guard daysAgo < planAgeDays else { return Double(startLevel) }
            let risen = Double(planRise) * Double(planAgeDays - daysAgo) / Double(planAgeDays - 4)
            return Double(startLevel) + risen
        }

        /// The day's share of `scatterSteps`. Days 1 to 7 before today are one block, 8 to 14 the
        /// next, and so on; within a block each day takes a different entry, so every block sums
        /// to zero. Today is in no block and takes none.
        static func scatter(daysAgo: Int) -> Int {
            guard daysAgo > 0 else { return 0 }
            let block = (daysAgo + 6) / 7
            let position = (daysAgo - 1) % 7
            // 1 to 6, each coprime with 7, so position to entry is a reordering of the block.
            let multiplier = 1 + block % 6
            return scatterSteps[(position * multiplier + block % 7) % 7]
        }
    }

    /// The curated history: one entry a day from `from` up to `to`, oldest first - the thirteen
    /// months of a reader who walked about 4,300 steps a day until they started their plan six
    /// weeks ago, and have walked a little more every week since.
    ///
    /// **Shaped for the Progress tab, and every number the tab states is its own arithmetic over
    /// these days.** Nothing on the tab is special-cased for a capture: with the plan seated six
    /// weeks back (`curatedPlanStart(calendar:now:)`), Goals met counts 31, the plan's goal rises
    /// from 4,800 to today's 6,400 and sits half the way to 8,000, this week is mostly met,
    /// Changes is up over every period and 1,600 a day since the plan started, and the last 30
    /// days are light activity on the way to moderate. Today is over its goal - or, for 03_Plan's
    /// capture, three quarters of the way to it (`todayPartWalked`) - which the hero
    /// frames' today's walk needs as well. `CuratedHistory` holds the shape, and the Progress
    /// tab's tests pin what it draws.
    ///
    /// There is no run of days over 10,000 any more: the tab keeps no streak for one to fill.
    static func curatedStepsSeries(
        from: Date,
        to: Date,
        calendar: Calendar,
        now: Date = Date(),
        todayPartWalked: Bool = MockHealthKitService.curatedTodayPartWalked
    ) -> [DayCount] {
        let todayStart = calendar.startOfDay(for: now)
        guard let historyStart = calendar.date(byAdding: .day, value: -CuratedHistory.days, to: todayStart)
        else { return [] }

        var out: [DayCount] = []
        var cursor = max(from, historyStart)
        while cursor < to {
            let daysAgo = calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: cursor), to: todayStart
            ).day ?? 0
            out.append(DayCount(
                day: DayKey(cursor, calendar: calendar),
                count: CuratedHistory.steps(daysAgo: daysAgo, todayPartWalked: todayPartWalked)
            ))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return out
    }

    /// The curated history from `start`'s day, its first day cut to the part after `start`: the
    /// history has no time of day, so a day's steps are taken as spread evenly across it, and a tank
    /// started at six in the evening sees a quarter of its first day. A start before the history
    /// begins cuts nothing, since its first day is not in it.
    static func curatedStepsSeries(since start: Date, to: Date, calendar: Calendar, now: Date = Date()) -> [DayCount] {
        let firstDay = calendar.startOfDay(for: start)
        var series = curatedStepsSeries(from: firstDay, to: to, calendar: calendar, now: now)
        guard let first = series.first,
              first.day == DayKey(firstDay, calendar: calendar),
              let nextDay = calendar.date(byAdding: .day, value: 1, to: firstDay),
              nextDay > firstDay
        else { return series }
        let share = min(1, max(0, nextDay.timeIntervalSince(start) / nextDay.timeIntervalSince(firstDay)))
        series[0] = DayCount(day: first.day, count: Int((Double(first.count) * share).rounded()))
        return series
    }

    /// The steps the curated history holds from `start` through today, its first day cut as
    /// `curatedStepsSeries(since:to:calendar:now:)` cuts it: what a tank started at `start` has
    /// walked, if the curated history is its walking.
    ///
    /// The 02_Plan seed makes this its tank's live count, so the tank, the days Your companion
    /// dates its stages from and the history all agree.
    public static func curatedSteps(since start: Date, calendar: Calendar = .current, now: Date = Date()) -> Int {
        let todayStart = calendar.startOfDay(for: now)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: todayStart) else { return 0 }
        return curatedStepsSeries(since: start, to: tomorrow, calendar: calendar, now: now)
            .reduce(0) { $0 + $1.count }
    }

    /// The day the curated history's plan started, six weeks before `now`: the day its walking
    /// starts to rise. The 02_Plan seed seats `planStartedOn` here; a plan seated on any other
    /// day would not start from 4,800.
    public static func curatedPlanStart(calendar: Calendar = .current, now: Date = Date()) -> DayKey {
        let todayStart = calendar.startOfDay(for: now)
        let day = calendar.date(byAdding: .day, value: -CuratedHistory.planAgeDays, to: todayStart) ?? todayStart
        return DayKey(day, calendar: calendar)
    }
}

// MARK: - Sample-stats mock (a populated daily history)

/// A `HealthKitService` that returns deterministic, realistic-looking step
/// data so every card on the Progress tab renders fully populated - they all
/// slice one daily history, Changes' longest periods included - for SwiftUI previews,
/// snapshot fixtures, and dev builds where the plain `MockHealthKitService`
/// shows only a single "today" bar.
///
/// Stateless: every value is a pure function of the calendar date, so the same
/// day always yields the same count (stable previews/snapshots) while the
/// series still looks varied — a weekday baseline (weekends higher) plus a
/// per-day jitter hashed from the date. No mutable state, no HealthKit, no
/// system sheet. Swap it in per-screen via `withDependencies { $0.healthKitService = SampleStatsHealthKitService() }`.
public struct SampleStatsHealthKitService: HealthKitService, Sendable {

    public init() {}

    public func requestAuthorization() async throws -> Bool { true }

    public func cumulativeSteps(since startDate: Date) async throws -> Int {
        Self.cumulativeSampleSteps(since: startDate)
    }

    public func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        let calendar = Calendar.current
        var counts: [DayCount] = []
        var cursor = from
        while cursor < to {
            let key = DayKey(cursor, calendar: calendar)
            counts.append(DayCount(day: key, count: Self.sampleSteps(key)))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return counts
    }

    public func stepUpdates(since startDate: Date) -> AsyncStream<Int> {
        let total = Self.cumulativeSampleSteps(since: startDate)
        return AsyncStream { continuation in
            continuation.yield(total)
            continuation.finish()
        }
    }

    // MARK: Deterministic sample generators

    /// Daily step count for a day — a weekday baseline (weekends higher) plus a
    /// stable per-day jitter. Ranges ~6,500–16,500, never zero, so every bar
    /// is visible.
    static func sampleSteps(_ key: DayKey) -> Int {
        let base = isWeekend(key) ? 12_500 : 8_500
        return base + jitter(key, span: 6_000, floor: -2_000)
    }

    /// Sum of `sampleSteps` from `startDate` (clamped to at most ~1 year back,
    /// to bound the loop) through today — backs `cumulativeSteps` + `stepUpdates`
    /// so the Tank steps bar also reads a plausible total if this mock is used
    /// app-wide.
    static func cumulativeSampleSteps(since startDate: Date) -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let earliest = calendar.date(byAdding: .day, value: -366, to: today) ?? today
        var cursor = max(calendar.startOfDay(for: startDate), earliest)
        var total = 0
        while cursor <= today {
            total += sampleSteps(DayKey(cursor, calendar: calendar))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return total
    }

    /// Stable pseudo-random offset in `[floor, floor + span)` hashed from the
    /// date components — overflow-safe (`&*`), no randomness, identical across
    /// runs.
    private static func jitter(_ key: DayKey, span: Int, floor: Int) -> Int {
        let hash = (key.year &* 73_856_093) ^ (key.month &* 19_349_663) ^ (key.day &* 83_492_791)
        let normalized = ((hash % span) + span) % span
        return normalized + floor
    }

    private static func isWeekend(_ key: DayKey) -> Bool {
        var components = DateComponents()
        components.year = key.year
        components.month = key.month
        components.day = key.day
        guard let date = Calendar.current.date(from: components) else { return false }
        let weekday = Calendar.current.component(.weekday, from: date)
        return weekday == 1 || weekday == 7 // Sunday or Saturday
    }
}

extension DependencyValues {

    public var healthKitService: any HealthKitService & Sendable {
        get { self[HealthKitServiceKey.self] }
        set { self[HealthKitServiceKey.self] = newValue }
    }

    public enum HealthKitServiceKey: DependencyKey {
        // The mock only on the simulator, whose Health store holds nothing a dev build or the
        // UI tests could use. A development build on a device reads the reader's own steps.
        #if DEBUG && targetEnvironment(simulator)
        public static let liveValue: any HealthKitService & Sendable = MockHealthKitService()
        #else
        public static let liveValue: any HealthKitService & Sendable = HealthKitServiceImpl()
        #endif
    }
}
#endif
