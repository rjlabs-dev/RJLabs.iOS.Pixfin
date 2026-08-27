import Foundation
import Testing

@testable import Models

/// Covers `Tank.allowsNewTank(currentTank:)` - the shared mid-tank-abandonment
/// guard. Both the Tank tab's new-tank flow and the species detail's
/// "raise this one next" CTA read this one predicate, so a regression here
/// silently either lets a live tank be destroyed or kills the CTA forever.
struct TankTests {

    private static let species = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling")],
        symbolPlaceholder: "fish"
    )

    private static func tank(completedAt: Date?) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: species,
            companionName: "Goldie",
            completedAt: completedAt
        )
    }

    @Test("no tank at all allows a new one")
    func nilTankAllows() {
        #expect(Tank.allowsNewTank(currentTank: nil))
    }

    @Test("an in-progress tank blocks a new one")
    func activeTankBlocks() {
        let active = Self.tank(completedAt: nil)

        #expect(active.isCompleted == false)
        #expect(Tank.allowsNewTank(currentTank: active) == false)
    }

    @Test("a completed tank awaiting its replacement allows a new one")
    func completedTankAllows() {
        let completed = Self.tank(completedAt: Date(timeIntervalSince1970: 86_400))

        #expect(completed.isCompleted)
        #expect(Tank.allowsNewTank(currentTank: completed))
    }
}
