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
/// And the page drawn larger on an iPad (`PaywallPlansPage.pageScale`), never on a phone, at about
/// the walk page's scale.
///
/// Every expected value is a typed `CGFloat` local, compared to within a thousandth of a point:
/// `#expect` type-checks its two sides apart, so a bare integer literal beside a `CGFloat`
/// compares false however equal the two are, and the tiles' thirds of a point are only nearly
/// exact in binary.
///
/// On the main actor, as the page's own sizes are: they are members of views.
@MainActor
struct PaywallPlansLayoutTests {

    private static let upperHeight: CGFloat = 248
    private static let timelineHeight: CGFloat = 68
    private static let lowerHeight: CGFloat = 123

    /// The page's own layout, drawn `pageScale` times its phone size, with the status bar ending
    /// `wallTop` down it.
    private static func layout(wallTop: CGFloat, displayScale: CGFloat, pageScale: CGFloat = 1) -> PaywallPlansLayout {
        PaywallPlansLayout(
            wallTop: wallTop,
            wallGap: PaywallPlansPage.Metrics.wallGap * pageScale,
            minWallGap: PaywallPlansPage.Metrics.minWallGap * pageScale,
            timelineGap: PaywallPlansPage.Metrics.timelineGap * pageScale,
            displayScale: displayScale,
            pageScale: pageScale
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

    /// From the plans' bottom edge down to the timeline's top, for plans `upperHeight` tall.
    private static func gapAboveTimeline(
        _ parts: PaywallPlansLayout.Arrangement,
        upperHeight: CGFloat = PaywallPlansLayoutTests.upperHeight
    ) -> CGFloat {
        parts.timelineTop - (parts.upperTop + upperHeight)
    }

    /// From the timeline's bottom edge down to the top of "Cancel anytime", for a timeline
    /// `timelineHeight` tall.
    private static func gapBelowTimeline(
        _ parts: PaywallPlansLayout.Arrangement,
        timelineHeight: CGFloat = PaywallPlansLayoutTests.timelineHeight
    ) -> CGFloat {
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

    // MARK: Drawn larger on an iPad

    @Test("on a 13-inch iPad everything is half as large again, the wall's tiles grown with the page rather than the screen")
    func iPadDrawsThePageHalfAsLargeAgain() {
        // The page at 1.5 on a 13-inch iPad, the status bar ending 32 pt down, its parts half as
        // large again: 372 pt for the headline and the plans, 102 for the timeline, 184.5 for the
        // rest.
        let scale: CGFloat = 1.5
        let upper = Self.upperHeight * scale
        let timeline = Self.timelineHeight * scale
        let lower = Self.lowerHeight * scale
        let parts = Self.layout(wallTop: 32, displayScale: 2, pageScale: scale).arrangement(
            height: 1376,
            width: 1032,
            upperHeight: upper,
            timelineHeight: timeline,
            lowerHeight: lower
        )
        // "Cancel anytime" on the floor: 1376 - 184.5.
        let lowerTop: CGFloat = 1191.5
        #expect(Self.isClose(parts.lowerTop, lowerTop))
        // The headline at its lowest is 1191.5 - 22.5 - 102 - 22.5 - 372 = 672.5, and the wall may
        // run to 24 over it.
        let wallHeight: CGFloat = 672.5 - 24 - 32
        #expect(Self.isClose(parts.wallHeight, wallHeight))

        // Three rows of 137.5 pt tiles 12 apart take 436.5 of it, where tiles sized across the
        // iPad's own width would have been 215.5 - and the gap under them widens to 54.
        let wall = CreatureWallLayout(height: wallHeight, width: 1032, displayScale: 2, scale: scale)
        #expect(wall.rows == 3)
        let tile: CGFloat = 137.5
        #expect(wall.tileHeight == tile)
        let upperTop: CGFloat = 32 + 436.5 + 54
        #expect(Self.isClose(parts.upperTop, upperTop))

        // The plans end at 894.5: 297 pt down to "Cancel anytime", less the 102 pt timeline,
        // split evenly either side of it - a Pro Max's 64, half as large again and a little more.
        let half: CGFloat = 97.5
        #expect(Self.isClose(Self.gapAboveTimeline(parts, upperHeight: upper), half))
        #expect(Self.isClose(Self.gapBelowTimeline(parts, timelineHeight: timeline), half))
    }

    @Test("every phone draws the page at its own size, however tall")
    func phonesDrawThePageAtItsOwnSize() {
        let own: CGFloat = 1
        // A 12 mini, a 17 Pro, a Pro Max and an SE, each with the room under its status bar.
        let phones: [(width: CGFloat, room: CGFloat)] = [(375, 762), (402, 812), (440, 894), (375, 647)]
        for phone in phones {
            #expect(Self.isClose(PaywallPlansPage.pageScale(width: phone.width, room: phone.room, textGrowth: 1), own))
        }
    }

    @Test("a 13-inch iPad draws the page half as large again, and an 11-inch one as large as its width allows")
    func iPadsDrawThePageLarger() {
        // 1032 pt wide with 1344 under its status bar: more than the page grows.
        let thirteen = PaywallPlansPage.pageScale(width: 1032, room: 1344, textGrowth: 1)
        let most: CGFloat = 1.5
        #expect(Self.isClose(thirteen, most))

        // 834 pt wide, 1.39 times the 600 a page grows from; its 1162 pt of room would allow 1.45.
        let eleven = PaywallPlansPage.pageScale(width: 834, room: 1162, textGrowth: 1)
        let byWidth: CGFloat = 834.0 / 600.0
        #expect(Self.isClose(eleven, byWidth))

        // Upright, the width decides both pages' scales, so the prices are drawn exactly as large
        // as the walk page before them, which has 1076 pt above its pinned bar.
        #expect(Self.isClose(eleven, PaywallWalkPage.pageScale(width: 834, room: 1076, textGrowth: 1)))
        #expect(Self.isClose(thirteen, PaywallWalkPage.pageScale(width: 1032, room: 1240, textGrowth: 1)))
    }

    @Test("an iPad on its side draws it as large as its height allows, about as large as the walk page before it")
    func iPadOnItsSide() {
        // A 13-inch iPad turned: 1000 pt under the status bar, 1.25 times the 800 the page wants.
        let prices = PaywallPlansPage.pageScale(width: 1376, room: 1000, textGrowth: 1)
        let byHeight: CGFloat = 1.25
        #expect(Self.isClose(prices, byHeight))

        // The walk page before it has about a hundred points less above its pinned bar, and wants
        // less: its scale lands within two hundredths of this one, so the words do not jump.
        let walk = PaywallWalkPage.pageScale(width: 1376, room: 898, textGrowth: 1)
        let near: CGFloat = 0.02
        #expect(abs(prices - walk) < near)

        // An 11-inch one turned has room for a little over the page's own size.
        let elevenOnItsSide = PaywallPlansPage.pageScale(width: 1194, room: 802, textGrowth: 1)
        let barelyLarger: CGFloat = 802.0 / 800.0
        #expect(Self.isClose(elevenOnItsSide, barelyLarger))
    }

    @Test("a reader whose text is larger already gets less of it, and at the larger accessibility sizes none")
    func largerTextGrowsThePageLess() {
        // The largest standard size sets body text at 23 pt where the default is 17.
        let largest = PaywallPlansPage.pageScale(width: 834, room: 1162, textGrowth: 23.0 / 17.0)
        let less: CGFloat = (834.0 / 600.0) / (23.0 / 17.0)
        #expect(Self.isClose(largest, less))

        // The third accessibility size sets it at 40.
        let accessibility = PaywallPlansPage.pageScale(width: 1032, room: 1344, textGrowth: 40.0 / 17.0)
        let own: CGFloat = 1
        #expect(Self.isClose(accessibility, own))
    }

    @Test("the least the page can be keeps the headline the least gap under the status bar, with no wall")
    func leastHeightKeepsTheHeadlineUnderTheStatusBar() {
        // A Pro Max's page, the status bar ending 62 pt down: the bar, the least gap, the words
        // and the least gaps either side of the timeline. 62 + 16 + 248 + 15 + 68 + 15 + 123.
        let layout = Self.layout(wallTop: 62, displayScale: 3)
        let least = layout.leastHeight(
            upperHeight: Self.upperHeight,
            timelineHeight: Self.timelineHeight,
            lowerHeight: Self.lowerHeight
        )
        let expected: CGFloat = 547
        #expect(Self.isClose(least, expected))

        // Laid out at that height, as a scrolling page is: no room for the wall, and the
        // headline the least gap under the status bar rather than up under it.
        let parts = Self.arrangement(wallTop: 62, displayScale: 3, height: least, width: 440)
        let noWall: CGFloat = 0
        #expect(Self.isClose(parts.wallHeight, noWall))
        let upperTop: CGFloat = 62 + 16
        #expect(Self.isClose(parts.upperTop, upperTop))
        let lowerTop: CGFloat = 547 - 123
        #expect(Self.isClose(parts.lowerTop, lowerTop))
    }

    @Test("under a navigation bar the least the page can be keeps only the least gap at its top")
    func leastHeightUnderANavigationBar() {
        // The standard sheet starts the page under its navigation bar, 40 pt below where the
        // status bar ends: nothing of the bar is on the page to keep clear of.
        let layout = Self.layout(wallTop: -40, displayScale: 3)
        let least = layout.leastHeight(
            upperHeight: Self.upperHeight,
            timelineHeight: Self.timelineHeight,
            lowerHeight: Self.lowerHeight
        )
        let expected: CGFloat = 16 + 248 + 15 + 68 + 15 + 123
        #expect(Self.isClose(least, expected))
    }
}
