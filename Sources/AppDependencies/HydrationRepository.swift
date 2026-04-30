import Dependencies
import Foundation
import Models
import Synchronization

public protocol HydrationRepository: Sendable {
    func entries(on date: Date) async throws -> [HydrationEntry]
    func add(on date: Date) async throws -> HydrationEntry
    func delete(id: UUID) async throws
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
}

extension DependencyValues {

    public var hydrationRepository: any HydrationRepository & Sendable {
        get { self[HydrationRepositoryKey.self] }
        set { self[HydrationRepositoryKey.self] = newValue }
    }

    public enum HydrationRepositoryKey: DependencyKey {
        public static let liveValue: any HydrationRepository & Sendable = MockHydrationRepository.shared
    }
}
