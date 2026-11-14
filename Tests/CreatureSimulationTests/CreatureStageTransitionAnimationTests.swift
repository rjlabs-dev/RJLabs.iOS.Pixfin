#if canImport(SpriteKit)
import AppDependencies
import CoreGraphics
import Models
import SpriteKit
import Testing

@testable import CreatureSimulation

/// The stage-up the tank and onboarding's showcase share, and the showcase's rule for
/// when a change of creatures is a stage-up rather than a new scene.
///
/// Running the flourish is render-side SpriteKit with no snapshot surface - it is
/// watched on device, on onboarding's first page and on a tank crossing a growth line.
/// What is pinned here is the arithmetic both surfaces time and size themselves by.
@MainActor
struct CreatureStageTransitionAnimationTests {

    // MARK: - Timing and size

    @Test("at the tank's pace the flourish takes exactly the beats the tank's freeze window is sized from")
    func tankPaceMatchesTheBeats() {
        #expect(abs(CreatureStageTransitionAnimation.duration(timeScale: 1) - StageTransition.Beat.total) < 0.000_1)
    }

    @Test("a time scale shortens every beat in proportion")
    func timeScaleShortensTheFlourish() {
        let half = CreatureStageTransitionAnimation.duration(timeScale: 0.5)
        #expect(abs(half - StageTransition.Beat.total / 2) < 0.000_1)
    }

    @Test("the ring starts just clear of the creature's longest edge")
    func ringStartsClearOfTheCreature() {
        let wide = CreatureStageTransitionAnimation.ringRadius(for: CGSize(width: 300, height: 120))
        let tall = CreatureStageTransitionAnimation.ringRadius(for: CGSize(width: 90, height: 260))
        #expect(wide > 150.0, "the ring would cut through a wide creature")
        #expect(tall > 130.0, "the ring would cut through a tall creature")
        #expect(abs(wide - 300 * 0.55) < 0.000_1)
    }

    // MARK: - How far the ring blooms

    /// A scene the size of the screen, as the tank's is, leaves the ring its full bloom.
    @Test("with room to spare the ring blooms as far as the tank's does")
    func roomToSpareBloomsFully() {
        let scale = CreatureStageTransitionAnimation.ringEndScale(
            radius: 100,
            center: .zero,
            bounds: CGRect(x: -1000, y: -1000, width: 2000, height: 2000)
        )
        #expect(abs(scale - CreatureStageTransitionAnimation.tankRingEndScale) < 0.000_1)
    }

    /// A showcase's scene ends a little past its picture, and the nearest edge decides:
    /// the ring blooms until its glow meets it, and no further.
    @Test("in a tighter scene the ring blooms until its glow meets the nearest edge")
    func nearestEdgeLimitsTheBloom() {
        let bounds = CGRect(x: -300, y: -200, width: 600, height: 400)
        let center = CGPoint(x: 0, y: 40)
        let radius: CGFloat = 100
        let scale = CreatureStageTransitionAnimation.ringEndScale(radius: radius, center: center, bounds: bounds)
        // The top edge is nearest: 160 pt above the centre in a y-up scene, and the glow
        // swells with the ring.
        let expected = 160 / (radius + CreatureStageTransitionAnimation.ringOverhang(radius: radius))
        #expect(abs(scale - expected) < 0.000_1)
        #expect(scale < CreatureStageTransitionAnimation.tankRingEndScale)
    }

    /// The halo is the same at every size: its stroke and glow are shares of its radius, so
    /// a tank creature's is the paywall rider's drawn larger, and it only swells a little.
    @Test("the ring's stroke, glow and bubbles grow with it, and it swells only a little")
    func haloScalesWithTheRing() {
        typealias Ring = CreatureStageTransitionAnimation
        let rider: CGFloat = 35
        let tank: CGFloat = 70
        #expect(abs(Ring.ringLineWidth(radius: tank) / Ring.ringLineWidth(radius: rider) - 2) < 0.000_1)
        #expect(abs(Ring.ringGlowWidth(radius: tank) / Ring.ringGlowWidth(radius: rider) - 2) < 0.000_1)
        #expect(Ring.ringGlowWidth(radius: 1_000) <= 40, "the glow is held to what a shape node draws cheaply")
        #expect(Ring.tankRingEndScale < 2, "a halo, not a wide pale circle")
        #expect(Ring.tankRingEndScale > 1)

        let riderBurst = Ring.bubbleBurst(ringRadius: rider)
        let tankBurst = Ring.bubbleBurst(ringRadius: tank)
        #expect(abs(riderBurst.particlePositionRange.dx - 70) < 0.000_1, "the rider's burst is the one it was tuned at")
        #expect(abs(tankBurst.particlePositionRange.dx - 2 * riderBurst.particlePositionRange.dx) < 0.000_1)
        #expect(riderBurst.numParticlesToEmit == 28)
        #expect(tankBurst.numParticlesToEmit > riderBurst.numParticlesToEmit)
        #expect(tankBurst.particleScale > riderBurst.particleScale)
    }

    /// Shrinking a ring that is already clipped would read as the flourish collapsing.
    @Test("a ring with no room to bloom keeps its starting size rather than shrinking")
    func noRoomNeverShrinks() {
        let scale = CreatureStageTransitionAnimation.ringEndScale(
            radius: 200,
            center: .zero,
            bounds: CGRect(x: -100, y: -100, width: 200, height: 200)
        )
        #expect(abs(scale - 1) < 0.000_1)
        #expect(abs(CreatureStageTransitionAnimation.ringEndScale(radius: 0, center: .zero, bounds: .zero) - 1) < 0.000_1)
    }

    // MARK: - Stage-up or rebuild

    private let catalog = BundledSpeciesRepository()

    private func creature(_ speciesID: String, stage index: Int, frame: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) throws -> CreatureShowcaseView.Creature {
        let species = try #require(catalog.species(id: speciesID))
        return CreatureShowcaseView.Creature(species: species, stage: species.growthStage(at: index), frame: frame)
    }

    @Test("the same creatures with a later stage are a stage-up on that creature")
    func stageMovedIsAStageUp() throws {
        let before = [try creature("betta", stage: 0), try creature("octopus", stage: 2)]
        let after = [try creature("betta", stage: 2), try creature("octopus", stage: 2)]
        let changes = try #require(CreatureShowcaseScene.stageChanges(from: before, to: after))
        #expect(changes.count == 1)
        #expect(changes.first?.index == 0)
        #expect(changes.first?.stage == after[0].stage)
        #expect(changes.first?.step == .forward)
    }

    /// Onboarding's meet page draws its companion at the stage its bar has reached, and the
    /// reader can drag the bar back: an earlier stage swaps at once rather than playing a
    /// stage-up, since growing down is not an event.
    @Test("an earlier stage of the same creature is a swap back, not a stage-up")
    func stageMovedBackIsASwap() throws {
        let before = [try creature("jellyfish", stage: 4)]
        let after = [try creature("jellyfish", stage: 1)]
        let changes = try #require(CreatureShowcaseScene.stageChanges(from: before, to: after))
        #expect(changes.count == 1)
        #expect(changes.first?.stage == after[0].stage)
        #expect(changes.first?.step == .back)
    }

    /// The paywall showcase cuts from one scene to the next out of sight, and the creature has to
    /// open the next scene at its stage rather than play the stages between as stage-ups: a later
    /// stage handed with `growsInPlace: false` swaps in at once, as an earlier one always does.
    @Test("a later stage plays the stage-up only where the creature grows in place")
    func laterStageSwapsWhereItDoesNotGrowInPlace() {
        #expect(CreatureShowcaseScene.playsStageUp(.forward, growsInPlace: true))
        #expect(!CreatureShowcaseScene.playsStageUp(.forward, growsInPlace: false))
        #expect(!CreatureShowcaseScene.playsStageUp(.back, growsInPlace: true))
        #expect(!CreatureShowcaseScene.playsStageUp(.back, growsInPlace: false))
    }

    /// Forward was the only way a stage moved before the scene could go back, so a stage the
    /// ladder does not hold keeps reading as one.
    @Test("a stage the creature's ladder does not hold reads as a stage-up")
    func unknownStageReadsForward() throws {
        let betta = try creature("betta", stage: 3)
        let stray = CreatureShowcaseView.Creature(
            species: betta.species,
            stage: GrowthStage(id: "not-a-stage", nameKey: "GrowthStage.NotAStage"),
            frame: betta.frame
        )
        let changes = try #require(CreatureShowcaseScene.stageChanges(from: [betta], to: [stray]))
        #expect(changes.first?.step == .forward)
    }

    @Test("identical creatures change nothing")
    func nothingMovedIsNothing() throws {
        let creatures = [try creature("betta", stage: 1)]
        #expect(CreatureShowcaseScene.stageChanges(from: creatures, to: creatures)?.isEmpty == true)
    }

    /// Anything but a stage rebuilds the scene: there is no old sprite of that creature
    /// on screen to fade from.
    @Test("another species, another frame, or another count is a new scene, not a stage-up")
    func anythingElseRebuilds() throws {
        let betta = try creature("betta", stage: 0)
        let goldfish = try creature("goldfish", stage: 0)
        let moved = try creature("betta", stage: 0, frame: CGRect(x: 0.1, y: 0, width: 0.8, height: 1))
        #expect(rebuilds(from: [betta], to: [goldfish]))
        #expect(rebuilds(from: [betta], to: [moved]))
        #expect(rebuilds(from: [betta], to: [betta, betta]))
        #expect(rebuilds(from: [], to: [betta]))
    }

    /// Outside `#expect`, which cannot compare an optional of tuples against `nil`.
    private func rebuilds(
        from old: [CreatureShowcaseView.Creature],
        to new: [CreatureShowcaseView.Creature]
    ) -> Bool {
        CreatureShowcaseScene.stageChanges(from: old, to: new) == nil
    }
}
#endif
