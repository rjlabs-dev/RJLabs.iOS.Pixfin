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

/// Lifetime hydration log — the union of every water log across all tanks (the
/// per-tank slice lives on `Tank.waterLogs`, maintained by `ProgressionFeature`).
/// Drives the weekly-stats water chart and is mirrored to Apple Health by
/// `HealthSyncFeature`.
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

    /// Walks the calendar from `from` (exclusive of `to`) one day at a time
    /// and counts entries in each bucket, zero-filling empty days — the
    /// result length is always `(to - from) / 1 day`.
    public func dailyCounts(from: Date, to: Date) async throws -> [DayCount] {
        let calendar = Calendar.current
        let snapshot = log
        var counts: [DayCount] = []
        var cursor = from
        while cursor < to {
            let bucketCount = snapshot.reduce(into: 0) { acc, entry in
                if calendar.isDate(entry.loggedAt, inSameDayAs: cursor) {
                    acc += 1
                }
            }
            counts.append(DayCount(
                day: DayKey(cursor, calendar: calendar),
                count: bucketCount
            ))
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

    /// Walks the calendar from `from` (exclusive of `to`) one day at a time
    /// and counts entries that land in each bucket. Zero-fills missing days
    /// — the result length is `(to - from) / 1 day` regardless of how many
    /// entries the in-memory store holds.
    public func dailyCounts(from: Date, to: Date) async throws -> [DayCount] {
        let calendar = Calendar.current
        let snapshot = storage.withLock { $0 }
        var counts: [DayCount] = []
        var cursor = from
        while cursor < to {
            let bucketCount = snapshot.reduce(into: 0) { acc, entry in
                if calendar.isDate(entry.loggedAt, inSameDayAs: cursor) {
                    acc += 1
                }
            }
            counts.append(DayCount(
                day: DayKey(cursor, calendar: calendar),
                count: bucketCount
            ))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return counts
    }
}

extension DependencyValues {

    public var hydrationRepository: any HydrationRepository & Sendable {
        get { self[HydrationRepositoryKey.self] }
        set { self[HydrationRepositoryKey.self] = newValue }
    }

    public enum HydrationRepositoryKey: DependencyKey {
        #if DEBUG
        // Dev: fully in-memory water log, no persistence — mirrors the other
        // mock-backed dev dependencies so the water flow runs without storage,
        // and dev runs start clean each launch (matching the `.inMemory`
        // SharedKeys).
        public static let liveValue: any HydrationRepository & Sendable = MockHydrationRepository.shared
        #else
        // Release: durable `@Shared(.hydrationLog)`-backed store (App Group
        // fileStorage today, CloudKit-mirrored when sync lands).
        public static let liveValue: any HydrationRepository & Sendable = HydrationRepositoryImpl.shared
        #endif
    }
}
