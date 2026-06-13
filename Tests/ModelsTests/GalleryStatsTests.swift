import Foundation
import Testing

@testable import Models

/// Covers `GalleryStats.contributed(...)` — the steps aggregation behind the
/// Gallery header's lifetime "Steps" pill. It sums each archived tank's
/// recorded `totalSteps` plus the active tank's in-progress delta
/// (`currentLifetimeSteps - tankStartStepsSnapshot`), clamped at 0. Water logs
/// are passed in (the hydration-log count) and flow straight through.
struct GalleryStatsTests {

    private static let species = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling")],
        symbolPlaceholder: "fish"
    )

    private static func record(steps: Int) -> GalleryRecord {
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
            totalWaterLogs: 0,
            seed: 1
        )
    }

    private static func tank(snapshot: Int) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: snapshot,
            tankOrdinal: 1,
            companionSpecies: species
        )
    }

    @Test("no tanks at all → zero across the board (raw counter must not leak)")
    func emptyEverything() {
        let stats = GalleryStats.contributed(
            records: [],
            currentTank: nil,
            currentLifetimeSteps: 2_500_000,   // device-lifetime counter must NOT leak in
            lifetimeWaterLogs: 0,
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
            currentTank: Self.tank(snapshot: 2_499_970),
            currentLifetimeSteps: 2_500_000,
            lifetimeWaterLogs: 2,
            daysActive: 1
        )
        #expect(stats.lifetimeSteps == 30)        // 2_500_000 − 2_499_970
        #expect(stats.lifetimeWaterLogs == 2)
        #expect(stats.daysActiveCount == 1)
    }

    @Test("active step delta clamps at 0 when the snapshot exceeds the counter")
    func activeStepDeltaClampedAtZero() {
        let stats = GalleryStats.contributed(
            records: [],
            currentTank: Self.tank(snapshot: 2_499_970),
            currentLifetimeSteps: 1_000,         // e.g. a stale snapshot from a pre-fix tank
            lifetimeWaterLogs: 0,
            daysActive: 1
        )
        #expect(stats.lifetimeSteps == 0)
    }

    @Test("archived records sum, plus the active tank's contribution; water passes through")
    func archivedPlusActive() {
        let stats = GalleryStats.contributed(
            records: [Self.record(steps: 50_000), Self.record(steps: 75_000)],
            currentTank: Self.tank(snapshot: 1_000),
            currentLifetimeSteps: 1_300,
            lifetimeWaterLogs: 43,
            daysActive: 12
        )
        #expect(stats.lifetimeSteps == 125_300)   // 50_000 + 75_000 + 300
        #expect(stats.lifetimeWaterLogs == 43)    // straight passthrough
        #expect(stats.daysActiveCount == 12)
    }
}
