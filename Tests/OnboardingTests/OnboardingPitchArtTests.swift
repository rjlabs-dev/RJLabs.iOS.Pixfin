import AppDependencies
import AppTesting
import Foundation
import GlanceShowcase
import Models
import Progression
import SharedUI
import SwiftUI
import Testing
import UIKit
import WidgetKit
import Widgets

@testable import CreatureSimulation
@testable import Onboarding

/// The pictures on onboarding's growth page and placement page, and the choices behind them
/// that no snapshot baseline would notice being undone.
///
/// A baseline records whatever creature a page draws. What it cannot say is that the
/// placement page's tile was meant to show the reader's own companion a stage short of
/// grown, whatever its ladder, or that the growth page's betta has started changing size as
/// it grows. Those are the assertions here.
@MainActor
struct OnboardingPitchArtTests {

    // MARK: Growth page

    /// The page shows what the tank does, stage for stage: its bar starts at 20,000
    /// steps, half a first tank's budget, and each of the betta's looks is the stage the
    /// tank draws at that point on its own bar, counted in the tank's own segments.
    @Test("the growth page starts at 20,000 steps and shows the stage the tank draws at each of its lines")
    func growthPageWalksTheTanksLadder() throws {
        let species = try #require(OnboardingShowcase.growthSpecies)
        let budget = OnboardingShowcase.growthStepBudget
        let segments = OnboardingShowcase.growthSegments
        #expect(budget == ProgressionBudgets.stepsBudget(forTankOrdinal: 1))
        #expect(segments == species.stageCount - 1)
        #expect(OnboardingShowcase.growthSteps == [20_000, 30_000, budget])

        let stages = OnboardingShowcase.growthStages
        #expect(stages.count == 3)
        for (steps, stage) in zip(OnboardingShowcase.growthSteps, stages) {
            let segment = ProgressionBudgets.stepsSegment(stepDelta: steps, tankOrdinal: 1, segmentsPerBar: segments)
            #expect(stage == species.growthStage(at: segment), "at \(steps) steps the tank draws another stage")
        }
        #expect(stages.first != species.growthStages.first, "the page opens on the see-through larva")
        #expect(stages.last == species.growthStages.last)

        // Two stage-ups that skip nothing: the three looks are neighbours on the ladder.
        let indices = stages.compactMap { species.growthStages.firstIndex(of: $0) }
        #expect(indices.count == 3)
        #expect(zip(indices, indices.dropFirst()).allSatisfy { $1 == $0 + 1 }, "a stage-up jumps a stage: \(indices)")
    }

    /// The bar leads and the creature follows: a look is only drawn once the bar has
    /// reached the steps the tank grows it at.
    @Test("each beat of the growth draws the look its bar has reached")
    func growthBeatsFollowTheBar() {
        let stages = OnboardingShowcase.growthStages
        let steps = OnboardingShowcase.growthSteps
        for growth in OnboardingFeature.ConceptGrowth.allCases {
            let creatures = OnboardingShowcase.growthCreatures(for: growth)
            #expect(creatures.count == 1, "\(growth)")
            #expect(creatures.first?.stage == stages[growth.lookIndex], "\(growth)")
            #expect(growth.barSteps >= steps[growth.lookIndex], "\(growth) draws a look its bar has not reached")
        }
        #expect(OnboardingFeature.ConceptGrowth.waiting.barSteps == OnboardingShowcase.growthStartSteps)
        // Started, and still showing where the bar starts: the page is seen at 20,000.
        #expect(OnboardingFeature.ConceptGrowth.holding.barSteps == OnboardingShowcase.growthStartSteps)
        #expect(OnboardingFeature.ConceptGrowth.holding.lookIndex == 0)
        #expect(OnboardingFeature.ConceptGrowth.grown.barSteps == OnboardingShowcase.growthStepBudget)
        #expect(OnboardingFeature.ConceptGrowth.grown.lookIndex == stages.count - 1)
    }

    /// The tank draws every growth stage at one longest edge; a creature that grew as it
    /// changed would promise a size change the tank never makes. Every betta sprite is
    /// wider in proportion than the slot, so each is bound by the slot's width - on the
    /// tallest phone's canvas and on an SE's narrower one.
    @Test(
        "every look of the growth page's betta is drawn at the same width, in the same place",
        arguments: [CGFloat(364), 327]
    )
    func growthLooksShareAWidth(canvasWidth: CGFloat) throws {
        let margins = 2 * OnboardingPitchArt.Metrics.horizontalMargin
        let canvas = OnboardingPitchArt.growth.canvasSize(forAvailableWidth: canvasWidth + margins)
        let content = CGRect(origin: .zero, size: canvas)
        let frame = OnboardingShowcase.growthFrame
        let slot = CreatureShowcaseLayout.slot(for: frame, in: content)
        let species = try #require(OnboardingShowcase.growthSpecies)
        for stage in OnboardingShowcase.growthStages {
            let sprite = try #require(CreatureSpriteAtlas.spriteImage(for: species, stage: stage))
            let rest = CreatureShowcaseLayout.restingRect(for: sprite.size, frame: frame, in: content)
            #expect(abs(rest.width - slot.width) < 0.001, "the \(stage.id) is held by the slot's height, so it is drawn narrower")
            #expect(abs(rest.midX - slot.midX) < 0.001)
            #expect(abs(rest.midY - slot.midY) < 0.001)
        }
    }

    /// The bar climbs for three and a half seconds, by product call, and stops at its
    /// middle line until the stage-up there has played, or the reader watches the bar
    /// leave while the new look is still fading in. At the tank's pace the stop is the
    /// tank's own: as long as its bar waits at a line.
    @Test("the growth page's bar climbs for three and a half seconds and stops for its stage-up as long as the tank's bar does")
    func growthTiming() {
        let growth = OnboardingFeature.ConceptGrowth.self
        #expect(abs(2 * growth.beatSeconds - 3.5) < 0.000_1)
        // The bar waits at its start before it moves, so the start is seen.
        #expect(growth.holdSeconds > 0.0)
        #expect(abs(growth.stageUpTimeScale - 1) < 0.000_1)
        let stageUp = CreatureStageTransitionAnimation.duration(timeScale: growth.stageUpTimeScale)
        #expect(growth.stageUpHoldSeconds >= stageUp, "the bar sets off before the stage-up has played")
        #expect(growth.stageUpHold == StageTransition.duration)
    }

    /// A stage-up plays with the bar stopped at the line that bought it, the tank's rule:
    /// no beat of the growth sets the bar climbing in the same state change that gives
    /// the betta a new look. One did, and the sub-adult's stage-up played under a bar
    /// that had already set off for the full bar. `allCases` is the order the growth
    /// runs in.
    @Test("no beat of the growth sets the bar climbing as it changes the betta's look")
    func growthStopsTheBarForEachStageUp() {
        let beats = OnboardingFeature.ConceptGrowth.allCases
        for (before, after) in zip(beats, beats.dropFirst()) {
            let barMoves = after.barSteps != before.barSteps
            let lookChanges = after.lookIndex != before.lookIndex
            #expect(!(barMoves && lookChanges), "\(before) to \(after) sets the bar climbing as the betta changes")
        }
        // The sub-adult arrives at the middle line, with the bar stopped on it.
        #expect(OnboardingFeature.ConceptGrowth.growingAtMiddle.barSteps == OnboardingShowcase.growthSteps[1])
        #expect(OnboardingFeature.ConceptGrowth.growingAtMiddle.lookIndex == 1)
    }

    /// The stage-up's ring starts just clear of the creature and blooms well past it,
    /// and a `SpriteView` clips at its bounds, so a ring that met the edge would be cut
    /// off square while still bright. The growth page's scene holds the whole bloom - on
    /// a phone, on a 13-inch iPad, and at the cap no page grows past.
    @Test(
        "the growth page's scene holds the stage-up ring's whole bloom",
        arguments: [CGFloat(1), 2.1, OnboardingPitchArt.Metrics.maximumPictureScale]
    )
    func growthSceneHoldsTheRing(pictureScale: CGFloat) throws {
        let canvas = OnboardingPitchArt.growth.canvasSize(forAvailableWidth: nil, pictureScale: pictureScale)
        let room = OnboardingPitchArt.Metrics.growthMotionRoom(forCanvas: canvas)
        let scene = CGRect(
            x: -room.leading,
            y: -room.top,
            width: canvas.width + room.leading + room.trailing,
            height: canvas.height + room.top + room.bottom
        )
        let adult = CreatureShowcaseView.restingBounds(of: OnboardingShowcase.growthCreatures(for: .grown), in: canvas)
        #expect(!adult.isNull)
        let reach = CreatureShowcaseView.stageUpReach(
            forCreatureSize: adult.size,
            bloom: OnboardingPitchArt.Metrics.growthRingBloom
        )
        let ring = CGRect(x: adult.midX - reach, y: adult.midY - reach, width: 2 * reach, height: 2 * reach)
        #expect(scene.insetBy(dx: -0.001, dy: -0.001).contains(ring), "the ring is cut off at the scene's edge")
        // The scene never has less room than every creature page gets for its swim.
        let minimum = OnboardingPitchArt.Metrics.motionRoom
        #expect(room.top >= minimum.top && room.bottom >= minimum.bottom)
        #expect(room.leading >= minimum.leading && room.trailing >= minimum.trailing)
    }

    /// The room under the growth page's canvas runs down over its bar and its headline,
    /// which take no taps. It has to stop above the Get started button, or the scene would
    /// take the button's taps: on any phone the button is at least the bar, a two-line
    /// headline and two of the page's gaps below the canvas, at the default text size.
    /// The button is in the shell's pinned bar now, further down than that and drawn above
    /// the page besides, so this is a floor rather than the button's actual place.
    @Test("the growth page's scene stops above the Get started button on a phone", arguments: [CGFloat(375), 402, 440])
    func growthSceneStopsAboveTheButton(pageWidth: CGFloat) {
        let art = OnboardingPitchArt.growth
        let canvas = art.canvasSize(forAvailableWidth: pageWidth)
        let room = OnboardingPitchArt.Metrics.growthMotionRoom(forCanvas: canvas)
        let defaultSize = UITraitCollection(preferredContentSizeCategory: .large)
        let label = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: defaultSize).lineHeight
        let headline = UIFont.preferredFont(forTextStyle: .largeTitle, compatibleWith: defaultSize).lineHeight
        // The bar's label row, the space under it and its segments.
        let bar = label + 4 + 14
        let button = art.growthBarGap(forCanvasWidth: canvas.width)
            + bar
            + art.gapBelow(forCanvasWidth: canvas.width)
            + 2 * headline
            + OnboardingPitchArt.Metrics.pageSpacing
        #expect(room.bottom < button, "the scene reaches \(room.bottom) pt below the canvas, and the button can start \(button) pt below it")
    }

    /// The growth page leads with "Walk more" and puts the daily step plan under it, and
    /// drops that second line where it runs out of room rather than squeeze the
    /// headline. That is meant for the Settings replay on an SE-sized phone and larger
    /// text sizes, not for a new reader: on the first launch on the smallest phone
    /// onboarding runs on, the page with both lines has to fit in every language.
    ///
    /// Measured the way `ViewThatFits` measures it, because the copy is the part of the page
    /// whose height the language decides - and inside the shell's column, its top band and
    /// pinned bar included, since those are what the page shares the screen with.
    @Test(
        "the growth page keeps both its lines on the first launch on an SE-sized phone, in every language",
        arguments: SnapshotLanguage.allCases
    )
    func growthPageKeepsBothLines(language: SnapshotLanguage) throws {
        let page = TightPage.firstLaunchOnSE
        let needed = try #require(Self.idealHeight(width: page.size.width, language: language) {
            GrowthPageHost()
        })
        #expect(
            needed <= page.size.height,
            "In \(language.label) the growth page with both its lines needs \(needed) pt, and \(page) leaves \(page.size.height) pt"
        )
    }

    /// The tightest page the growth page is drawn on, which is the whole screen the tour gets,
    /// split by the shell between its top band, the page and its pinned bar.
    ///
    /// **The Settings replay is left out**, since the page with both lines is promised to a new
    /// reader rather than to somebody replaying the tour: the replay's sheet leaves an estimated
    /// 570 pt on an SE-sized phone, where the page may drop its second line.
    private enum TightPage: CustomStringConvertible {
        /// The first launch on an SE-sized phone (375 × 667): the whole screen under its
        /// 20 pt status bar, with no home indicator.
        case firstLaunchOnSE

        var size: CGSize {
            switch self {
            case .firstLaunchOnSE: CGSize(width: 375, height: 647)
            }
        }

        var description: String {
            switch self {
            case .firstLaunchOnSE: "the first launch on an SE-sized phone"
            }
        }
    }

    // MARK: Placement page

    /// The placement page asks where the reader's companion should live, over that companion on
    /// the home-screen widget and the wrist, so the tank it draws is the reader's own: the
    /// species they chose, a stage short of grown whatever its ladder. Grown is a full bar, and
    /// a full bar is a finished tank, whose tile reads "Tank complete!" - an ending, on a page
    /// about where the companion will go on living.
    @Test("the placement page draws every companion a stage short of grown, in a first tank still in progress, on day 4")
    func placementTankIsAStageShortOfGrown() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let catalog = BundledSpeciesRepository().allSpecies()
        #expect(!catalog.isEmpty)
        for species in catalog {
            let snapshot = OnboardingShowcase.placementSnapshot(species: species, name: "Pip", journeyID: nil, now: now)
            let tank = try #require(snapshot.tank, "\(species.id) draws no tank")
            #expect(tank.companionSpecies == species)
            #expect(tank.tankOrdinal == OnboardingShowcase.PlacementTank.tankOrdinal)
            #expect(!tank.isCompleted, "\(species.id)'s tank is complete, which turns the tile into a completion card")
            #expect(
                snapshot.stageIndex == species.stageCount - 2,
                "\(species.id) is drawn at stage \(snapshot.stageIndex) of \(species.stageCount)"
            )
            #expect(snapshot.dayNumber == OnboardingShowcase.PlacementTank.startedDaysAgo + 1)
            #expect(snapshot.dayNumber == 4)
        }
    }

    /// Somebody choosing where their companion lives sees the ring they will get there: the
    /// tile draws today's walk under the tank's bar, partway round, as the App Store frame does.
    /// It is the day the page is drawn on, so the tile draws it as that day's walk rather than
    /// the no-steps walk of a later one.
    @Test("the placement tank carries the App Store frame's open ring, for the day the page is drawn")
    func placementTankCarriesTodaysWalk() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let catalog = BundledSpeciesRepository().allSpecies()
        #expect(!catalog.isEmpty)
        for species in catalog {
            let snapshot = OnboardingShowcase.placementSnapshot(species: species, name: "Pip", journeyID: nil, now: now)
            let walk = try #require(snapshot.dailyWalk, "\(species.id) draws no walk")
            #expect(walk == TankWidgetShowcase.illustrativeWalk(on: DayKey(now)))
            #expect(!walk.isMet, "\(species.id)'s ring is closed")
        }
    }

    /// For page one's betta, the second-to-last stage is the sub-adult page one turns it into,
    /// the look a reader who watched page one has already met.
    @Test("the betta's placement tank is one of page one's looks short of the adult")
    func placementBettaIsAPageOneLook() throws {
        let species = try #require(OnboardingShowcase.growthSpecies)
        let snapshot = OnboardingShowcase.placementSnapshot(
            species: species,
            name: "Pip",
            journeyID: nil,
            now: Date(timeIntervalSince1970: 1_800_000_000)
        )
        let stage = species.growthStage(at: snapshot.stageIndex)
        #expect(OnboardingShowcase.growthStages.dropLast().contains(stage))
    }

    /// The tile and the glance carry the name the tour kept, so the page's picture says who it
    /// is asking about. Unnamed, the tank carries none, which is what makes the tile draw the
    /// species' localized name, as it does for any unnamed creature.
    @Test("the placement tank carries the kept name, and none without one")
    func placementTankCarriesTheName() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let species = try #require(OnboardingShowcase.growthSpecies)
        let named = try #require(OnboardingShowcase.placementSnapshot(species: species, name: "Pip", journeyID: nil, now: now).tank)
        #expect(named.companionName == "Pip")
        let unnamed = try #require(OnboardingShowcase.placementSnapshot(species: species, name: nil, journeyID: nil, now: now).tank)
        #expect(unnamed.companionName.isEmpty)
    }

    /// The tank swims in the water the companion's carousel tank was drawn in, which is the
    /// water the tour has been in since. A journey the catalog does not know falls back to the
    /// theme's default, as every render path does, and so does no journey at all.
    @Test("the placement tank swims in the companion's own water, or its theme's default")
    func placementTankSwimsInTheCompanionsWater() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let repository = BundledJourneyRepository()
        let seaPig = try #require(BundledSpeciesRepository().species(id: "sea-pig"))
        let fallback = repository.defaultJourney(for: seaPig.theme)

        let own = try #require(OnboardingShowcase.placementSnapshot(species: seaPig, name: nil, journeyID: "marine-snow", now: now).tank)
        #expect(own.journeyID == "marine-snow")
        let unknown = try #require(OnboardingShowcase.placementSnapshot(species: seaPig, name: nil, journeyID: "not-a-journey", now: now).tank)
        #expect(unknown.journeyID == fallback.id)
        let none = try #require(OnboardingShowcase.placementSnapshot(species: seaPig, name: nil, journeyID: nil, now: now).tank)
        #expect(none.journeyID == fallback.id)
    }

    /// The tour always keeps a companion before the placement page, so this is a fallback: the
    /// betta page one grows, rather than an empty tile.
    @Test("with no companion kept, the placement tank is page one's betta")
    func placementTankFallsBackToTheBetta() throws {
        let snapshot = OnboardingShowcase.placementSnapshot(
            species: nil,
            name: nil,
            journeyID: nil,
            now: Date(timeIntervalSince1970: 1_800_000_000)
        )
        let tank = try #require(snapshot.tank)
        #expect(tank.companionSpecies.id == OnboardingShowcase.growthSpeciesID)
    }

    /// The watch shrinks to the room the page has, so both ends of its range are held
    /// to the glance inside it rather than to a number of points: at its tallest the
    /// glance is exactly the size it was authored at, never resampled up, and at its
    /// shortest it is still a third of that size.
    @Test("the watch's glance is never magnified, and never below a third of its size")
    func watchSizeRange() {
        let metrics = OnboardingPitchArt.Metrics.self
        func glanceScale(atHeight height: CGFloat) -> CGFloat {
            WatchGlanceMockup.glanceScale(forWidth: height * WatchGlanceMockup.aspectRatio)
        }

        #expect(abs(glanceScale(atHeight: metrics.watchMaximumHeight) - 1) < 0.000_1)
        #expect(abs(glanceScale(atHeight: metrics.watchMinimumHeight) - metrics.watchMinimumGlanceScale) < 0.000_1)
        #expect(metrics.watchMinimumHeight < metrics.watchMaximumHeight)
        // Taller than the maximum would magnify: the ceiling is the real one.
        #expect(glanceScale(atHeight: metrics.watchMaximumHeight + 10) > 1.0)
    }

    /// The height `content` asks for at `width` in `language`, with no height to go by.
    private static func idealHeight<Content: View>(
        width: CGFloat,
        language: SnapshotLanguage,
        @ViewBuilder content: () -> Content
    ) -> CGFloat? {
        let page = content()
        let recorder = IdealHeightRecorder()
        let renderer = ImageRenderer(
            content: IdealHeightProbe(recorder: recorder) {
                page
            }
            .frame(width: width)
            .snapshotLanguage(language)
        )
        // Rendering is what runs the layout the probe records.
        _ = renderer.uiImage
        return recorder.height
    }

    // MARK: Centring

    /// The growth page's betta stands on its bar, so the two go up as one, and they are
    /// centred from the top of the screen rather than of the page: the water runs on up
    /// under the status bar, `waterTopInset` above the page's top.
    @Test("the growth page's betta and bar are drawn higher as one, centred between the top of the screen and the copy")
    func growthPairCentresBelowTheScreenTop() {
        let pair = CGRect(x: 38, y: 190, width: 364, height: 250)
        let inset: CGFloat = 62
        let lift = OnboardingPitchArt.growthLift(pairFrame: pair, waterTopInset: inset)

        let top = pair.minY + lift
        let bottom = pair.maxY + lift
        let copyTop = pair.maxY + OnboardingPitchArt.Metrics.pageSpacing
        #expect(top < pair.minY, "the pair should move up into the water above it")
        #expect(abs((top + inset) - (copyTop - bottom)) < 0.000_1)
    }

    /// Grown on an iPad, the canvas layout's frame runs on past the bar by what the
    /// grown gap adds to the page's spacing. The pair is the canvas and the bar, not that
    /// water under them, and the copy starts where the grown gap ends.
    @Test("the growth page's pair centres against the copy wherever the gap under its bar puts it")
    func growthLiftFollowsTheGap() {
        let gap: CGFloat = 37
        let extra = gap - OnboardingPitchArt.Metrics.pageSpacing
        let pair = CGRect(x: 234, y: 312, width: 564, height: 386 + extra)
        let inset: CGFloat = 24
        let lift = OnboardingPitchArt.growthLift(pairFrame: pair, waterTopInset: inset, gapBelow: gap)

        let top = pair.minY + lift
        let barBottom = pair.maxY - extra + lift
        let copyTop = pair.maxY + OnboardingPitchArt.Metrics.pageSpacing
        #expect(top < pair.minY, "the pair should move up into the water above it")
        #expect(abs((top + inset) - (copyTop - barBottom)) < 0.000_1)
    }

    /// With less water above the pair than the gap under it, centring would draw the
    /// bar down into the copy.
    @Test("a growth page with too little water keeps its betta and bar where they are laid out")
    func growthPairIsNeverLowered() {
        let pair = CGRect(x: 24, y: 8, width: 327, height: 250)
        #expect(OnboardingPitchArt.growthLift(pairFrame: pair, waterTopInset: 0).isZero)
    }

    @Test("the growth page's creature rests inside its picture's canvas")
    func frameStaysInsideTheCanvas() {
        let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        let frame = OnboardingShowcase.growthFrame
        #expect(unit.contains(frame), "\(frame) spills out of the canvas the page lays out")
    }

    // MARK: Canvas

    @Test("a picture keeps the button's margins, stops at its nominal canvas, and keeps its proportions")
    func canvasSizing() {
        let metrics = OnboardingPitchArt.Metrics.self
        let phoneWidth: CGFloat = 375

        let pictures: [(art: OnboardingPitchArt, nominal: CGSize)] = [
            (.growth, metrics.growthCanvas),
            (.widget, metrics.widgetCanvas),
        ]
        for (art, nominal) in pictures {
            let aspect = nominal.width / nominal.height

            // A phone narrower than the canvas plus its margins.
            let phone = art.canvasSize(forAvailableWidth: phoneWidth)
            let expectedPhoneWidth = phoneWidth - 2 * metrics.horizontalMargin
            #expect(phone.width == expectedPhoneWidth, "\(art)")
            #expect(abs(phone.width / phone.height - aspect) < 0.000_1, "\(art)")

            // Far wider than the canvas: stops at it.
            #expect(art.canvasSize(forAvailableWidth: 1024) == nominal, "\(art)")
            // No width to go by, or an unbounded one: the canvas.
            #expect(art.canvasSize(forAvailableWidth: nil) == nominal, "\(art)")
            #expect(art.canvasSize(forAvailableWidth: .infinity) == nominal, "\(art)")
            // Narrower than the margins: nothing, rather than a negative size.
            #expect(art.canvasSize(forAvailableWidth: 10) == CGSize.zero, "\(art)")

            // As narrow as a phone however tall the page, a Split View column on an
            // iPad: the margins hold it to the phone's canvas.
            let column = art.canvasSize(forAvailableWidth: phoneWidth, pictureScale: metrics.maximumPictureScale)
            #expect(column.width == phone.width, "\(art)")
            #expect(abs(column.height - phone.height) < 0.000_1, "\(art)")

            // A phone draws every picture at its nominal size or narrower, so nothing on
            // it grows, the gap under the picture included.
            #expect(art.drawnScale(forCanvasWidth: phone.width) == CGFloat(1), "\(art)")
            #expect(art.gapBelow(forCanvasWidth: nominal.width) == metrics.pageSpacing, "\(art)")
        }
    }

    // MARK: iPad

    /// Every phone's page is at most the tallest phone's, so every phone's picture keeps
    /// the size it was drawn at, and a page taller than that grows it twice as fast as
    /// the page, since the copy and the button under it do not grow at all.
    @Test("a picture grows with a page taller than any phone's, and on no phone")
    func pictureScaleFollowsThePageHeight() {
        let metrics = OnboardingPitchArt.Metrics.self
        let unchanged = CGFloat(1)

        // The 6.9-inch phone's first launch, the tallest page a phone gets, then a
        // 6.3-inch phone's and an SE's.
        #expect(metrics.pictureScale(forPageHeight: metrics.largestPhonePageHeight) == unchanged)
        #expect(metrics.pictureScale(forPageHeight: 778) == unchanged)
        #expect(metrics.pictureScale(forPageHeight: 647) == unchanged)

        // A 13-inch iPad in portrait: 1376 pt, less its 24 pt status bar and 20 pt home
        // indicator. Its page is about 1.55 times the tallest phone's, so the picture is
        // about 2.1 times its phone size.
        let iPad = metrics.pictureScale(forPageHeight: 1332)
        #expect(abs(iPad - (1 + 2 * (1332 / metrics.largestPhonePageHeight - 1))) < 0.000_1)
        #expect(iPad > 2.0)

        // A window taller than any iPad's stops at the cap the pictures are checked at.
        #expect(metrics.pictureScale(forPageHeight: 4000) == metrics.maximumPictureScale)

        // No height to go by.
        #expect(metrics.pictureScale(forPageHeight: .infinity) == unchanged)
        #expect(metrics.pictureScale(forPageHeight: 0) == unchanged)
    }

    /// On a 13-inch iPad's page the growth page's picture grows with the page, at its
    /// proportions, with the gap under it. The placement page swaps its medium tile for the
    /// extra-large family's, at that family's own canvas: a medium tile grown to fill the
    /// space would be a widget the app never renders.
    @Test("an iPad's page grows the creature picture and gives the placement page the extra-large tile")
    func canvasOnAnIPad() {
        let metrics = OnboardingPitchArt.Metrics.self
        let width: CGFloat = 1032
        let scale = metrics.pictureScale(forPageHeight: 1332)
        #expect(scale > 2.0)

        let growth = OnboardingPitchArt.growth
        let nominal = metrics.growthCanvas
        let canvas = growth.canvasSize(forAvailableWidth: width, pictureScale: scale)
        #expect(abs(canvas.width - nominal.width * scale) < 0.000_1)
        #expect(abs(canvas.height - nominal.height * scale) < 0.000_1)
        #expect(abs(growth.drawnScale(forCanvasWidth: canvas.width) - scale) < 0.000_1)
        #expect(abs(growth.gapBelow(forCanvasWidth: canvas.width) - metrics.pageSpacing * scale) < 0.000_1)

        let widget = OnboardingPitchArt.widget
        let tile = widget.canvasSize(forAvailableWidth: width, pictureScale: scale)
        #expect(tile == metrics.extraLargeWidgetCanvas)
        #expect(OnboardingPitchArt.widgetFamily(forCanvasWidth: tile.width) == .systemExtraLarge)
        // Swapped rather than grown, so the gap under it stays the page's.
        #expect(widget.gapBelow(forCanvasWidth: tile.width) == metrics.pageSpacing)
    }

    /// The extra-large tile needs a page taller than any phone's and wide enough to hold
    /// it with its margins. A phone never gets it, nor does a page that is wide but no
    /// taller than a phone's, nor an iPad mini's, too narrow for it.
    @Test("the placement page keeps its medium tile unless the page is taller than a phone's and wide enough for the extra-large one")
    func extraLargeTileNeedsAnIPadPage() {
        let metrics = OnboardingPitchArt.Metrics.self
        let widget = OnboardingPitchArt.widget
        let medium = metrics.widgetCanvas
        let extraLarge = metrics.extraLargeWidgetCanvas

        // The widest phone.
        #expect(widget.canvasSize(forAvailableWidth: 440) == medium)
        // An 11-inch iPad in landscape: wide, on a page no taller than a phone's.
        #expect(widget.canvasSize(forAvailableWidth: 1210, pictureScale: metrics.pictureScale(forPageHeight: 790)) == medium)
        // An iPad mini in portrait: taller than a phone's page, narrower than the tile.
        let mini = widget.canvasSize(forAvailableWidth: 744, pictureScale: metrics.pictureScale(forPageHeight: 1089))
        #expect(mini == medium)
        #expect(OnboardingPitchArt.widgetFamily(forCanvasWidth: mini.width) == .systemMedium)
        // Exactly wide enough, on a page a little taller than a phone's.
        let justWideEnough = extraLarge.width + 2 * metrics.horizontalMargin
        #expect(widget.canvasSize(forAvailableWidth: justWideEnough, pictureScale: 1.01) == extraLarge)
        #expect(widget.canvasSize(forAvailableWidth: justWideEnough - 1, pictureScale: 1.01) == medium)
    }
}

// MARK: - Measuring the growth page

/// The growth page with both its lines, inside the shell's column as the tour draws it -
/// its top band empty, since the first page draws no chrome, and its pinned bar holding Get
/// started with the restore link under it, which is what a new reader's first launch
/// draws - and at a phone's picture size, which is what every phone's page gets.
private struct GrowthPageHost: View {

    @AccessibilityFocusState var focusedStep: OnboardingFeature.Step?

    init() {}

    var body: some View {
        OnboardingShellColumn(
            topBar: OnboardingTopBar.Model(showsChrome: false, position: 1, count: 4, isBackEnabled: true),
            onBack: {},
            page: {
                OnboardingPitchScreen(
                    art: .growth,
                    reduceMotion: true,
                    onCreatureGesture: { _, _ in },
                    // The shell's keys for this page, so the copy measured is the copy shipped.
                    titleKey: "Onboarding.Concept.Title",
                    subtitleKey: "Onboarding.Concept.Subtitle",
                    step: .concept,
                    focusedStep: $focusedStep
                )
                .plainPage(pictureScale: 1)
            },
            bar: {
                // The page's own controls, so the room they take from the betta is the
                // room they really take: the link under Get started is most of it.
                OnboardingConceptControls(link: .restore)
            }
        )
        // The betta at rest in SwiftUI rather than a SpriteKit scene, which renders
        // nothing offscreen and adds nothing to the height.
        .snapshotCreatureScenesDisabled()
    }
}

/// Offers its content the width it is given and no height, the question
/// `ViewThatFits(in: .vertical)` asks each of its choices, and keeps the answer.
private struct IdealHeightProbe: Layout {

    let recorder: IdealHeightRecorder

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
        recorder.height = size.height
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        for subview in subviews {
            subview.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
        }
    }
}

/// Where the probe writes its answer. A reference, because a `Layout` is a value
/// SwiftUI copies and calls on its own, out of the test's reach.
private final class IdealHeightRecorder: @unchecked Sendable {
    var height: CGFloat?
}
