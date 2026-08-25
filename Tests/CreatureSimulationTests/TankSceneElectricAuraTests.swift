#if canImport(SpriteKit)
import AppDependencies
import Models
import Testing

@testable import CreatureSimulation

/// Which creature gets a permanent electric crackle.
///
/// The emitter itself, its placement and its per-frame re-pinning are render-side
/// SpriteKit with no reducer or snapshot surface — the whole `SpriteView` is
/// absent from the offscreen snapshot path — so they are verified on device. This
/// covers the one part that is a decision rather than a drawing: *which* species.
@MainActor
struct TankSceneElectricAuraTests {

    private var catalog: [Species] { BundledSpeciesRepository().allSpecies() }

    @Test("the electric eel sparks")
    func theEelSparks() throws {
        let eel = try #require(catalog.first { $0.id == "electric-eel" })
        #expect(TankScene.emitsElectricAura(species: eel))
    }

    /// Asserted against the **shipped catalog** rather than a hand-built
    /// `Species`, because the failure worth catching is the predicate's id
    /// drifting from the one the catalog actually ships — a locally constructed
    /// species would only restate the constant back at itself and pass whatever
    /// the two of them said.
    ///
    /// It is also the guard on a *new* species arriving with a colliding id, and
    /// on someone widening the predicate without meaning to: the aura is
    /// deliberately one creature's, not a family's.
    @Test("no other shipped species does")
    func onlyTheEelSparks() {
        let sparking = catalog.filter { TankScene.emitsElectricAura(species: $0) }
        #expect(sparking.map(\.id) == ["electric-eel"])
    }

    /// The aura answers to the species and nothing else — not the theme, not the
    /// journey, not the growth stage. Amazon is the eel's own theme, so if any
    /// part of the predicate had reached for the biome instead, its seven
    /// neighbours are where that would show.
    @Test("its theme-mates do not, so the aura is the animal's and not the biome's")
    func theBiomeDoesNotSpark() {
        let neighbours = catalog.filter { $0.theme == .amazon && $0.id != "electric-eel" }
        #expect(!neighbours.isEmpty, "precondition: the eel has theme-mates to compare against")
        #expect(neighbours.allSatisfy { !TankScene.emitsElectricAura(species: $0) })
    }
}
#endif
