import CoreGraphics
import Testing

@testable import Onboarding

/// How the naming page shares out its room (`OnboardingNamingLayout`): the tank takes what
/// the header and the field leave it, up to the carousel's size, shrinks as the keyboard
/// rises, and gives its room up where too little is left to draw one worth seeing - so the
/// field above the keyboard is never what gives way.
///
/// The heights are the ones the page measures on an iPhone 17 Pro at the default text size,
/// rounded: a two-line title over a two-line subtitle, and the field over its counter.
struct OnboardingNamingLayoutTests {

    typealias NamingLayout = OnboardingNamingLayout

    private static let header: CGFloat = 134
    private static let field: CGFloat = 55
    private static let width: CGFloat = 354
    /// The carousel's tank on that phone: a third of an 874 pt screen.
    private static let carouselSide: CGFloat = 291

    private static func side(pageHeight: CGFloat, width: CGFloat = width, displayScale: CGFloat = 3) -> CGFloat {
        NamingLayout.tankSide(
            pageHeight: pageHeight,
            headerHeight: header,
            fieldHeight: field,
            width: width,
            maxSide: carouselSide,
            displayScale: displayScale
        )
    }

    /// The room left under the header and around the field, before the gaps.
    private static let fixed = NamingLayout.Metrics.topPadding + header + NamingLayout.Metrics.headerGap
        + NamingLayout.Metrics.tankGap + field + NamingLayout.Metrics.bottomGap

    @Test("with the keyboard down the tank is the carousel's size, as the reader just saw it")
    func roomyPageDrawsTheCarouselsTank() {
        #expect(Self.side(pageHeight: 646) == Self.carouselSide)
    }

    @Test("as the keyboard rises the tank takes what the header and the field leave it")
    func keyboardShrinksTheTank() {
        // Typed, because `#expect` checks its operands apart: a bare `120` would be an
        // `Int`, and never equal to the `CGFloat` it is compared with.
        let room: CGFloat = 120
        #expect(Self.side(pageHeight: Self.fixed + room) == room)
    }

    /// Where the room left is less than a tank worth drawing - a small phone with the keyboard
    /// up - the tank gives it up, rather than the field being pushed under the keyboard.
    @Test("with too little room the tank gives its room up")
    func tooLittleRoomHidesTheTank() {
        #expect(Self.side(pageHeight: Self.fixed + NamingLayout.Metrics.minTankSide) == NamingLayout.Metrics.minTankSide)
        #expect(Self.side(pageHeight: Self.fixed + NamingLayout.Metrics.minTankSide - 1) == .zero)
        #expect(Self.side(pageHeight: 255) == .zero)
    }

    @Test("the tank is never wider than the page")
    func tankNeverOutgrowsThePage() {
        let narrow: CGFloat = 200
        #expect(Self.side(pageHeight: 1_000, width: narrow) == narrow)
    }

    /// Its water is a particle field, and the pages push sideways: a size between pixels
    /// would round differently frame to frame and re-simulate the field each time.
    @Test("the tank's side is a whole number of device pixels", arguments: [CGFloat(2), CGFloat(3)])
    func tankIsWholePixels(displayScale: CGFloat) {
        let side = Self.side(pageHeight: Self.fixed + 100.4, displayScale: displayScale)
        let pixels = side * displayScale
        #expect(abs(pixels - pixels.rounded()) < 0.000_001)
        #expect(side <= 100.4)
        #expect(side > 100.4 - 1 / displayScale)
    }

    /// Like a question page's rows, the tank and the field sit centred in the room under the
    /// header when there is room to spare.
    @Test("with room to spare the tank and the field are centred under the header")
    func roomyPageCentresTheBlock() {
        let pageHeight: CGFloat = 646
        let plan = NamingLayout.plan(
            pageHeight: pageHeight,
            headerHeight: Self.header,
            fieldHeight: Self.field,
            width: Self.width,
            maxSide: Self.carouselSide,
            displayScale: 3
        )
        let block = plan.tankSide + NamingLayout.Metrics.tankGap + plan.fieldHeight
        let below = plan.height - NamingLayout.Metrics.topPadding - plan.headerHeight - plan.gapAboveBlock - block
        #expect(plan.height == pageHeight)
        #expect(abs(plan.gapAboveBlock - below) < 0.001)
    }

    /// At the largest text sizes the header alone can outgrow the page. The tank goes, the
    /// field keeps its place under the header, and the page grows to hold it and scrolls.
    @Test("a page its header outgrows drops the tank and grows to scroll, keeping every gap")
    func tallHeaderGrowsThePage() {
        let plan = NamingLayout.plan(
            pageHeight: 344,
            headerHeight: 400,
            fieldHeight: 90,
            width: Self.width,
            maxSide: Self.carouselSide,
            displayScale: 3
        )
        #expect(plan.tankSide == .zero)
        #expect(plan.gapAboveBlock == NamingLayout.Metrics.headerGap)
        #expect(plan.height == NamingLayout.Metrics.topPadding + 400 + NamingLayout.Metrics.headerGap + 90 + NamingLayout.Metrics.bottomGap)
    }

    @Test("with no companion there is no tank, however much room")
    func noCompanionDrawsNoTank() {
        #expect(NamingLayout.tankSide(
            pageHeight: 646,
            headerHeight: Self.header,
            fieldHeight: Self.field,
            width: Self.width,
            maxSide: 0,
            displayScale: 3
        ) == .zero)
    }
}
