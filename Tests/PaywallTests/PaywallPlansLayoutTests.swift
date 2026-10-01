import CoreGraphics
import CreatureCarousel
import Testing

@testable import Paywall

/// The prices page's arrangement, Brainrot's: the wall of creatures from where the status bar
/// ends, the headline and the plans hanging under its rows, "Cancel anytime", the button and the
/// small print on the page's floor, and the timeline midway between the plans and "Cancel
/// anytime". The room the wall's Brainrot-sized tiles leave on a taller phone first widens the
/// gap under the rows to Brainrot's, then opens evenly either side of the timeline; on a phone
/// with none, everything closes up and the tiles shrink. The wall is what gives way, so the words
/// never have to scroll on a phone.
///
/// The parts are given round heights rather than measured ones - 248 pt for the headline and the
/// plans, 68 for the timeline, 123 for the rest - since the arrangement is arithmetic on whatever
/// they measure.
///
/// Every expected value is a typed `CGFloat` local, compared to within a thousandth of a point:
/// `#expect` type-checks its two sides apart, so a bare integer literal beside a `CGFloat`
/// compares false however equal the two are, and the tiles' thirds of a point are only nearly
/// exact in binary.
struct PaywallPlansLayoutTests {

    private static let upperHeight: CGFloat = 248
    private static let timelineHeight: CGFloat = 68
    private static let lowerHeight: CGFloat = 123

    /// The page's own layout, with the status bar ending `wallTop` down it.
    private static func layout(wallTop: CGFloat, displayScale: CGFloat) -> PaywallPlansLayout {
        PaywallPlansLayout(
            wallTop: wallTop,
            wallGap: PaywallPlansPage.Metrics.wallGap,
            minWallGap: PaywallPlansPage.Metrics.minWallGap,
            timelineGap: PaywallPlansPage.Metrics.timelineGap,
            displayScale: displayScale
        )
    }

    private static func arrangement(
        wallTop: CGFloat,
        displayScale: CGFloat,
        height: CGFloat,
        width: CGFloat
    ) -> PaywallPlansLayout.Arrangement {
        layout(wallTop: wallTop, displayScale: displayScale).arrangement(
            height: height,
            width: width,
            upperHeight: upperHeight,
            timelineHeight: timelineHeight,
            lowerHeight: lowerHeight
        )
    }

    /// From the plans' bottom edge down to the timeline's top.
    private static func gapAboveTimeline(_ parts: PaywallPlansLayout.Arrangement) -> CGFloat {
        parts.timelineTop - (parts.upperTop + upperHeight)
    }

    /// From the timeline's bottom edge down to the top of "Cancel anytime".
    private static func gapBelowTimeline(_ parts: PaywallPlansLayout.Arrangement) -> CGFloat {
        parts.lowerTop - (parts.timelineTop + timelineHeight)
    }

    private static func isClose(_ value: CGFloat, _ expected: CGFloat) -> Bool {
        abs(value - expected) < 0.001
    }

    @Test("on a Pro Max the headline hangs Brainrot's gap under the rows, and the timeline sits midway in the room below")
    func headlineHangsUnderTheWallOnATallPhone() {
        // A Pro Max's page, laid out from the screen's top edge, the status bar ending 62 pt down.
        let parts = Self.arrangement(wallTop: 62, displayScale: 3, height: 956, width: 440)
        // "Cancel anytime" on the floor: 956 - 123.
        let lowerTop: CGFloat = 833
        #expect(Self.isClose(parts.lowerTop, lowerTop))
        // The wall may run down to 16 over the headline at its lowest, which is the timeline's
        // and the plans' heights and two least gaps over the floor: 833 - 98 - 248 = 487.
        let wallHeight: CGFloat = 487 - 16 - 62
        #expect(Self.isClose(parts.wallHeight, wallHeight))

        // Its three rows of Brainrot-sized tiles take 291 of that, then the gap widens to 36.
        let wall = CreatureWallLayout(height: wallHeight, width: 440, displayScale: 3)
        #expect(wall.rows == 3)
        let upperTop: CGFloat = 62 + 291 + 36
        #expect(Self.isClose(parts.upperTop, upperTop))

        // The plans end at 637: 196 pt down to "Cancel anytime", less the 68 pt timeline, split
        // evenly either side of it.
        let half: CGFloat = 64
        #expect(Self.isClose(Self.gapAboveTimeline(parts), half))
        #expect(Self.isClose(Self.gapBelowTimeline(parts), half))
    }

    @Test("on a 12 mini the gap under the wall is Brainrot's, and the timeline sits midway in what is left")
    func headlineHangsUnderTheWallOnASmallPhone() {
        // The status bar ends 50 pt down; "Cancel anytime" at 689, the headline at its lowest at
        // 343, so the wall may run to 327.
        let parts = Self.arrangement(wallTop: 50, displayScale: 3, height: 812, width: 375)
        let wallHeight: CGFloat = 277
        #expect(Self.isClose(parts.wallHeight, wallHeight))
        // Rows of 78.33 pt take 251, and 26 are left: 20 widen the gap, and the other 6 go 3 to
        // either side of the timeline.
        let upperTop: CGFloat = 50 + 251 + 36
        #expect(Self.isClose(parts.upperTop, upperTop))
        let half: CGFloat = 15 + 3
        #expect(Self.isClose(Self.gapAboveTimeline(parts), half))
        #expect(Self.isClose(Self.gapBelowTimeline(parts), half))
    }

    @Test("on an iPhone SE there is no room: the parts close up to their least gaps and the tiles shrink")
    func partsCloseUpWithoutRoom() {
        // The status bar ends 20 pt down; "Cancel anytime" at 544, the headline at its lowest at
        // 198.
        let parts = Self.arrangement(wallTop: 20, displayScale: 2, height: 667, width: 375)
        let wallHeight: CGFloat = 162
        #expect(Self.isClose(parts.wallHeight, wallHeight))
        // Three rows of 48.5 pt fill it bar half a point, so the gap is 16.5 and the headline
        // starts as low as it can.
        let wall = CreatureWallLayout(height: wallHeight, width: 375, displayScale: 2)
        #expect(wall.rows == 3)
        let lowest: CGFloat = 198
        #expect(Self.isClose(parts.upperTop, lowest))
        let leastGap: CGFloat = PaywallPlansPage.Metrics.timelineGap
        #expect(Self.isClose(Self.gapAboveTimeline(parts), leastGap))
        #expect(Self.isClose(Self.gapBelowTimeline(parts), leastGap))
    }

    @Test("a page that starts under the navigation bar puts the headline where one from the screen's top edge does")
    func headlineLandsInTheSamePlaceWhereverThePageStarts() {
        // The Pro Max's page again, starting 106 pt down under a 44 pt bar and ending 34 above
        // the bottom: the status bar ends 44 above its top.
        let inset: CGFloat = 106
        let parts = Self.arrangement(wallTop: 62 - inset, displayScale: 3, height: 956 - inset - 34, width: 440)
        // On screen the headline starts where it does on the page that runs edge to edge: the
        // rows hang from the status bar either way. The timeline is still midway.
        let onScreen: CGFloat = 62 + 291 + 36
        #expect(Self.isClose(parts.upperTop + inset, onScreen))
        #expect(Self.isClose(Self.gapAboveTimeline(parts), Self.gapBelowTimeline(parts)))
    }

    @Test("words that leave the wall no rows stand the headline and the plans on the timeline")
    func noRowsStackTheWords() {
        // "Cancel anytime" at 397 and the headline at its lowest at 51: 51 - 16 - 62 is less than
        // nothing.
        let parts = Self.arrangement(wallTop: 62, displayScale: 3, height: 520, width: 440)
        let none: CGFloat = 0
        #expect(Self.isClose(parts.wallHeight, none))
        let stacked: CGFloat = 51
        #expect(Self.isClose(parts.upperTop, stacked))
        let leastGap: CGFloat = PaywallPlansPage.Metrics.timelineGap
        #expect(Self.isClose(Self.gapAboveTimeline(parts), leastGap))
        #expect(Self.isClose(Self.gapBelowTimeline(parts), leastGap))

        // A sliver of water too short for a tile draws none either: 42 pt.
        #expect(CreatureWallLayout(height: 42, width: 440, displayScale: 3).rows == 0)
    }
}
