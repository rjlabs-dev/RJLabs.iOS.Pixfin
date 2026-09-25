import CoreGraphics
import Testing

@testable import Paywall

/// The trial offer's tank takes the room its copy leaves, up to the carousel's own size, in
/// whole device pixels, and gives its room up rather than shrinking to an icon; the page
/// scrolls only where the copy alone outgrows it.
///
/// Every expected value is a typed `CGFloat` local: `#expect` type-checks its two sides apart,
/// so a bare integer literal beside a `CGFloat` compares false however equal the two are.
struct PaywallTrialOfferLayoutTests {

    /// A 6.1-inch phone's carousel tank: a third of its 852 pt screen.
    private static let phoneCarouselSide: CGFloat = 284

    @Test("with room to spare, the tank is the carousel's, so a tapped tank arrives at its own size")
    func tankIsTheCarouselsWhereThereIsRoom() {
        let side = PaywallTrialOfferLayout.tankSide(
            pageHeight: 600,
            copyHeight: 150,
            width: 393,
            maxSide: Self.phoneCarouselSide,
            displayScale: 3
        )
        #expect(side == Self.phoneCarouselSide)
    }

    @Test("copy that runs longer shrinks the tank to the room it leaves")
    func longerCopyShrinksTheTank() {
        // 500 less the copy and three gaps of 24 leaves 208.
        let side = PaywallTrialOfferLayout.tankSide(
            pageHeight: 500,
            copyHeight: 220,
            width: 393,
            maxSide: Self.phoneCarouselSide,
            displayScale: 3
        )
        let expected: CGFloat = 208
        #expect(side == expected)
    }

    @Test("a page narrower than the tank bounds it by the button's margins")
    func narrowPageBoundsTheTank() {
        let side = PaywallTrialOfferLayout.tankSide(
            pageHeight: 900,
            copyHeight: 150,
            width: 200,
            maxSide: Self.phoneCarouselSide,
            displayScale: 2
        )
        let expected: CGFloat = 200 - 2 * PaywallTrialOfferLayout.Metrics.horizontalMargin
        #expect(side == expected)
    }

    @Test("below the smallest tank worth drawing, the tank gives its room up")
    func tooLittleRoomDrawsNoTank() {
        // 400 less the copy and the gaps leaves 108, under the 120 a tank needs.
        let side = PaywallTrialOfferLayout.tankSide(
            pageHeight: 400,
            copyHeight: 220,
            width: 393,
            maxSide: Self.phoneCarouselSide,
            displayScale: 3
        )
        let none: CGFloat = 0
        #expect(side == none)
        // And none at all where there is no creature to draw.
        let noCreature = PaywallTrialOfferLayout.tankSide(
            pageHeight: 900,
            copyHeight: 150,
            width: 393,
            maxSide: 0,
            displayScale: 3
        )
        #expect(noCreature == none)
    }

    /// A particle layer that moves - here, with the pager's slide - has to keep a whole-pixel
    /// size, or its edges round differently frame to frame and its field is re-simulated.
    @Test("the tank's side is a whole number of device pixels", arguments: [2.0, 3.0])
    func tankIsWholePixels(displayScale: Double) {
        let scale = CGFloat(displayScale)
        let side = PaywallTrialOfferLayout.tankSide(
            pageHeight: 523.37,
            copyHeight: 180.11,
            width: 393,
            maxSide: Self.phoneCarouselSide,
            displayScale: scale
        )
        let pixels = side * scale
        #expect(pixels == pixels.rounded(), "\(side) pt at \(scale)x")
        let room: CGFloat = 523.37 - 180.11 - 3 * PaywallTrialOfferLayout.Metrics.spacing
        #expect(side <= room)
        #expect(room - side < 1 / scale)
    }

    @Test("the tank and the copy sit centred in the page as one block")
    func blockIsCentred() {
        let plan = PaywallTrialOfferLayout.plan(
            pageHeight: 600,
            copyHeight: 150,
            width: 393,
            maxSide: Self.phoneCarouselSide,
            displayScale: 3
        )
        let block: CGFloat = Self.phoneCarouselSide + PaywallTrialOfferLayout.Metrics.spacing + 150
        let pageHeight: CGFloat = 600
        #expect(plan.height == pageHeight, "a page that fits reports the page's height, so nothing scrolls")
        #expect(plan.blockTop == (pageHeight - block) / 2)
    }

    @Test("where the copy alone outgrows the page, the tank goes and the page grows to hold the copy")
    func copyThatOutgrowsThePageScrolls() {
        let plan = PaywallTrialOfferLayout.plan(
            pageHeight: 300,
            copyHeight: 400,
            width: 393,
            maxSide: Self.phoneCarouselSide,
            displayScale: 3
        )
        let none: CGFloat = 0
        let spacing = PaywallTrialOfferLayout.Metrics.spacing
        let copyHeight: CGFloat = 400
        #expect(plan.tankSide == none)
        #expect(plan.height == copyHeight + 2 * spacing)
        #expect(plan.blockTop == spacing)
    }
}
