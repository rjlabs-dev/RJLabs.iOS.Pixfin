import CoreGraphics
import Testing

@testable import Diver

/// The diver's wide-page rule (`DiverSizing`): a phone keeps each screen's own size for the
/// diver; a page 600 pt wide or more grows it to 40% of the page's width, up to 420 pt, never
/// below the screen's own size.
struct DiverSizingTests {

    @Test("A phone, however large, keeps the screen's own size", arguments: [CGFloat(320), 393, 440])
    func phone(page: CGFloat) {
        #expect(DiverSizing.canvasWidth(phoneWidth: 150, pageWidth: page) == 150)
        #expect(DiverSizing.growth(phoneWidth: 150, pageWidth: page) == 0)
    }

    @Test("An iPad grows the diver to its share of the page", arguments: [CGFloat(744), 820, 1032])
    func iPad(page: CGFloat) {
        let canvas = DiverSizing.canvasWidth(phoneWidth: 150, pageWidth: page)
        #expect(canvas == min(page * DiverSizing.widePageShare, DiverSizing.maxWidth))
        #expect(DiverSizing.growth(phoneWidth: 150, pageWidth: page) == canvas - 150)
    }

    @Test("The diver is never drawn wider than the largest")
    func capped() {
        #expect(DiverSizing.canvasWidth(phoneWidth: 150, pageWidth: 2000) == DiverSizing.maxWidth)
    }

    @Test("The tank's share and cap draw its buddy bigger than the tour's", arguments: [CGFloat(744), 990, 1336])
    func tank(page: CGFloat) {
        let tank = DiverSizing.canvasWidth(
            phoneWidth: 150, pageWidth: page, share: DiverSizing.tankPageShare, maxWidth: DiverSizing.tankMaxWidth
        )
        #expect(tank == min(page * DiverSizing.tankPageShare, DiverSizing.tankMaxWidth))
        #expect(tank > DiverSizing.canvasWidth(phoneWidth: 150, pageWidth: page))
    }

    @Test("A screen's own size larger than the page's share is kept")
    func neverShrinks() {
        #expect(DiverSizing.canvasWidth(phoneWidth: 400, pageWidth: 700) == 400)
    }
}
