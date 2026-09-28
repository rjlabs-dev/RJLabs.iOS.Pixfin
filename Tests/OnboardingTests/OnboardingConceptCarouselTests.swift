import AppDependencies
import AppTesting
import CreatureSimulation
import Foundation
import Models
import Progression
import SharedUI
import SwiftUI
import Testing

@testable import Onboarding

/// Page one's drawn iPhone as numbers: the slides it turns through, the wheel it turns on, the
/// layout that sizes it, and the example reader its screens show.
///
/// The turning itself is an effect the reducer tests drive on a test clock, and what the phone
/// looks like is the snapshot suite's. What neither can say is that the phones either side of
/// the one on screen are off the page on every screen the tour runs on, or that the words and
/// the buttons still leave the phone room on the smallest phone in every language. Those are
/// the assertions here.
@MainActor
struct OnboardingConceptCarouselTests {

    // MARK: Slides

    /// The wheel only ever turns forward by itself, but a VoiceOver swipe can turn it back past
    /// the first slide, so a negative count has to land on a slide too.
    @Test("the slide after any number of turns, forward or back, wraps round the three")
    func slidesWrapBothWays() {
        let slides = OnboardingConceptSlide.allCases
        #expect(slides == [.tank, .plan, .collection])
        for turns in -7...7 {
            let expected = slides[((turns % slides.count) + slides.count) % slides.count]
            #expect(OnboardingConceptSlide(turns: turns) == expected, "\(turns) turns")
        }
        #expect(OnboardingConceptSlide(turns: -1) == .collection)
        #expect(OnboardingConceptSlide(turns: 3) == .tank)
    }

    // MARK: The wheel

    /// The phone on screen is upright, the next is a spacing clockwise and the last one
    /// counterclockwise, so a turn swings the phone on screen out to the left and brings the
    /// next in from the right. Only those three are drawn.
    @Test("a turn swings the phone on screen out to the left and the next in from the right")
    func turnsSwingLeftToRight() {
        #expect(OnboardingConceptCarousel.renderedTurns(around: 5) == 4...6)
        let spacing = OnboardingConceptCarousel.spacingDegrees
        #expect(OnboardingConceptCarousel.angle(ofTurn: 5, at: 5).degrees == 0.0)
        #expect(OnboardingConceptCarousel.angle(ofTurn: 6, at: 5).degrees == spacing)
        #expect(OnboardingConceptCarousel.angle(ofTurn: 4, at: 5).degrees == -spacing)
        // After the turn, the phone that was on screen is the last one, and the next is upright.
        #expect(OnboardingConceptCarousel.angle(ofTurn: 5, at: 6).degrees == -spacing)
        #expect(OnboardingConceptCarousel.angle(ofTurn: 6, at: 6).degrees == 0.0)
    }

    /// The phones either side of the one on screen are drawn all the time, so at rest they have
    /// to be clear of the page, with a margin, on every screen the tour runs on: the phones, an
    /// SE's short one, the iPads either way up, and an iPad's sheet. Checked with the phone at
    /// the smallest the layout draws it and at the largest the page's width allows.
    @Test(
        "at rest, the phones either side of the one on screen are off the page",
        arguments: [CGFloat(375), 390, 402, 440, 540, 704, 744, 834, 1024, 1032, 1210, 1376]
    )
    func neighboursRestOffThePage(pageWidth: CGFloat) {
        let margin = OnboardingConceptCarousel.edgeMargin
        for height in [OnboardingConceptLayout.Metrics.minimumPhoneHeight, Self.largestPhoneHeight(pageWidth: pageWidth)] {
            let phone = OnboardingConceptCarousel.phoneSize(forHeight: height)
            let next = Self.neighbourSpan(phone: phone, pageWidth: pageWidth, clockwise: true)
            let last = Self.neighbourSpan(phone: phone, pageWidth: pageWidth, clockwise: false)
            #expect(next.lowerBound >= pageWidth + margin - 0.001, "the next phone shows on a \(pageWidth) pt page at \(height) pt")
            #expect(last.upperBound <= -margin + 0.001, "the last phone shows on a \(pageWidth) pt page at \(height) pt")
        }
    }

    /// The hub sits `hubRatio` phone heights below the phone, which is the reference's swing,
    /// and only goes further down where that would leave a neighbour on the page.
    @Test("the hub stays at the reference's depth on a phone tall for its page, and goes deeper on an iPad")
    func hubMovesOnlyWhereItMust() {
        let ratio = OnboardingConceptCarousel.hubRatio

        // A 6.3-inch phone, its phone half its screen: the reference's swing.
        let tall = OnboardingConceptCarousel.phoneSize(forHeight: 437)
        #expect(abs(OnboardingConceptCarousel.hubDistance(phone: tall, pageWidth: 402) - ratio * tall.height) < 0.001)

        // A 13-inch iPad in portrait, the phone half its screen: deeper, to clear the edge.
        let iPad = OnboardingConceptCarousel.phoneSize(forHeight: 688)
        #expect(OnboardingConceptCarousel.hubDistance(phone: iPad, pageWidth: 1032) > ratio * iPad.height)

        // Never shallower than the ratio, however narrow the page.
        let narrow = OnboardingConceptCarousel.phoneSize(forHeight: 300)
        #expect(OnboardingConceptCarousel.hubDistance(phone: narrow, pageWidth: 100) >= ratio * narrow.height)
    }

    @Test("the hub is centred across the phone, its distance below the phone's middle")
    func hubAnchorSitsBelowThePhone() {
        let phone = OnboardingConceptCarousel.phoneSize(forHeight: 400)
        let anchor = OnboardingConceptCarousel.hubAnchor(phone: phone, hubDistance: 480)
        #expect(anchor.x == 0.5)
        #expect(abs(anchor.y - (0.5 + 480.0 / 400)) < 0.000_1)
        // No phone: rotate about its middle rather than divide by nothing.
        #expect(OnboardingConceptCarousel.hubAnchor(phone: .zero, hubDistance: 480) == .center)
    }

    @Test("the phone keeps the drawn iPhone's proportions at any height")
    func phoneKeepsItsProportions() {
        let drawing = PhoneMockupGeometry.size
        for height in [CGFloat(220), 327, 478, 688] {
            let phone = OnboardingConceptCarousel.phoneSize(forHeight: height)
            #expect(phone.height == height)
            #expect(abs(phone.width / phone.height - drawing.width / drawing.height) < 0.000_1)
        }
    }

    // MARK: The layout

    /// The phone takes what the words, the dots and their gaps leave, up into the empty band
    /// above the page, and is centred in it.
    @Test("the phone is centred in the room above the dots, and the dots and words stack under it")
    func phoneIsCentredInItsRoom() {
        let metrics = OnboardingConceptLayout.Metrics.self
        let plan = OnboardingConceptLayout.plan(
            pageSize: CGSize(width: 402, height: 640),
            copyHeight: 118,
            fullScreenHeight: 874
        )
        #expect(plan.showsPhone)
        #expect(plan.copyTop == 640 - metrics.bottomGap - 118)
        #expect(plan.dotsTop == plan.copyTop - metrics.dotsGap - metrics.dotsHeight)
        let above = plan.phoneTop + metrics.topRise
        let below = plan.dotsTop - metrics.phoneGap - (plan.phoneTop + plan.phoneHeight)
        #expect(abs(above - below) < 0.001, "\(above) pt above the phone, \(below) pt below it")
        #expect(above >= -0.001)
    }

    /// The phone takes at most half the screen, however much room the page has, and is never
    /// drawn bigger than the drawing it is scaled from.
    @Test("the phone takes at most half the screen, and never grows past its drawing")
    func phoneIsCapped() {
        let tallPhone = OnboardingConceptLayout.plan(
            pageSize: CGSize(width: 440, height: 720),
            copyHeight: 110,
            fullScreenHeight: 956
        )
        #expect(tallPhone.phoneHeight == 956 * OnboardingConceptLayout.Metrics.screenShare)

        let window = OnboardingConceptLayout.plan(
            pageSize: CGSize(width: 1600, height: 2400),
            copyHeight: 110,
            fullScreenHeight: 2600
        )
        #expect(window.phoneHeight == PhoneMockupGeometry.size.height)
    }

    /// Too little room for a phone anybody could read, and the page shows the words alone, with
    /// the ground's crest above the dots' place rather than across a phone.
    @Test("below its minimum the phone is dropped, not squeezed")
    func phoneDropsBelowItsMinimum() {
        let metrics = OnboardingConceptLayout.Metrics.self
        let plan = OnboardingConceptLayout.plan(
            pageSize: CGSize(width: 375, height: 330),
            copyHeight: 118,
            fullScreenHeight: 667
        )
        #expect(!plan.showsPhone)
        #expect(plan.phoneHeight.isZero)
        #expect(plan.crestTop == plan.dotsTop - metrics.crestAboveDots)
    }

    /// The crest crosses the phone a quarter of the way up from its foot, and the ground runs on
    /// from there past the foot of the screen, under the pinned bar and the home indicator.
    @Test("the ground's crest crosses the phone near its foot, and the ground runs past the screen's foot")
    func groundCrossesThePhone() {
        let plan = OnboardingConceptLayout.plan(
            pageSize: CGSize(width: 402, height: 640),
            copyHeight: 118,
            fullScreenHeight: 874
        )
        #expect(plan.crestTop > plan.phoneTop)
        #expect(plan.crestTop < plan.phoneTop + plan.phoneHeight)
        #expect(abs(plan.crestTop - (plan.phoneTop + plan.phoneHeight * OnboardingConceptLayout.Metrics.crestShare)) < 0.001)
        #expect(abs(plan.crestTop + plan.groundHeight - (640 + 874)) < 0.001)
    }

    /// The crest peaks on its frame's top edge at the middle and meets both sides, so the ground
    /// is exactly as wide as the page and never paints over the page sliding in beside it.
    @Test("the crest fills its frame edge to edge and peaks on its top edge", arguments: [CGFloat(375), 440, 1032])
    func crestFillsItsFrame(width: CGFloat) {
        let rect = CGRect(x: 0, y: 100, width: width, height: 500)
        let bounds = OnboardingConceptCrest().path(in: rect).cgPath.boundingBoxOfPath
        #expect(abs(bounds.minX - rect.minX) < 0.001)
        #expect(abs(bounds.maxX - rect.maxX) < 0.001)
        #expect(abs(bounds.minY - rect.minY) < 0.001)
        #expect(abs(bounds.maxY - rect.maxY) < 0.001)
        // A tenth of the width on a phone, held on a wide page.
        #expect(OnboardingConceptCrest.sagitta(forWidth: width) == min(width * 0.1, 64))
    }

    // MARK: The example reader

    /// The first screen is the placement page's tank - page one's betta a stage short of grown,
    /// four days into a first tank - and its walk is the plan's goal for today on the second.
    @Test("page one's screens tell one story: the betta's tank, its walk as today's goal, a plan half way")
    func sampleTellsOneStory() throws {
        let snapshot = OnboardingConceptSample.tank
        let tank = try #require(snapshot.tank)
        let species = tank.companionSpecies
        #expect(species.id == OnboardingShowcase.pageOneSpeciesID)
        #expect(tank.journeyID == BundledJourneyRepository.JourneyID.quietPond)
        #expect(!tank.isCompleted)
        #expect(snapshot.stageIndex == species.stageCount - 2, "the betta is drawn at stage \(snapshot.stageIndex)")
        #expect(snapshot.dayNumber == 4)

        let walk = try #require(snapshot.dailyWalk)
        #expect(OnboardingConceptSample.walk == walk)
        #expect(!walk.isMet)
        #expect(OnboardingConceptSample.planTodayGoal == walk.goal)
        #expect(OnboardingConceptSample.planStartGoal < OnboardingConceptSample.planTodayGoal)
        #expect(abs(OnboardingConceptSample.planFraction - 0.5) < 0.000_1)

        let week = OnboardingConceptSample.week
        #expect(week.count == 7)
        #expect(week.filter { $0.isToday }.count == 1)
        let today = try #require(week.first { $0.isToday })
        #expect(abs(today.fraction - walk.fraction) < 0.000_1)
        #expect(today.isMet == walk.isMet)
        // A met day is a full ring and nothing short of one is met.
        for day in week {
            #expect(day.isMet == (day.fraction >= 1))
        }
        // No more goals met this week than since the plan started.
        #expect(week.filter { $0.isMet }.count <= OnboardingConceptSample.goalsMet)
    }

    /// The Gallery's grid is the catalog, biome by biome in the order every surface draws them,
    /// so the phone's first nine tiles are the app's own first nine.
    @Test("the Gallery on page one's phone is the catalog's first nine, some raised and some not")
    func sampleGalleryIsTheCatalogsFirstNine() {
        let repository = BundledSpeciesRepository()
        let grid = SpeciesTheme.allCases.flatMap { repository.species(in: $0) }
        let tiles = OnboardingConceptSample.galleryTiles
        #expect(tiles.count == 9)
        #expect(tiles.map { $0.species } == Array(grid.prefix(9)))
        let raised = tiles.filter { $0.isCollected }.count
        #expect(raised > 0 && raised < tiles.count)
        #expect(raised <= OnboardingConceptSample.speciesCollected)
        #expect(OnboardingConceptSample.speciesCollected < OnboardingConceptSample.speciesTotal)
        #expect(OnboardingConceptSample.speciesTotal == repository.allSpecies().count)
    }

    /// The line under the tank's walk is the tank's own projection for this tank and walk: the
    /// betta is 8,000 steps short of grown, finishing today's walk leaves 6,400 of them, and
    /// tomorrow's goal is 6,400.
    @Test("the tank on page one's phone promises what the tank would: the betta grows up tomorrow")
    func sampleProjectionGrowsUpTomorrow() throws {
        let projection = try #require(OnboardingConceptSample.projection)
        #expect(projection == DailyWalkProjection(milestone: .growsUp, daysFromToday: 1))
    }

    /// The betta rests where the tank would rest it on this screen: halfway down the water
    /// between the top row and the steps panel, at the tank's own size, centred across.
    @Test("the betta on page one's phone rests in the tank's band, at the tank's size")
    func tankCreatureRestsInTheBand() {
        let screen = PhoneMockupGeometry.screen
        let frame = OnboardingConceptTankScreen.creatureFrame
        let side = CreatureShowcaseView.tankCreatureLongestEdge(onScreenOfSize: screen)
        let chrome = OnboardingConceptTankScreen.Chrome.self
        #expect(abs(frame.width * screen.width - side) < 0.000_1)
        #expect(abs(frame.height * screen.height - side) < 0.000_1)
        #expect(abs(frame.midX - 0.5) < 0.000_1)
        #expect(abs(frame.midY * screen.height - (chrome.topRowBottom + chrome.panelTop) / 2) < 0.000_1)
        // The whole square is water: below the top row and above the panel.
        #expect(frame.minY * screen.height > chrome.topRowBottom)
        #expect(frame.maxY * screen.height < chrome.panelTop)
    }

    // MARK: Fit

    /// The words reserve the tallest slide's height, so nothing under them or above them jumps as
    /// the wheel turns.
    @Test("the words are the same height on every slide", arguments: SnapshotLanguage.allCases)
    func wordsKeepOneHeight(language: SnapshotLanguage) throws {
        let heights = try (0..<OnboardingConceptSlide.allCases.count).map { turns in
            try #require(Self.idealHeight(width: 375, language: language) { ConceptCopyHost(turns: turns) })
        }
        #expect(Set(heights).count == 1, "In \(language.label) the words change height as the wheel turns: \(heights)")
    }

    /// On the first launch on the smallest phone the tour runs on, the words and the buttons
    /// under them leave the phone its minimum in every language, so no reader meets the page
    /// without its phone. Measured inside the shell's column, its top band and pinned bar
    /// included, since those are what the page shares the screen with.
    ///
    /// **The Settings replay is left out**: its sheet is shorter, and dropping the phone there is
    /// the layout's rule rather than a failure.
    @Test("the words and buttons leave the phone room on an SE-sized phone's first launch, in every language",
          arguments: SnapshotLanguage.allCases)
    func phoneFitsOnAnSE(language: SnapshotLanguage) throws {
        let screen = CGSize(width: 375, height: 667)
        // The whole screen under its 20 pt status bar, with no home indicator.
        let column = CGSize(width: screen.width, height: screen.height - 20)
        let page = try #require(Self.pageSize(column: column, language: language))
        let copy = try #require(Self.idealHeight(width: page.width, language: language) { ConceptCopyHost(turns: 0) })
        let plan = OnboardingConceptLayout.plan(pageSize: page, copyHeight: copy, fullScreenHeight: screen.height)
        #expect(
            plan.showsPhone,
            "In \(language.label) the page is \(page.height) pt and its words \(copy) pt, which leaves the phone \(plan.phoneHeight) pt"
        )
    }

    // MARK: Helpers

    /// The tallest the layout draws the phone on a page `pageWidth` wide: the drawing's own
    /// height, or what the page's margins leave for its width.
    private static func largestPhoneHeight(pageWidth: CGFloat) -> CGFloat {
        let drawing = PhoneMockupGeometry.size
        let byWidth = (pageWidth - 2 * OnboardingConceptLayout.Metrics.sideMargin) * drawing.height / drawing.width
        return min(drawing.height, byWidth)
    }

    /// How far across the wheel's frame the phone `spacing` round the wheel reaches at rest,
    /// clockwise for the next phone and counterclockwise for the last: its corners, turned about
    /// the hub straight below the middle of the phone on screen, which is centred on the page.
    private static func neighbourSpan(phone: CGSize, pageWidth: CGFloat, clockwise: Bool) -> ClosedRange<CGFloat> {
        let hub = OnboardingConceptCarousel.hubDistance(phone: phone, pageWidth: pageWidth)
        let angle = CGFloat((clockwise ? 1.0 : -1.0) * OnboardingConceptCarousel.spacing.radians)
        let corners: [(CGFloat, CGFloat)] = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        let xs = corners.map { corner -> CGFloat in
            // The corner from the hub, which is `hub` below the phone's middle.
            let dx = corner.0 * phone.width / 2
            let dy = corner.1 * phone.height / 2 - hub
            // Clockwise on a screen whose y runs down.
            return pageWidth / 2 + dx * cos(angle) - dy * sin(angle)
        }
        return xs.min()!...xs.max()!
    }

    /// The page page one gets inside the shell's column on a screen `column` big, in `language`:
    /// its top band, which page one draws nothing in, and its pinned bar holding Get started with
    /// the restore link under it, which is what a new reader's first launch draws.
    private static func pageSize(column: CGSize, language: SnapshotLanguage) -> CGSize? {
        let recorder = SizeRecorder()
        let renderer = ImageRenderer(
            content: OnboardingShellColumn(
                topBar: OnboardingTopBar.Model(showsChrome: false, position: 1, count: 4, isBackEnabled: true),
                onBack: {},
                page: { PageSizeProbe(recorder: recorder) { Color.clear } },
                bar: { OnboardingConceptControls(link: .restore) }
            )
            .frame(width: column.width, height: column.height)
            .snapshotLanguage(language)
        )
        // Rendering is what runs the layout the probe records.
        _ = renderer.uiImage
        return recorder.size
    }

    /// The height `content` asks for at `width` in `language`, with no height to go by: the
    /// question page one's layout asks its words.
    private static func idealHeight<Content: View>(
        width: CGFloat,
        language: SnapshotLanguage,
        @ViewBuilder content: () -> Content
    ) -> CGFloat? {
        let recorder = SizeRecorder()
        let renderer = ImageRenderer(
            content: IdealHeightProbe(recorder: recorder) {
                content()
            }
            .frame(width: width)
            .snapshotLanguage(language)
        )
        _ = renderer.uiImage
        return recorder.size?.height
    }
}

// MARK: - Measuring

/// Page one's words for the slide `turns` turns in, with the VoiceOver focus binding they take.
private struct ConceptCopyHost: View {

    let turns: Int
    @AccessibilityFocusState var focusedStep: OnboardingFeature.Step?

    init(turns: Int) {
        self.turns = turns
    }

    var body: some View {
        OnboardingConceptCopy(turns: turns, focusedStep: $focusedStep, onStep: { _ in })
    }
}

/// Offers its content the width it is given and no height, the question page one's layout asks
/// its words, and keeps the answer.
private struct IdealHeightProbe: Layout {

    let recorder: SizeRecorder

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
        recorder.size = size
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        for subview in subviews {
            subview.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
        }
    }
}

/// Takes whatever it is offered and keeps the size it is finally placed at: the page's share of
/// the shell's column.
private struct PageSizeProbe: Layout {

    let recorder: SizeRecorder

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        recorder.size = bounds.size
        for subview in subviews {
            subview.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
        }
    }
}

/// Where a probe writes its answer. A reference, because a `Layout` is a value SwiftUI copies
/// and calls on its own, out of the test's reach.
private final class SizeRecorder: @unchecked Sendable {
    var size: CGSize?
}
