import CoreGraphics
import Testing

@testable import Paywall

/// The prices page's hero: the tank takes a share of the width, between its two bounds and in
/// whole device pixels, the words take what it leaves, and the band is as tall as the taller of
/// the two - so it costs about the tank's height on a phone, and the plan rows stay above the
/// pinned bar.
///
/// Every expected value is a typed `CGFloat` local: `#expect` type-checks its two sides apart,
/// so a bare integer literal beside a `CGFloat` compares false however equal the two are.
struct PaywallPlansHeroLayoutTests {

    private typealias Layout = PaywallPlansHeroLayout

    /// The band's width on a 375 pt phone: the page's width less its 20 pt margins.
    private static let smallPhoneWidth: CGFloat = 335

    @Test("the tank is 30% of the width, about 100 pt on a 375 pt phone and 120 on a 440 pt one")
    func tankFollowsTheWidth() {
        let small = Layout.tankSide(forWidth: Self.smallPhoneWidth, displayScale: 3)
        let large = Layout.tankSide(forWidth: 400, displayScale: 3)
        // 100.5 on the 3x grid is 301 pixels.
        let expectedSmall: CGFloat = 301.0 / 3
        let expectedLarge: CGFloat = 120
        #expect(small == expectedSmall)
        #expect(large == expectedLarge)
    }

    @Test("an iPad's width stops the tank at its largest")
    func wideBandCapsTheTank() {
        let side = Layout.tankSide(forWidth: 984, displayScale: 2)
        #expect(side == Layout.Metrics.maxTankSide)
    }

    @Test("a band narrower than any phone keeps the smallest tank")
    func narrowBandFloorsTheTank() {
        let side = Layout.tankSide(forWidth: 200, displayScale: 2)
        #expect(side == Layout.Metrics.minTankSide)
    }

    /// The tank's water is a particle field, and the page scrolls and the pager slides it: a size
    /// between pixels would round differently frame to frame and restart the field.
    @Test("the tank is a whole number of device pixels", arguments: [2.0, 3.0] as [CGFloat])
    func tankIsWholePixels(scale: CGFloat) {
        for width in stride(from: CGFloat(320), through: 700, by: 7.3) {
            let pixels = Layout.tankSide(forWidth: width, displayScale: scale) * scale
            #expect(abs(pixels - pixels.rounded()) < 0.000_001, "\(width) pt at \(scale)x")
        }
    }

    @Test("the words take the width the tank and its gap leave")
    func wordsTakeTheRest() {
        var measured: CGFloat = 0
        let band = Layout.plan(width: Self.smallPhoneWidth, showsTank: true, displayScale: 3) { width in
            measured = width
            return 80
        }
        let expected: CGFloat = Self.smallPhoneWidth - band.tankSide - Layout.Metrics.spacing
        #expect(measured == expected)
        #expect(band.copyWidth == expected)
    }

    @Test("short words leave the band the tank's height")
    func shortWordsLeaveTheTanksHeight() {
        let band = Layout.plan(width: Self.smallPhoneWidth, showsTank: true, displayScale: 3) { _ in 80 }
        #expect(band.height == band.tankSide)
    }

    @Test("words taller than the tank make the band theirs")
    func tallWordsSetTheHeight() {
        let tall: CGFloat = 178
        let band = Layout.plan(width: Self.smallPhoneWidth, showsTank: true, displayScale: 3) { _ in tall }
        #expect(band.height == tall)
        #expect(band.copyHeight == tall)
    }

    /// The accessibility text sizes, where the words need all of the width - and a catalog that
    /// has lost the creature, which draws none either.
    @Test("without the tank the words take the whole width, and nothing is kept for it")
    func noTankGivesTheWordsEverything() {
        let words: CGFloat = 64
        let band = Layout.plan(width: Self.smallPhoneWidth, showsTank: false, displayScale: 3) { _ in words }
        let none: CGFloat = 0
        #expect(band.tankSide == none)
        #expect(band.copyWidth == Self.smallPhoneWidth)
        #expect(band.height == words)
    }
}
