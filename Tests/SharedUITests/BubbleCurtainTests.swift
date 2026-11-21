import Foundation
import Testing

@testable import SharedUI

/// The bubble curtain's motion, the part that is not drawing.
struct BubbleCurtainTests {

    typealias Curtain = BubbleCurtain

    /// Where every bubble is at `elapsed`, in screen heights from the top.
    static func positions(at elapsed: Double, releasedAfter: Double? = nil, aspect: Double) -> [Double] {
        Curtain.bubbles.map {
            Curtain.position(of: $0, at: elapsed, releasedAfter: releasedAfter, aspect: aspect)
        }
    }

    /// Whether every slice of the screen, a tenth of its height, has a bubble in it.
    static func coversTheScreen(_ positions: [Double]) -> Bool {
        (0..<10).allSatisfy { slice in
            let top = Double(slice) / 10
            return positions.contains { $0 >= top && $0 < top + 0.1 }
        }
    }

    /// The bubbles start out of sight below the screen and have come in to cover it by
    /// `coverTime`, where the tour swaps in the tank under them.
    @Test("the bubbles come in from below and cover the screen by the cover time", arguments: [0.46, 1.33])
    func bubblesComeInAndCover(aspect: Double) {
        let margin = Curtain.margin(aspect: aspect)
        #expect(Self.positions(at: 0, aspect: aspect).allSatisfy { $0 >= 1 + margin })
        #expect(Self.coversTheScreen(Self.positions(at: Curtain.coverTime, aspect: aspect)))
    }

    /// Held, the curtain keeps streaming for as long as it takes: the screen stays covered and
    /// no bubble is ever lost out of sight - it rises in once, never twice.
    @Test("held, the curtain keeps the screen covered", arguments: [1.0, 2.37, 4.6])
    func heldCurtainKeepsCovering(elapsed: Double) {
        let aspect = 0.46
        let margin = Curtain.margin(aspect: aspect)
        let positions = Self.positions(at: elapsed, aspect: aspect)
        #expect(Self.coversTheScreen(positions))
        #expect(positions.allSatisfy { $0 >= -margin && $0 < 1 + margin })
    }

    /// Let go, nothing comes in from below any more, and the last bubble is out of sight over
    /// the top `clearTime` later.
    @Test("released, the bubbles rise clear over the top", arguments: [0.6, 2.37])
    func releasedCurtainRisesClear(releasedAfter: Double) {
        let aspect = 0.46
        let margin = Curtain.margin(aspect: aspect)
        let atRelease = Self.positions(at: releasedAfter, releasedAfter: releasedAfter, aspect: aspect)
        let later = Self.positions(at: releasedAfter + 0.2, releasedAfter: releasedAfter, aspect: aspect)
        // Every bubble only rises from the release on: none wraps back in below.
        #expect(zip(atRelease, later).allSatisfy { $1 < $0 })
        let cleared = Self.positions(at: releasedAfter + Curtain.clearTime, releasedAfter: releasedAfter, aspect: aspect)
        #expect(cleared.allSatisfy { $0 <= -margin + 1e-9 })
    }

    /// A release asked for before the curtain covers the screen waits for the cover.
    @Test("the curtain never lets go before it covers the screen")
    func releaseWaitsForTheCover() {
        let start = Date(timeIntervalSince1970: 1_000)
        let early = Curtain.Run(startedAt: start, releasedAt: start.addingTimeInterval(0.2))
        #expect(early.releasedAfter == Curtain.coverTime)
        let late = Curtain.Run(startedAt: start, releasedAt: start.addingTimeInterval(2.5))
        #expect(late.releasedAfter == 2.5)
        #expect(Curtain.Run(startedAt: start).releasedAfter == nil)
    }
}
