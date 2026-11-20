import Testing

@testable import Paywall

/// The bubble curtain's timing, the part that is not drawing.
struct PaywallBubbleCurtainTests {

    /// The bubbles start below what they cover, cover it at the middle of their rise, where a
    /// caller swaps what is under them, and are gone over the top by the end.
    @Test("the bubbles cover everything at the middle, and clear it either side")
    func bubblesCoverTheMiddle() {
        typealias Curtain = PaywallBubbleCurtain
        #expect(Curtain.cover == Curtain.duration / 2)
        let starts = Curtain.bubbles.map(\.start)
        let lowest = starts.min() ?? 0
        let highest = starts.max() ?? 0
        // In heights of what is covered, from its top: below it at the start, above it at the end.
        #expect(lowest - Curtain.rise(at: 0) >= 1)
        #expect(highest - Curtain.rise(at: Curtain.duration) <= 0)
        // At the middle the curtain spans it.
        let atCover = starts.map { $0 - Curtain.rise(at: Curtain.cover) }
        #expect(atCover.contains { $0 < 0.25 })
        #expect(atCover.contains { $0 > 0.75 && $0 < 1 })
    }
}
