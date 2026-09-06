#if os(iOS)
import CoreGraphics
import Models
import SharedUI
import Testing

@testable import TankBackground

/// Holds the share cards' still particle field to the same density rule as the
/// live one.
///
/// The card cannot import `TankParticleDriver` — it lives in `TankBackground`,
/// which depends on `SharedUI`, so the numbers are restated in
/// `StaticParticleMetrics` on the other side of that boundary. A restated
/// constant is a constant free to drift, and the drift would be invisible: the
/// card would keep rendering, just at a density that no longer matches the tank
/// it claims to depict. This suite is the only place that sees both, so it is
/// the only place that can notice.
///
/// It asserts *equality*, not a range. If the live ramp is retuned, the right
/// move is to copy the new value across and let the card follow — never to
/// loosen the assertion.
@MainActor
struct StaticParticleParityTests {

    @Test("the card's coverage ramp is the live field's")
    func coverageRamp() {
        #expect(StaticParticleMetrics.minCoverage == TankParticleDriver.minCoverage)
        #expect(StaticParticleMetrics.maxCoverage == TankParticleDriver.maxCoverage)
    }

    @Test("the card bounds scene area the same way, so a big canvas thins rather than flooding")
    func areaBound() {
        #expect(
            StaticParticleMetrics.spawnReferenceExtent
                == TankParticleDriver.particleSpawnReferenceExtent
        )
        #expect(StaticParticleMetrics.maxAreaFactor == TankParticleDriver.particleMaxAreaFactor)
    }

    @Test("the card prices a rain column off the same wake the curtain sheds")
    func rainColumnPricing() {
        #expect(StaticParticleMetrics.rainBubblesPerFall == RainCurtain.bubblesPerFall)
        #expect(StaticParticleMetrics.rainMeanBubbleAlpha == RainCurtain.meanBubbleAlpha)
        #expect(
            StaticParticleMetrics.rainAerationCoverageShare
                == TankParticleDriver.aerationCoverageShare
        )
        #expect(StaticParticleMetrics.maxRainColumns == TankParticleDriver.maxRainColumns)
        // The drop is a sprite, not a particle: it takes neither the wake's
        // scale nor its alpha ramp, so the card has to know its own opacity.
        #expect(StaticParticleMetrics.rainDropAlpha == Double(RainCurtain.dropAlpha))
        // A card whose rain hangs vertical over water whose rain slants is a
        // card that visibly is not the tank it claims to be.
        #expect(StaticParticleMetrics.rainShearFraction == TankParticleDriver.rainShearFraction)
    }

    /// The ramp is a straight line between the two endpoints in both renderers,
    /// so agreeing on the endpoints is only half of it — this pins the shape
    /// between them.
    @Test("coverage interpolates linearly and clamps outside 0…1")
    func coverageCurve() {
        #expect(StaticParticleMetrics.coverage(0) == StaticParticleMetrics.minCoverage)
        #expect(StaticParticleMetrics.coverage(1) == StaticParticleMetrics.maxCoverage)
        #expect(StaticParticleMetrics.coverage(-3) == StaticParticleMetrics.minCoverage)
        #expect(StaticParticleMetrics.coverage(9) == StaticParticleMetrics.maxCoverage)

        let midpoint = (StaticParticleMetrics.minCoverage + StaticParticleMetrics.maxCoverage) / 2
        #expect(abs(StaticParticleMetrics.coverage(0.5) - midpoint) < 0.000_01)
    }

    /// Below the ceiling the area is the scene's own, which is what makes
    /// coverage resolution-free — it cancels against the count it implies. Above
    /// it the count stops growing and the water thins instead.
    /// **Both expected values are pinned to `CGFloat` locals on purpose.**
    /// `#expect` expands into a generic call that type-checks its two operands
    /// *independently*, so a bare `== 360 * 640` loses the contextual type that
    /// would have made the literal a `CGFloat` and it defaults to `Int`. The
    /// comparison then resolves to a heterogeneous overload that answers `false`
    /// for numerically equal operands — which reads as an impossible failure:
    /// `230400.0 == 230400` refusing to hold, with both sides printed in the
    /// diagnostic.
    ///
    /// **It is specific to *integer* literals.** A float literal is fine —
    /// `CGFloat < 0.000_01` above works, because the implicit CGFloat/Double
    /// conversion covers it. Only the integer default breaks.
    @Test("scene area is bounded above the ceiling and exact below it")
    func boundedArea() {
        let card = CGSize(width: 360, height: 640)   // the story aspect, the larger of the two
        let cardArea: CGFloat = 360 * 640
        #expect(StaticParticleMetrics.boundedArea(of: card) == cardArea)

        let ceiling = StaticParticleMetrics.spawnReferenceExtent
            * StaticParticleMetrics.spawnReferenceExtent
            * StaticParticleMetrics.maxAreaFactor
        let huge = CGSize(width: 4_000, height: 4_000)
        #expect(StaticParticleMetrics.boundedArea(of: huge) == ceiling)
    }
}

#endif
