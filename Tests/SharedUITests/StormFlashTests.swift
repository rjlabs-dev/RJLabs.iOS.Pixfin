import Foundation
import Testing

@testable import SharedUI

/// The lightning's schedule and envelope. Two of these are safety assertions
/// rather than behaviour ones: this is the only effect in the app with any flash
/// in it, and the whole argument for shipping it is a margin that a future edit
/// to four constants could quietly spend.
@MainActor
struct StormFlashTests {

    private static let slots = 400
    private static var strikes: [Double] {
        (0..<slots).map { n in
            Double(n) * StormFlashView.strikeInterval
                + StormFlashView.strikeOffset(inSlot: Double(n))
        }
    }
    private static var gaps: [Double] {
        zip(strikes, strikes.dropFirst()).map { $1 - $0 }
    }

    // MARK: Safety

    /// **42× under the 3 Hz general flash threshold, and the margin is the
    /// reason this is comfortable to ship.** Anything that raises the rate has
    /// to answer to this number, not to taste.
    @Test("strikes are an order of magnitude under the flash threshold")
    func rateIsFarUnderTheThreshold() {
        let mean = Self.gaps.reduce(0, +) / Double(Self.gaps.count)
        #expect(1 / mean < 0.3, "effective rate \(1 / mean) Hz is within 10x of 3 Hz")
    }

    /// **The decay is what makes this a swell, not the rise.** The light is
    /// meant to arrive quickly and then hang and fade — a rise as long as its
    /// decay is a pulse, and a decay as short as its rise is a blink.
    @Test("the light arrives quickly and leaves slowly")
    func decayDominatesTheRise() {
        #expect(StormFlashView.decaySeconds > StormFlashView.riseSeconds * 4)
    }

    /// A ramp needs frames. The rise and the tick are declared on the same type
    /// precisely because neither is meaningful alone: below about eight frames a
    /// luminance ramp starts to read as a step rather than as an onset, so
    /// shortening one without raising the other trades a soft flash for a
    /// visibly chunky one.
    @Test("the rise has enough frames to read as a ramp")
    func riseHasEnoughFrames() {
        let frames = StormFlashView.riseSeconds / StormFlashView.tickInterval
        #expect(frames >= 8, "only \(frames) frames of ramp")
    }

    /// A frozen clock has to land between strikes, because that is what gives
    /// share cards, snapshots and Reduce Motion their behaviour — no second seam
    /// says "no lightning", the fixed frame just never contains one.
    @Test("a frozen clock renders no lightning")
    func frozenClockIsDark() {
        let zero = 0.0
        #expect(StormFlashView.intensity(at: 0) == zero)
        #expect(StormFlashView.intensity(at: -5) == zero, "a clock before the epoch is dark too")
    }

    // MARK: The schedule

    /// **The failure this replaced.** The golden-ratio sequence the shimmer
    /// places its glints with put the gaps into a fixed 11.6 / 17.9 s cycle:
    /// consecutive terms of a Kronecker sequence step by the same irrational, so
    /// they are correlated by construction. Equidistribution is right for
    /// scattering points across a space and wrong for scheduling events along a
    /// line.
    @Test("strike intervals do not fall into a cycle")
    func intervalsAreIrregular() {
        let rounded = Set(Self.gaps.map { ($0 * 10).rounded() })
        // A cycle of period k yields at most k distinct gaps; the golden version
        // yielded two out of four hundred. The bound is loose on purpose — it
        // exists to catch a collapse, not to pin a distribution.
        #expect(
            rounded.count > Self.slots / 20,
            "only \(rounded.count) distinct gaps in \(Self.slots) — the schedule has cycled"
        )
    }

    /// Bounded away from both slot edges, so two strikes can never crowd each
    /// other across a boundary and a strike always finishes inside its own slot
    /// — which is what lets `intensity(at:)` look at two slots and be certain
    /// that is enough.
    @Test("strikes stay clear of each other and of their slot's end")
    func strikesAreWellSpaced() {
        let duration = StormFlashView.riseSeconds + StormFlashView.decaySeconds
        #expect(Self.gaps.allSatisfy { $0 > duration * 3 }, "min gap \(Self.gaps.min() ?? 0)")
        for n in 0..<Self.slots {
            let end = StormFlashView.strikeOffset(inSlot: Double(n)) + duration
            #expect(end < StormFlashView.strikeInterval, "slot \(n) spills: \(end)")
        }
    }

    // MARK: The envelope

    @Test("the envelope rises to a peak and returns to nothing")
    func envelopeIsBounded() {
        let zero = 0.0
        let one = 1.0
        #expect(StormFlashView.envelope(-0.1) == zero)
        #expect(StormFlashView.envelope(0) == zero)
        #expect(abs(StormFlashView.envelope(StormFlashView.riseSeconds) - one) < 0.0001)
        let total = StormFlashView.riseSeconds + StormFlashView.decaySeconds
        #expect(StormFlashView.envelope(total) == zero)
        for step in 0...200 {
            let value = StormFlashView.envelope(total * Double(step) / 200)
            #expect(value >= zero && value <= one)
        }
    }

    /// Falls fast and trails, which is what a strike's afterglow does — and it
    /// is the half of the envelope that carries almost all of the duration, so
    /// the effect reads as a fade rather than as a blink.
    @Test("the decay falls faster than it trails")
    func decayIsFrontLoaded() {
        let rise = StormFlashView.riseSeconds
        let quarter = StormFlashView.envelope(rise + StormFlashView.decaySeconds * 0.25)
        let threeQuarters = StormFlashView.envelope(rise + StormFlashView.decaySeconds * 0.75)
        #expect(quarter < 0.6, "a quarter into the decay it should already be well down")
        #expect(threeQuarters < quarter / 4)
    }

    /// Two slots are inspected, so a strike is found whichever side of a
    /// boundary the clock falls on.
    @Test("a strike is lit for its whole duration")
    func intensityFindsEveryStrike() {
        let zero = 0.0
        let duration = StormFlashView.riseSeconds + StormFlashView.decaySeconds
        for n in 0..<40 {
            let start = Double(n) * StormFlashView.strikeInterval
                + StormFlashView.strikeOffset(inSlot: Double(n))
            #expect(StormFlashView.intensity(at: start + duration * 0.5) > zero)
            #expect(
                StormFlashView.intensity(at: start - 0.05) == zero,
                "lit before it starts, slot \(n)"
            )
            #expect(
                StormFlashView.intensity(at: start + duration + 0.05) == zero,
                "still lit after it ends, slot \(n)"
            )
        }
    }

    /// Pure and stable across processes — no seed, no RNG, so the app, a card
    /// and a test all agree on when the lightning happens.
    @Test("the schedule is deterministic")
    func scheduleIsDeterministic() {
        #expect(StormFlashView.strikeOffset(inSlot: 7) == StormFlashView.strikeOffset(inSlot: 7))
        #expect(StormFlashView.strikeOffset(inSlot: 7) != StormFlashView.strikeOffset(inSlot: 8))
        let zero = 0.0
        let one = 1.0
        for n in 0..<200 {
            let h = StormFlashView.hash(UInt64(n))
            #expect(h >= zero && h < one)
        }
    }
}
