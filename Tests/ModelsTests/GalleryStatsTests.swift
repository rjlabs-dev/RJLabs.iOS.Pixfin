import Foundation
import Testing

@testable import Models

/// Covers `GalleryStats.contributed(...)` - the steps aggregation behind the
/// Gallery header's lifetime "Steps" total. `currentLifetimeSteps` is the active
/// tank's own step count (HealthSync anchors the observer at the tank's
/// `startedAt`), so it's added directly - 0 when no tank is active - and the
/// (now vestigial) `tankStartStepsSnapshot` is ignored.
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
            seed: 1
        )
    }

    private static func tank(snapshot: Int = 0) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: snapshot,
            tankOrdinal: 1,
            companionSpecies: species
        )
    }

    @Test("no active tank → active steps are 0, raw counter does not leak in")
    func noTankIgnoresCounter() {
        let stats = GalleryStats.contributed(
            records: [],
            currentTank: nil,
            currentLifetimeSteps: 2_500_000,   // device-lifetime counter must NOT leak
            daysActive: 0
        )
        #expect(stats.lifetimeSteps == 0)
        #expect(stats.daysActiveCount == 0)
    }

    @Test("active tank → counts currentLifetimeSteps directly, ignoring the snapshot")
    func activeTankUsesCounterDirectly() {
        let stats = GalleryStats.contributed(
            records: [],
            // A stale, huge snapshot must be ignored — this is the bug the
            // snapshot subtraction caused (3516 − huge → clamped 0).
            currentTank: Self.tank(snapshot: 26_643_661),
            currentLifetimeSteps: 3_516,
            daysActive: 1
        )
        #expect(stats.lifetimeSteps == 3_516)
        #expect(stats.daysActiveCount == 1)
    }

    @Test("archived records sum, plus the active tank's steps")
    func archivedPlusActive() {
        let stats = GalleryStats.contributed(
            records: [Self.record(steps: 50_000), Self.record(steps: 75_000)],
            currentTank: Self.tank(),
            currentLifetimeSteps: 300,
            daysActive: 12
        )
        #expect(stats.lifetimeSteps == 125_300)   // 50_000 + 75_000 + 300
        #expect(stats.daysActiveCount == 12)
    }
}
