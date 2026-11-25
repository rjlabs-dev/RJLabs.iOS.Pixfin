import AppDependencies
import AppTesting
import CreatureSimulation
import Diver
import Foundation
import Models
import Progression
import SharedUI
import SwiftUI
import Testing

@testable import Onboarding

/// Page one's drawn device as numbers - an iPhone, or on an iPad an iPad: the slides it turns
/// through, the wheel it turns on, the layout that sizes it, the chrome its screens are laid out
/// in, and the example reader its screens show.
///
/// The turning itself is an effect the reducer tests drive on a test clock, and what the device
/// looks like is the snapshot suite's. What neither can say is that the devices either side of
/// the one on screen are off the page on every screen the tour runs on, that the words and the
/// buttons still leave the phone room on the smallest phone in every language, or that the iPad's
/// screens sit where the app's do. Those are the assertions here.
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

    /// The devices either side of the one on screen are drawn all the time, so at rest they have
    /// to be clear of the page, with a margin, on every screen the tour runs on: the phones, an
    /// SE's short one among them, with an iPhone on the wheel, and the iPads either way up and an
    /// iPad's sheet, with an iPad on it. Checked with the device at the smallest the layout draws
    /// it and at the largest the page's width allows.
    @Test(
        "at rest, the devices either side of the one on screen are off the page",
        arguments: MockupDevice.allCases
    )
    func neighboursRestOffThePage(device: MockupDevice) {
        let margin = OnboardingConceptCarousel.edgeMargin
        for pageWidth in Self.pageWidths(for: device) {
            let heights = [
                OnboardingConceptLayout.Metrics.minimumDeviceHeight,
                Self.largestDeviceHeight(pageWidth: pageWidth, device: device),
            ]
            for height in heights {
                let size = OnboardingConceptCarousel.deviceSize(forHeight: height, device: device)
                let next = Self.neighbourSpan(device: size, pageWidth: pageWidth, clockwise: true)
                let last = Self.neighbourSpan(device: size, pageWidth: pageWidth, clockwise: false)
                #expect(next.lowerBound >= pageWidth + margin - 0.001, "the next \(device) shows on a \(pageWidth) pt page at \(height) pt")
                #expect(last.upperBound <= -margin + 0.001, "the last \(device) shows on a \(pageWidth) pt page at \(height) pt")
            }
        }
    }

    /// The hub sits `hubRatio` device heights below the device, which is the reference's swing,
    /// and only goes further down where that would leave a neighbour on the page.
    @Test("the hub stays at the reference's depth on a phone tall for its page, and goes deeper for an iPad")
    func hubMovesOnlyWhereItMust() {
        let ratio = OnboardingConceptCarousel.hubRatio

        // A 6.3-inch phone, its phone half its screen: the reference's swing.
        let tall = OnboardingConceptCarousel.deviceSize(forHeight: 437, device: .iPhone)
        #expect(abs(OnboardingConceptCarousel.hubDistance(device: tall, pageWidth: 402) - ratio * tall.height) < 0.001)

        // A 13-inch iPad in portrait, its iPad half its screen: deeper, to clear the edge.
        let iPad = OnboardingConceptCarousel.deviceSize(forHeight: 688, device: .iPad)
        #expect(OnboardingConceptCarousel.hubDistance(device: iPad, pageWidth: 1032) > ratio * iPad.height)

        // Never shallower than the ratio, however narrow the page.
        let narrow = OnboardingConceptCarousel.deviceSize(forHeight: 300, device: .iPhone)
        #expect(OnboardingConceptCarousel.hubDistance(device: narrow, pageWidth: 100) >= ratio * narrow.height)
    }

    @Test("the hub is centred across the device, its distance below the device's middle")
    func hubAnchorSitsBelowTheDevice() {
        let size = OnboardingConceptCarousel.deviceSize(forHeight: 400, device: .iPhone)
        let anchor = OnboardingConceptCarousel.hubAnchor(device: size, hubDistance: 480)
        #expect(anchor.x == 0.5)
        #expect(abs(anchor.y - (0.5 + 480.0 / 400)) < 0.000_1)
        // No device: rotate about its middle rather than divide by nothing.
        #expect(OnboardingConceptCarousel.hubAnchor(device: .zero, hubDistance: 480) == .center)
    }

    @Test("the device keeps its drawing's proportions at any height", arguments: MockupDevice.allCases)
    func deviceKeepsItsProportions(device: MockupDevice) {
        let drawing = device.size
        for height in [CGFloat(220), 327, 478, 688] {
            let size = OnboardingConceptCarousel.deviceSize(forHeight: height, device: device)
            #expect(size.height == height)
            #expect(abs(size.width / size.height - drawing.width / drawing.height) < 0.000_1)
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
            fullScreenHeight: 874,
            device: .iPhone
        )
        #expect(plan.showsDevice)
        #expect(plan.copyTop == 640 - metrics.bottomGap - 118)
        #expect(plan.dotsTop == plan.copyTop - metrics.dotsGap - metrics.dotsHeight)
        let above = plan.deviceTop + metrics.topRise
        let below = plan.dotsTop - metrics.deviceGap - (plan.deviceTop + plan.deviceHeight)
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
            fullScreenHeight: 956,
            device: .iPhone
        )
        #expect(tallPhone.deviceHeight == 956 * OnboardingConceptLayout.Metrics.screenShare)

        let window = OnboardingConceptLayout.plan(
            pageSize: CGSize(width: 1600, height: 2400),
            copyHeight: 110,
            fullScreenHeight: 2600,
            device: .iPhone
        )
        #expect(window.deviceHeight == MockupDevice.iPhone.size.height)
    }

    /// On a 13-inch iPad the page draws an iPad at half the screen's height, the phone's share,
    /// and in the iPad's own proportions: wider than a phone of that height, and inside the page's
    /// margins.
    @Test("an iPad's page draws an iPad at half the screen, in the iPad's own proportions")
    func padIsDrawnAtHalfTheScreen() {
        let metrics = OnboardingConceptLayout.Metrics.self
        let plan = OnboardingConceptLayout.plan(
            pageSize: CGSize(width: 1032, height: 1180),
            copyHeight: 120,
            fullScreenHeight: 1376,
            device: .iPad
        )
        #expect(plan.showsDevice)
        #expect(plan.deviceHeight == 1376 * metrics.screenShare)
        let pad = OnboardingConceptCarousel.deviceSize(forHeight: plan.deviceHeight, device: .iPad)
        let phone = OnboardingConceptCarousel.deviceSize(forHeight: plan.deviceHeight, device: .iPhone)
        #expect(pad.width > phone.width)
        #expect(pad.width <= 1032 - 2 * metrics.sideMargin)
    }

    /// Too little room for a phone anybody could read, and the page shows the words alone, with
    /// the ground's crest above the dots' place rather than across a phone.
    @Test("below its minimum the device is dropped, not squeezed")
    func deviceDropsBelowItsMinimum() {
        let metrics = OnboardingConceptLayout.Metrics.self
        let plan = OnboardingConceptLayout.plan(
            pageSize: CGSize(width: 375, height: 330),
            copyHeight: 118,
            fullScreenHeight: 667,
            device: .iPhone
        )
        #expect(!plan.showsDevice)
        #expect(plan.deviceHeight.isZero)
        #expect(plan.crestTop == plan.dotsTop - metrics.crestAboveDots)
    }

    /// The crest crosses the phone a quarter of the way up from its foot, and the ground runs on
    /// from there past the foot of the screen, under the pinned bar and the home indicator.
    @Test("the ground's crest crosses the device near its foot, and the ground runs past the screen's foot")
    func groundCrossesTheDevice() {
        let plan = OnboardingConceptLayout.plan(
            pageSize: CGSize(width: 402, height: 640),
            copyHeight: 118,
            fullScreenHeight: 874,
            device: .iPhone
        )
        #expect(plan.crestTop > plan.deviceTop)
        #expect(plan.crestTop < plan.deviceTop + plan.deviceHeight)
        #expect(abs(plan.crestTop - (plan.deviceTop + plan.deviceHeight * OnboardingConceptLayout.Metrics.crestShare)) < 0.001)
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

    /// The moment the example reader is drawn at here: Thursday, 24 September 2026, at noon UTC,
    /// the day the snapshot suite pins page one to. Every number below holds on any day; only the
    /// dates move (`sampleIsDatedFromItsMoment`).
    private static let now = Date(timeIntervalSince1970: 1_790_251_200)
    private static let sample = OnboardingConceptSample(now: now)

    /// The paywall's prices page puts the reader's companion in the same tank
    /// (`CompanionTankPhoneScreen`): every creature the catalog has lands on the stage before its
    /// last, whatever its ladder, in the water and under the name it is given.
    @Test("any creature in the sample's tank is a stage short of grown, in its own water and name")
    func anyCreatureIsAStageShortOfGrown() throws {
        let species = BundledSpeciesRepository().allSpecies()
        #expect(!species.isEmpty)
        for creature in species {
            let snapshot = Self.sample.tank(of: creature, journeyID: nil, name: "Pip")
            let tank = try #require(snapshot.tank)
            #expect(snapshot.stageIndex == creature.stageCount - 2, "\(creature.id) is drawn at stage \(snapshot.stageIndex)")
            #expect(!tank.isCompleted)
            #expect(tank.companionName == "Pip")
            #expect(tank.journeyID == BundledJourneyRepository().defaultJourney(for: creature.theme).id)
        }
        let goldfish = try #require(BundledSpeciesRepository().species(id: "goldfish"))
        let chosen = Self.sample.tank(of: goldfish, journeyID: BundledJourneyRepository.JourneyID.quietPond)
        #expect(chosen.tank?.journeyID == BundledJourneyRepository.JourneyID.quietPond)
        #expect(chosen.tank?.companionName == "")
    }

    /// The first screen is page one's Shubunkin, nine days into its tank and a stage short of grown, and
    /// its walk is the plan's goal for today on the second: one reader on both screens.
    @Test("page one's screens tell one story: the Shubunkin's tank, its walk as today's goal")
    func sampleTellsOneStory() throws {
        let sample = Self.sample
        let snapshot = sample.tank
        let tank = try #require(snapshot.tank)
        let species = tank.companionSpecies
        #expect(species.id == "goldfish")
        #expect(snapshot.creature?.variantID == "shubunkin")
        #expect(tank.journeyID == BundledJourneyRepository.JourneyID.stillWater)
        #expect(!tank.isCompleted)
        #expect(snapshot.stageIndex == species.stageCount - 2)
        #expect(snapshot.creature?.stage.id == "sub-adult")
        #expect(snapshot.dayNumber == OnboardingConceptSample.tankAgeDays + 1)
        #expect(snapshot.dayNumber == 9)

        // The tank's count is the reader's steps since it started, and those are the history's.
        let tankSteps = sample.tankDays.reduce(0) { $0 + $1.count }
        #expect(snapshot.tankStepDelta == tankSteps)
        #expect(snapshot.tankStepDelta == 50_750)
        #expect(ProgressionBudgets.stepsBudget(forTankOrdinal: tank.tankOrdinal) == 60_000)
        // It is the tank after the creatures the Gallery counts, and carries the Gallery's counts.
        let gallery = OnboardingConceptSample.gallery
        #expect(tank.tankOrdinal == gallery.creaturesRaised + 1)
        #expect(snapshot.creaturesRaised == gallery.creaturesRaised)
        #expect(snapshot.daysActive == gallery.daysActive)
        for day in sample.tankDays {
            #expect(sample.history.steps(on: day.day) == day.count)
        }
        // The same tank whenever the phone is drawn.
        #expect(tank.id == sample.tank.tank?.id)

        let walk = try #require(snapshot.dailyWalk)
        #expect(sample.walk == walk)
        #expect(!walk.isMet)
        #expect(sample.plan.walk == walk)
        #expect(sample.plan.todayGoal == walk.goal)

        let beforeStageUp = sample.tankBeforeStageUp
        #expect(beforeStageUp.tank?.id == tank.id)
        #expect(beforeStageUp.creature?.variantID == "shubunkin")
        #expect(beforeStageUp.creature?.stage.id == "juvenile")
        #expect(beforeStageUp.dayNumber == snapshot.dayNumber - 1)
        let previousDay = try #require(sample.today.adding(days: -1, in: sample.calendar))
        #expect(beforeStageUp.dailyWalk?.day == previousDay)
        #expect(beforeStageUp.tankStepDelta + sample.history.steps(on: previousDay) + walk.steps == snapshot.tankStepDelta)
        #expect(beforeStageUp.dailyWalk?.steps == 0)
    }

    /// Today's walk is what a reader has walked by 9:41 in the morning, the phone's time: under
    /// half of the day's goal, with a real walk still to do, rather than a day all but done.
    @Test("today's walk on page one's phone is a morning's: 3,120 of 6,300, about 35 minutes left")
    func sampleWalkIsAMorningsWalk() {
        let walk = Self.sample.walk
        #expect(walk.steps == 3_120)
        #expect(walk.goal == 6_300)
        #expect(walk.fraction < 0.5)
        #expect(walk.minutesLeft == 35)
    }

    /// Every number on the Progress screen is the tab's own arithmetic on the reader's steps: the
    /// goal on the plan's first day is the week before it plus five minutes' walking, today's is
    /// the last week's, and how far it has come and when it arrives are `WalkPlanProjection`'s.
    @Test("the plan on page one's phone is the Progress tab's arithmetic: 4,900 to 6,300 in five weeks, 45% of the way")
    func samplePlanIsTheTabsArithmetic() throws {
        let sample = Self.sample
        let plan = sample.plan
        let history = sample.history
        let today = sample.today

        // The week before the plan averaged 4,400 a day, which set its first goal.
        let start = sample.planStart
        #expect(start == today.adding(days: -35, in: sample.calendar))
        #expect(plan.startDay == start)
        #expect(history.goal(on: start) == 4_900)
        #expect(plan.startGoal == 4_900)
        #expect(plan.todayGoal == 6_300)
        #expect(plan.todayGoal == history.goal(on: today))

        // Your plan's bar and Plan progress's pill.
        #expect(plan.percentOfTheWay == 45)
        #expect(plan.percentOfTheWay == WalkPlanProjection.percentOfTheWay(fromGoal: 4_900, toGoal: 6_300))
        #expect(abs(plan.barFraction - 1_400.0 / 3_100.0) < 0.000_1)

        // The line: a goal a day from the plan's first through today, and the rise from today.
        #expect(plan.todayIndex == 35)
        #expect(plan.walked.count == 36)
        #expect(plan.walked.map(\.day) == Array(0...35))
        #expect(plan.walked.first?.steps == 4_900)
        #expect(plan.walked.last?.steps == 6_300)
        #expect(plan.daysToTarget == 24)
        #expect(plan.arrivalIndex == 59)
        #expect(plan.rise.first == WalkPlanProjection.Point(day: 35, steps: 6_300))
        #expect(plan.rise.last == WalkPlanProjection.Point(day: 59, steps: WalkPlanProjection.targetSteps))
    }

    /// A plan drawn from real weeks does not climb in a straight line: some days its goal falls
    /// back, and most weeks it rises.
    @Test("the plan's line on page one's phone climbs unevenly, as a real reader's does")
    func samplePlanClimbsUnevenly() {
        let steps = Self.sample.plan.walked.map(\.steps)
        let changes = zip(steps.dropFirst(), steps).map { $0 - $1 }
        #expect(changes.contains { $0 < 0 }, "the goal never fell back: \(steps)")
        #expect(changes.contains { $0 > 0 })
        #expect(Set(changes).count > 3, "the goal climbed in even steps: \(steps)")
        // Goals are whole hundreds, as the tank sets them.
        #expect(steps.allSatisfy { $0 % 100 == 0 })
    }

    /// Your companion dates each stage by the tank's own steps: a hatchling on the tank's first
    /// day, a sub-adult yesterday, and grown up tomorrow, the day the tank's walk projects.
    @Test("the companion on page one's phone reached its stages on the days its steps did")
    func sampleCompanionIsDatedByItsSteps() throws {
        let sample = Self.sample
        let companion = try #require(sample.companion)
        func daysAgo(_ days: Int) -> DayKey? { sample.today.adding(days: -days, in: sample.calendar) }

        #expect(companion.species.id == OnboardingShowcase.pageOneSpeciesID)
        #expect(companion.variantID == "shubunkin")
        #expect(companion.name.isEmpty)
        #expect(companion.currentIndex == companion.species.stageCount - 2)
        #expect(companion.stages.map(\.status) == [
            .reached(daysAgo(8)),
            .reached(daysAgo(6)), // Day 3 crosses the 15,000-step fry threshold.
            .reached(daysAgo(4)),
            .reached(daysAgo(1)),
            .next(daysFromToday: 1),
        ])
        #expect(companion.stages.filter(\.isCurrent).map(\.index) == [companion.currentIndex])
        // The tank draws the same stage.
        #expect(companion.currentIndex == sample.tank.stageIndex)
    }

    /// The phone's dates are the day it is drawn on, counted the way the app counts them: today is
    /// that day, the plan started five weeks before it, the tank eight days before it, and the
    /// goldfish reaches sub-adult the day before today, across a month's end, a year's end and a leap
    /// day alike. The numbers are the same on every one of those days.
    @Test(
        "page one's phone is dated from the moment it is drawn",
        arguments: [
            Date(timeIntervalSince1970: 1_790_251_200), // 24 September 2026, the pinned day
            Date(timeIntervalSince1970: 1_798_718_400), // 31 December 2026
            Date(timeIntervalSince1970: 1_801_483_200), // 1 February 2027
            Date(timeIntervalSince1970: 1_835_438_400), // 29 February 2028
        ]
    )
    func sampleIsDatedFromItsMoment(now: Date) throws {
        let calendar = Calendar.current
        let sample = OnboardingConceptSample(now: now, calendar: calendar)
        let today = DayKey(now, calendar: calendar)
        func daysAgo(_ days: Int) -> DayKey? { today.adding(days: -days, in: calendar) }

        #expect(sample.today == today)
        #expect(sample.walk.day == today)
        #expect(sample.planStart == daysAgo(OnboardingConceptSample.planAgeDays))
        #expect(sample.plan.startDay == daysAgo(OnboardingConceptSample.planAgeDays))
        #expect(sample.dailyCounts.last?.day == today)
        #expect(sample.dailyCounts.first?.day == daysAgo(OnboardingConceptSample.dailySteps.count - 1))
        #expect(DayKey(sample.tankStartedAt, calendar: calendar) == daysAgo(OnboardingConceptSample.tankAgeDays))
        #expect(sample.tank.dayNumber == OnboardingConceptSample.tankAgeDays + 1)
        let companion = try #require(sample.companion)
        #expect(companion.stages[companion.currentIndex].status == .reached(daysAgo(1)))

        // The numbers do not move with the day.
        let pinned = Self.sample
        #expect(sample.plan.walked.map(\.steps) == pinned.plan.walked.map(\.steps))
        #expect(sample.plan.percentOfTheWay == pinned.plan.percentOfTheWay)
        #expect(sample.plan.daysToTarget == pinned.plan.daysToTarget)
        #expect(sample.tank.tankStepDelta == pinned.tank.tankStepDelta)
        #expect(sample.walk.steps == pinned.walk.steps)
        #expect(sample.walk.goal == pinned.walk.goal)
    }

    /// The Gallery on the phone is the whole catalog in the Gallery's own sections - every biome in
    /// the order every surface draws them, each biome's species in catalog order - and the reader has
    /// raised every species in it, so every habitat is complete.
    @Test("the Gallery on page one's phone is the whole catalog, every species collected")
    func sampleGalleryHasEverySpecies() {
        let catalog = BundledSpeciesRepository().allSpecies()
        let gallery = OnboardingConceptSample.gallery
        let sections = SpeciesCollection.make(catalog: catalog, records: []).sections
        #expect(gallery.sections.map(\.theme) == sections.map(\.theme))
        #expect(gallery.sections.map(\.theme) == SpeciesTheme.allCases)
        #expect(gallery.sections.map { $0.cells.map(\.species.id) } == sections.map { $0.entries.map(\.species.id) })

        #expect(gallery.speciesTotal == catalog.count)
        #expect(gallery.speciesCollected == gallery.speciesTotal)
        #expect(gallery.habitatTotal == SpeciesTheme.allCases.count)
        #expect(gallery.habitatsComplete == gallery.habitatTotal)
        #expect(gallery.sections.allSatisfy { $0.isComplete })
    }

    /// The reader came back to a few species - the three Freshwater fish and the angelfish - and the
    /// Gallery shows a Marble betta and every other species in its standard colours, including
    /// the goldfish and guppy. The Marble betta has artwork for every stage.
    @Test("the Gallery on page one's phone counts 38 creatures, each species in its latest one's colours")
    func sampleGalleryCountsAndColours() throws {
        let gallery = OnboardingConceptSample.gallery
        let cells = gallery.sections.flatMap(\.cells)
        func cell(_ id: String) throws -> OnboardingConceptSample.Gallery.Cell {
            try #require(cells.first { $0.species.id == id }, "no \(id) in the catalog")
        }

        #expect(try cell("goldfish").timesRaised == 3)
        #expect(try cell("betta").timesRaised == 3)
        #expect(try cell("guppy").timesRaised == 2)
        #expect(try cell("angelfish").timesRaised == 2)
        #expect(cells.filter { $0.timesRaised > 1 }.count == OnboardingConceptSample.timesRaised.count)
        #expect(cells.allSatisfy { $0.timesRaised >= 1 })
        #expect(gallery.creaturesRaised == cells.reduce(0) { $0 + $1.timesRaised })
        #expect(gallery.creaturesRaised == 38)

        #expect(try cell("goldfish").variantID == nil)
        #expect(try cell("betta").variantID == "marble")
        #expect(try cell("guppy").variantID == nil)
        #expect(cells.filter { $0.variantID != nil }.count == OnboardingConceptSample.latestColours.count)

        let variants = BundledVariantRepository()
        for id in OnboardingConceptSample.timesRaised.keys {
            _ = try cell(id)
        }
        for (speciesID, variantID) in OnboardingConceptSample.latestColours {
            let species = try cell(speciesID).species
            #expect(variants.variants(forSpeciesID: speciesID).contains { $0.id == variantID }, "\(variantID) is not a \(speciesID) morph")
            #expect(species.resolvesEveryStage(variant: variantID), "\(variantID) has no art for every stage")
        }
    }

    /// Days active are the days the reader has been walking toward a creature: every day of the
    /// history, and before it the rest of the creatures' steps on the tanks' own budgets, at the pace
    /// of the week before the plan. Over the whole of it, the creatures and the betta's tank so far
    /// come to a pace between that week's and today's goal, which is how the reader walks.
    @Test("the Gallery on page one's phone has 516 days active: its creatures' steps at the reader's pace")
    func sampleGalleryDaysActiveAreTheReadersPace() {
        let gallery = OnboardingConceptSample.gallery
        #expect(gallery.daysActive == 516)
        #expect(gallery.daysActive == OnboardingConceptSample.daysActive(creaturesRaised: gallery.creaturesRaised))

        let budgets = (1...gallery.creaturesRaised).reduce(0) { $0 + ProgressionBudgets.stepsBudget(forTankOrdinal: $1) }
        #expect(budgets == 2_250_000)
        let pace = (budgets + Self.sample.tank.tankStepDelta) / gallery.daysActive
        #expect(pace >= 4_400, "\(pace) steps a day")
        #expect(pace <= Self.sample.walk.goal, "\(pace) steps a day")

        // A reader who had raised nothing yet would have been walking the history's days alone.
        #expect(OnboardingConceptSample.daysActive(creaturesRaised: 0) == OnboardingConceptSample.dailySteps.count)
    }

    /// The Gallery's cells in the device are as wide as the Gallery's adaptive grid makes them on
    /// a screen that wide: as many columns of at least 100 pt as fit between the margins, 12 pt
    /// apart. Three of 122 pt on the phone, eight of 113.5 pt on the iPad.
    @Test(
        "the Gallery's cells on page one's device are the app's width on a screen that size",
        arguments: [
            (MockupDevice.iPhone, 3, CGFloat(122)),
            (MockupDevice.iPad, 8, CGFloat(113.5)),
        ]
    )
    func galleryCellsAreTheAppsWidth(device: MockupDevice, columns: Int, cellWidth: CGFloat) {
        let metrics = OnboardingConceptGalleryScreen.Metrics.self
        let chrome = device.conceptChrome
        let width = chrome.screen.width - 2 * metrics.margin
        let fitting = Int((width + metrics.spacing) / (metrics.minimumCellWidth + metrics.spacing))
        #expect(metrics.columns(in: chrome) == fitting)
        #expect(metrics.columns(in: chrome) == columns)
        let shared = (width - CGFloat(fitting - 1) * metrics.spacing) / CGFloat(fitting)
        #expect(abs(metrics.cellWidth(in: chrome) - shared) < 0.001)
        #expect(abs(metrics.cellWidth(in: chrome) - cellWidth) < 0.001)
    }

    /// The phone shows the grid's first four rows, biome by biome, and nothing past them: the
    /// Freshwater three, then all eight of the Amazon's, down to the arapaima and the mimic poison
    /// frog, whose names are the last thing above the tab bar.
    @Test("the Gallery on page one's phone shows its first four rows, down to the arapaima and the frog")
    func galleryShowsItsFirstFourRows() {
        let gallery = OnboardingConceptSample.gallery
        let grid = OnboardingConceptGalleryScreen.Metrics.grid(in: .phone)
        let drawn = OnboardingConceptGalleryPage.drawnSections(of: gallery, grid: grid)
        let rows = drawn.flatMap(\.rows)
        #expect(grid.rows == OnboardingConceptGalleryScreen.Metrics.drawnRows)
        #expect(rows.count == OnboardingConceptGalleryScreen.Metrics.drawnRows)
        #expect(rows.map { $0.map(\.id) } == Self.rows(of: gallery, columns: grid.columns).prefix(rows.count).map { $0.map(\.id) })
        #expect(drawn.map(\.section.theme) == [.freshwater, .amazon])
        #expect(rows.last?.map(\.id) == ["arapaima", "poison-frog"])
    }

    /// An iPad's Gallery opens at its top, and its grid is wide enough to give every biome a row
    /// of its own: eight to a row, which the Amazon's eight fill, so all five biomes are drawn,
    /// every species of each, in the Gallery's order.
    @Test("the Gallery on page one's iPad shows every biome, a row each")
    func padGalleryShowsEveryBiome() {
        let gallery = OnboardingConceptSample.gallery
        let grid = OnboardingConceptGalleryScreen.Metrics.grid(in: .pad)
        let drawn = OnboardingConceptGalleryPage.drawnSections(of: gallery, grid: grid)
        #expect(grid.rows == nil)
        #expect(drawn.map(\.section.theme) == gallery.sections.map(\.theme))
        #expect(drawn.allSatisfy { $0.rows.count == 1 }, "\(drawn.map { $0.rows.count }) rows")
        #expect(drawn.flatMap(\.rows).map { $0.map(\.id) } == Self.rows(of: gallery, columns: grid.columns).map { $0.map(\.id) })
        #expect(drawn.flatMap(\.rows).joined().count == gallery.speciesTotal)
    }

    /// The Gallery's page on the phone fits between the bars in every language. A page taller than
    /// the room it rests in lifts to end clear of the tab bar, toward the navigation bar's edge, so
    /// what this checks is that no language lifts it past `maxLift`, where the navigation bar would
    /// cut its first title. The tall ones are English, where
    /// "Amazon river dolphin" wraps at a cell this narrow, and Japanese and Chinese, whose fonts set
    /// every line taller.
    @Test("the Gallery's page on page one's phone fits above the tab bar, in every language",
          arguments: SnapshotLanguage.allCases)
    func galleryPageFitsAboveTheTabBar(language: SnapshotLanguage) throws {
        let metrics = OnboardingConceptGalleryScreen.Metrics.self
        let chrome = OnboardingConceptChrome.phone
        let height = try #require(Self.idealHeight(width: chrome.screen.width, language: language) {
            OnboardingConceptGalleryPage(gallery: OnboardingConceptSample.gallery, grid: metrics.grid(in: chrome))
                .dynamicTypeSize(.large)
        })
        let room = metrics.pageRoom(in: chrome)
        #expect(
            height <= room + metrics.maxLift,
            "In \(language.label) the Gallery's page is \(height) pt, with \(room) pt where it rests"
        )
    }

    /// An iPhone Duo's Gallery is scrolled past its header, as screenshots of the app on the
    /// Simulator have it, and shows the first four rows of the regular layout's grid: open, five to
    /// a row, Freshwater, the Amazon's two rows and the reef's first; folded, three to a row,
    /// Freshwater and the whole of the Amazon, down to the arapaima and the frog.
    @Test("the Gallery on page one's Duo is scrolled past its header, its first four rows drawn")
    func duoGalleryShowsItsFirstFourRows() {
        let gallery = OnboardingConceptSample.gallery
        let metrics = OnboardingConceptGalleryScreen.Metrics.self

        let open = metrics.grid(in: .duoOpen)
        let openDrawn = OnboardingConceptGalleryPage.drawnSections(of: gallery, grid: open)
        #expect(OnboardingConceptChrome.duoOpen.galleryScrolledTop == 12)
        #expect(open.columns == 5)
        #expect(open.rows == metrics.drawnRows)
        #expect(openDrawn.map(\.section.theme) == [.freshwater, .amazon, .tropicalReef])
        #expect(openDrawn.flatMap(\.rows).map { $0.map(\.id) } == Self.rows(of: gallery, columns: 5).prefix(4).map { $0.map(\.id) })

        let folded = metrics.grid(in: .duoFolded)
        let foldedDrawn = OnboardingConceptGalleryPage.drawnSections(of: gallery, grid: folded)
        #expect(OnboardingConceptChrome.duoFolded.galleryScrolledTop == 4)
        #expect(folded.columns == 3)
        #expect(foldedDrawn.map(\.section.theme) == [.freshwater, .amazon])
        #expect(foldedDrawn.flatMap(\.rows).last?.map(\.id) == ["arapaima", "poison-frog"])

        #expect(OnboardingConceptChrome.pad.galleryScrolledTop == nil)
    }

    /// Nothing of the open Duo's Gallery is drawn under its floating tab bar, in any language: its
    /// four rows end clear of the bar's top edge, lifting at most as far as where its first title
    /// would reach the bar across the top.
    @Test("the Gallery's page on page one's open Duo fits above the tab bar, in every language",
          arguments: SnapshotLanguage.allCases)
    func openDuoGalleryPageFitsAboveTheTabBar(language: SnapshotLanguage) throws {
        let metrics = OnboardingConceptGalleryScreen.Metrics.self
        let chrome = OnboardingConceptChrome.duoOpen
        let height = try #require(Self.idealHeight(width: chrome.screen.width, language: language) {
            OnboardingConceptGalleryPage(gallery: OnboardingConceptSample.gallery, grid: metrics.grid(in: chrome))
                .dynamicTypeSize(.large)
        })
        let tabBarTop = chrome.bottomTabBarCentre.y - OnboardingConceptChrome.BottomTabBar.height / 2
        let room = tabBarTop - chrome.safeAreaTop - metrics.tabBarClearance
        #expect(height <= room, "In \(language.label) the Gallery's page is \(height) pt, with \(room) pt above the tab bar")
    }

    /// Goals met, which only an iPad's Progress tab has the room to show, is the tab's own count
    /// over the sample's plan: its days from the first through today, each measured against the
    /// goal it had then, 23 of them met. Today is not among them - its morning is short of its goal,
    /// as the tank's walk says.
    @Test("goals met on page one's iPad is the Progress tab's count: 23, and not yet today")
    func sampleGoalsMetIsTheTabsCount() throws {
        let sample = Self.sample
        var days: [DayKey] = []
        var day = sample.planStart
        while day <= sample.today {
            days.append(day)
            day = try #require(day.adding(days: 1, in: sample.calendar))
        }
        #expect(days.count == OnboardingConceptSample.planAgeDays + 1)
        #expect(sample.goalsMet == days.filter { sample.history.isGoalMet(on: $0) }.count)
        #expect(sample.goalsMet == 23)
        #expect(!sample.history.isGoalMet(on: sample.today))
    }

    /// The companion card's next stage is the tank's own projection for this tank and walk: the
    /// goldfish is 9,250 steps short of grown, finishing today's walk leaves 6,070 of them, and
    /// tomorrow's goal is 6,300.
    @Test("page one's sample promises what the tank would: the Shubunkin grows up tomorrow")
    func sampleProjectionGrowsUpTomorrow() throws {
        let projection = try #require(Self.sample.projection)
        #expect(projection == DailyWalkProjection(milestone: .growsUp, daysFromToday: 1))
    }

    /// The creature rests where the tank would rest it on this screen: halfway down the water
    /// between the camera button and the steps panel, 12 pt clear of each, at the tank's own size
    /// for a screen that big, centred across.
    @Test("the creature on page one's device rests in the tank's band, at the tank's size", arguments: MockupDevice.allCases)
    func tankCreatureRestsInTheBand(device: MockupDevice) {
        let chrome = device.conceptChrome
        let screen = chrome.screen
        let frame = OnboardingConceptTankScreen.creatureFrame(in: chrome)
        let side = CreatureShowcaseView.tankCreatureLongestEdge(onScreenOfSize: screen)
        let tank = OnboardingConceptTankScreen.TankChrome.self
        let buttonBottom = tank.memoryButtonBottom(in: chrome, showsWeather: false)
        let panelTop = tank.panelTop(in: chrome)
        #expect(buttonBottom == tank.waterTop(in: chrome) + 54)
        #expect(abs(frame.width * screen.width - side) < 0.000_1)
        #expect(abs(frame.height * screen.height - side) < 0.000_1)
        #expect(abs(frame.midX - 0.5) < 0.000_1)
        #expect(abs(frame.midY * screen.height - (buttonBottom + 12 + panelTop - 12) / 2) < 0.000_1)
        // The whole square is water: below the camera button and above the panel.
        #expect(frame.minY * screen.height > buttonBottom)
        #expect(frame.maxY * screen.height < panelTop)
    }

    /// With weather the camera button stands under the forecast, 12 pt below it, and the creature's
    /// band starts 12 pt under the button, as the tank's sky chrome lays them out.
    @Test("with weather, page one's camera button stands under the forecast", arguments: MockupDevice.allCases)
    func weatherPutsTheCameraUnderTheForecast(device: MockupDevice) {
        let chrome = device.conceptChrome
        let tank = OnboardingConceptTankScreen.TankChrome.self
        let readout = tank.weatherReadoutHeight(in: chrome)
        #expect(tank.memoryButtonBottom(in: chrome, showsWeather: true) == tank.waterTop(in: chrome) + readout + 12 + 54)
        #expect(tank.bandTop(in: chrome, showsWeather: true) == tank.memoryButtonBottom(in: chrome, showsWeather: true) + 12)
    }

    /// Pixfin rests on the panel at the tank's size: on a phone 58% of the panel's width, at most
    /// 320 pt; on an iPad grown to 55% of it, at most 540 pt, but its shown part never over a
    /// quarter of the water above the panel.
    @Test("Pixfin on page one's device rests at the tank's size")
    func restingDiverTakesTheTanksSize() {
        typealias Screen = OnboardingConceptTankScreen
        // A phone's panel, 402 - 2 x 20 pt wide.
        #expect(abs(Screen.diverWidth(forPanelWidth: 362, waterHeight: 600) - 362 * 0.58) < 0.000_1)
        // On a phone-sized page the panel counts up to 520 pt, so the diver stops at 58% of that.
        #expect(abs(Screen.diverWidth(forPanelWidth: 580, waterHeight: 2_000) - 520 * 0.58) < 0.000_1)
        // A tall iPad: 55% of the panel, held to 540 pt.
        #expect(Screen.diverWidth(forPanelWidth: 984, waterHeight: 10_000) == 540)
        // A short, wide page: held to a quarter of the water, never under the phone size.
        let short = Screen.diverWidth(forPanelWidth: 984, waterHeight: 700)
        #expect(abs(DiverPeek.shownHeight(canvasWidth: short) - 175) < 0.001)
        #expect(short > 520 * 0.58)
        // Never under the phone size, however short the water.
        #expect(abs(Screen.diverWidth(forPanelWidth: 984, waterHeight: 100) - 520 * 0.58) < 0.000_1)
    }

    // MARK: Devices

    /// Each device is drawn in its own layout under its own status bar, on its own screen.
    @Test("each device's screens take the device's own screen, layout and status bar")
    func chromeFollowsTheDevice() {
        let phone = MockupDevice.iPhone.conceptChrome
        #expect(phone.screen == MockupDevice.iPhone.screen)
        #expect(phone.layout == .compact)
        #expect(phone.statusBar == .phone)
        #expect(phone.homeIndicator == nil)

        let pad = MockupDevice.iPad.conceptChrome
        #expect(pad.screen == MockupDevice.iPad.screen)
        #expect(pad.layout == .regular)
        #expect(pad.tabBar == .top)
        #expect(pad.statusBar == .pad)
        #expect(pad.homeIndicator != nil)

        let folded = MockupDevice.iPhoneDuoFolded.conceptChrome
        #expect(folded.screen == MockupDevice.iPhoneDuoFolded.screen)
        #expect(folded.layout == .regular)
        #expect(folded.statusBar == .duo(.folded))
        #expect(folded.homeIndicator == nil)

        let open = MockupDevice.iPhoneDuoOpen.conceptChrome
        #expect(open.screen == MockupDevice.iPhoneDuoOpen.screen)
        #expect(open.layout == .regular)
        #expect(open.statusBar == .duo(.open))
        #expect(open.homeIndicator == nil)
    }

    /// The open Duo's tabs are laid out where screenshots of the app on the Simulator's iPhone Duo
    /// put them: in the regular layout, but under a tab bar floating 401 pt wide over the foot of
    /// the screen, 21 pt up, the tank's content starting 90 pt down and its panel 30 pt over the
    /// tab bar, and the tab's buttons centred 48 pt down with the last one's middle 501 pt in.
    @Test("the tabs on page one's open Duo are laid out where the app lays them out")
    func openDuoIsLaidOutAsTheAppsIs() {
        let chrome = OnboardingConceptChrome.duoOpen
        #expect(chrome.tabBar == .bottom(width: 401))
        #expect(chrome.bottomTabBarCentre.y + OnboardingConceptChrome.BottomTabBar.height / 2 == 930)
        let tank = OnboardingConceptTankScreen.TankChrome.self
        #expect(tank.waterTop(in: chrome) == 90)
        #expect(tank.panelTop(in: chrome) + tank.panelHeight == 838)
        #expect(chrome.toolbar.centreY == 48)
        #expect(chrome.toolbar.buttonDiameter == 48)
        #expect(chrome.screen.width - chrome.toolbar.trailingInset == 525)
    }

    /// The folded Duo's tabs are laid out where screenshots of the app on the Simulator's iPhone Duo
    /// put them: in the regular layout left of a column down the right side, the content ending
    /// 383 pt in, the tank's content starting 8 pt down and its panel ending 610 pt down, the large titles'
    /// band starting 30 pt down, the tab's buttons stacked from 197 pt centred 419 pt in, and the
    /// tab bar upright at the column's foot, from 394 to 442 pt across and 439 to 650 pt down.
    @Test("the tabs on page one's folded Duo are laid out where the app lays them out")
    func foldedDuoIsLaidOutAsTheAppsIs() {
        let chrome = OnboardingConceptChrome.duoFolded
        #expect(chrome.contentWidth == 383)
        let tank = OnboardingConceptTankScreen.TankChrome.self
        #expect(tank.waterTop(in: chrome) == 8)
        #expect(tank.panelTop(in: chrome) + tank.panelHeight == 610)
        #expect(chrome.largeTitleTop == 30)
        #expect(chrome.toolbar.axis == .vertical)
        #expect(chrome.toolbar.centreY == 197)
        #expect(chrome.screen.width - chrome.toolbar.trailingInset - chrome.toolbar.buttonDiameter / 2 == 419)
        #expect(chrome.tabBar == .trailing(size: CGSize(width: 48, height: 211), trailingGap: 24, bottomGap: 28))
        #expect(OnboardingConceptGalleryScreen.Metrics.columns(in: chrome) == 3)
    }

    /// The floating tab bar is a phone's 22 pt in from each side, and never wider than the open
    /// Duo's, so a phone's stays as it was.
    @Test("the floating tab bar keeps a phone's margins, and never grows past 401 pt")
    func bottomTabBarWidth() {
        typealias Bar = OnboardingConceptChrome.BottomTabBar
        #expect(Bar.width(onScreenWidth: 430) == 386)
        #expect(Bar.width(onScreenWidth: 669) == 401)
        #expect(OnboardingConceptChrome.phone.bottomTabBarSize.width == 386)
    }

    /// The tank on an iPad is laid out where screenshots of the app on the Simulator's iPad Pro
    /// 13-inch (M5) put it: the content starting 94 pt down, under the tab bar's row, and the
    /// steps panel ending 1,326 pt down, 50 pt above the foot of the screen, 96 pt tall now that
    /// it has no projection line (it started at 1,211 pt with it). The creature rests halfway
    /// between the camera button (to 148 pt) and the panel, 12 pt clear of each: 689 pt down. On
    /// the phone the content starts 70 pt down.
    @Test("the tank on page one's iPad is laid out where the app lays it out")
    func padTankIsLaidOutAsTheAppsIs() {
        let tank = OnboardingConceptTankScreen.TankChrome.self
        let padWaterTop: CGFloat = 94
        let padPanelBottom: CGFloat = 1_326
        let phoneWaterTop: CGFloat = 70
        #expect(tank.waterTop(in: .pad) == padWaterTop)
        #expect(tank.panelTop(in: .pad) + tank.panelHeight == padPanelBottom)
        #expect(tank.memoryButtonBottom(in: .pad, showsWeather: false) == 148)
        #expect(tank.waterTop(in: .phone) == phoneWaterTop)

        let screen = OnboardingConceptChrome.pad.screen
        let restingY = OnboardingConceptTankScreen.creatureFrame(in: .pad).midY * screen.height
        #expect(abs(restingY - 689) < 1.0, "the creature rests \(restingY) pt down")
    }

    /// The iPad's tab bar sits in the middle of the row across the top of its screen, and the
    /// Gallery's two buttons at the row's right end: in every language the bar's names are short
    /// enough to keep the bar clear of them.
    @Test("the iPad's tab bar keeps clear of the Gallery's buttons, in every language", arguments: SnapshotLanguage.allCases)
    func padTabBarClearsTheButtons(language: SnapshotLanguage) throws {
        let bar = try #require(Self.idealSize(language: language) {
            OnboardingConceptTopTabBar(selected: .gallery)
        })
        let screen = OnboardingConceptChrome.pad.screen
        let buttons = OnboardingConceptToolbarButtons.width(count: OnboardingConceptGalleryScreen.Metrics.toolbarSymbols.count)
        let buttonsLeading = screen.width - OnboardingConceptChrome.TopRow.buttonInset - buttons
        let barTrailing = (screen.width + bar.width) / 2
        #expect(
            barTrailing + 12 <= buttonsLeading,
            "In \(language.label) the tab bar is \(bar.width) pt wide and ends \(barTrailing) pt across, the buttons start \(buttonsLeading) pt across"
        )
    }

    /// The iPad's Gallery has its segmented control at the start of the row across the top, as the
    /// app's bar has it: in every language it ends clear of the tab bar in the row's middle.
    @Test("the iPad's tab bar keeps clear of the Gallery's segments, in every language", arguments: SnapshotLanguage.allCases)
    func padTabBarClearsTheSegments(language: SnapshotLanguage) throws {
        let bar = try #require(Self.idealSize(language: language) {
            OnboardingConceptTopTabBar(selected: .gallery)
        })
        let segments = try #require(Self.idealSize(language: language) {
            OnboardingConceptSegmentedControl(segments: OnboardingConceptGalleryScreen.segments)
        })
        let chrome = OnboardingConceptChrome.pad
        let segmentsTrailing = chrome.toolbar.leadingInset + segments.width
        let barLeading = (chrome.screen.width - bar.width) / 2
        #expect(
            segmentsTrailing + 12 <= barLeading,
            "In \(language.label) the segments end \(segmentsTrailing) pt across, the tab bar starts \(barLeading) pt across"
        )
    }

    /// The phone's Gallery bar holds the segmented control at its leading end and the two buttons
    /// at its trailing end: in every language the control's names are short enough to keep it
    /// clear of the buttons.
    @Test("the phone's Gallery bar fits its segments beside its buttons, in every language", arguments: SnapshotLanguage.allCases)
    func phoneGalleryBarFitsTheSegments(language: SnapshotLanguage) throws {
        let segments = try #require(Self.idealSize(language: language) {
            OnboardingConceptSegmentedControl(segments: OnboardingConceptGalleryScreen.segments)
        })
        let screen = OnboardingConceptChrome.phone.screen
        let inset: CGFloat = 20
        let buttons = OnboardingConceptToolbarButtons.width(count: OnboardingConceptGalleryScreen.Metrics.toolbarSymbols.count)
        let buttonsLeading = screen.width - inset - buttons
        #expect(
            inset + segments.width + 12 <= buttonsLeading,
            "In \(language.label) the segments are \(segments.width) pt wide, the buttons start \(buttonsLeading) pt across"
        )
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
        let plan = OnboardingConceptLayout.plan(
            pageSize: page,
            copyHeight: copy,
            fullScreenHeight: screen.height,
            device: .iPhone
        )
        #expect(
            plan.showsDevice,
            "In \(language.label) the page is \(page.height) pt and its words \(copy) pt, which leaves the phone \(plan.deviceHeight) pt"
        )
    }

    // MARK: Helpers

    /// The widths of the pages the tour runs on with `device` on its wheel: the phones', an SE's
    /// among them, or the iPads' either way up, their sheets' and their Split View's.
    private static func pageWidths(for device: MockupDevice) -> [CGFloat] {
        switch device {
        case .iPhone:          [375, 390, 402, 440]
        case .iPad:            [540, 704, 744, 820, 834, 1024, 1032, 1133, 1180, 1210, 1366, 1376]
        case .iPhoneDuoFolded: [466]
        case .iPhoneDuoOpen:   [669, 951]
        }
    }

    /// The tallest the layout draws `device` on a page `pageWidth` wide: the drawing's own
    /// height, or what the page's margins leave for its width.
    private static func largestDeviceHeight(pageWidth: CGFloat, device: MockupDevice) -> CGFloat {
        let drawing = device.size
        let byWidth = (pageWidth - 2 * OnboardingConceptLayout.Metrics.sideMargin) * drawing.height / drawing.width
        return min(drawing.height, byWidth)
    }

    /// How far across the wheel's frame the device `spacing` round the wheel reaches at rest,
    /// clockwise for the next device and counterclockwise for the last: its corners, turned about
    /// the hub straight below the middle of the device on screen, which is centred on the page.
    private static func neighbourSpan(device: CGSize, pageWidth: CGFloat, clockwise: Bool) -> ClosedRange<CGFloat> {
        let hub = OnboardingConceptCarousel.hubDistance(device: device, pageWidth: pageWidth)
        let angle = CGFloat((clockwise ? 1.0 : -1.0) * OnboardingConceptCarousel.spacing.radians)
        let corners: [(CGFloat, CGFloat)] = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        let xs = corners.map { corner -> CGFloat in
            // The corner from the hub, which is `hub` below the device's middle.
            let dx = corner.0 * device.width / 2
            let dy = corner.1 * device.height / 2 - hub
            // Clockwise on a screen whose y runs down.
            return pageWidth / 2 + dx * cos(angle) - dy * sin(angle)
        }
        return xs.min()!...xs.max()!
    }

    /// The Gallery's grid, `columns` to a row and biome by biome, every row of it: what the Gallery
    /// lays out, which the device draws all or the first rows of.
    private static func rows(
        of gallery: OnboardingConceptSample.Gallery,
        columns: Int
    ) -> [[OnboardingConceptSample.Gallery.Cell]] {
        gallery.sections.flatMap { section in
            stride(from: 0, to: section.cells.count, by: columns).map {
                Array(section.cells[$0..<min($0 + columns, section.cells.count)])
            }
        }
    }

    /// The page page one gets inside the shell's column on a screen `column` big, in `language`:
    /// its top band, which page one draws nothing in, and its pinned bar holding Get started,
    /// which is what a new reader's first launch draws.
    private static func pageSize(column: CGSize, language: SnapshotLanguage) -> CGSize? {
        let recorder = SizeRecorder()
        let renderer = ImageRenderer(
            content: OnboardingShellColumn(
                topBar: OnboardingTopBar.Model(showsChrome: false, position: 1, count: 4, isBackEnabled: true),
                onBack: {},
                page: { PageSizeProbe(recorder: recorder) { Color.clear } },
                bar: { OnboardingConceptControls() }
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

    /// The size `content` asks for with nothing to go by in either direction, in `language`: what
    /// a view that sizes itself to its words, as the iPad's tab bar does, is drawn at.
    private static func idealSize<Content: View>(
        language: SnapshotLanguage,
        @ViewBuilder content: () -> Content
    ) -> CGSize? {
        let recorder = SizeRecorder()
        let renderer = ImageRenderer(
            content: IdealSizeProbe(recorder: recorder) {
                content()
            }
            .snapshotLanguage(language)
        )
        _ = renderer.uiImage
        return recorder.size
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

/// Offers its content nothing to go by in either direction and keeps the size it asks for: the
/// question a view that sizes itself to its words answers.
private struct IdealSizeProbe: Layout {

    let recorder: SizeRecorder

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let size = subviews.first?.sizeThatFits(.unspecified) ?? .zero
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
