import Dependencies
import Foundation
import Models
import Sharing
import Synchronization

public protocol GalleryRepository: Sendable {
    /// Returns the user's lifetime gallery, sorted newest-matured first.
    func records() async -> [GalleryRecord]
}

/// Live `GalleryRepository` backed by the `@Shared(.galleryRecords)` slice.
///
/// This implementation is read-only on purpose: the gallery itself is a
/// pure view of the archived-tank list. Tank's archive flow (when it ships)
/// is the only writer — it'll mutate the same `@Shared` slice via
/// `state.$galleryRecords.withLock { $0.append(...) }` from inside its own
/// reducer, never through this repository. Keeping the protocol read-only
/// also fits the no-destructive-actions rule: there's no `delete(id:)` — a
/// matured creature stays in the gallery permanently.
public struct GalleryRepositoryImpl: GalleryRepository, Sendable {

    @Shared(.galleryRecords) private var galleryRecords: [GalleryRecord]

    public init() {}

    public func records() async -> [GalleryRecord] {
        galleryRecords.sorted { $0.completedAt > $1.completedAt }
    }
}

extension DependencyValues {

    public var galleryRepository: any GalleryRepository & Sendable {
        get { self[GalleryRepositoryKey.self] }
        set { self[GalleryRepositoryKey.self] = newValue }
    }

    public enum GalleryRepositoryKey: DependencyKey {
        #if DEBUG
        // Dev: a fixed six-record seed so the gallery has a stable, varied
        // set to render against. Release reads the real archived-tank list
        // from the `@Shared(.galleryRecords)` slice.
        public static let liveValue: any GalleryRepository & Sendable = MockGalleryRepository()
        #else
        public static let liveValue: any GalleryRepository & Sendable = GalleryRepositoryImpl()
        #endif
    }
}

/// In-memory `GalleryRepository` seeded with six fixed-date records so dev
/// runs and snapshot tests have a stable, varied gallery to render against.
///
/// The seed covers all three themes (2 records each), mixes fish + non-fish
/// species (octopus, jellyfish) to exercise the non-fish sprite paths, and
/// uses fixed `Date(timeIntervalSince1970:)` constants so the rendered
/// captions ("[species] · [N] days") are deterministic across runs.
public final class MockGalleryRepository: GalleryRepository, Sendable {

    public static let shared = MockGalleryRepository()

    /// Anchor: 2026-05-01 00:00 UTC. All seed records' `completedAt` /
    /// `startedAt` are derived from this anchor by integer-day offsets.
    private static let anchor = Date(timeIntervalSince1970: 1_778_025_600)
    private static let secondsPerDay: TimeInterval = 86_400

    public static let seed: [GalleryRecord] = [
        record(
            id: "11111111-1111-1111-1111-111111111111",
            tankID: "21111111-1111-1111-1111-111111111111",
            ordinal: 6,
            name: "Bubbles",
            speciesID: "jellyfish",
            theme: .deepSea,
            completedDaysAgo: 5,
            daysToComplete: 14,
            totalSteps: 142_300,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_0006
        ),
        record(
            id: "22222222-2222-2222-2222-222222222222",
            tankID: "32222222-2222-2222-2222-222222222222",
            ordinal: 5,
            name: "Octavia",
            speciesID: "octopus",
            theme: .tropicalReef,
            completedDaysAgo: 18,
            daysToComplete: 11,
            totalSteps: 118_500,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_0005
        ),
        record(
            id: "33333333-3333-3333-3333-333333333333",
            tankID: "43333333-3333-3333-3333-333333333333",
            ordinal: 4,
            name: "Lanterna",
            speciesID: "anglerfish",
            theme: .deepSea,
            completedDaysAgo: 32,
            daysToComplete: 9,
            totalSteps: 102_700,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_0004
        ),
        record(
            id: "44444444-4444-4444-4444-444444444444",
            tankID: "54444444-4444-4444-4444-444444444444",
            ordinal: 3,
            name: "Coral",
            speciesID: "clownfish",
            theme: .tropicalReef,
            completedDaysAgo: 50,
            daysToComplete: 8,
            totalSteps: 95_400,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_0003
        ),
        record(
            id: "55555555-5555-5555-5555-555555555555",
            tankID: "65555555-5555-5555-5555-555555555555",
            ordinal: 2,
            name: "Sunny",
            speciesID: "betta",
            theme: .freshwater,
            completedDaysAgo: 75,
            daysToComplete: 6,
            totalSteps: 80_200,
            totalWaterLogs: 23,
            seed: 0x0000_0000_0000_0002
        ),
        record(
            id: "66666666-6666-6666-6666-666666666666",
            tankID: "76666666-6666-6666-6666-666666666666",
            ordinal: 1,
            name: "Goldie",
            speciesID: "goldfish",
            theme: .freshwater,
            completedDaysAgo: 110,
            daysToComplete: 5,
            totalSteps: 50_100,
            totalWaterLogs: 15,
            seed: 0x0000_0000_0000_0001
        ),
    ]

    private static func record(
        id: String,
        tankID: String,
        ordinal: Int,
        name: String,
        speciesID: String,
        theme: SpeciesTheme,
        completedDaysAgo: Int,
        daysToComplete: Int,
        totalSteps: Int,
        totalWaterLogs: Int,
        seed: UInt64
    ) -> GalleryRecord {
        let completedAt = anchor.addingTimeInterval(-Double(completedDaysAgo) * secondsPerDay)
        let startedAt = completedAt.addingTimeInterval(-Double(daysToComplete) * secondsPerDay)
        // Force-unwrap is safe: the seed reaches into `BundledSpeciesRepository`'s
        // canonical catalog by id, and these ids are pinned in the catalog.
        let species = BundledSpeciesRepository.shared.species(id: speciesID)!
        return GalleryRecord(
            id: UUID(uuidString: id)!,
            tankID: UUID(uuidString: tankID)!,
            tankOrdinal: ordinal,
            creatureName: name,
            species: species,
            theme: theme,
            startedAt: startedAt,
            completedAt: completedAt,
            daysToComplete: daysToComplete,
            totalSteps: totalSteps,
            totalWaterLogs: totalWaterLogs,
            seed: seed
        )
    }

    private let storage: Mutex<[GalleryRecord]>

    public init(initial: [GalleryRecord] = MockGalleryRepository.seed) {
        self.storage = Mutex<[GalleryRecord]>(initial)
    }

    public func records() async -> [GalleryRecord] {
        storage.withLock { records in
            records.sorted { $0.completedAt > $1.completedAt }
        }
    }
}
