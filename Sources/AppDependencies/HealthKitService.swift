// `#if os(iOS)`, not `#if canImport(HealthKit)` - the same trap
// `ParticleEmitterFactory` records for SpriteKit, and for the same reason.
// HealthKit *is* available on watchOS, so a capability check compiles this file
// into the watch app, and App Store validation rejects the upload with
// ITMS-90683: the two `NSHealth*UsageDescription` strings are demanded on any
// bundle whose binary *references* the API, whether or not it ever calls it.
//
// The watch never does. The phone is the source of truth and the wrist renders
// a `WatchTankSnapshot` delivered over `WCSession`, so it holds no HealthKit
// entitlement and can never present the permission sheet. It compiled this in
// only because it links `AppDependencies` whole. Nothing in `WatchUI` or
// `WatchComplications` names `healthKitService`, so compiling the file out
// costs the watch nothing and removes the reference the validator trips on.
//
// The alternative - restoring the two usage strings to the watch target - would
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

    /// Requests authorization for the v1.0 read/write set (steps read, water
    /// write). Idempotent — iOS won't re-show the system sheet for already-
    /// decided types, so HealthSync calls this on every app launch (silent
    /// retry, per the v1.0 plan: tanks can't complete without steps).
    func requestAuthorization() async throws -> Bool

    /// Whether requesting authorization would actually present the system sheet. Because
    /// Apple hides read-auth status, this is the only way to tell "never asked" (the sheet
    /// will show) from "already decided" (it won't — `requestAuthorization()` no-ops). The
    /// onboarding Connect screen uses it to route an already-decided-but-not-readable user
    /// to the Health app instead of a silently-failing prompt.
    func requestStatusForAuthorization() async -> HealthAuthorizationRequestStatus

    /// Whether the user has granted *write* access to dietaryWater. (Steps-read
    /// authorization isn't surfaced — Apple hides readable status for read-only
    /// types; `stepsReadAccess()` is the functional steps signal instead.)
    func isWaterWriteAuthorized() async -> Bool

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
    func dailySteps(from: Date, to: Date) async throws -> [DayCount]

    /// Daily-average step count for each calendar month overlapping the
    /// half-open `[from, to)` window, oldest first — one `MonthAverage` per
    /// month. Each month's `value` is its total steps divided by the
    /// days elapsed within the window (full days for past months, days-so-far
    /// for the current partial month), so the latest bar reflects the running
    /// pace instead of being dragged down by days that haven't happened yet.
    /// `from` MUST be the start of a month; the live impl anchors an
    /// `HKStatisticsCollectionQuery` at `.month` granularity there. Returns an
    /// empty array if HealthKit is unavailable. Drives the premium "Monthly
    /// average" stats card — only fetched for subscribed users.
    func monthlyAverageSteps(from: Date, to: Date) async throws -> [MonthAverage]

    /// Writes a water sample to HealthKit. Pixfin tracks water by count,
    /// not volume — but Apple's `dietaryWater` API requires an
    /// `HKQuantitySample` with units, so the live impl writes a fixed
    /// canonical sample (~1 cup) on every log. The onboarding screen
    /// tells the user we'll mirror their water intake to Apple Health,
    /// so this write must actually happen.
    func writeWater(on date: Date) async throws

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
    /// Settings "Steps" status line and the Stats steps cards gate on. Apple doesn't expose
    /// read-authorization status for a read-only type (privacy), so the only positive signal
    /// is a successful read: any steps in a recent window prove access. dietaryWater *write*
    /// permission is deliberately NOT consulted - it's an independent toggle that says nothing
    /// about steps-read (a user can grant water-write while denying steps-read, and vice versa).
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
}

// MARK: - Live implementation

public final class HealthKitServiceImpl: HealthKitService, @unchecked Sendable {

    private let store = HKHealthStore()

    public init() {}

    private var stepsType: HKQuantityType { HKQuantityType(.stepCount) }
    private var waterType: HKQuantityType { HKQuantityType(.dietaryWater) }

    /// Volume written for every water log sample. Pixfin's domain model is
    /// count-based; this constant only exists because HealthKit's
    /// `dietaryWater` requires a quantity. ~250 mL ≈ one cup / standard glass.
    private static let canonicalWaterSampleML: Double = 250

    public func requestAuthorization() async throws -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        // Steps is the only read type. Pixfin reads water from its own local
        // hydration log, never from HealthKit, so requesting dietaryWater read
        // would surface a "Water" toggle under "Allow to read" that the app
        // never uses. Water stays in `toShare` only — we mirror logs *out* to
        // Health, we don't read them back.
        try await store.requestAuthorization(
            toShare: [waterType],
            read: [stepsType]
        )
        // Read perms aren't readable (Apple privacy); trust the write perm
        // as the functional-access signal — if water write is authorized,
        // the user went through the sheet, so steps read is also decided.
        return store.authorizationStatus(for: waterType) == .sharingAuthorized
    }

    public func requestStatusForAuthorization() async -> HealthAuthorizationRequestStatus {
        guard HKHealthStore.isHealthDataAvailable() else { return .unknown }
        let store = self.store
        let waterType = self.waterType
        let stepsType = self.stepsType
        return await withCheckedContinuation { continuation in
            store.getRequestStatusForAuthorization(
                toShare: [waterType],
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

    public func isWaterWriteAuthorized() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        return store.authorizationStatus(for: waterType) == .sharingAuthorized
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

    public func writeWater(on date: Date) async throws {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let quantity = HKQuantity(
            unit: .literUnit(with: .milli),
            doubleValue: Self.canonicalWaterSampleML
        )
        let sample = HKQuantitySample(
            type: waterType,
            quantity: quantity,
            start: date,
            end: date
        )
        try await store.save(sample)
    }

    public func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        guard HKHealthStore.isHealthDataAvailable() else { return [] }
        let calendar = Calendar.current
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let store = self.store
        let stepsType = self.stepsType
        // `anchorDate: from` requires `from` to be `startOfDay`-aligned —
        // see the protocol doc. `intervalComponents: .day` yields one bucket
        // per calendar day, zero-summed where no samples landed. The `guard`
        // in the enumeration below drops the bucket anchored at `to`, so the
        // result is the half-open [from, to) window — one DayCount per day in
        // range, matching HydrationRepository's water counts.
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsCollectionQuery(
                quantityType: stepsType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: from,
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
                collection.enumerateStatistics(from: from, to: to) { statistics, _ in
                    // `enumerateStatistics(from:to:)` is INCLUSIVE of `to`, so the
                    // bucket anchored exactly at `to` (start of tomorrow, a day
                    // boundary) is enumerated too — a spurious extra trailing day.
                    // Skip it to honor the half-open [from, to) window.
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

    public func monthlyAverageSteps(from: Date, to: Date) async throws -> [MonthAverage] {
        guard HKHealthStore.isHealthDataAvailable() else { return [] }
        let calendar = Calendar.current
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let store = self.store
        let stepsType = self.stepsType
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsCollectionQuery(
                quantityType: stepsType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: from,
                intervalComponents: DateComponents(month: 1)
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
                var averages: [MonthAverage] = []
                collection.enumerateStatistics(from: from, to: to) { statistics, _ in
                    // Half-open [from, to): drop the bucket anchored at `to`.
                    // For months this only bites on a month's last day, when
                    // tomorrow is the 1st and lands on a month boundary — same
                    // inclusive-`to` quirk as dailySteps.
                    guard statistics.startDate < to else { return }
                    let total = statistics.sumQuantity()?.doubleValue(for: .count()) ?? 0
                    // Divide by days *elapsed within the window*: full month for
                    // a past month, days-so-far for the current one. Clamping the
                    // bucket end to `to` stops the latest average from being
                    // divided by days that haven't happened yet.
                    let bucketEnd = min(statistics.endDate, to)
                    let days = calendar.dateComponents([.day], from: statistics.startDate, to: bucketEnd).day ?? 0
                    averages.append(MonthAverage(
                        month: DayKey(statistics.startDate, calendar: calendar),
                        value: Int((total / Double(max(1, days))).rounded())
                    ))
                }
                continuation.resume(returning: averages)
            }
            store.execute(query)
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
    private static let waterWriteCount = Mutex<Int>(0)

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

    /// Marketing-video seed — schedules a climb from the stored count to `target`, starting `delay`
    /// from now and lasting `duration`. Every `stepUpdates` stream opened before it ends follows it.
    public static func rampSteps(to target: Int, after delay: Duration, over duration: Duration) {
        let from = steps.withLock { $0 }
        stepsRamp.withLock {
            $0 = StepsRamp(from: from, target: target, start: .now + delay, duration: duration)
        }
    }

    /// Count of `writeWater(on:)` calls — lets tests assert the
    /// water-mirror path without touching HealthKit.
    public static var writtenWaterSamples: Int {
        waterWriteCount.withLock { $0 }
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

    /// `true` unless the UI-test `denyPermissions` flag is set, which flips this to `false` so the
    /// denied-permission UI becomes reachable (Stats' "Connect Apple Health" prompt, the Settings
    /// "Not connected" row). The raw key mirrors `UITestLaunchArgument.denyPermissions` — this
    /// target can't import `SharedUI`, so keep the string in sync.
    public func isWaterWriteAuthorized() async -> Bool {
        !UserDefaults.standard.bool(forKey: "uitest-deny-permissions")
    }

    public func cumulativeSteps(since startDate: Date) async throws -> Int {
        // Respect the UI-test deny flag for steps too, so `stepsReadAccess()`
        // reads `.notReadable` and the denied-steps UI surfaces - mirrors the
        // dietaryWater write side in `isWaterWriteAuthorized()`.
        guard !UserDefaults.standard.bool(forKey: "uitest-deny-permissions") else { return 0 }
        return Self.steps.withLock { $0 }
    }

    public func writeWater(on date: Date) async throws {
        Self.waterWriteCount.withLock { $0 += 1 }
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
        // App Store screenshot / marketing-video mode (raw key mirrors
        // `UITestLaunchArgument.screenshotStats` — this target can't import SharedUI).
        if UserDefaults.standard.bool(forKey: "uitest-screenshot-stats") {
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

    /// Mock semantics: the mock has no real monthly history, so it returns a
    /// fixed, gently-varying daily-average per month (cycled if more than 12
    /// months are requested) — enough for a premium dev build to render a
    /// plausible-looking chart. Walks months from `from` so the result length
    /// matches the requested window, mirroring the live impl's contract.
    public func monthlyAverageSteps(from: Date, to: Date) async throws -> [MonthAverage] {
        let calendar = Calendar.current
        let template = [8_200, 9_100, 7_600, 10_400, 9_800, 8_700, 11_200, 10_600, 9_300, 12_100, 11_500, 10_900]
        var averages: [MonthAverage] = []
        var cursor = from
        var index = 0
        while cursor < to {
            averages.append(MonthAverage(
                month: DayKey(cursor, calendar: calendar),
                value: template[index % template.count]
            ))
            guard let next = calendar.date(byAdding: .month, value: 1, to: cursor) else { break }
            cursor = next
            index += 1
        }
        return averages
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

    /// Deterministic ~13-month daily step history for the stats fixtures.
    ///
    /// The previous version cycled one 7-value template across whatever window it was handed. That
    /// was fine for the weekly chart, but the premium personal-bests card asks for a **ten-year**
    /// window, so every record became a tie between hundreds of identical days — and `max(by:)`
    /// keeps the first match, which put "best day" in 2016 and "best month" in 2019. The
    /// template's ≥10k days also sat at indices 1/3/6, never adjacent, so the longest streak was
    /// mathematically always 1 day. Next to the water card's real 345-day streak it read as broken
    /// software on the App Store stats screenshot.
    ///
    /// So the series is now shaped deliberately:
    /// - the trailing week is pinned to the original template, so the weekly chart and the
    ///   06_Stats capture render exactly as they always have;
    /// - one unmistakable peak gives "best day" and "best week" a unique, recent answer;
    /// - twelve consecutive goal-hitting days give "longest streak" something real to report;
    /// - everything older varies deterministically, crossing the 10k goal often enough to look
    ///   lived-in without ever rivalling the seeded streak;
    /// - nothing at all is returned before the window. A real history is finite, and that empty
    ///   prefix is what keeps every record inside the last year however far back the caller asks.
    static func statsStepsSeries(from: Date, to: Date, calendar: Calendar) -> [DayCount] {
        let todayStart = calendar.startOfDay(for: Date())
        let historyDays = 400                                    // comfortably past the 12-month card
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
}

// MARK: - Sample-stats mock (populated weekly + monthly data)

/// A `HealthKitService` that returns deterministic, realistic-looking step
/// data so the Stats screen's weekly **and** monthly charts render fully
/// populated — for SwiftUI previews, snapshot fixtures, and dev builds where
/// the plain `MockHealthKitService` shows only a single "today" bar.
///
/// Stateless: every value is a pure function of the calendar date, so the same
/// day always yields the same count (stable previews/snapshots) while the
/// series still looks varied — a weekday baseline (weekends higher) plus a
/// per-day jitter hashed from the date. No mutable state, no HealthKit, no
/// system sheet. Swap it in per-screen via `withDependencies { $0.healthKitService = SampleStatsHealthKitService() }`.
public struct SampleStatsHealthKitService: HealthKitService, Sendable {

    public init() {}

    public func requestAuthorization() async throws -> Bool { true }
    public func isWaterWriteAuthorized() async -> Bool { true }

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

    public func monthlyAverageSteps(from: Date, to: Date) async throws -> [MonthAverage] {
        let calendar = Calendar.current
        var averages: [MonthAverage] = []
        var cursor = from
        while cursor < to {
            let key = DayKey(cursor, calendar: calendar)
            averages.append(MonthAverage(month: key, value: Self.sampleMonthlyAverage(key)))
            guard let next = calendar.date(byAdding: .month, value: 1, to: cursor) else { break }
            cursor = next
        }
        return averages
    }

    public func writeWater(on date: Date) async throws {}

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
        return base + jitter(key, span: 6_000, floor: -2_000, includeDay: true)
    }

    /// Daily-average step count for a month — a baseline plus a stable
    /// per-month jitter. Ranges ~8,000–13,000.
    static func sampleMonthlyAverage(_ key: DayKey) -> Int {
        10_000 + jitter(key, span: 5_000, floor: -2_000, includeDay: false)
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
    /// runs. `includeDay` mixes in the day for per-day variation (weekly) and
    /// is dropped for months (whose `DayKey.day` is always 1).
    private static func jitter(_ key: DayKey, span: Int, floor: Int, includeDay: Bool) -> Int {
        var hash = (key.year &* 73_856_093) ^ (key.month &* 19_349_663)
        if includeDay { hash ^= (key.day &* 83_492_791) }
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
