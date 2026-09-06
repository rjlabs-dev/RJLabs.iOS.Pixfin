import CoreGraphics
import Models
import Testing

@testable import SharedUI

/// The shimmer's geometry, which is the half of it a test can see. What the
/// glints *look like* is a snapshot's job (`TankBackgroundSnapshotTests`); what
/// is pinned here is that the field lands inside the water it was given, dies
/// with depth, and only exists where there is weather to make it.
@MainActor
struct SurfaceShimmerTests {

    // MARK: Where it appears at all

    /// The surface disturbance is derived from the band rather than authored, so
    /// the derivation is the contract: no falling band, no shimmer.
    @Test("only a falling band disturbs the surface")
    func depthOnlyForFallingBands() {
        #expect(SurfaceShimmerView.depthFraction(for: nil) == nil)
        #expect(
            SurfaceShimmerView.depthFraction(
                for: ParticleConfig(kind: .bubbles, motion: .ambient)
            ) == nil,
            "an ambient field is water, not weather"
        )
        let band = ParticleConfig(
            kind: .rainstrike,
            motion: .fallingBand(travelFraction: 1.0 / 3.0, rampProgress: 1.0)
        )
        #expect(SurfaceShimmerView.depthFraction(for: band) != nil)
    }

    /// **It reaches as far as the weather does, and no further.** The first cut
    /// stopped at 42% of the band and was invisible on device: the tank's water
    /// is full-bleed under the chrome, so a shallow band hides behind the status
    /// bar and the pill row rather than sitting on water anyone can see.
    @Test("the disturbance reaches the whole band and never past it")
    func depthMatchesTheBand() throws {
        let travel = 1.0 / 3.0
        let band = ParticleConfig(
            kind: .rainstrike,
            motion: .fallingBand(travelFraction: travel, rampProgress: 1.0)
        )
        let depth = try #require(SurfaceShimmerView.depthFraction(for: band))
        #expect(depth > 0)
        #expect(depth <= travel, "the surface cannot be disturbed below the rain")
    }

    /// The reason the first cut failed, written down as arithmetic so it cannot
    /// quietly come back: on a 6.9" tank the chrome covers the first ~122 pt of
    /// full-bleed water, and a field that puts most of itself above that line is
    /// a field nobody sees.
    @Test("most of the field lands on water the chrome does not cover")
    func fieldClearsTheChrome() throws {
        let scene = 956.0
        let chrome = 122.0
        let band = ParticleConfig(
            kind: .rainstrike,
            motion: .fallingBand(travelFraction: 1.0 / 3.0, rampProgress: 1.0)
        )
        let depth = try #require(SurfaceShimmerView.depthFraction(for: band)) * scene
        let visible = (0..<SurfaceShimmerView.glintCount)
            .map { SurfaceShimmerView.glint($0, width: 390, depth: depth) }
            .filter { $0.y > chrome }
        #expect(
            visible.count * 2 > SurfaceShimmerView.glintCount,
            "only \(visible.count) of \(SurfaceShimmerView.glintCount) glints clear the chrome"
        )
    }

    /// A zero-deep band has no surface to break, and a `nil` here is what stops
    /// the caller mounting a `TimelineView` that redraws an empty canvas 30
    /// times a second.
    @Test("a band with no reach asks for no shimmer")
    func zeroTravelAsksForNothing() {
        let band = ParticleConfig(
            kind: .rainstrike,
            motion: .fallingBand(travelFraction: 0, rampProgress: 1.0)
        )
        #expect(SurfaceShimmerView.depthFraction(for: band) == nil)
    }

    // MARK: The field

    private static let width = 390.0
    private static let depth = 120.0

    private var glints: [SurfaceShimmerView.Glint] {
        (0..<SurfaceShimmerView.glintCount).map {
            SurfaceShimmerView.glint($0, width: Self.width, depth: Self.depth)
        }
    }

    /// Nothing may sit outside the water it was handed — a glint above the
    /// surface or below the disturbance is drawing weather where there is none.
    @Test("every glint lands inside the strip")
    func glintsStayInTheStrip() {
        let zero = 0.0
        for glint in glints {
            #expect(glint.x >= zero && glint.x <= Self.width)
            #expect(glint.y >= zero && glint.y <= Self.depth)
            #expect(glint.width > zero && glint.height > zero)
        }
    }

    /// A specular highlight on water is a stretched reflection. A round one is
    /// the plain dot every procedural texture in this app is written to avoid.
    @Test("glints are wide and flat, never round")
    func glintsAreStretched() {
        for glint in glints {
            #expect(glint.width > glint.height * 2)
        }
    }

    /// The disturbance is *entering* at the surface, so it has to concentrate
    /// there. An even spread through the band is the failure this guards: it
    /// would read as a second froth layer.
    @Test("the field clusters at the surface and dies with depth")
    func fieldClustersAtTheSurface() {
        let sorted = glints.sorted { $0.y < $1.y }
        let half = sorted.count / 2
        let shallow = sorted.prefix(half)
        let deep = sorted.suffix(half)

        // More of them near the top…
        let midpoint = Self.depth / 2
        #expect(shallow.filter { $0.y < midpoint }.count > deep.filter { $0.y < midpoint }.count)
        // …and the ones that are deep are dimmer than the ones that are not.
        let shallowFade = shallow.map(\.depthFade).reduce(0, +) / Double(half)
        let deepFade = deep.map(\.depthFade).reduce(0, +) / Double(half)
        #expect(shallowFade > deepFade)
        let floor = 0.0
        #expect(deep.allSatisfy { $0.depthFade >= floor }, "nothing may fade to a negative")
    }

    /// **Incoherence is the whole effect.** Every glint on the same rate and
    /// phase is a field that pulses in unison, which reads as a light being
    /// switched rather than as a surface being hit — and a coherent pulse is
    /// also the one thing here that would deserve suppressing under Reduce
    /// Motion.
    @Test("no two glints breathe together")
    func glintsBreatheOutOfStep() {
        let phases = Set(glints.map(\.phase))
        let rates = Set(glints.map(\.rate))
        #expect(phases.count == SurfaceShimmerView.glintCount)
        #expect(rates.count == SurfaceShimmerView.glintCount)
    }

    /// The positions come from a low-discrepancy sequence precisely so they
    /// spread rather than clump. A degenerate multiplier would stack every
    /// glint into a column, which no amount of eyeballing a snapshot reliably
    /// catches at this size.
    @Test("the field spreads across the full width")
    func fieldSpreadsAcrossTheWidth() {
        let buckets = Set(glints.map { Int($0.x / Self.width * 5) })
        #expect(buckets.count == 5, "a fifth of the surface is unlit: \(buckets.sorted())")
    }

    /// A fixed frame has to be a *varied* one, or freezing the shimmer for a
    /// snapshot, a share card or Reduce Motion would render every glint at the
    /// identical brightness.
    @Test("the frozen frame is a natural still, not a flat one")
    func frozenFrameIsVaried() {
        let atRest = Set(glints.map { SurfaceShimmerView.wave($0.phase) })
        #expect(atRest.count > 1)
    }

    // MARK: Arithmetic

    @Test("the oscillation stays in range")
    func waveIsBounded() {
        let zero = 0.0
        let one = 1.0
        for step in 0...40 {
            let value = SurfaceShimmerView.wave(Double(step) / 10)
            #expect(value >= zero && value <= one)
        }
    }

    @Test("the sequence stays in the unit interval")
    func goldenIsBounded() {
        let zero = 0.0
        let one = 1.0
        for index in 0..<200 {
            let value = SurfaceShimmerView.golden(Double(index), 0.618_033_988_75, offset: 0.13)
            #expect(value >= zero && value < one)
        }
    }
}
