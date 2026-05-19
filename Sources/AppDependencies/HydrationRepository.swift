import Dependencies
import Foundation
import Models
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

// TODO: Finish implementation
public struct HydrationRepositoryImpl: HydrationRepository {
    
    public static let shared = HydrationRepositoryImpl()
    
    public func entries(on date: Date) async throws -> [HydrationEntry] {
        fatalError()
    }
    
    public func add(on date: Date) async throws -> HydrationEntry {
        fatalError()
    }
    
    public func delete(id: UUID) async throws {
        fatalError()
    }

    public func dailyCounts(from: Date, to: Date) async throws -> [DayCount] {
        fatalError()
    }
}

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
        // mock-backed dev dependencies so the water flow runs without storage.
        public static let liveValue: any HydrationRepository & Sendable = MockHydrationRepository.shared
        #else
        // TODO: HydrationRepositoryImpl is still an unimplemented persistence
        // stub (every method fatalErrors). It must be finished before a real
        // release — but gating here guarantees the in-memory mock can never
        // reach production.
        public static let liveValue: any HydrationRepository & Sendable = HydrationRepositoryImpl.shared
        #endif
    }
}
