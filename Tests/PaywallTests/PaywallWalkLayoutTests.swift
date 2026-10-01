import CoreGraphics
import Testing

@testable import Paywall

/// The walk page's arrangement (`PaywallWalkLayout`): its four blocks in the middle of the page
/// wherever they fit and never above the status bar, and where they do not fit, the rows
/// scrolling in what the card, the headline and the research leave them - down to about a row and
/// a bit, under which the whole page scrolls instead. And the page drawn larger on an iPad
/// (`PaywallWalkPage.pageScale`), never on a phone.
///
/// The blocks are given round heights rather than measured ones - 269 pt for the card with the
/// tank over it, 53 for the headline, 254 for the rows and 60 for the research, about what an
/// iPhone 12 mini measures in English - since the arrangement is arithmetic on whatever they
/// measure.
///
/// Every expected value is a typed `CGFloat` local, compared to within a thousandth of a point:
/// `#expect` type-checks its two sides apart, so a bare integer literal beside a `CGFloat`
/// compares false however equal the two are.
///
/// On the main actor, as the page's own sizes are: they are members of views.
@MainActor
struct PaywallWalkLayoutTests {

    private static let card: CGFloat = 269
    private static let headline: CGFloat = 53
    private static let rows: CGFloat = 254
    private static let research: CGFloat = 60

    /// The page at its phone size, `height` tall from its top edge to the pinned bar, the status
    /// bar ending `top` down it.
    private static func arrangement(height: CGFloat, top: CGFloat) -> PaywallWalkLayout.Arrangement {
        PaywallWalkLayout(
            height: height,
            top: top,
            margin: PaywallWalkPage.Metrics.verticalMargin,
            spacing: PaywallWalkPage.Metrics.spacing
        )
        .arrangement(card: card, headline: headline, rows: rows, research: research)
    }

    private static func isClose(_ value: CGFloat, _ expected: CGFloat) -> Bool {
        abs(value - expected) < 0.001
    }

    // MARK: Where the blocks go

    @Test("on a 12 mini the rows scroll in what the rest leaves them, and the tank starts under the notch")
    func rowsScrollOnASmallPhone() {
        // The page runs 702 pt from the screen's top edge to the pinned bar, and the status bar
        // ends 50 pt down. The four blocks and their three gaps take 684; under the status bar,
        // less the least margin above and below, there are 644.
        let parts = Self.arrangement(height: 702, top: 50)
        let page: CGFloat = 702
        #expect(Self.isClose(parts.height, page))
        // The tank starts the least margin under the status bar, clear of the notch - where the
        // page laid out from the screen's top edge put it 20 pt down, under the notch.
        let blockTop: CGFloat = 54
        #expect(Self.isClose(parts.blockTop, blockTop))
        // The rows get what the rest leaves: 644 - 269 - 53 - 60 - 48. Two rows and part of the
        // third.
        let rowsHeight: CGFloat = 214
        #expect(Self.isClose(parts.rowsHeight, rowsHeight))
    }

    @Test("on a Pro Max the blocks sit in the middle of the page, as they always have")
    func blocksSitInTheMiddleOfATallPhone() {
        // 846 pt of page, and the 684 of blocks well clear of the status bar's 62 in its middle.
        let parts = Self.arrangement(height: 846, top: 62)
        let page: CGFloat = 846
        #expect(Self.isClose(parts.height, page))
        let middle: CGFloat = 81
        #expect(Self.isClose(parts.blockTop, middle))
        // The rows whole.
        #expect(Self.isClose(parts.rowsHeight, Self.rows))
    }

    @Test("where the middle would lift the tank into the status bar, the blocks start under it instead")
    func blocksStartUnderTheStatusBar() {
        // 764 pt of page: the blocks fit under the status bar's 62, but in the middle of the page
        // they would start 40 pt down, inside it.
        let parts = Self.arrangement(height: 764, top: 62)
        let underTheStatusBar: CGFloat = 66
        #expect(Self.isClose(parts.blockTop, underTheStatusBar))
        // Still whole, and still clear of the pinned bar: they end at 750, over the least margin.
        #expect(Self.isClose(parts.rowsHeight, Self.rows))
        let blocks: CGFloat = 684
        let page: CGFloat = 764
        #expect(parts.blockTop + blocks <= page - PaywallWalkPage.Metrics.verticalMargin)
    }

    @Test("on an SE the rows would have too little to scroll in, so the whole page scrolls, the rows whole")
    func wholePageScrollsWithoutRoomForTheRows() {
        // 555 pt of page, the status bar ending 20 down: the rest leaves the rows 97, under the
        // 101.6 that two fifths of them come to.
        let parts = Self.arrangement(height: 555, top: 20)
        // As tall as the blocks need, so the scroll view around the page scrolls: 20 + 8 + 684.
        let blocksOwn: CGFloat = 712
        #expect(Self.isClose(parts.height, blocksOwn))
        let blockTop: CGFloat = 24
        #expect(Self.isClose(parts.blockTop, blockTop))
        // At their own height, so no scroll view in the page scrolls the same way as the page.
        #expect(Self.isClose(parts.rowsHeight, Self.rows))
    }

    @Test("the rows scroll in as little as two fifths of their height, and no less")
    func rowsScrollDownToTwoFifths() {
        // 561 pt of page leaves them 103, a little over two fifths of 254: they scroll in it.
        let enough = Self.arrangement(height: 561, top: 20)
        let left: CGFloat = 103
        #expect(Self.isClose(enough.rowsHeight, left))
        let page: CGFloat = 561
        #expect(Self.isClose(enough.height, page))

        // 558 leaves them 100, a little under: the whole page scrolls instead.
        let tooLittle = Self.arrangement(height: 558, top: 20)
        #expect(Self.isClose(tooLittle.rowsHeight, Self.rows))
        let shorterPage: CGFloat = 558
        #expect(tooLittle.height > shorterPage)
    }

    @Test("on a 13-inch iPad the larger page still sits in the middle")
    func largerPageSitsInTheMiddleOfAnIPad() {
        // The page drawn half as large again, as a 13-inch iPad draws it: the blocks, the gaps
        // and the margins all half as large again, the blocks a little shorter than a phone's
        // since the wider page wraps its words less. 1264 pt of page under a 24 pt status bar.
        let scale: CGFloat = 1.5
        let layout = PaywallWalkLayout(
            height: 1264,
            top: 24,
            margin: PaywallWalkPage.Metrics.verticalMargin * scale,
            spacing: PaywallWalkPage.Metrics.spacing * scale
        )
        let parts = layout.arrangement(card: 375, headline: 40, rows: 374, research: 57)
        // 918 pt of blocks, with 173 above and below.
        let middle: CGFloat = 173
        #expect(Self.isClose(parts.blockTop, middle))
        let rowsWhole: CGFloat = 374
        #expect(Self.isClose(parts.rowsHeight, rowsWhole))
    }

    // MARK: Drawn larger on an iPad

    @Test("every phone draws the page at its own size, however tall")
    func phonesDrawThePageAtItsOwnSize() {
        let own: CGFloat = 1
        // A 12 mini, a 17 Pro, a Pro Max, and an SE: each room is what is left under its status
        // bar.
        let phones: [(width: CGFloat, room: CGFloat)] = [(375, 652), (402, 702), (440, 784), (375, 535)]
        for phone in phones {
            #expect(Self.isClose(PaywallWalkPage.pageScale(width: phone.width, room: phone.room, textGrowth: 1), own))
        }
    }

    @Test("a 13-inch iPad draws the page half as large again, the most it grows")
    func thirteenInchIPad() {
        // 1032 pt wide with 1240 under its status bar: 1.72 times the page's width and its room,
        // more than the page grows.
        let scale = PaywallWalkPage.pageScale(width: 1032, room: 1240, textGrowth: 1)
        let most: CGFloat = 1.5
        #expect(Self.isClose(scale, most))
    }

    @Test("an 11-inch iPad draws it as large as its width allows")
    func elevenInchIPad() {
        // 834 pt wide, 1.39 times the 600 the page grows from; its 1076 pt of room would allow
        // 1.49.
        let scale = PaywallWalkPage.pageScale(width: 834, room: 1076, textGrowth: 1)
        let byWidth: CGFloat = 834.0 / 600.0
        #expect(Self.isClose(scale, byWidth))
    }

    @Test("an iPad on its side draws it as large as its height allows")
    func iPadOnItsSide() {
        // A 13-inch iPad turned: 898 pt under the status bar, 1.25 times the 720 the page wants.
        let scale = PaywallWalkPage.pageScale(width: 1376, room: 898, textGrowth: 1)
        let byHeight: CGFloat = 898.0 / 720.0
        #expect(Self.isClose(scale, byHeight))

        // An 11-inch one turned has less room than that, and draws the page at its own size.
        let elevenOnItsSide = PaywallWalkPage.pageScale(width: 1210, room: 700, textGrowth: 1)
        let own: CGFloat = 1
        #expect(Self.isClose(elevenOnItsSide, own))
    }

    @Test("a reader whose text is larger already gets less of it, and at the larger accessibility sizes none")
    func largerTextGrowsThePageLess() {
        // The largest standard size sets body text at 23 pt where the default is 17.
        let largest = PaywallWalkPage.pageScale(width: 834, room: 1076, textGrowth: 23.0 / 17.0)
        let less: CGFloat = (834.0 / 600.0) / (23.0 / 17.0)
        #expect(Self.isClose(largest, less))

        // The third accessibility size sets it at 40.
        let accessibility = PaywallWalkPage.pageScale(width: 1032, room: 1240, textGrowth: 40.0 / 17.0)
        let own: CGFloat = 1
        #expect(Self.isClose(accessibility, own))
    }

    @Test("the tank keeps a whole number of points at any scale")
    func tankSideIsWholePoints() {
        // 112 at a phone's size, 156 at an 11-inch iPad's 1.39, 168 at a 13-inch one's 1.5.
        let sides: [(scale: CGFloat, side: CGFloat)] = [(1, 112), (834.0 / 600.0, 156), (1.5, 168)]
        for expected in sides {
            #expect(Self.isClose(PaywallWalkComparisonCard.tankSide(pageScale: expected.scale), expected.side))
        }
    }

    @Test("the bars grow with the page, the stub with them")
    func barsGrowWithThePage() {
        // Half of the 56 pt bar, half as large again; and the 3 pt stub of a day with nothing on
        // it, half as large again too.
        let half: CGFloat = 42
        #expect(Self.isClose(PaywallWalkBars.height(for: 4_000, scale: 8_000, pageScale: 1.5), half))
        let stub: CGFloat = 4.5
        #expect(Self.isClose(PaywallWalkBars.height(for: 0, scale: 8_000, pageScale: 1.5), stub))
    }
}
