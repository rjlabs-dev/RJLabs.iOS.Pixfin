import Dependencies
import Foundation
import Models
import Sharing
import Synchronization

public protocol HydrationRepository: Sendable {
    func entries(on date: Date) async throws -> [HydrationEntry]
    func add(on date: Date) async throws -> HydrationEntry
    func delete(id: UUID) async throws

    /// Per-day log counts over the half-open `[from, to)` window. Returns
    /// one `DayCount` per calendar day in the window — including zero-count
    /// days — so callers can render a fixed-length bar series without
    /// gap-filling. `from` MUST be `startOfDay`-aligned (callers compute it
    /// via `Calendar.startOfDay(for:)`); impls walk the calendar one day
    /// at a time so unaligned anchors would emit overlapping/partial days.
    func dailyCounts(from: Date, to: Date) async throws -> [DayCount]
}

// MARK: - Live implementation

/// Lifetime hydration log — the union of every water log across all tanks and
/// the single source of truth for water: the per-tank water bar / creature stage
/// derive from the entries logged at or after each tank's `startedAt` (no
/// per-tank duplicate). Drives the weekly-stats water chart and is mirrored to
/// Apple Health by `HealthSyncFeature`.
///
/// Backed by `@Shared(.hydrationLog)` rather than hand-rolled file IO, which
/// keeps it on the CloudKit-mirroring path: when sync lands, the `hydrationLog`
/// key flips from `.fileStorage` to `.cloudKitMirroredFileStorage` in one line
/// and this repository is untouched. It also inherits swift-sharing's App Group
/// cross-process persistence + change observation for free. The watch keeps its own container and reconciles through
/// `WatchSyncService`, since App Group containers don't cross the watch ⇄ phone
/// device boundary.
///
/// A `struct` (not an actor): `@Shared` is itself thread-safe — reads snapshot
/// the current value and writes go through `$log.withLock` — so no extra
/// isolation is needed to satisfy the `Sendable` protocol.
public struct HydrationRepositoryImpl: HydrationRepository {

    public static let shared = HydrationRepositoryImpl()

    @Shared(.hydrationLog) private var log: [HydrationEntry]

    public init() {}

    public func entries(on date: Date) async throws -> [HydrationEntry] {
        let calendar = Calendar.current
        return log
            .filter { calendar.isDate($0.loggedAt, inSameDayAs: date) }
            .sorted { $0.loggedAt < $1.loggedAt }
    }

    public func add(on date: Date) async throws -> HydrationEntry {
        // `loggedAt` is the caller's clock value (TankFeature passes the
        // `date.now` dependency), so the write stays deterministic in tests.
        let entry = HydrationEntry(loggedAt: date)
        $log.withLock { $0.append(entry) }
        return entry
    }

    public func delete(id: UUID) async throws {
        $log.withLock { $0.removeAll { $0.id == id } }
    }

    /// Counts water logs per calendar day across the half-open `[from, to)`
    /// window, zero-filling empty days — the result length is always
    /// `(to - from) / 1 day`. Buckets the whole log into per-day counts in a
    /// single pass, then fills the window from that, so the cost is
    /// `O(log + days)` rather than re-scanning the log for every day — which
    /// matters for the 12-month monthly-stats window over a large lifetime log.
    public func dailyCounts(from: Date, to: Date) async throws -> [DayCount] {
        let calendar = Calendar.current
        let snapshot = log
        var byDay: [DayKey: Int] = [:]
        for entry in snapshot {
            byDay[DayKey(entry.loggedAt, calendar: calendar), default: 0] += 1
        }
        var counts: [DayCount] = []
        var cursor = from
        while cursor < to {
            let key = DayKey(cursor, calendar: calendar)
            counts.append(DayCount(day: key, count: byDay[key] ?? 0))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return counts
    }
}

// MARK: - Mock (memory-based, no persistence)

public final class MockHydrationRepository: HydrationRepository, Sendable {

    public static let shared = MockHydrationRepository()

    private let storage = Mutex<[HydrationEntry]>([])

    public init() {}

    public func entries(on date: Date) async throws -> [HydrationEntry] {
        let calendar = Calendar.current
        return storage.withLock { entries in
            entries
                .filter { calendar.isDate($0.loggedAt, inSameDayAs: date) }
                .sorted { $0.loggedAt < $1.loggedAt }
        }
    }

    public func add(on date: Date) async throws -> HydrationEntry {
        let entry = HydrationEntry(loggedAt: Date())
        storage.withLock { entries in
            entries.append(entry)
        }
        return entry
    }

    public func delete(id: UUID) async throws {
        storage.withLock { entries in
            entries.removeAll { $0.id == id }
        }
    }

    /// Counts water logs per calendar day across the half-open `[from, to)`
    /// window, zero-filling missing days — the result length is always
    /// `(to - from) / 1 day`. Single-pass per-day bucketing then a windowed
    /// fill, matching the live impl (`O(log + days)`).
    public func dailyCounts(from: Date, to: Date) async throws -> [DayCount] {
        let calendar = Calendar.current
        let snapshot = storage.withLock { $0 }
        var byDay: [DayKey: Int] = [:]
        for entry in snapshot {
            byDay[DayKey(entry.loggedAt, calendar: calendar), default: 0] += 1
        }
        var counts: [DayCount] = []
        var cursor = from
        while cursor < to {
            let key = DayKey(cursor, calendar: calendar)
            counts.append(DayCount(day: key, count: byDay[key] ?? 0))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return counts
    }
}

// MARK: - Sample-stats mock (populated water logs)

/// A `HydrationRepository` that returns deterministic, realistic-looking water
/// logs so the Stats screen's weekly water chart renders populated — the
/// companion to `SampleStatsHealthKitService` for previews, snapshot fixtures,
/// and dev builds. Stateless: each day's count is a pure hash of the date
/// (2–5 logs, never zero so every bar shows), so previews/snapshots stay
/// stable. Pair it with the steps mock where you wire that one, e.g.
/// `withDependencies { $0.hydrationRepository = SampleStatsHydrationRepository() }`.
public struct SampleStatsHydrationRepository: HydrationRepository, Sendable {

    public init() {}

    public func entries(on date: Date) async throws -> [HydrationEntry] {
        let calendar = Calendar.current
        let count = Self.sampleCount(DayKey(date, calendar: calendar))
        let dayStart = calendar.startOfDay(for: date)
        // Spread the day's logs across waking hours (from 08:00, ~2h apart).
        return (0..<count).compactMap { index in
            calendar.date(byAdding: .hour, value: 8 + index * 2, to: dayStart)
                .map { HydrationEntry(loggedAt: $0) }
        }
    }

    public func add(on date: Date) async throws -> HydrationEntry {
        HydrationEntry(loggedAt: date)
    }

    public func delete(id: UUID) async throws {}

    public func dailyCounts(from: Date, to: Date) async throws -> [DayCount] {
        let calendar = Calendar.current
        var counts: [DayCount] = []
        var cursor = from
        while cursor < to {
            let key = DayKey(cursor, calendar: calendar)
            counts.append(DayCount(day: key, count: Self.sampleCount(key)))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return counts
    }

    /// 2–5 logs for a day, deterministic per date — overflow-safe hash, no
    /// randomness, never zero so every bar shows.
    static func sampleCount(_ key: DayKey) -> Int {
        let hash = (key.year &* 73_856_093) ^ (key.month &* 19_349_663) ^ (key.day &* 83_492_791)
        return 2 + ((hash % 4) + 4) % 4 // 2...5
    }
}

extension DependencyValues {

    public var hydrationRepository: any HydrationRepository & Sendable {
        get { self[HydrationRepositoryKey.self] }
        set { self[HydrationRepositoryKey.self] = newValue }
    }

    public enum HydrationRepositoryKey: DependencyKey {
        // Durable `@Shared(.hydrationLog)`-backed store (App Group fileStorage
        // today, CloudKit-mirrored when sync lands) in every configuration.
        public static let liveValue: any HydrationRepository & Sendable = HydrationRepositoryImpl.shared
    }
}
