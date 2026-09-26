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

    /// Default for conformances that don't model the request status (most test stubs):
    /// `.shouldRequest`, i.e. the fresh-prompt path. The live impl and the DEBUG mock
    /// override this; the onboarding "blocked → Open Health" route only triggers on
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
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: nil)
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
                continuation.resume(returning: Int(sum))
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
    /// counted whole, in both.
    private func dailyStepCounts(samplesFrom: Date, firstDay: Date, to: Date) async throws -> [DayCount] {
        guard HKHealthStore.isHealthDataAvailable(), firstDay < to else { return [] }
        let calendar = Calendar.current
        let predicate = HKQuery.predicateForSamples(withStart: samplesFrom, end: to)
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
                        count: Int(sum)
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

/// In-memory `HealthKitService` for development and tests. Holds a mutable
/// cumulative step count behind a `Mutex` (no `HKHealthStore`) and never
/// presents a system permission sheet — `requestAuthorization()` simply
/// returns `true`. The steps it generates are still written through
/// `@Shared(.currentLifetimeSteps)`, so in a DEBUG build they persist across
/// relaunch like in any other build. Seed the steps bar in dev via
/// `setSteps(_:)`.
public final class MockHealthKitService: HealthKitService, Sendable {

    // Process-wide mock state (formerly instance state behind a `static let
    // shared`). Static so a fresh `MockHealthKitService()` — the DEBUG liveValue
    // — and the launch-time `setSteps(_:)` seed reach the same store with no
    // singleton.
    private static let steps = Mutex<Int>(0)
    private static let stepsRamp = Mutex<StepsRamp?>(nil)

    /// A climb of the step count on a fixed schedule, armed by a marketing-video seed so the steps
    /// bar fills on camera. Scheduled against the clock rather than started by a stream, so an
    /// observer that is cancelled and re-armed mid-climb picks the count up where it should be.
    private struct StepsRamp: Sendable {
        let from: Int
        let target: Int
        let start: ContinuousClock.Instant
        let duration: Duration

        var end: ContinuousClock.Instant { start + duration }

        /// Eased at both ends, the way a real count settles.
        func count(at now: ContinuousClock.Instant) -> Int {
            let t = min(max((now - start) / duration, 0), 1)
            let eased = t * t * (3 - 2 * t)
            return from + Int((Double(target - from) * eased).rounded())
        }
    }

    public init() {}

    /// Dev/test seed — sets the in-memory cumulative step count. The next
    /// `cumulativeSteps` / `stepUpdates` reflects it.
    public static func setSteps(_ count: Int) {
        steps.withLock { $0 = count }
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

    /// Marketing-video seed — schedules a climb from the stored count to `target`, starting `delay`
    /// from now and lasting `duration`. Every `stepUpdates` stream opened before it ends follows it.
    public static func rampSteps(to target: Int, after delay: Duration, over duration: Duration) {
        let from = steps.withLock { $0 }
        stepsRamp.withLock {
            $0 = StepsRamp(from: from, target: target, start: .now + delay, duration: duration)
        }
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
    /// decided", so onboarding's Connect tap reaches the blocked → Open Health route rather
    /// than a fresh prompt. `.shouldRequest` otherwise (the normal prompt path). Raw key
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
        return Self.steps.withLock { $0 }
    }

    /// Mock semantics: the in-memory store carries a single cumulative
    /// total, not per-day deltas, so the bar series is honest about what
    /// the mock knows — every day in the window is zero except today, which
    /// carries the full cumulative count. The DEBUG ±5,000 step controls
    /// bump that total via `setSteps(_:)`; only today's bar moves. Walks
    /// the calendar day-by-day so the returned array length matches
    /// `(to - from) / 1 day` exactly, mirroring the live impl's contract.
    public func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        let calendar = Calendar.current
        // App Store screenshot / marketing-video mode.
        if Self.usesCuratedHistory {
            return Self.statsStepsSeries(from: from, to: to, calendar: calendar)
        }
        // Deny flag zeroes the series too (see `cumulativeSteps`).
        let total = UserDefaults.standard.bool(forKey: "uitest-deny-permissions")
            ? 0
            : Self.steps.withLock { $0 }
        let todayStart = calendar.startOfDay(for: Date())
        var counts: [DayCount] = []
        var cursor = from
        while cursor < to {
            let isToday = calendar.isDate(cursor, inSameDayAs: todayStart)
            counts.append(DayCount(
                day: DayKey(cursor, calendar: calendar),
                count: isToday ? total : 0
            ))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return counts
    }

    /// The running tank's days, as the mock knows them.
    ///
    /// Its one total already means "since the tank began" - it is what `cumulativeSteps(since:)`
    /// answers whatever the start - and it sits on today, so the first day needs no cutting: the
    /// honest one-day series, from the first day's midnight. The curated history is whole days, so
    /// there the first day is cut to the part of it after `start` (`statsStepsSeries(since:to:
    /// calendar:)`).
    public func dailySteps(since start: Date, to: Date) async throws -> [DayCount] {
        let calendar = Calendar.current
        if Self.usesCuratedHistory {
            return Self.statsStepsSeries(since: start, to: to, calendar: calendar)
        }
        return try await dailySteps(from: calendar.startOfDay(for: start), to: to)
    }

    /// Yields the stored count once and finishes - unless the `steps-completion` video seed scheduled
    /// a climb that has not ended yet, in which case the stream stays open and follows it. The
    /// stored total moves with the climb, so `cumulativeSteps` and the stats reads agree with the
    /// bar mid-take.
    public func stepUpdates(since startDate: Date) -> AsyncStream<Int> {
        let current = Self.steps.withLock { $0 }
        guard let ramp = Self.stepsRamp.withLock({ $0 }), ContinuousClock.now < ramp.end else {
            return AsyncStream { continuation in
                continuation.yield(current)
                continuation.finish()
            }
        }
        return AsyncStream { continuation in
            continuation.yield(current)
            let climb = Task {
                let clock = ContinuousClock()
                if ramp.start > clock.now { try? await clock.sleep(until: ramp.start) }
                var last = current
                // Twenty updates a second: smooth enough for the count label, light on the reducer.
                while !Task.isCancelled {
                    let now = clock.now
                    let count = ramp.count(at: now)
                    if count != last {
                        Self.steps.withLock { $0 = count }
                        continuation.yield(count)
                        last = count
                    }
                    if now >= ramp.end { break }
                    try? await clock.sleep(for: .milliseconds(50))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in climb.cancel() }
        }
    }

    /// Whether a marketing capture is running, which reads the curated history below rather
    /// than the mock's honest one-day series.
    ///
    /// The Stats frame was the only reader once. Today's walk on the tank is the second, and
    /// it reads the same week: without this the hero frames, which seat a tank tens of
    /// thousands of steps in, would put that whole count on *today* against a starter goal -
    /// "Today 48,000 / 5,000" under the listing's lead creature - and the video takes would
    /// do the same on camera. So every capture that draws a running tank gets the week the
    /// Stats frame already draws, and today's walk reads as a real day of a real week.
    ///
    /// Raw keys mirror `UITestLaunchArgument` and `UITestLaunchValue`; this target can't
    /// import `SharedUI`, so keep the strings in sync.
    static var usesCuratedHistory: Bool {
        let defaults = UserDefaults.standard
        return defaults.bool(forKey: "uitest-screenshot-stats")
            || defaults.bool(forKey: "uitest-screenshot-home")
            || defaults.bool(forKey: "uitest-screenshot-flooded-forest")
            || defaults.string(forKey: "uitest-video-shot") != nil
    }

    /// Deterministic ~13-month daily step history for the stats fixtures.
    ///
    /// The previous version cycled one 7-value template across whatever window it was handed. That
    /// was fine for the weekly chart, but the Progress tab reads a **ten-year** window for its
    /// personal bests, so every record became a tie between hundreds of identical days — and `max(by:)`
    /// keeps the first match, which put "best day" in 2016 and "best month" in 2019. The
    /// template's ≥10k days also sat at indices 1/3/6, never adjacent, so the longest streak was
    /// mathematically always 1 day, which read as broken software on the App Store stats
    /// screenshot.
    ///
    /// So the series is now shaped deliberately:
    /// - the trailing week is pinned to the original template, so the week's bars and the
    ///   06_Stats capture render exactly as they always have;
    /// - one unmistakable peak gives "best day" and "best week" a unique, recent answer;
    /// - twelve consecutive goal-hitting days give "longest streak" something real to report;
    /// - everything older varies deterministically, crossing the 10k goal often enough to look
    ///   lived-in without ever rivalling the seeded streak;
    /// - nothing at all is returned before the window. A real history is finite, and that empty
    ///   prefix is what keeps every record inside the last year however far back the caller asks.
    static func statsStepsSeries(from: Date, to: Date, calendar: Calendar) -> [DayCount] {
        let todayStart = calendar.startOfDay(for: Date())
        let historyDays = 400                                    // comfortably past Changes' 90 + 90 days
        let recentWeek = [8_300, 11_200, 6_900, 10_400, 9_600, 7_800, 12_100]   // oldest → newest
        let peakDaysAgo = 45
        let peakSteps = 21_400
        let streakDaysAgo = 30...41                              // twelve in a row, all over goal

        guard let historyStart = calendar.date(byAdding: .day, value: -historyDays, to: todayStart)
        else { return [] }

        var out: [DayCount] = []
        var cursor = max(from, historyStart)
        while cursor < to {
            let daysAgo = calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: cursor), to: todayStart
            ).day ?? 0

            let steps: Int
            if daysAgo < recentWeek.count {
                steps = recentWeek[recentWeek.count - 1 - daysAgo]
            } else if daysAgo == peakDaysAgo {
                steps = peakSteps
            } else if streakDaysAgo.contains(daysAgo) {
                steps = 10_200 + (daysAgo % 7) * 600              // 10,200 … 13,800
            } else {
                steps = 5_400 + (daysAgo * 4_637) % 6_200         // ~5,400 … 11,600
            }

            out.append(DayCount(day: DayKey(cursor, calendar: calendar), count: steps))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return out
    }

    /// The curated history from `start`'s day, its first day cut to the part after `start`: the
    /// history has no time of day, so a day's steps are taken as spread evenly across it, and a tank
    /// started at six in the evening sees a quarter of its first day. A start before the history
    /// begins cuts nothing, since its first day is not in it.
    static func statsStepsSeries(since start: Date, to: Date, calendar: Calendar) -> [DayCount] {
        let firstDay = calendar.startOfDay(for: start)
        var series = statsStepsSeries(from: firstDay, to: to, calendar: calendar)
        guard let first = series.first,
              first.day == DayKey(firstDay, calendar: calendar),
              let nextDay = calendar.date(byAdding: .day, value: 1, to: firstDay),
              nextDay > firstDay
        else { return series }
        let share = min(1, max(0, nextDay.timeIntervalSince(start) / nextDay.timeIntervalSince(firstDay)))
        series[0] = DayCount(day: first.day, count: Int((Double(first.count) * share).rounded()))
        return series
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
        #if DEBUG
        public static let liveValue: any HealthKitService & Sendable = MockHealthKitService()
        #else
        public static let liveValue: any HealthKitService & Sendable = HealthKitServiceImpl()
        #endif
    }
}
#endif
