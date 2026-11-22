#if canImport(SpriteKit)
import Foundation
import Testing

@testable import CreatureSimulation

/// Pure-function coverage for the tank-size creature scale. Applying the scale
/// to the SKSpriteNode and re-running it on resize is render-side SpriteKit
/// with no reducer/snapshot surface — verified manually on device (a compact
/// iPhone tank vs. the filled iPad tank).
@MainActor
struct TankSceneScaleTests {

    @Test("compact iPhone-sized tanks keep the creature at its base size (scale 1)")
    func compactTankIsUnscaled() {
        // Short side (280 / 320 / 200) is at or below the reference extent.
        #expect(TankScene.creatureSceneScale(for: CGSize(width: 350, height: 280)) == 1)
        #expect(TankScene.creatureSceneScale(for: CGSize(width: 320, height: 320)) == 1)
        #expect(TankScene.creatureSceneScale(for: CGSize(width: 240, height: 200)) == 1)
    }

    @Test("a large iPad tank scales the creature up, capped at 2×")
    func largeTankScalesUp() {
        // ~iPad portrait tank: short side 950 → 1 + (950/320 - 1) * 0.5, the
        // height leaving it room.
        let ipad = TankScene.creatureSceneScale(for: CGSize(width: 950, height: 1400))
        #expect(abs(ipad - 1.984375) < 0.0001)
        #expect(ipad > 1 && ipad <= 2)
        // An enormous tank clamps at the 2× ceiling.
        #expect(TankScene.creatureSceneScale(for: CGSize(width: 3000, height: 3000)) == 2)
    }

    @Test("scale keys off the SHORT side, so a wide-but-short tank doesn't over-scale")
    func usesShortSide() {
        // Very wide but iPhone-short: short side 280 < reference → unscaled.
        #expect(TankScene.creatureSceneScale(for: CGSize(width: 2000, height: 280)) == 1)
    }

    @Test("scale is monotonic in tank size and never drops below 1")
    func monotonicAndFloored() {
        let small = TankScene.creatureSceneScale(for: CGSize(width: 500, height: 500))
        let big = TankScene.creatureSceneScale(for: CGSize(width: 900, height: 900))
        #expect(small >= 1)
        #expect(big >= small)
    }

    @Test("a short tank holds the creature to a third of its height, never below scale 1")
    func shortTankIsHeldToItsHeight() {
        // A folded iPhone Duo: the short side alone would scale it to about 1.23.
        let folded = TankScene.creatureSceneScale(for: CGSize(width: 466, height: 678))
        #expect(abs(TankScene.creatureLongestEdge(inSceneOfSize: CGSize(width: 466, height: 678))
            - 678 * TankScene.creatureMaxHeightShare) < 0.0001)
        #expect(folded < 1 + (466.0 / 320 - 1) * 0.5)
        // An iPhone in portrait keeps its short-side scale.
        let phone = TankScene.creatureSceneScale(for: CGSize(width: 393, height: 852))
        #expect(abs(phone - (1 + (393.0 / 320 - 1) * 0.5)) < 0.0001)
        // A very short tank still never draws it below its base size.
        #expect(TankScene.creatureSceneScale(for: CGSize(width: 900, height: 400)) == 1)
    }

    @Test("a degenerate zero size falls back to scale 1")
    func zeroSizeIsSafe() {
        #expect(TankScene.creatureSceneScale(for: .zero) == 1)
    }

    /// Onboarding's first page draws the tank's creature in its drawn iPhone at the size the
    /// tank would, so the showcase has to report the tank's own number.
    @Test("the longest edge a creature is drawn at is the tank's box grown by the scale, and the showcase reports it")
    func longestEdgeIsTheScaledBox() {
        #expect(TankScene.creatureLongestEdge(inSceneOfSize: CGSize(width: 320, height: 568)) == 220.0)
        // A 430 pt-wide phone: 1 + (430 / 320 - 1) * 0.5 = 1.171875 times the 220 pt box.
        let phone = CGSize(width: 430, height: 932)
        #expect(abs(TankScene.creatureLongestEdge(inSceneOfSize: phone) - 257.8125) < 0.000_1)
        #expect(
            CreatureShowcaseView.tankCreatureLongestEdge(onScreenOfSize: phone)
                == TankScene.creatureLongestEdge(inSceneOfSize: phone)
        )
    }
}
#endif
