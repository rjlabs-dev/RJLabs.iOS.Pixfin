import Foundation
import Testing

@testable import Models

/// Covers `GalleryStats.contributed(...)` — the pure aggregation behind the
/// Gallery header's lifetime Steps / Water-logs pills. It sums each archived
/// tank's recorded totals plus the active tank's in-progress amount; the
/// active step contribution is the home-bar delta
/// (`currentLifetimeSteps - tankStartStepsSnapshot`), clamped at 0 so the raw
/// device counter never leaks in.
struct GalleryStatsTests {

    private static let species = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling")],
        symbolPlaceholder: "fish"
    )

    private static func record(steps: Int, waterLogs: Int) -> GalleryRecord {
        GalleryRecord(
            tankID: UUID(),
            tankOrdinal: 1,
            creatureName: "Goldie",
            species: species,
            theme: .freshwater,
            startedAt: Date(timeIntervalSince1970: 0),
            completedAt: Date(timeIntervalSince1970: 86_400),
            daysToComplete: 1,
            totalSteps: steps,
            totalWaterLogs: waterLogs,
            seed: 1
        )
    }

    private static func tank(snapshot: Int, waterLogCount: Int) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: snapshot,
            tankOrdinal: 1,
            companionSpecies: species,
            waterLogs: (0..<waterLogCount).map { index in
                HydrationEntry(
                    id: UUID(uuidString: "00000000-0000-0000-0000-\(String(format: "%012X", index))")!,
                    loggedAt: Date(timeIntervalSince1970: TimeInterval(index))
                )
            }
        )
    }

    @Test("no tanks at all → zero across the board (raw counter must not leak)")
    func emptyEverything() {
        let stats = GalleryStats.contributed(
            records: [],
            currentTank: nil,
            currentLifetimeSteps: 16_431,
            daysActive: 0
        )
        #expect(stats.lifetimeSteps == 0)
        #expect(stats.lifetimeWaterLogs == 0)
        #expect(stats.daysActiveCount == 0)
    }

    @Test("active tank only → counts the in-progress delta, not the raw counter")
    func activeTankDelta() {
        let stats = GalleryStats.contributed(
            records: [],
            currentTank: Self.tank(snapshot: 16_401, waterLogCount: 2),
            currentLifetimeSteps: 16_431,
            daysActive: 1
        )
        #expect(stats.lifetimeSteps == 30)        // 16_431 − 16_401
        #expect(stats.lifetimeWaterLogs == 2)
        #expect(stats.daysActiveCount == 1)
    }

    @Test("active step delta clamps at 0 when the snapshot exceeds the counter")
    func activeStepDeltaClampedAtZero() {
        let stats = GalleryStats.contributed(
            records: [],
            currentTank: Self.tank(snapshot: 16_401, waterLogCount: 0),
            currentLifetimeSteps: 500,            // e.g. after a midnight HealthKit reset
            daysActive: 1
        )
        #expect(stats.lifetimeSteps == 0)
    }

    @Test("archived records sum, plus the active tank's contribution")
    func archivedPlusActive() {
        let stats = GalleryStats.contributed(
            records: [
                Self.record(steps: 50_000, waterLogs: 15),
                Self.record(steps: 75_000, waterLogs: 23),
            ],
            currentTank: Self.tank(snapshot: 1_000, waterLogCount: 5),
            currentLifetimeSteps: 1_300,
            daysActive: 12
        )
        #expect(stats.lifetimeSteps == 125_300)   // 50_000 + 75_000 + 300
        #expect(stats.lifetimeWaterLogs == 43)    // 15 + 23 + 5
        #expect(stats.daysActiveCount == 12)
    }
}
