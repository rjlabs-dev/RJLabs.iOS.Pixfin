import Dependencies
import Foundation
import HealthKit
import Models
import Synchronization

public protocol HealthKitService: Sendable {

    /// Requests authorization for the v1.0 read/write set (steps read, water
    /// write). Idempotent — iOS won't re-show the system sheet for already-
    /// decided types, so HealthSync calls this on every app launch (silent
    /// retry, per the v1.0 plan: tanks can't complete without steps).
    func requestAuthorization() async throws -> Bool

    /// Whether the user has granted *write* access to dietaryWater. Read
    /// authorization for steps is intentionally not surfaced here — Apple
    /// doesn't expose readable status for read-only types (privacy), so we
    /// treat "first successful sample fetch" as the functional read signal.
    func isAuthorized() async -> Bool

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
        try await store.requestAuthorization(
            toShare: [waterType],
            read: [stepsType, waterType]
        )
        // Read perms aren't readable (Apple privacy); trust the write perm
        // as the functional-access signal — if water write is authorized,
        // the user went through the sheet, so steps read is also decided.
        return store.authorizationStatus(for: waterType) == .sharingAuthorized
    }

    public func isAuthorized() async -> Bool {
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
        // see the protocol doc. `intervalComponents: .day` yields one
        // bucket per calendar day. Statistics objects exist for every
        // bucket in the window, zero-summed where no samples landed, so
        // the returned array length matches the requested window exactly.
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
                defer { completionHandler() }
                guard let self, error == nil else { return }
                Task { [weak self] in
                    guard let self else { return }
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

    public static let shared = MockHealthKitService()

    private let steps = Mutex<Int>(0)
    private let waterWriteCount = Mutex<Int>(0)

    public init() {}

    /// Dev/test seed — sets the in-memory cumulative step count. The next
    /// `cumulativeSteps` / `stepUpdates` reflects it.
    public func setSteps(_ count: Int) {
        steps.withLock { $0 = count }
    }

    /// Count of `writeWater(on:)` calls — lets tests assert the
    /// water-mirror path without touching HealthKit.
    public var writtenWaterSamples: Int {
        waterWriteCount.withLock { $0 }
    }

    public func requestAuthorization() async throws -> Bool { true }

    /// `true` unless the UI-test `denyPermissions` flag is set, which flips this to `false` so the
    /// denied-permission UI becomes reachable (Stats' "Connect Apple Health" prompt, the Settings
    /// "Not connected" row). The raw key mirrors `UITestLaunchArgument.denyPermissions` — this
    /// target can't import `SharedUI`, so keep the string in sync.
    public func isAuthorized() async -> Bool {
        !UserDefaults.standard.bool(forKey: "uitest-deny-permissions")
    }

    public func cumulativeSteps(since startDate: Date) async throws -> Int {
        steps.withLock { $0 }
    }

    public func writeWater(on date: Date) async throws {
        waterWriteCount.withLock { $0 += 1 }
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
        let total = steps.withLock { $0 }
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

    public func stepUpdates(since startDate: Date) -> AsyncStream<Int> {
        let current = steps.withLock { $0 }
        return AsyncStream { continuation in
            continuation.yield(current)
            continuation.finish()
        }
    }
}

extension DependencyValues {

    public var healthKitService: any HealthKitService & Sendable {
        get { self[HealthKitServiceKey.self] }
        set { self[HealthKitServiceKey.self] = newValue }
    }

    public enum HealthKitServiceKey: DependencyKey {
        #if DEBUG
        // Dev: fully in-memory, no HealthKit, no system sheet. The Tank
        // screen's DEBUG "+5,000 steps" control drives this mock; the steps it
        // generates persist through `@Shared(.currentLifetimeSteps)` like in
        // any other build. Release builds compile the real HealthKit-backed
        // impl.
        public static let liveValue: any HealthKitService & Sendable = MockHealthKitService.shared
        #else
        public static let liveValue: any HealthKitService & Sendable = HealthKitServiceImpl()
        #endif
    }
}
