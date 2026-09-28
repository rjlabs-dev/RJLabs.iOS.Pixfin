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

    /// The moment the example reader is drawn at here: Thursday, 24 September 2026, at noon UTC,
    /// the day the snapshot suite pins page one to. Every number below holds on any day; only the
    /// dates move (`sampleIsDatedFromItsMoment`).
    private static let now = Date(timeIntervalSince1970: 1_790_251_200)
    private static let sample = OnboardingConceptSample(now: now)

    /// The first screen is page one's betta, nine days into its tank and a stage short of grown, and
    /// its walk is the plan's goal for today on the second: one reader on both screens.
    @Test("page one's screens tell one story: the betta's tank, its walk as today's goal")
    func sampleTellsOneStory() throws {
        let sample = Self.sample
        let snapshot = sample.tank
        let tank = try #require(snapshot.tank)
        let species = tank.companionSpecies
        #expect(species.id == OnboardingShowcase.pageOneSpeciesID)
        #expect(tank.journeyID == BundledJourneyRepository.JourneyID.quietPond)
        #expect(!tank.isCompleted)
        #expect(snapshot.stageIndex == species.stageCount - 2, "the betta is drawn at stage \(snapshot.stageIndex)")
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
    /// day, a fry two days later, a juvenile two after that, a sub-adult yesterday, and grown up
    /// tomorrow, the day the tank's line under its walk names.
    @Test("the companion on page one's phone reached its stages on the days its steps did")
    func sampleCompanionIsDatedByItsSteps() throws {
        let sample = Self.sample
        let companion = try #require(sample.companion)
        func daysAgo(_ days: Int) -> DayKey? { sample.today.adding(days: -days, in: sample.calendar) }

        #expect(companion.species.id == OnboardingShowcase.pageOneSpeciesID)
        #expect(companion.name.isEmpty)
        #expect(companion.currentIndex == companion.species.stageCount - 2)
        #expect(companion.stages.map(\.status) == [
            .reached(daysAgo(8)),
            .reached(daysAgo(6)),
            .reached(daysAgo(4)),
            .reached(daysAgo(1)),
            .next(daysFromToday: 1),
        ])
        #expect(companion.stages.filter(\.isCurrent).map(\.index) == [companion.currentIndex])
        // The tank draws the same stage.
        #expect(companion.currentIndex == sample.tank.stageIndex)
    }

    /// The phone's dates are the day it is drawn on, counted the way the app counts them: today is
    /// that day, the plan started five weeks before it, the betta's tank eight days before it, and
    /// its last stage was reached the day before - across a month's end, a year's end and a leap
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
        #expect(gallery.sections.allSatisfy(\.isComplete))
    }

    /// The reader came back to a few species - the three Freshwater fish and the angelfish - and the
    /// Gallery draws each species in the colours its latest raising wore: a Shubunkin goldfish, a
    /// Marble betta, and every other in its own, the guppy included. Each colour is a morph its
    /// species really has, drawn for every stage, so the tile shows the morph rather than falling
    /// back to the species' own art.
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

        #expect(try cell("goldfish").variantID == "shubunkin")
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

    /// The Gallery's cells on the phone are as wide as the Gallery's adaptive grid makes them on a
    /// phone that wide: as many columns of at least 100 pt as fit between the margins, 12 pt apart.
    @Test("the Gallery's cells on page one's phone are the app's width on a phone that size")
    func galleryCellsAreTheAppsWidth() {
        let metrics = OnboardingConceptGalleryScreen.Metrics.self
        let width = PhoneMockupGeometry.screen.width - 2 * metrics.margin
        let columns = Int((width + metrics.spacing) / (100 + metrics.spacing))
        #expect(columns == metrics.columns)
        #expect(abs(metrics.cellWidth - (width - CGFloat(columns - 1) * metrics.spacing) / CGFloat(columns)) < 0.001)
        #expect(abs(metrics.cellWidth - 122) < 0.001)
    }

    /// The phone shows the grid's first three rows, biome by biome, and nothing past them: the
    /// Freshwater three, then the Amazon's first six, down to the piranha, the electric eel and the
    /// silver arowana, whose names are the last thing above the tab bar.
    @Test("the Gallery on page one's phone shows its first three rows, down to the piranha, eel and arowana")
    func galleryShowsItsFirstThreeRows() {
        let gallery = OnboardingConceptSample.gallery
        let drawn = OnboardingConceptGalleryPage.drawnSections(of: gallery)
        let rows = drawn.flatMap(\.rows)
        let columns = OnboardingConceptGalleryScreen.Metrics.columns
        let grid = gallery.sections.flatMap { section in
            stride(from: 0, to: section.cells.count, by: columns).map {
                Array(section.cells[$0..<min($0 + columns, section.cells.count)])
            }
        }
        #expect(rows.count == OnboardingConceptGalleryScreen.Metrics.drawnRows)
        #expect(rows.map { $0.map(\.id) } == grid.prefix(rows.count).map { $0.map(\.id) })
        #expect(drawn.map(\.section.theme) == [.freshwater, .amazon])
        #expect(rows.last?.map(\.id) == ["piranha", "electric-eel", "silver-arowana"])
    }

    /// The Gallery's page on the phone, header and rows, fits above the tab bar in every language.
    /// A page taller than the room it rests in lifts to end clear of the bar, sliding the header's
    /// top further under the nav bar, so what this checks is that no language lifts it past
    /// `maxLift`, where the header's numbers would reach the bar. The tall ones are English, where
    /// "Amazon river dolphin" wraps at a cell this narrow, and Japanese and Chinese, whose fonts set
    /// every line taller.
    @Test("the Gallery's page on page one's phone fits above the tab bar, in every language",
          arguments: SnapshotLanguage.allCases)
    func galleryPageFitsAboveTheTabBar(language: SnapshotLanguage) throws {
        let height = try #require(Self.idealHeight(width: PhoneMockupGeometry.screen.width, language: language) {
            OnboardingConceptGalleryPage(gallery: OnboardingConceptSample.gallery)
                .dynamicTypeSize(.large)
        })
        let metrics = OnboardingConceptGalleryScreen.Metrics.self
        #expect(
            height <= metrics.pageRoom + metrics.maxLift,
            "In \(language.label) the Gallery's page is \(height) pt, with \(metrics.pageRoom) pt where it rests"
        )
    }

    /// The line under the tank's walk is the tank's own projection for this tank and walk: the
    /// betta is 9,250 steps short of grown, finishing today's walk leaves 6,070 of them, and
    /// tomorrow's goal is 6,300.
    @Test("the tank on page one's phone promises what the tank would: the betta grows up tomorrow")
    func sampleProjectionGrowsUpTomorrow() throws {
        let projection = try #require(Self.sample.projection)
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
