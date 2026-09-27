#if os(iOS)
import CoreGraphics
import Testing

@testable import SharedUI

/// Where the still particle field puts its particles when a caller names the
/// regions it wants them in, which the widget does to keep its particles out
/// from under its type. The whole-canvas scatter the share cards draw takes
/// none of this path.
@MainActor
struct StaticParticlePlacementTests {

    private typealias Spec = StaticParticleField.Spec

    @Test("a floor lifts a sparse layer, and never one that is suspended")
    func floorLiftsSparseLayersOnly() {
        #expect(Spec.ambientCount(priced: 3, coverage: 0.01, minimumCount: 4) == 4)
        #expect(Spec.ambientCount(priced: 9, coverage: 0.01, minimumCount: 4) == 9)
        #expect(Spec.ambientCount(priced: 2, coverage: 0.01, minimumCount: 0) == 2)
        // Intensity 0 suspends a layer outright; the floor does not bring it back.
        #expect(Spec.ambientCount(priced: 0, coverage: 0, minimumCount: 4) == 0)
    }

    @Test("the regions' shares split the count by area and always add up to it")
    func sharesSplitTheCountByArea() {
        let bands = [
            CGRect(x: 0, y: 0, width: 1, height: 0.2),
            CGRect(x: 0, y: 0.8, width: 1, height: 0.2),
        ]
        #expect(Spec.shares(of: 4, across: bands) == [2, 2])
        #expect(Spec.shares(of: 5, across: bands).reduce(0, +) == 5)
        #expect(Spec.shares(of: 0, across: bands) == [0, 0])

        let lopsided = [
            CGRect(x: 0, y: 0, width: 1, height: 0.75),
            CGRect(x: 0, y: 0.75, width: 1, height: 0.25),
        ]
        #expect(Spec.shares(of: 4, across: lopsided) == [3, 1])
    }

    /// The case that made this: the medium widget's words take the trailing
    /// half, so every particle has to land beside them, and a handful of them has
    /// to spread through that water rather than bunch in one corner of it.
    @Test("particles land only in their region, one to each slice of its longer side")
    func pointsSpreadEvenlyThroughTheirRegion() {
        let size = CGSize(width: 364, height: 170)
        let region = CGRect(x: 0, y: 0, width: 0.46, height: 1)
        let overscan: CGFloat = 12
        var rng = SplitMix64(seed: StaticParticleField.seed(for: "quiet-pond"))

        let points = Spec.spawnPoints(count: 4, regions: [region], size: size, overscan: overscan, rng: &rng)
        let bounds = Spec.spawnBounds(of: region, in: size, overscan: overscan)

        // Out past the canvas edges the region lies on, so particles still clip
        // at the border; not past the edge inside the canvas, where the words begin.
        #expect(bounds.minX == -overscan)
        #expect(bounds.minY == -overscan)
        #expect(bounds.maxY == size.height + overscan)
        #expect(abs(bounds.maxX - 0.46 * size.width) < 0.0001)

        #expect(points.count == 4)
        for point in points {
            #expect(point.x >= bounds.minX && point.x <= bounds.maxX, "\(point) is outside \(bounds)")
            #expect(point.y >= bounds.minY && point.y <= bounds.maxY, "\(point) is outside \(bounds)")
        }
        // Taller than wide once overscanned, so the slices run down it, and each
        // of the four holds exactly one particle.
        let slices = points.map { Int((($0.y - bounds.minY) / bounds.height * 4).rounded(.down)) }
        #expect(Set(slices) == [0, 1, 2, 3])
    }

    @Test("every region gets its share of the particles")
    func everyRegionGetsItsShare() {
        let size = CGSize(width: 158, height: 158)
        let regions = [
            CGRect(x: 0, y: 0, width: 1, height: 0.19),
            CGRect(x: 0, y: 0.81, width: 1, height: 0.19),
        ]
        var rng = SplitMix64(seed: 7)

        let points = Spec.spawnPoints(count: 4, regions: regions, size: size, overscan: 10, rng: &rng)

        #expect(points.count == 4)
        let top = points.filter { $0.y < size.height / 2 }
        #expect(top.count == 2)
        #expect(points.allSatisfy { $0.y <= 0.19 * size.height || $0.y >= 0.81 * size.height })
    }
}
#endif
