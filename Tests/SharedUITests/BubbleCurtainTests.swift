import Testing

@testable import SharedUI

/// The bubble curtain's timing, the part that is not drawing.
struct BubbleCurtainTests {

    /// The bubbles start below what they cover, cover it at the middle of their rise, where a
    /// caller swaps what is under them, and are gone over the top by the end - at any duration.
    @Test("the bubbles cover everything at the middle, and clear it either side", arguments: [0.6, 1.2])
    func bubblesCoverTheMiddle(duration: Double) {
        typealias Curtain = BubbleCurtain
        let cover = Curtain.cover(duration: duration)
        #expect(cover == duration / 2)
        let starts = Curtain.bubbles.map(\.start)
        let lowest = starts.min() ?? 0
        let highest = starts.max() ?? 0
        // In heights of what is covered, from its top: below it at the start, above it at the end.
        #expect(lowest - Curtain.rise(at: 0, duration: duration) >= 1.0)
        #expect(highest - Curtain.rise(at: duration, duration: duration) <= 0.0)
        // At the middle the curtain spans it.
        let atCover = starts.map { $0 - Curtain.rise(at: cover, duration: duration) }
        #expect(atCover.contains { $0 < 0.25 })
        #expect(atCover.contains { $0 > 0.75 && $0 < 1 })
    }

    /// The wash hides the swap: nothing at either end, most at the middle.
    @Test("the wash is clear at both ends and fullest at the middle", arguments: [0.6, 1.2])
    func washPeaksAtTheMiddle(duration: Double) {
        typealias Curtain = BubbleCurtain
        #expect(Curtain.wash(at: 0, duration: duration) < 1e-9)
        #expect(Curtain.wash(at: duration, duration: duration) < 1e-9)
        let middle = Curtain.wash(at: Curtain.cover(duration: duration), duration: duration)
        #expect(middle > Curtain.wash(at: duration / 4, duration: duration))
        #expect(middle > Curtain.wash(at: duration * 3 / 4, duration: duration))
    }
}
