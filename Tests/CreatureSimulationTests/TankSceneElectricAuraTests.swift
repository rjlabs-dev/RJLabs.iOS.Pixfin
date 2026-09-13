#if canImport(SpriteKit)
import AppDependencies
import Foundation
import Models
import Testing

@testable import CreatureSimulation

/// Which creature gets a permanent electric crackle, and how far it reaches.
///
/// The emitter itself, its placement and its per-frame re-pinning are render-side
/// SpriteKit with no reducer or snapshot surface — the whole `SpriteView` is
/// absent from the offscreen snapshot path — so they are verified on device. This
/// covers the two parts that are decisions rather than drawing: *which* species,
/// and the shape of the field around it, which the tank and onboarding's showcase
/// both size from.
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

    /// The field is the sprite grown by one reach on all four sides, and that reach is
    /// keyed to the sprite's width alone. It was a pair of per-axis multipliers once,
    /// which bought less room on the eel's short axis and clipped the field close above
    /// and below it; the reach itself is left unpinned, since it moves with the
    /// emitter's birth rate.
    @Test("the spark field reaches as far above and below the creature as beside it, keyed to its width")
    func sparkFieldReachIsKeyedToWidth() {
        let eel = CGSize(width: 200, height: 30)
        let field = TankScene.electricAuraField(around: eel)
        let reachBeside = field.dx - eel.width
        let reachAboveAndBelow = field.dy - eel.height
        #expect(reachBeside > 0, "a field inside the silhouette reads as sparks stuck to the artwork")
        #expect(abs(reachBeside - reachAboveAndBelow) < 0.000_1)

        // A taller sprite of the same width reaches no further; a longer one twice as far.
        let taller = TankScene.electricAuraField(around: CGSize(width: 200, height: 90))
        #expect(abs((taller.dy - 90) - reachBeside) < 0.000_1)
        let longer = TankScene.electricAuraField(around: CGSize(width: 400, height: 30))
        #expect(abs((longer.dx - 400) - 2 * reachBeside) < 0.000_1)
    }
}
#endif
