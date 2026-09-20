import Foundation
import Models
import Testing

@testable import Progression

/// Covers `WatchTankSnapshot.stageIndex` / `.creature` - the stage every glance
/// surface draws. The phone picks which sprite to send the wrist from this, and
/// the wrist and the widget pick which sprite to draw from it, so it has to land
/// on exactly the stage the tank screen shows: the growth segment the steps have
/// reached, floored by the stage the tank has recorded.
struct WatchTankSnapshotCreatureTests {

    private static let goldfish = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
            GrowthStage(id: "fry", nameKey: "GrowthStage.Fry"),
            GrowthStage(id: "juvenile", nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
            GrowthStage(id: "mature", nameKey: "GrowthStage.Mature"),
        ],
        symbolPlaceholder: "fish"
    )

    /// A first tank's goldfish: a 40,000-step budget over a 4-segment growth bar.
    private static func tank(variantID: String? = nil) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            growthSegmentsPerBar: goldfish.stageCount - 1,
            variantID: variantID
        )
    }

    private static func snapshot(tank: Tank?, steps: Int) -> WatchTankSnapshot {
        WatchTankSnapshot(
            tank: tank,
            currentLifetimeSteps: steps,
            dayNumber: tank == nil ? 0 : 1,
            creaturesRaised: 0,
            daysActive: 0,
            generatedAt: Date(timeIntervalSince1970: 0)
        )
    }

    @Test("no tank: no creature, and stage 0")
    func noTankNoCreature() {
        let snapshot = Self.snapshot(tank: nil, steps: 30_000)

        // Through `species`, because the tuple itself is not Equatable.
        #expect(snapshot.creature?.species == nil)
        #expect(snapshot.stageIndex == 0)
    }

    @Test(
        "the stage follows the steps walked, one stage per growth segment",
        arguments: [
            (0, "hatchling"), (9_999, "hatchling"), (10_000, "fry"),
            (20_000, "juvenile"), (39_999, "sub-adult"), (40_000, "mature"),
            (99_000, "mature"),
        ]
    )
    func stageFollowsTheSteps(steps: Int, stageID: String) {
        let snapshot = Self.snapshot(tank: Self.tank(), steps: steps)

        #expect(snapshot.creature?.stage.id == stageID)
        #expect(snapshot.creature?.species.id == "goldfish")
    }

    /// The wrist derives the stage from the synced step count and nothing else, through the
    /// same `Tank.displayedStageIndex` the phone uses - so a snapshot carrying no steps draws
    /// the creature at stage 0 on both, rather than the two disagreeing.
    @Test("no steps walked: the wrist draws the first stage")
    func noStepsDrawsTheFirstStage() {
        let snapshot = Self.snapshot(tank: Self.tank(), steps: 0)

        #expect(snapshot.stageIndex == 0)
        #expect(snapshot.creature?.stage.id == "hatchling")
    }

    @Test("the colour morph rides along inside the tank")
    func morphRidesAlong() {
        let snapshot = Self.snapshot(tank: Self.tank(variantID: "shubunkin"), steps: 0)

        #expect(snapshot.creature?.variantID == "shubunkin")
    }
}
