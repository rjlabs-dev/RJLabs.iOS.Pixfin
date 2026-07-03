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
        // ~iPad portrait tank: short side 950 → 1 + (950/320 - 1) * 0.5.
        let ipad = TankScene.creatureSceneScale(for: CGSize(width: 950, height: 1000))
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

    @Test("a degenerate zero size falls back to scale 1")
    func zeroSizeIsSafe() {
        #expect(TankScene.creatureSceneScale(for: .zero) == 1)
    }
}
#endif
