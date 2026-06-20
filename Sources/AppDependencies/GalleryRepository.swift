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
        // Reads the real archived-tank list from the `@Shared(.galleryRecords)`
        // slice in every configuration.
        public static let liveValue: any GalleryRepository & Sendable = GalleryRepositoryImpl()
    }
}

/// In-memory `GalleryRepository` seeded with one fixed-date record per v1
/// species — all 14 — so dev runs and snapshot tests have a stable gallery
/// that exercises every creature's mature sprite.
///
/// The seed spans all three themes and both non-fish phyla (octopus + giant
/// squid cephalopods, jellyfish cnidarian) to cover every sprite path. It
/// uses descending `tankOrdinal` 14 → 1 with the ordinal-based stat tiers
/// (ordinal 1 = 50k steps / 15 logs, ordinal 2 = 75k / 23, ordinal 3+ =
/// 100k / 30) and fixed `Date(timeIntervalSince1970:)` constants, so the
/// rendered captions ("[species] · [N] days") and newest-first sort order
/// are deterministic across runs.
public final class MockGalleryRepository: GalleryRepository, Sendable {

    /// Anchor: 2026-05-01 00:00 UTC. All seed records' `completedAt` /
    /// `startedAt` are derived from this anchor by integer-day offsets.
    private static let anchor = Date(timeIntervalSince1970: 1_778_025_600)
    private static let secondsPerDay: TimeInterval = 86_400

    public static let seed: [GalleryRecord] = [
        record(
            id: "11111111-1111-1111-1111-111111111111",
            tankID: "21111111-1111-1111-1111-111111111111",
            ordinal: 14,
            name: "Bubbles",
            speciesID: "jellyfish",
            theme: .deepSea,
            completedDaysAgo: 3,
            daysToComplete: 14,
            totalSteps: 142_300,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_000E
        ),
        record(
            id: "22222222-2222-2222-2222-222222222222",
            tankID: "32222222-2222-2222-2222-222222222222",
            ordinal: 13,
            name: "Octavia",
            speciesID: "octopus",
            theme: .tropicalReef,
            completedDaysAgo: 11,
            daysToComplete: 11,
            totalSteps: 118_500,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_000D
        ),
        record(
            id: "33333333-3333-3333-3333-333333333333",
            tankID: "43333333-3333-3333-3333-333333333333",
            ordinal: 12,
            name: "Lanterna",
            speciesID: "anglerfish",
            theme: .deepSea,
            completedDaysAgo: 19,
            daysToComplete: 9,
            totalSteps: 102_700,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_000C
        ),
        record(
            id: "44444444-4444-4444-4444-444444444444",
            tankID: "54444444-4444-4444-4444-444444444444",
            ordinal: 11,
            name: "Sunny",
            speciesID: "clownfish",
            theme: .tropicalReef,
            completedDaysAgo: 28,
            daysToComplete: 8,
            totalSteps: 95_400,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_000B
        ),
        record(
            id: "77777777-7777-7777-7777-777777777777",
            tankID: "87777777-7777-7777-7777-777777777777",
            ordinal: 10,
            name: "Kraken",
            speciesID: "giant-squid",
            theme: .deepSea,
            completedDaysAgo: 37,
            daysToComplete: 13,
            totalSteps: 138_900,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_000A
        ),
        record(
            id: "88888888-8888-8888-8888-888888888888",
            tankID: "98888888-8888-8888-8888-888888888888",
            ordinal: 9,
            name: "Noodle",
            speciesID: "snowflake-moray",
            theme: .tropicalReef,
            completedDaysAgo: 46,
            daysToComplete: 14,
            totalSteps: 131_400,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_0009
        ),
        record(
            id: "99999999-9999-9999-9999-999999999999",
            tankID: "a9999999-9999-9999-9999-999999999999",
            ordinal: 8,
            name: "Pegasus",
            speciesID: "seahorse",
            theme: .tropicalReef,
            completedDaysAgo: 55,
            daysToComplete: 9,
            totalSteps: 116_800,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_0008
        ),
        record(
            id: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
            tankID: "baaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
            ordinal: 7,
            name: "Fang",
            speciesID: "viperfish",
            theme: .deepSea,
            completedDaysAgo: 64,
            daysToComplete: 10,
            totalSteps: 126_700,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_0007
        ),
        record(
            id: "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb",
            tankID: "cbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb",
            ordinal: 6,
            name: "Pip",
            speciesID: "guppy",
            theme: .freshwater,
            completedDaysAgo: 74,
            daysToComplete: 7,
            totalSteps: 104_900,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_0006
        ),
        record(
            id: "cccccccc-cccc-cccc-cccc-cccccccccccc",
            tankID: "dccccccc-cccc-cccc-cccc-cccccccccccc",
            ordinal: 5,
            name: "Azure",
            speciesID: "blue-tang",
            theme: .tropicalReef,
            completedDaysAgo: 85,
            daysToComplete: 10,
            totalSteps: 112_500,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_0005
        ),
        record(
            id: "dddddddd-dddd-dddd-dddd-dddddddddddd",
            tankID: "eddddddd-dddd-dddd-dddd-dddddddddddd",
            ordinal: 4,
            name: "Pelican",
            speciesID: "gulper-eel",
            theme: .deepSea,
            completedDaysAgo: 97,
            daysToComplete: 12,
            totalSteps: 121_300,
            totalWaterLogs: 30,
            seed: 0x0000_0000_0000_0004
        ),
        record(
            id: "eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee",
            tankID: "feeeeeee-eeee-eeee-eeee-eeeeeeeeeeee",
            ordinal: 3,
            name: "Seraph",
            speciesID: "angelfish",
            theme: .tropicalReef,
            completedDaysAgo: 110,
            daysToComplete: 8,
            totalSteps: 108_300,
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
            completedDaysAgo: 124,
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
            completedDaysAgo: 140,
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
        let species = BundledSpeciesRepository().species(id: speciesID)!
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
            seed: seed,
            dailyEffort: dailyEffort(
                days: daysToComplete,
                totalSteps: totalSteps,
                totalWaterLogs: totalWaterLogs,
                seed: seed
            )
        )
    }

    /// A deterministic per-day breakdown for a seed record so the dev gallery's
    /// per-tank breakdown looks realistic — varied (not flat) bars whose columns
    /// sum to the record's totals. Production records instead get their
    /// `dailyEffort` from the archival HealthKit query at completion.
    private static func dailyEffort(
        days: Int,
        totalSteps: Int,
        totalWaterLogs: Int,
        seed: UInt64
    ) -> [DayEffort] {
        guard days > 0 else { return [] }
        // Per-day weights in 0.5...1.5 from the seed so days differ.
        let weights = (0..<days).map { day -> Double in
            let hash = seed ^ (UInt64(day &+ 1) &* 0x9E37_79B9_7F4A_7C15)
            return 0.5 + Double(hash % 1_000) / 1_000.0
        }
        let weightSum = weights.reduce(0, +)
        var stepsAssigned = 0
        var waterAssigned = 0
        return (0..<days).map { day in
            // The last day absorbs the rounding remainder so the columns sum
            // exactly to `totalSteps` / `totalWaterLogs`.
            if day == days - 1 {
                return DayEffort(
                    steps: max(0, totalSteps - stepsAssigned),
                    waterLogs: max(0, totalWaterLogs - waterAssigned)
                )
            }
            let steps = Int((Double(totalSteps) * weights[day] / weightSum).rounded())
            let water = Int((Double(totalWaterLogs) * weights[day] / weightSum).rounded())
            stepsAssigned += steps
            waterAssigned += water
            return DayEffort(steps: steps, waterLogs: water)
        }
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
