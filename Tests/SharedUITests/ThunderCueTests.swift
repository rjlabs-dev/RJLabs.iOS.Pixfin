import Foundation
import Testing

@testable import SharedUI

/// The half of the flash↔thunder contract that is pure: given a moment, which
/// strike comes next and which cue does it sound. `TankFeatureTests` covers the
/// other half - that the effect actually starts, sleeps and cancels.
struct ThunderCueTests {

    // MARK: - nextStrike

    @Test("nextStrike lands strictly after the moment asked about")
    func nextStrikeIsStrictlyAfter() {
        for step in stride(from: 0.0, through: 240.0, by: 0.37) {
            let strike = StormFlashView.nextStrike(after: step)
            #expect(strike.time > step)
        }
    }

    /// The whole point of the type: the sound is scheduled off the *same*
    /// schedule the picture draws from. If these two ever diverge, thunder
    /// sounds over dark water.
    @Test("every strike nextStrike reports is one the flash actually draws")
    func nextStrikeMatchesTheRenderedFlash() {
        var cursor = 0.0
        for _ in 0 ..< 60 {
            let strike = StormFlashView.nextStrike(after: cursor)
            // The flash is dark immediately before it and lit at its peak.
            #expect(StormFlashView.intensity(at: strike.time - 0.01) == 0)
            #expect(
                StormFlashView.intensity(at: strike.time + StormFlashView.riseSeconds) > 0.99
            )
            cursor = strike.time
        }
    }

    /// The weather sky draws its bolt from `currentStrike`, so the bolt has to
    /// name the same strike the thunder is scheduled for.
    @Test("currentStrike is the strike nextStrike scheduled, from its first instant")
    func currentStrikeMatchesTheScheduledStrike() {
        var cursor = 0.0
        for _ in 0 ..< 60 {
            let strike = StormFlashView.nextStrike(after: cursor)
            #expect(StormFlashView.currentStrike(at: strike.time - 0.01) == nil)
            let lit = StormFlashView.currentStrike(at: strike.time + 0.05)
            #expect(lit.map { abs($0.elapsed - 0.05) < 0.000_1 } == true)
            #expect(lit.map { StormFlashView.nextStrike(after: $0.slot * StormFlashView.strikeInterval).time }
                == strike.time)
            cursor = strike.time
        }
    }

    @Test("walking the schedule reproduces it in order, with no strike skipped")
    func nextStrikeVisitsEveryStrikeInOrder() {
        // Independently enumerate the schedule from the slot maths, then check
        // the walk hits exactly those times in exactly that order.
        let expected = (0 ..< 30).map { n -> Double in
            let slot = Double(n)
            return slot * StormFlashView.strikeInterval
                + StormFlashView.strikeOffset(inSlot: slot)
        }
        var walked: [Double] = []
        var cursor = -1.0
        for _ in expected.indices {
            let strike = StormFlashView.nextStrike(after: cursor)
            walked.append(strike.time)
            cursor = strike.time
        }
        #expect(walked == expected)
    }

    @Test("gaps stay inside the documented 4.9–11.4 s band around the 8 s mean")
    func gapsMatchTheDocumentedBand() {
        var times: [Double] = []
        var cursor = 0.0
        for _ in 0 ..< 400 {
            let strike = StormFlashView.nextStrike(after: cursor)
            times.append(strike.time)
            cursor = strike.time
        }
        let gaps = zip(times.dropFirst(), times).map { $0 - $1 }
        #expect(gaps.allSatisfy { $0 > 4.0 && $0 < 12.0 })
        let mean = gaps.reduce(0, +) / Double(gaps.count)
        #expect(abs(mean - StormFlashView.strikeInterval) < 0.5)
    }

    @Test("a moment before the first strike still resolves, rather than walking backwards")
    func handlesTimeBeforeTheFirstStrike() {
        let first = StormFlashView.nextStrike(after: -500)
        #expect(first.time == StormFlashView.nextStrike(after: 0).time)
        #expect(first.time > 0)
    }

    // MARK: - Cue selection

    @Test("the cue for a slot is a pure function of the slot")
    func cueIsDeterministic() {
        for n in 0 ..< 200 {
            #expect(ThunderCue.forSlot(Double(n)) == ThunderCue.forSlot(Double(n)))
        }
    }

    @Test("all three cues are used, and none dominates")
    func allCuesAppear() {
        var counts: [ThunderCue: Int] = [:]
        for n in 0 ..< 600 { counts[ThunderCue.forSlot(Double(n)), default: 0] += 1 }
        #expect(counts.count == ThunderCue.allCases.count)
        // Even-ish: no cue below half or above double its fair share. A hash
        // that had collapsed onto one or two cues is the failure this catches.
        for cue in ThunderCue.allCases {
            let share = Double(counts[cue] ?? 0) / 600.0
            #expect(share > 0.16 && share < 0.50, "\(cue) took \(share) of 600 slots")
        }
    }

    /// `ThunderCue.forSlot` and `StormFlashView.strikeOffset` both hash the slot
    /// index, and salting them apart is what stops the cue being a function of
    /// *where in its slot* the strike falls. Sharing the salt would tie every
    /// late strike to one cue forever - inaudible in code, obvious over a
    /// fortnight of tanks.
    @Test("the cue is independent of where in its slot the strike falls")
    func cueIsDecorrelatedFromStrikeOffset() {
        var offsets: [ThunderCue: [Double]] = [:]
        for n in 0 ..< 900 {
            let slot = Double(n)
            offsets[ThunderCue.forSlot(slot), default: []]
                .append(StormFlashView.strikeOffset(inSlot: slot))
        }
        let all = offsets.values.flatMap { $0 }
        let overall = all.reduce(0, +) / Double(all.count)
        for (cue, group) in offsets {
            let mean = group.reduce(0, +) / Double(group.count)
            // Independent ⇒ each cue's mean offset sits on the overall mean.
            // Shared salt drives these apart into disjoint bands.
            #expect(
                abs(mean - overall) < 0.25,
                "\(cue) mean offset \(mean) vs overall \(overall) - salts may be shared"
            )
        }
    }

    // MARK: - Cue assets

    /// The raw value *is* the bundled filename, so a rename here silently stops
    /// the cue resolving and the storm goes quiet again - the exact regression
    /// this whole change exists to undo. Pinned literally.
    @Test("cue filenames are the shipped ones")
    func cueFilenamesArePinned() {
        #expect(ThunderCue.crack.soundEffectName == "thunder-crack")
        #expect(ThunderCue.clap.soundEffectName == "thunder-clap")
        #expect(ThunderCue.roll.soundEffectName == "thunder-roll")
        #expect(ThunderCue.allCases.count == 3)
    }

    /// One lag for all three. Varying it per cue reads as the sound being late
    /// rather than as distance, because every flash is drawn identically - see
    /// `ThunderCue.lag`.
    @Test("the lag is shared, tight, and lands while the flash is still lit")
    func lagKeepsTheFlashAndThunderBound() {
        #expect(ThunderCue.lag > 0)
        // Inside the ~200 ms audiovisual binding window, measured from the
        // flash's peak rather than its onset.
        #expect(ThunderCue.lag - StormFlashView.riseSeconds <= 0.2)
        // And well before the flash has faded out.
        #expect(ThunderCue.lag < StormFlashView.riseSeconds + StormFlashView.decaySeconds)
        // The light is still near full when the cue starts.
        #expect(StormFlashView.envelope(ThunderCue.lag) > 0.75)
    }
}
