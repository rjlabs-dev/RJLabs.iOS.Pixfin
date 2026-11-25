#if os(iOS)
import CoreGraphics
import Models
import Testing

@testable import SharedUI

/// Where the still particle field puts its particles when a caller names the
/// regions it wants them in, which both glances do, the widget and the watch, to
/// keep their particles out from under their type. The whole-canvas scatter the
/// share cards draw takes none of this path.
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

    /// The watch showed no bubbles on a fresh tank because the floor counted
    /// particles: a bubble is lit a quarter of its life, so four of them were
    /// mostly drawn at nothing.
    @Test("the floor counts particles lit enough to see, not particles")
    func floorCountsMarks() {
        // Lit a quarter of its life, a kind draws four particles for each mark.
        #expect(Spec.ambientCount(priced: 3, coverage: 0.01, minimumCount: 4, visibleShare: 0.25) == 16)
        #expect(Spec.ambientCount(priced: 30, coverage: 0.01, minimumCount: 4, visibleShare: 0.25) == 30)
        // A kind barely ever lit cannot ask for a flood.
        #expect(Spec.ambientCount(priced: 0, coverage: 0.01, minimumCount: 4, visibleShare: 0.01) == 40)
        // No floor, no lift; and a suspended layer stays suspended.
        #expect(Spec.ambientCount(priced: 3, coverage: 0.01, minimumCount: 0, visibleShare: 0.25) == 3)
        #expect(Spec.ambientCount(priced: 0, coverage: 0, minimumCount: 4, visibleShare: 0.25) == 0)
    }

    @Test("the lit share is the stretch of a life on the bright side of the threshold")
    func visibleShareFollowsTheFade() {
        // Typed, not bare literals: `#expect` would read `== 1` as an Int.
        let always = CGFloat(1)
        let never = CGFloat(0)
        // A bubble: born at 0.6 and falling 1.6 over its life, it is under 0.2 a
        // quarter of the way through.
        #expect(abs(Self.spec(alpha: 0.6, drift: -1.6).visibleShare - 0.25) < 0.0001)
        // A slow fade that never gets there.
        #expect(Self.spec(alpha: 0.85, drift: -0.33).visibleShare == always)
        #expect(Self.spec(alpha: 1, drift: 0).visibleShare == always)
        #expect(Self.spec(alpha: 0.1, drift: 0).visibleShare == never)
        // Fading in: dark at birth, and lit from a fifth of the way on.
        #expect(abs(Self.spec(alpha: 0, drift: 1).visibleShare - 0.8) < 0.0001)
        // A keyframe sequence: the share of its samples that are lit.
        #expect(abs(Self.spec(alpha: 1, drift: 0, samples: [0, 0.5, 1, 0.1]).visibleShare - 0.5) < 0.0001)
    }

    /// The extra-large widget drew about three baitfish for every one in the tank,
    /// because its budget counted each mark's opacity while the live standard is
    /// priced at full opacity and then fades.
    @Test("the live field's mean alpha is its alpha averaged over a life")
    func meanLiveAlphaAveragesTheFade() {
        // Baitfish: born at 0.5, losing 0.3 over a life, so 0.35 on average.
        #expect(abs(Self.spec(alpha: 0.5, drift: -0.3).meanLiveAlpha - 0.35) < 0.001)
        #expect(abs(Self.spec(alpha: 0.8, drift: 0).meanLiveAlpha - 0.8) < 0.001)
        // A bubble fades out a little over a third of the way through; the
        // rest of its life adds nothing rather than taking alpha away.
        #expect(abs(Self.spec(alpha: 0.6, drift: -1.6).meanLiveAlpha - 0.1125) < 0.002)
        // A keyframe sequence: the mean of its samples.
        #expect(abs(Self.spec(alpha: 1, drift: 0, samples: [0, 0.5, 1, 0.5]).meanLiveAlpha - 0.5) < 0.0001)
    }

    /// The widget's sky, words and creature are kept clear, and pricing them in
    /// crowded the whole canvas's budget into the water left over.
    @Test("the open area leaves out the union of the exclusions, inside the canvas")
    func openAreaLeavesOutTheExclusions() {
        let size = CGSize(width: 100, height: 200)
        #expect(abs(Spec.openArea(of: size, excluding: []) - 20_000) < 0.001)
        // The top 48 pt, clearance spilling past the canvas edges. The area is sampled on a
        // 4 pt grid, so the band ends on a grid line, where the sampling is exact.
        let sky = CGRect(x: -10, y: -10, width: 120, height: 58)
        #expect(abs(Spec.openArea(of: size, excluding: [sky]) - 15_200) < 1)
        // A word inside the sky's band costs nothing more.
        let word = CGRect(x: 20, y: 10, width: 40, height: 20)
        #expect(abs(Spec.openArea(of: size, excluding: [sky, word]) - 15_200) < 1)
        // Everything covered leaves nothing to price.
        let everything = CGRect(x: 0, y: 0, width: 100, height: 200)
        #expect(Spec.openArea(of: size, excluding: [everything]) < 0.001)
    }

    @Test("ages go one to each slice of a life, in no particular order")
    func agesSpreadThroughALife() {
        var rng = SplitMix64(seed: StaticParticleField.seed(for: "freshwater-drift"))
        let ages = Spec.evenAges(count: 8, rng: &rng)

        #expect(ages.count == 8)
        #expect(Set(ages.map { Int(($0 * 8).rounded(.down)) }) == Set(0..<8))
        #expect(ages != ages.sorted(), "handed out in order, the field would fade from one end of a region to the other")
        #expect(Spec.evenAges(count: 0, rng: &rng).isEmpty)
    }

    /// A spec with nothing to draw, for the rules that read only its alpha.
    private static func spec(alpha: CGFloat, drift: CGFloat, samples: [CGFloat] = []) -> Spec {
        Spec(
            variants: [],
            meanInkUnit: 1,
            scale: 1,
            scaleRange: 0,
            alphaBase: alpha,
            alphaRange: 0,
            alphaDrift: drift,
            alphaSamples: samples,
            baseRotation: 0,
            rotationRange: 0,
            additive: false,
            rainDrop: nil,
            rainDropInkUnit: 0
        )
    }

    /// A widget inside a scroll view is laid out again on every frame of a scroll, and
    /// rebuilt the field each time with freshly resolved exclusions. Equal fields let
    /// SwiftUI skip the redraw, which is what made Settings stutter while it scrolled.
    @Test("the visible field is equal when it would draw the same, to half a point")
    func visibleFieldEqualityIgnoresSubPointJitter() {
        let config = ParticleConfig(kind: .bubbles)
        let rect = CGRect(x: 10, y: 20, width: 40, height: 30)
        func field(
            _ rects: [CGRect], config: ParticleConfig = ParticleConfig(kind: .bubbles),
            seed: UInt64 = 7, minimumCount: Int = 4
        ) -> VisibleParticleField {
            VisibleParticleField(config: config, seed: seed, exclusionRects: rects, minimumCount: minimumCount)
        }

        #expect(field([rect]) == field([rect]))
        #expect(field([rect]) == field([rect.offsetBy(dx: 0.3, dy: -0.2)]))
        #expect(field([rect]) != field([rect.offsetBy(dx: 2, dy: 0)]))
        #expect(field([rect]) != field([rect, rect]))
        #expect(field([rect]) != field([rect], seed: 8))
        #expect(field([rect]) != field([rect], minimumCount: 5))
        #expect(field([rect], config: config) != field([rect], config: ParticleConfig(kind: .snow)))
    }
}
#endif
