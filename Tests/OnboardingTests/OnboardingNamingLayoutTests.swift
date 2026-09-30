import CoreGraphics
import CreatureCarousel
import Testing

@testable import Onboarding

/// How the naming page shares out its room (`OnboardingNamingLayout`): the creature is drawn at
/// the size the carousel drew it at, takes what the header and the field leave it, shrinks at its
/// own proportions as the keyboard rises, and gives its room up where too little is left to draw
/// one worth seeing - so the field above the keyboard is never what gives way.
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

    /// A round creature and a long, flat one, each a whole power of two, so every share of
    /// them the room tests take comes out exact.
    private static let round = CGSize(width: 256, height: 256)
    private static let flat = CGSize(width: 256, height: 64)

    /// The room left under the header and around the field, before the gaps.
    private static let fixed = NamingLayout.Metrics.topPadding + header + NamingLayout.Metrics.headerGap
        + NamingLayout.Metrics.creatureGap + field + NamingLayout.Metrics.bottomGap

    private static func drawn(_ creature: CGSize, pageHeight: CGFloat, width: CGFloat = width) -> CGSize {
        NamingLayout.drawnCreature(
            pageHeight: pageHeight,
            headerHeight: header,
            fieldHeight: field,
            width: width,
            creature: creature
        )
    }

    /// The creature the reader tapped arrives at the size they tapped it: its sprite fitted into
    /// the water the carousel's tank leaves around its creature, at the sprite's own proportions.
    @Test("a creature is the size the carousel drew it at, fitted into the water around it in its tank")
    func carouselsSize() {
        let box = Self.carouselSide * CreatureCarouselRoster.creatureFrame.width
        let square = NamingLayout.creatureSize(forSprite: CGSize(width: 800, height: 800), carouselTankSide: Self.carouselSide)
        #expect(abs(square.width - box) < 0.001)
        #expect(abs(square.height - box) < 0.001)

        let long = NamingLayout.creatureSize(forSprite: CGSize(width: 1_200, height: 300), carouselTankSide: Self.carouselSide)
        #expect(abs(long.width - box) < 0.001)
        #expect(abs(long.height - box / 4) < 0.001)

        #expect(NamingLayout.creatureSize(forSprite: .zero, carouselTankSide: Self.carouselSide) == .zero)
        #expect(NamingLayout.creatureSize(forSprite: CGSize(width: 800, height: 800), carouselTankSide: 0) == .zero)
    }

    @Test("with the keyboard down the creature keeps its size, as the reader just saw it")
    func roomyPageDrawsTheWholeCreature() {
        let creature = NamingLayout.creatureSize(forSprite: CGSize(width: 800, height: 800), carouselTankSide: Self.carouselSide)
        #expect(Self.drawn(creature, pageHeight: 646) == creature)
        #expect(Self.drawn(Self.flat, pageHeight: 646) == Self.flat)
    }

    @Test("as the keyboard rises the creature takes what the header and the field leave it, at its own proportions")
    func keyboardShrinksTheCreature() {
        // Typed, because `#expect` checks its operands apart: a bare `120` would be an
        // `Int`, and never equal to the `CGFloat` it is compared with.
        let room: CGFloat = 120
        #expect(Self.drawn(Self.round, pageHeight: Self.fixed + room) == CGSize(width: room, height: room))
        // A flat creature is only as tall as its proportions make it, so the same room leaves
        // it whole.
        #expect(Self.drawn(Self.flat, pageHeight: Self.fixed + room) == Self.flat)
    }

    /// Where the room left is less than a creature worth drawing - a small phone with the
    /// keyboard up - the creature gives it up, rather than the field being pushed under the
    /// keyboard.
    @Test("with too little room the creature gives its room up")
    func tooLittleRoomHidesTheCreature() {
        let least = NamingLayout.Metrics.minimumLongestEdge
        #expect(Self.drawn(Self.round, pageHeight: Self.fixed + least) == CGSize(width: least, height: least))
        #expect(Self.drawn(Self.round, pageHeight: Self.fixed + least - 1) == .zero)
        #expect(Self.drawn(Self.round, pageHeight: 255) == .zero)
    }

    @Test("the creature is never wider than the page")
    func creatureNeverOutgrowsThePage() {
        let narrow: CGFloat = 200
        #expect(Self.drawn(Self.flat, pageHeight: 1_000, width: narrow) == CGSize(width: narrow, height: 50))
    }

    /// Like a question page's rows, the creature and the field sit centred in the room under
    /// the header when there is room to spare.
    @Test("with room to spare the creature and the field are centred under the header")
    func roomyPageCentresTheBlock() {
        let pageHeight: CGFloat = 646
        let plan = NamingLayout.plan(
            pageHeight: pageHeight,
            headerHeight: Self.header,
            fieldHeight: Self.field,
            width: Self.width,
            creature: Self.round
        )
        let block = plan.creature.height + NamingLayout.Metrics.creatureGap + plan.fieldHeight
        let below = plan.height - NamingLayout.Metrics.topPadding - plan.headerHeight - plan.gapAboveBlock - block
        #expect(plan.creature == Self.round)
        #expect(plan.height == pageHeight)
        #expect(abs(plan.gapAboveBlock - below) < 0.001)
    }

    /// The block decides where the field goes, and the creature is drawn midway between the
    /// header and the field, rather than sitting on the field with the spare room above it.
    @Test("the creature is centred between the header and the field")
    func creatureCentredBetweenHeaderAndField() {
        let plan = NamingLayout.plan(
            pageHeight: 1_000,
            headerHeight: Self.header,
            fieldHeight: Self.field,
            width: Self.width,
            creature: Self.round
        )
        let fieldTop = plan.gapAboveBlock + plan.creature.height + NamingLayout.Metrics.creatureGap
        let below = fieldTop - plan.gapAboveCreature - plan.creature.height
        #expect(plan.creature == Self.round)
        #expect(abs(plan.gapAboveCreature - below) < 0.001)
        #expect(plan.gapAboveCreature > NamingLayout.Metrics.creatureGap)
    }

    /// A creature shrunk to the room left fills the page exactly, and rounding can put the block
    /// a hair past it. That is not a page with anything to scroll, and a page that scrolls clips
    /// the creature's bubbles at the top band.
    @Test("a creature filling the room left leaves the page its own height, which does not scroll")
    func filledPageDoesNotScroll() {
        let pageHeight = Self.fixed + 100.3
        let plan = NamingLayout.plan(
            pageHeight: pageHeight,
            headerHeight: Self.header,
            fieldHeight: Self.field,
            width: Self.width,
            creature: Self.round
        )
        #expect(plan.creature.height > 0)
        #expect(plan.height == pageHeight)
        #expect(!NamingLayout.scrolls(contentHeight: plan.height, pageHeight: pageHeight))
    }

    /// At the largest text sizes the header alone can outgrow the page. The creature goes, the
    /// field keeps its place under the header, and the page grows to hold it and scrolls.
    @Test("a page its header outgrows drops the creature and grows to scroll, keeping every gap")
    func tallHeaderGrowsThePage() {
        let plan = NamingLayout.plan(
            pageHeight: 344,
            headerHeight: 400,
            fieldHeight: 90,
            width: Self.width,
            creature: Self.round
        )
        #expect(plan.creature == .zero)
        #expect(plan.gapAboveBlock == NamingLayout.Metrics.headerGap)
        #expect(plan.gapAboveCreature == plan.gapAboveBlock)
        #expect(plan.height == NamingLayout.Metrics.topPadding + 400 + NamingLayout.Metrics.headerGap + 90 + NamingLayout.Metrics.bottomGap)
        #expect(NamingLayout.scrolls(contentHeight: plan.height, pageHeight: 344))
    }

    /// The layout reports the viewport's own height whenever the page fits, so only content past
    /// it by more than a rounding error is a page that scrolls - and clips.
    @Test("a page scrolls only when its content is past the viewport by more than a rounding error")
    func scrollsOnlyPastTheViewport() {
        let pageHeight: CGFloat = 600
        #expect(!NamingLayout.scrolls(contentHeight: pageHeight, pageHeight: pageHeight))
        #expect(!NamingLayout.scrolls(contentHeight: pageHeight + 0.4, pageHeight: pageHeight))
        #expect(NamingLayout.scrolls(contentHeight: pageHeight + 1, pageHeight: pageHeight))
    }

    @Test("with no companion there is no creature, however much room")
    func noCompanionDrawsNoCreature() {
        #expect(Self.drawn(.zero, pageHeight: 646) == .zero)
    }
}
