import CoreGraphics
import Testing

@testable import Paywall

@MainActor
struct PaywallPlansLayoutTests {
    private static let headerHeight: CGFloat = 68
    private static let plansHeight: CGFloat = 180
    private static let footerHeight: CGFloat = 123

    private static func layout(statusBarBottom: CGFloat, showsCompanion: Bool) -> PaywallPlansLayout {
        PaywallPlansLayout(
            topInset: max(0, statusBarBottom) + PaywallPlansPage.Metrics.minTopGap,
            plansGap: PaywallPlansPage.Metrics.plansGap,
            showsCompanion: showsCompanion
        )
    }

    private static func isClose(_ value: CGFloat, _ expected: CGFloat) -> Bool {
        abs(value - expected) < 0.001
    }

    @Test("the companion scene takes the space above the plans and the footer stays at the bottom")
    func companionTakesAvailableSpace() {
        let layout = Self.layout(statusBarBottom: 50, showsCompanion: true)
        let parts = layout.arrangement(
            height: 812,
            headerHeight: Self.headerHeight,
            plansHeight: Self.plansHeight,
            footerHeight: Self.footerHeight
        )
        let headerTop: CGFloat = 66
        let headerHeight: CGFloat = 419
        let plansTop: CGFloat = 485
        let footerTop: CGFloat = 689
        #expect(Self.isClose(parts.headerTop, headerTop))
        #expect(Self.isClose(parts.headerHeight, headerHeight))
        #expect(Self.isClose(parts.plansTop, plansTop))
        #expect(Self.isClose(parts.footerTop, footerTop))
    }

    @Test("the general heading, plans and footer stay together in the available space")
    func generalPlansStayTogether() {
        let layout = Self.layout(statusBarBottom: 50, showsCompanion: false)
        let parts = layout.arrangement(
            height: 812,
            headerHeight: Self.headerHeight,
            plansHeight: Self.plansHeight,
            footerHeight: Self.footerHeight
        )
        let headerTop: CGFloat = 241.5
        let plansTop: CGFloat = 309.5
        let footerTop: CGFloat = 513.5
        #expect(Self.isClose(parts.headerTop, headerTop))
        #expect(Self.isClose(parts.headerHeight, Self.headerHeight))
        #expect(Self.isClose(parts.plansTop, plansTop))
        #expect(Self.isClose(parts.footerTop, footerTop))
    }

    // MARK: The page's scale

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

        // Upright, the prices are drawn about as large as the showcase, so the words do not jump.
        let near: CGFloat = 0.02
        #expect(abs(eleven - PaywallShowcasePage.pageScale(width: 834, room: 1076, textGrowth: 1)) < near)
        #expect(Self.isClose(thirteen, PaywallShowcasePage.pageScale(width: 1032, room: 1240, textGrowth: 1)))
    }

    @Test("an iPad on its side draws it as large as its height allows")
    func iPadOnItsSide() {
        // A 13-inch iPad turned: 1000 pt under the status bar, 1.25 times the 800 the page wants.
        let prices = PaywallPlansPage.pageScale(width: 1376, room: 1000, textGrowth: 1)
        let byHeight: CGFloat = 1.25
        #expect(Self.isClose(prices, byHeight))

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

    // MARK: The least height

    @Test("the least height keeps the heading below the status bar")
    func leastHeightKeepsTheHeadlineUnderTheStatusBar() {
        let layout = Self.layout(statusBarBottom: 62, showsCompanion: false)
        let least = layout.leastHeight(
            headerHeight: Self.headerHeight,
            plansHeight: Self.plansHeight,
            footerHeight: Self.footerHeight
        )
        let expected: CGFloat = 473
        #expect(Self.isClose(least, expected))

        let parts = layout.arrangement(
            height: least,
            headerHeight: Self.headerHeight,
            plansHeight: Self.plansHeight,
            footerHeight: Self.footerHeight
        )
        let headerTop: CGFloat = 62 + 16
        #expect(Self.isClose(parts.headerTop, headerTop))
    }

    @Test("the least height keeps only the minimum gap when the status bar is above the page")
    func leastHeightUnderANavigationBar() {
        let layout = Self.layout(statusBarBottom: -40, showsCompanion: false)
        let least = layout.leastHeight(
            headerHeight: Self.headerHeight,
            plansHeight: Self.plansHeight,
            footerHeight: Self.footerHeight
        )
        let expected: CGFloat = 16 + 248 + 24 + 123
        #expect(Self.isClose(least, expected))
    }
}
