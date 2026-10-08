#if os(iOS)
import Testing

@testable import SharedUI

/// Covers how much of the day's ring the green arc covers - under the tank's steps bar, and on
/// the Progress tab's Goals met card, once for each day of the week.
@MainActor
struct DailyWalkRingTests {

    /// Nothing walked is an empty track: today at midnight, a day with no steps, a day still to
    /// come, a day before the plan. It used to draw a sliver at nothing walked too, a claim of steps
    /// nobody had taken.
    @Test("nothing walked draws no arc")
    func nothingWalkedDrawsNoArc() {
        #expect(DailyWalkRing.drawnFraction(0) == 0)
        #expect(DailyWalkRing.drawnFraction(-0.2) == 0)
    }

    /// A walk under way draws at least a sliver, so a morning's first few hundred steps show as
    /// something, and past the sliver exactly how far it has got.
    @Test("a walk under way draws at least a sliver, then how far it has got")
    func walkUnderWayDrawsItsWay() {
        #expect(DailyWalkRing.drawnFraction(0.001) == DailyWalkRing.minimumFraction)
        #expect(DailyWalkRing.drawnFraction(0.6) == 0.6)
    }

    /// Never more than the whole ring, whatever it is handed.
    @Test("never more than the whole ring")
    func neverMoreThanTheWholeRing() {
        #expect(DailyWalkRing.drawnFraction(1) == 1)
        #expect(DailyWalkRing.drawnFraction(1.4) == 1)
    }
}
#endif
