#if canImport(SpriteKit)
import AppDependencies
import Models
import Testing

@testable import CreatureSimulation

/// Which way the double-tap plume leaves each creature.
///
/// The emitter, its placement and its recoil are render-side SpriteKit with no
/// reducer or snapshot surface — the whole `SpriteView` is absent from the
/// offscreen snapshot path — so they are verified on device. This covers the one
/// part that is a decision rather than a drawing: *which direction*, which is a
/// fact about how each stage sprite is drawn and is exactly the thing that goes
/// silently wrong when a new sprite lands facing a different way.
@MainActor
struct TankSceneFartVentTests {

    private var catalog: [Species] { BundledSpeciesRepository().allSpecies() }

    /// The whole override table, resolved against every shipped sprite in one
    /// pass — which sprites vent off the side-on default, and which way each of
    /// them goes.
    ///
    /// Asserted against the **shipped catalog** rather than hand-built species,
    /// because the failure worth catching is a table key drifting from the ids
    /// the catalog actually ships. A typo'd key is invisible any other way: it
    /// simply never matches, the plume quietly reverts to the default, and a
    /// test built from locally constructed values would only restate the
    /// constants back at themselves and pass.
    ///
    /// Reading it as one map is also what makes the two shapes of exception
    /// legible. The crab's entries point *opposite ways* — grown it is drawn
    /// head-on with the eyes and claws along the bottom edge, so its rear is the
    /// top of the frame, while its hatchling is a plan view facing up-screen, so
    /// its rear is the bottom. The octopus makes the same point from the other
    /// direction: only its paralarva is head-on, and its two grown sprites are
    /// three-quarter with the mantle already where the default points. Neither
    /// species could be expressed one answer at a time.
    ///
    /// Being an equality on the *whole* map rather than a per-entry check, this
    /// is equally the guard against the match widening by accident. `hatchling`,
    /// `juvenile` and `adult` are shared vocabulary (the medaka and the pond
    /// turtle carry all three), so a decision that reached for the bare stage id
    /// would turn a dozen side-on fish sideways, and this is where that shows.
    @Test("exactly these sprites vent off the side-on default, and each its own way")
    func overriddenSpritesVentTheirDrawnDirection() {
        let overridden = Dictionary(uniqueKeysWithValues: catalog.flatMap { species in
            species.growthStages
                .map { ("\(species.id)-\($0.id)", TankScene.fartVent(species: species, stage: $0)) }
                .filter { $0.1 != .rear }
        })
        #expect(overridden == [
            "freshwater-crab-juvenile": .above,
            "freshwater-crab-adult": .above,
            "freshwater-crab-hatchling": .below,
            "octopus-paralarva": .above,
        ])
    }

    /// A fourth crab sprite arriving one day should get the catalog default and
    /// an obvious thing to fix, not silently inherit the head-on reading of the
    /// two stages that happen to sit next to it in the ladder. Unreachable from
    /// the sweep above, which can only walk stages the catalog already ships.
    @Test("an unlisted stage of an overridden species falls back to the default")
    func unlistedStageVentsRear() throws {
        let crab = try #require(catalog.first { $0.id == "freshwater-crab" })
        let unshipped = GrowthStage(id: "megalopa", nameKey: "GrowthStage.Megalopa")
        #expect(!crab.growthStages.contains(unshipped), "precondition: not a shipped stage")
        #expect(TankScene.fartVent(species: crab, stage: unshipped) == .rear)
    }
}
#endif
