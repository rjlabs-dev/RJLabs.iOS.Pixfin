import AppDependencies
import CoreGraphics
import CreatureSimulation
import Foundation
import Models
import Onboarding
import Progression
import Sharing
import Testing

@testable import Paywall

/// The showcase's plan, the rules that are not drawing: the week it reads, the goal it starts from
/// without one, whether it may say the plan came from the reader's answers, which obstacle it
/// answers, which sentence plays in which scene and for how long, when it may draw, and how large an iPad draws it. The walk page's rules
/// until it was folded into the showcase.
///
/// Every expected size is a typed `CGFloat` local: `#expect` type-checks its two sides apart, so a
/// bare integer literal beside a `CGFloat` compares false however equal the two are.
@MainActor
struct PaywallShowcasePlanTests {

    init() {
        // Without a week the plan starts from the tour's answers, which are persisted, so they
        // are cleared for each test.
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0 = OnboardingProfile() }
    }

    /// Six recorded days averaging 4,300 and one with nothing on it.
    private static let ordinaryCounts = [4_200, 4_400, 0, 4_300, 4_250, 4_350, 4_300]

    private static func isClose(_ value: CGFloat, _ expected: CGFloat) -> Bool {
        abs(value - expected) < 0.001
    }

    // MARK: The week

    @Test("a week keeps its days, the empty one included, and the pace they set")
    func weekKeepsItsDays() throws {
        let week = try #require(PaywallWeek(dailyCounts: stepWeek(Self.ordinaryCounts), stepsBudget: 40_000))
        #expect(week.counts == Self.ordinaryCounts)
        // A first tank's 40,000 steps at the 4,800 a day that 4,300 plans.
        #expect(week.pace == StepPace(dailyAverage: 4_300, daysToGrowUp: 8))
    }

    @Test("too few days make no week")
    func tooFewDaysMakeNoWeek() {
        #expect(PaywallWeek(dailyCounts: stepWeek([0, 0, 0, 0, 0, 6_000, 7_000]), stepsBudget: 40_000) == nil)
        #expect(PaywallWeek(dailyCounts: [], stepsBudget: 40_000) == nil)
    }

    // MARK: The starting goal

    /// Read when the paywall is presented, from how active the reader said their days are. Not
    /// parameterized: the answers are persisted, and the cases of one parameterized test share them.
    @Test("without a week the plan starts from the tour's activity answer, or 5,000 unasked")
    func starterGoalReadsTheTour() {
        #expect(PaywallFeature.State(entryPoint: .launchGate, presentation: .guided).starterGoal == 5_000)

        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0.activity = .sitting }
        #expect(PaywallFeature.State(entryPoint: .launchGate, presentation: .guided).starterGoal == 3_500)

        $profile.withLock { $0.activity = .very }
        #expect(PaywallFeature.State(entryPoint: .newTankGate, presentation: .guided).starterGoal == 10_000)
    }

    // MARK: Based on your answers

    /// Every guided paywall draws this page, including for a reader the tour never asked.
    @Test("the page only claims to be based on answers the reader gave")
    func basedOnAnswersNeedsAnswers() {
        #expect(!PaywallShowcasePage.isBasedOnAnswers(OnboardingProfile()))
        #expect(PaywallShowcasePage.isBasedOnAnswers(OnboardingProfile(activity: .sitting)))
        #expect(PaywallShowcasePage.isBasedOnAnswers(OnboardingProfile(obstacles: [.weather])))
    }

    // MARK: Drawn larger on an iPad

    @Test("every phone draws the page at its own size, however tall")
    func phonesDrawThePageAtItsOwnSize() {
        let own: CGFloat = 1
        let phones: [(width: CGFloat, room: CGFloat)] = [(375, 652), (402, 702), (440, 784), (375, 535)]
        for phone in phones {
            #expect(Self.isClose(PaywallShowcasePage.pageScale(width: phone.width, room: phone.room, textGrowth: 1), own))
        }
    }

    @Test("an iPad draws it as large as its width and height allow, up to half as large again")
    func iPadsDrawThePageLarger() {
        let most: CGFloat = 1.5
        #expect(Self.isClose(PaywallShowcasePage.pageScale(width: 1032, room: 1240, textGrowth: 1), most))

        // On its side a 13-inch iPad's height decides.
        let byHeight: CGFloat = 898.0 / 780.0
        #expect(Self.isClose(PaywallShowcasePage.pageScale(width: 1376, room: 898, textGrowth: 1), byHeight))
    }

    @Test("at the larger accessibility sizes the page does not grow")
    func accessibilitySizesDoNotGrowThePage() {
        // The third accessibility size sets body text at 40 pt.
        let own: CGFloat = 1
        #expect(Self.isClose(PaywallShowcasePage.pageScale(width: 1032, room: 1240, textGrowth: 40.0 / 17.0), own))
    }

    // MARK: The languages

    /// The showcase's plan words are English keys, so a string nobody translated still draws, in
    /// English, inside a German or Japanese paywall. Every language's table has to hold every key
    /// English has, the regional ones included, since iOS does not fall back from them key by key.
    @Test("every paywall string is in every shipped language")
    func everyStringIsTranslated() throws {
        func table(_ localization: String) -> [String: Any]? {
            guard let path = Bundle.module.path(
                forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: localization
            ) else { return nil }
            return NSDictionary(contentsOfFile: path) as? [String: Any]
        }
        let english = try #require(table("en"))
        for localization in ["de", "es", "fr", "fr-CA", "it", "ja", "pt", "zh-Hans", "zh-Hant", "en-GB", "en-AU", "en-CA", "en-NZ"] {
            let keys = try #require(table(localization), "\(localization) has no table").keys
            let missing = Set(english.keys).subtracting(keys)
            #expect(missing.isEmpty, "\(localization) is missing \(missing.sorted())")
        }
    }
}

// MARK: - The obstacles and the scenes

extension PaywallShowcasePlanTests {

    private typealias Caption = PaywallShowcaseCaption

    @Test("the first obstacle is picked in a fixed order, the most specific barriers first")
    func obstaclesPickTheFirst() {
        #expect(WalkObstacles(obstacles: [.scrolling, .weather, .busy], prior: []).first == .weather)
        #expect(WalkObstacles(obstacles: [.scrolling, .busy], prior: []).first == .busy)
        #expect(WalkObstacles(obstacles: [.scrolling, .start], prior: []).first == .start)
        #expect(WalkObstacles(obstacles: [.scrolling], prior: [.forgot]).first == .forgetting)
        #expect(WalkObstacles(obstacles: [.scrolling], prior: []).first == .scrolling)
        #expect(WalkObstacles(obstacles: [], prior: [.effort]).first == .effort)
        #expect(WalkObstacles(obstacles: [.boring, .motivation], prior: []).first == .other)
    }

    @Test("forgetting counts as an obstacle or as why another app stopped working")
    func forgettingFromEitherAnswer() {
        #expect(WalkObstacles(obstacles: [.forget], prior: []).forgets)
        #expect(WalkObstacles(obstacles: [.weather], prior: [.forgot]).forgets)
        #expect(!WalkObstacles(obstacles: [.weather], prior: [.boring]).forgets)
    }

    /// One sentence a scene, narrating what the phone then shows: the beats that share a
    /// sentence play as one scene, which the progress counts and a tap skips.
    @Test("a weather reader's scenes, one sentence each, the sky among them")
    func weatherReadersScenes() {
        let obstacles = WalkObstacles(obstacles: [.weather], prior: [])
        let beats = PaywallShowcaseBeat.sequence(placements: [.homeScreen], obstacle: obstacles.first)
        let scenes = PaywallShowcaseScene.scenes(along: beats, obstacles: obstacles)
        #expect(scenes.map(\.caption) == [
            .teaser,
            .growsWithSteps(.plain),
            .dailyGoal,
            .planTarget,
            .sky,
            .homeScreen,
            .wrist,
            .reminder(forgetting: false),
            .outcome,
        ])
        #expect(scenes[0].beats == [.teaser, .teaserArriving, .teaserGrown])
        #expect(scenes[1].beats == [.arrive, .walk])
        #expect(scenes[5].beats == [.zoomWidget, .widgetLarge, .widgetExtraLarge])
    }

    @Test("the first sentence speaks to the obstacles that have no scene of their own")
    func firstSentenceFollowsTheObstacle() {
        let leads: [(Set<OnboardingProfile.Obstacle>, Set<OnboardingProfile.OtherAppsReason>, Caption.Lead)] = [
            ([.busy], [], .busy),
            ([.start], [], .start),
            ([.scrolling], [], .scrolling),
            ([], [.effort], .effort),
            ([.weather], [], .plain),
            ([.forget], [], .plain),
            ([], [], .plain),
        ]
        for (answers, prior, lead) in leads {
            let obstacles = WalkObstacles(obstacles: answers, prior: prior)
            #expect(Caption.caption(for: .arrive, obstacles: obstacles) == .growsWithSteps(lead), "\(answers) \(prior)")
        }
    }

    @Test("the reminder speaks to forgetting where the reader forgets")
    func reminderFollowsForgetting() {
        let forgets = WalkObstacles(obstacles: [.busy], prior: [.forgot])
        #expect(Caption.caption(for: .reminder, obstacles: forgets) == .reminder(forgetting: true))
        let remembers = WalkObstacles(obstacles: [.busy], prior: [])
        #expect(Caption.caption(for: .reminder, obstacles: remembers) == .reminder(forgetting: false))
    }

    /// Every scene cuts in and plays its sentence over its picture at once: it lasts as long as
    /// its picture, or as long as its words take to come in and be read where they run longer,
    /// and the progress segment covers the cut too. No scene holds a picture past about five
    /// seconds without a cut, but the end and the completion's run of beats.
    @Test("every scene plays its words over its picture, as long as the longer of the two")
    func scenesPlayWordsOverThePicture() {
        let seeing: Double = 1.5
        let words = 7
        let reading = PaywallShowcaseScene.readingTime(words: words, reveals: true, reduceMotion: false)
        #expect(abs(reading - ((Double(words) + PaywallShowcaseWordRenderer.heroSettle) * PaywallShowcaseScene.wordInterval + PaywallShowcaseScene.readTail)) < 0.001)
        #expect(PaywallShowcaseScene.readingTime(words: 0, reveals: true, reduceMotion: false) == 0)
        #expect(PaywallShowcaseScene.readingTime(words: words, reveals: false, reduceMotion: false) == PaywallShowcaseScene.readTail)
        for obstacle: WalkObstacles.Obstacle in [.weather, .other] {
            let obstacles = WalkObstacles(obstacles: obstacle == .weather ? [.weather] : [], prior: [])
            let beats = PaywallShowcaseBeat.sequence(placements: [.watch], obstacle: obstacle)
            for scene in PaywallShowcaseScene.scenes(along: beats, obstacles: obstacles) {
                let pictures = scene.beats.map(\.hold).reduce(0, +)
                #expect(pictures >= seeing, "\(scene.caption)")
                let said = scene.caption.showsWords ? reading : 0
                #expect(abs(scene.duration(reduceMotion: false, words: words, reveals: true) - (PaywallShowcaseScene.cut + max(pictures, said))) < 0.001, "\(scene.caption)")
                #expect(scene.duration(reduceMotion: true, words: words, reveals: false) > scene.duration(reduceMotion: false, words: 0, reveals: false))
                if scene.caption != .outcome {
                    #expect(pictures <= 5, "\(scene.caption) holds too long without a cut")
                }
            }
        }
    }

    /// The video opens on the payoff, the companion grown, rising in from below on its full tank
    /// and only then turning to the completed screen, so the celebration's ring plays in sight;
    /// then the story starts on Day 1.
    @Test("the video opens on the companion grown, rising in, its celebration in sight, before Day 1")
    func opensOnThePayoff() throws {
        let obstacles = WalkObstacles(obstacles: [], prior: [])
        let beats = PaywallShowcaseBeat.sequence(placements: [.homeScreen], obstacle: obstacles.first)
        let scenes = PaywallShowcaseScene.scenes(along: beats, obstacles: obstacles)
        let first = try #require(scenes.first)
        #expect(first.caption == .teaser)
        #expect(first.caption.showsWords)
        #expect(first.beats == [.teaser, .teaserArriving, .teaserGrown])
        #expect(first.beats.map(\.completion) == [nil, .arriving, .grown], "the completed screen, and its ring, wait for the phone to rise")
        #expect(PaywallShowcaseBeat.teaserGrown.growsInSight, "the creature grows on it, with the stage-up's halo")
        #expect(PaywallShowcaseBeat.teaserGrown.completesTank)
        #expect(Set(PaywallShowcaseBeat.allCases.filter(\.risesIn)) == [.teaser])
        #expect(scenes[1].beats.first == .arrive, "the story starts on Day 1")

        let species = try #require(BundledSpeciesRepository().species(id: "goldfish"))
        let goal = 4_800
        let budget = ProgressionBudgets.stepsBudget(forTankOrdinal: 1)
        let grown = PaywallShowcaseBeat.teaserGrown.progress(goal: goal, species: species)
        #expect(grown.tankSteps == budget)
        let teaser = PaywallShowcaseBeat.teaser.progress(goal: goal, species: species)
        #expect(teaser.tankSteps < budget, "a walk short, the creature a stage short")
        #expect(teaser.tankSteps == PaywallShowcaseBeat.reminder.progress(goal: goal, species: species).tankSteps)
        #expect(PaywallShowcaseBeat.teaserArriving.progress(goal: goal, species: species) == grown)
        #expect(PaywallShowcaseBeat.teaserGrown.progress(goal: goal, species: species) == grown)
        #expect(PaywallShowcaseBeat.teaser.hold >= 0.8, "it holds until the phone has risen")
    }

    /// The opening's completed screen shows the days the first tank takes at the plan's goal,
    /// and the days of the story count up to that one.
    @Test("the completed screen's days are the first tank's at the goal, and the days of the story count up to them", arguments: [3_500, 4_800, 8_000, 12_000, 30_000])
    func grownUpDayMatchesThePlan(goal: Int) throws {
        let species = try #require(BundledSpeciesRepository().species(id: "goldfish"))
        let budget = ProgressionBudgets.stepsBudget(forTankOrdinal: 1)
        let grownUp = PaywallShowcaseBeat.teaserGrown.progress(goal: goal, species: species)
        #expect(grownUp.dayNumber == PaywallShowcaseBeat.grownUpDay(goal: goal))
        if let said = StepPace.daysToGrowUp(steps: budget, goal: goal) {
            #expect(grownUp.dayNumber == said)
        }
        #expect(grownUp.tankSteps == budget)
        let before = PaywallShowcaseBeat.daysLater.progress(goal: goal, species: species).dayNumber
        let reminder = PaywallShowcaseBeat.reminder.progress(goal: goal, species: species).dayNumber
        #expect(before <= reminder && reminder <= grownUp.dayNumber)
    }

    /// The last scene is the reader's plan: the creature rides the line and lands grown, comes out
    /// of the card, wiggles, and fades into the free trial's offer. No completed screen: the
    /// opening plays that celebration, and the end does not repeat it.
    @Test("the last scene rides the plan, frees the creature, wiggles it and ends on the offer, with no completed screen")
    func lastScenePlaysThePlan() throws {
        let obstacles = WalkObstacles(obstacles: [], prior: [])
        let beats = PaywallShowcaseBeat.sequence(placements: [.homeScreen], obstacle: obstacles.first)
        let last = try #require(PaywallShowcaseScene.scenes(along: beats, obstacles: obstacles).last)
        #expect(last.caption == .outcome)
        #expect(last.beats == [.outcome, .release, .wiggle, .offer])
        let allBeatsDrawOnPlanCard = last.beats.allSatisfy(\.isEnd)
        #expect(allBeatsDrawOnPlanCard, "the plan's card draws the whole scene")
        #expect(last.beats.map { $0.reaction(reduceMotion: false) } == [nil, nil, .wiggle, nil])
        #expect(Array(beats.suffix(5)) == [.reminder, .outcome, .release, .wiggle, .offer], "the plan follows the reminder")
        // The completed screen is the opening's alone.
        let completed = beats.filter { $0.completion != nil }
        #expect(completed == [.teaserArriving, .teaserGrown])
        #expect(Set(PaywallShowcaseBeat.allCases.filter(\.isEnd)) == [.outcome, .release, .wiggle, .offer])
        #expect(PaywallShowcaseBeat.release.moveDuration < PaywallShowcaseBeat.release.hold, "the creature is out before it wiggles")
    }

    /// Each reaction plays its own sound as it starts: the bubbles a second into the tank days
    /// later, not as it fades in, and the wiggle once the creature is out of the plan. The growths'
    /// stage-up is sent ahead of them by the scene player, so no moment plays it. A reader with
    /// Reduce Motion, whose creature plays no reaction, hears none.
    @Test("each reaction sounds as it starts, a growth's moment sounds nothing, and no reaction sound under Reduce Motion")
    func movesStartTheirSounds() {
        typealias Moment = PaywallShowcaseMoment
        func sound(_ old: Moment, _ new: Moment, reduceMotion: Bool = false) -> PaywallShowcaseSound? {
            PaywallShowcaseSound(from: old, to: new, reduceMotion: reduceMotion)
        }
        #expect(sound(Moment(beat: .arrive, inSight: true, reacting: false), Moment(beat: .walk, inSight: true, reacting: false)) == nil)
        #expect(sound(Moment(beat: .teaserArriving, inSight: true, reacting: false), Moment(beat: .teaserGrown, inSight: true, reacting: false)) == nil)

        let hidden = Moment(beat: .daysLater, inSight: false, reacting: false)
        let shown = Moment(beat: .daysLater, inSight: true, reacting: false)
        let blowing = Moment(beat: .daysLater, inSight: true, reacting: true)
        #expect(sound(hidden, shown) == nil)
        #expect(sound(shown, blowing) == .reaction(.fart))
        #expect(sound(shown, blowing, reduceMotion: true) == nil)

        let freed = Moment(beat: .wiggle, inSight: true, reacting: false)
        let wiggling = Moment(beat: .wiggle, inSight: true, reacting: true)
        #expect(sound(freed, wiggling) == .reaction(.wiggle))
    }

    /// The stage-up swells in, so its sound is sent from the beat before the growth, or the
    /// opening's bloom: there has to be one, in the same scene, long enough to send it from.
    @Test("every growth, and the opening's bloom, has a beat before it in its scene to send its sound ahead from")
    func growthsSendTheirSoundAhead() {
        let obstacles = WalkObstacles(obstacles: [.weather], prior: [])
        let beats = PaywallShowcaseBeat.sequence(placements: [.homeScreen], obstacle: obstacles.first)
        for scene in PaywallShowcaseScene.scenes(along: beats, obstacles: obstacles) {
            for (index, beat) in scene.beats.enumerated() where beat.soundsStageUp {
                #expect(index > 0, "\(beat) opens its scene")
                if index > 0 {
                    #expect(scene.beats[index - 1].hold >= PaywallShowcaseBeat.stageUpSoundLead, "\(beat)")
                }
            }
        }
        #expect(Set(PaywallShowcaseBeat.allCases.filter(\.growsInSight)) == [.walk, .teaserGrown])
        #expect(Set(PaywallShowcaseBeat.allCases.filter(\.soundsStageUp)) == [.walk, .teaserGrown])
        #expect(Set(PaywallShowcaseBeat.allCases.filter(\.completesTank)) == [.teaserGrown])
    }

    @Test("the bubbles wait a second into their beat, the opening's roll for its ring, both well inside their beats; the wiggle starts at once")
    func reactionsWaitTheirMoment() {
        let second: Double = 1
        #expect(PaywallShowcaseBeat.daysLater.reactionDelay == second)
        #expect(PaywallShowcaseBeat.daysLater.reactionDelay < PaywallShowcaseBeat.daysLater.hold)
        #expect(PaywallShowcaseBeat.teaserGrown.reactionDelay > 0)
        #expect(PaywallShowcaseBeat.teaserGrown.reactionDelay + 1 < PaywallShowcaseBeat.teaserGrown.hold)
        #expect(PaywallShowcaseBeat.wiggle.reactionDelay == 0)
    }

    /// The opening rolls; the plan's scene, "Keep up your 10,000 steps a day." or "Then up to
    /// 8,000 steps a day by ...", shows the creature releasing the tank's bubble burst; the end
    /// its wiggle. Nothing else reacts, and nothing reacts under Reduce Motion.
    @Test("the opening rolls, the plan's scene blows bubbles and the end spins, and nothing reacts under Reduce Motion")
    func reactionsOnTheirBeats() {
        #expect(PaywallShowcaseBeat.teaserGrown.reaction(reduceMotion: false) == .flip)
        #expect(PaywallShowcaseBeat.daysLater.reaction(reduceMotion: false) == .fart)
        #expect(PaywallShowcaseBeat.wiggle.reaction(reduceMotion: false) == .wiggle)
        for beat in PaywallShowcaseBeat.allCases {
            #expect(beat.reaction(reduceMotion: true) == nil, "\(beat)")
            if beat != .teaserGrown && beat != .daysLater && beat != .wiggle {
                #expect(beat.reaction(reduceMotion: false) == nil, "\(beat)")
            }
        }
        let obstacles = WalkObstacles(obstacles: [], prior: [])
        let beats = PaywallShowcaseBeat.sequence(placements: [.homeScreen], obstacle: obstacles.first)
        let plan = PaywallShowcaseScene.scenes(along: beats, obstacles: obstacles).first { $0.caption == .planTarget }
        #expect(plan?.beats.first == .daysLater, "the bubbles open the plan's picture")
    }

    /// The video ends on the reader's plan, straight after the reminder, the creature freed from
    /// it into the free trial's offer, where the loop stops over the button.
    @Test("the last scene is the reader's plan, wordless, ending on the offer")
    func endsOnTheOutcome() throws {
        for placements: Set<OnboardingProfile.Placement> in [[.homeScreen], [.watch]] {
            let obstacles = WalkObstacles(obstacles: [.weather], prior: [])
            let beats = PaywallShowcaseBeat.sequence(placements: placements, obstacle: obstacles.first)
            let scenes = PaywallShowcaseScene.scenes(along: beats, obstacles: obstacles)
            let last = try #require(scenes.last)
            #expect(last.caption == .outcome)
            #expect(last.beats == [.outcome, .release, .wiggle, .offer])
            #expect(!last.caption.showsWords, "the end is told by its picture, not typed")
            #expect(scenes.dropLast().last?.caption == .reminder(forgetting: false))
        }
        #expect(PaywallShowcaseBeat.outcome.reaction(reduceMotion: false) == nil)
    }

    /// Every other scene has its sentence over it; only the end is told by its picture alone, and
    /// it holds long enough for the ride, the landing and a moment on the result.
    @Test("only the end goes without words, and it holds past its ride")
    func onlyTheEndIsWordless() {
        for caption: PaywallShowcaseCaption in [.teaser, .growsWithSteps(.plain), .dailyGoal, .planTarget, .sky, .homeScreen, .wrist, .reminder(forgetting: false)] {
            #expect(caption.showsWords, "\(caption)")
        }
        #expect(!PaywallShowcaseCaption.outcome.showsWords)
        #expect(PaywallShowcaseBeat.outcome.hold > PaywallShowcaseOutcome.lead + PaywallShowcaseOutcome.rideDuration)
    }

    /// On the plan's line a growth starts the stage-up's fade-out ahead of its stage point, so the
    /// new stage swaps in on the point; started on it, the morph landed visibly late. Never
    /// before the ride has started.
    @Test("each ride growth starts a fade-out ahead of its stage point, never before the ride")
    func rideGrowthsLeadTheirPoints() {
        let point: Double = 2
        let fadeOut = StageTransition.Beat.fadeOut
        #expect(abs(PaywallShowcaseOutcome.growthStart(atStagePoint: point) - (point - fadeOut)) < 0.000_1)
        #expect(abs(PaywallShowcaseOutcome.growthStart(atStagePoint: 0.1) - PaywallShowcaseOutcome.lead) < 0.000_1)
    }

    /// The scene ids are analytics property values, frozen once shipped: one per scene, the
    /// obstacle's and the reminder's wordings included, never shared between two.
    @Test("every scene reports under an id of its own, the same whatever its wording")
    func sceneIDsAreFrozenAndDistinct() {
        let captions: [PaywallShowcaseCaption] = [
            .teaser, .growsWithSteps(.plain), .dailyGoal, .planTarget, .sky, .homeScreen, .wrist,
            .reminder(forgetting: false), .outcome,
        ]
        #expect(captions.map(\.analyticsID) == [
            "teaser", "grows_with_steps", "daily_goal", "plan_target", "sky", "home_screen", "wrist",
            "reminder", "outcome",
        ])
        // The completed-screen end's id is retired: no scene may report under it again.
        #expect(!captions.map(\.analyticsID).contains("grown_up"))
        #expect(PaywallShowcaseCaption.growsWithSteps(.busy).analyticsID == "grows_with_steps")
        #expect(PaywallShowcaseCaption.reminder(forgetting: true).analyticsID == "reminder")
    }

    /// The reminder lands as a notification does, a moment after the scene has cut in on the
    /// top of the phone's screen - the reminder opens its scene, so the camera is already there -
    /// and well inside its beat so it is read.
    @Test("the reminder's notification lands a moment into its beat, well inside it")
    func notificationLandsInsideItsBeat() {
        let obstacles = WalkObstacles(obstacles: [], prior: [])
        let beats = PaywallShowcaseBeat.sequence(placements: [.homeScreen], obstacle: obstacles.first)
        let scene = PaywallShowcaseScene.scenes(along: beats, obstacles: obstacles).first { $0.beats.contains(.reminder) }
        #expect(scene?.beats.first == .reminder)
        #expect(PaywallShowcaseBeat.notificationDelay > 0)
        #expect(PaywallShowcaseBeat.notificationDelay + 1.5 < PaywallShowcaseBeat.reminder.hold)
    }

    // MARK: Waiting for the week

    /// The guided flow draws the plan only once Health has answered, with a week or without.
    /// The presentations that read no week never draw the showcase, and wait for nothing.
    @Test("the plan waits for Health's answer, and only where a week is read")
    func planWaitsForTheWeek() {
        var tour = PaywallFeature.State(entryPoint: .onboardingCompleted, presentation: .guided)
        #expect(!tour.planIsReady)
        tour.hasReadWeek = true
        #expect(tour.planIsReady)

        #expect(PaywallFeature.State(entryPoint: .homeScreenGift, presentation: .guided).planIsReady)
        #expect(PaywallFeature.State(entryPoint: .resubscribeBanner, presentation: .specialOffer).planIsReady)
    }
}

// MARK: - The words, the counters and the cut

extension PaywallShowcasePlanTests {

    /// A sentence comes in a word at a time: spaces and punctuation go with the word before
    /// them, a grouped number is one word, and a sentence with no spaces is still cut by its
    /// language's own words rather than arriving whole.
    @Test("a sentence is cut into its words, punctuation riding the word before")
    func sentencesAreCutIntoWords() {
        let goal = PaywallShowcaseWords(string: "Your daily goal: 3,500 steps")
        #expect(goal.count == 5)
        // "Your " is word 0, "goal: " word 2, "3,500 " word 3.
        #expect(Array(goal.wordOfCharacter.prefix(5)) == [0, 0, 0, 0, 0])
        #expect(goal.wordOfCharacter[15] == 2, "the colon rides 'goal'")
        #expect(goal.wordOfCharacter[17] == 3 && goal.wordOfCharacter[21] == 3, "3,500 is one word")
        #expect(goal.wordOfCharacter.last == 4)

        let japanese = PaywallShowcaseWords(string: "一歩ごとにPipが育ちます。")
        #expect(japanese.count > 1, "Japanese is cut into words without spaces")

        #expect(PaywallShowcaseWords(string: "").count == 0)
        #expect(PaywallShowcaseWords(string: "!").count == 1, "a sentence of no words still draws as one")
    }

    /// The hero words are the ones holding the accent: the reader's own number, time or name.
    @Test("the hero words are the ones in the accent, the first of them the one that taps")
    func heroWordsAreTheAccentedOnes() {
        var number = AttributedString("8,000")
        number.swiftUI.foregroundColor = .accentColor
        var day = AttributedString("21 Nov")
        day.swiftUI.foregroundColor = .accentColor
        let sentence = AttributedString("Then up to ") + number + AttributedString(" steps a day by ") + day
        let words = PaywallShowcaseWords(sentence)
        // Then up to 8,000 steps a day by 21 Nov
        #expect(words.count == 10)
        #expect(words.heroes == [3, 8, 9])
        #expect(words.firstHero == 3)
        #expect(PaywallShowcaseWords(AttributedString("Plain words only.")).firstHero == nil)
        #expect(words.end == Double(words.count) + PaywallShowcaseWordRenderer.heroSettle)
    }

    /// Each word lands over one word's time, a hero word over longer, so it can settle from its
    /// larger size; nothing of a word is drawn before its turn, and by the sentence's end every
    /// word, a last hero word included, has landed.
    @Test("each word comes in over its turn, a hero word over longer, and all have landed by the end")
    func wordsLandInTurn() {
        typealias Renderer = PaywallShowcaseWordRenderer
        let none: Double = 0
        let half: Double = 0.5
        let whole: Double = 1
        #expect(Renderer.progress(revealed: 2, word: 3, isHero: false) == none)
        #expect(Renderer.progress(revealed: 3.5, word: 3, isHero: false) == half)
        #expect(Renderer.progress(revealed: 4, word: 3, isHero: false) == whole)
        #expect(Renderer.progress(revealed: 4, word: 3, isHero: true) < whole)
        #expect(Renderer.progress(revealed: 3 + Renderer.heroSettle, word: 3, isHero: true) == whole)
        let words = PaywallShowcaseWords(string: "Pip grows")
        #expect(Renderer.progress(revealed: words.end, word: words.count - 1, isHero: true) == whole)
        #expect(Renderer.heroArrivalScale > 1)
    }

    /// The counters climb only forward, where a walk or days pass, and never on the completed
    /// screen or a beat that only moves the camera; the tank's steps, and so the creature's
    /// stage, are always the beat's own.
    @Test("the counters climb where a walk or days pass, and nowhere else")
    func countersClimbWhereTimePasses() throws {
        let species = try #require(BundledSpeciesRepository().species(id: "goldfish"))
        let goal = 4_800
        func start(_ from: PaywallShowcaseBeat, _ to: PaywallShowcaseBeat) -> CompanionTankProgress? {
            PaywallShowcaseCount.start(from: from, to: to, goal: goal, species: species)
        }
        let walk = PaywallShowcaseBeat.walk.progress(goal: goal, species: species)
        let zoomGoal = PaywallShowcaseBeat.zoomGoal.progress(goal: goal, species: species)
        let firstWalk = try #require(start(.arrive, .walk))
        #expect(firstWalk.walkSteps == 0)
        #expect(firstWalk.dayNumber == 1)
        #expect(firstWalk.tankSteps == walk.tankSteps, "the bar is the beat's own")

        let daysLater = try #require(start(.zoomGoal, .daysLater))
        #expect(daysLater.dayNumber == 1)
        #expect(daysLater.walkSteps == 0, "a new day's walk starts from nothing")

        let reminder = try #require(start(.watch, .reminder))
        #expect(reminder.dayNumber == PaywallShowcaseBeat.daysLater.progress(goal: goal, species: species).dayNumber)
        #expect(start(.reminder, .outcome) == nil, "the plan's card counts its own numbers")
        #expect(start(.outcome, .release) == nil)

        // The walk gets halfway; the close-up on the ring counts the rest of the way to the goal.
        #expect(walk.walkSteps == goal / 2)
        #expect(zoomGoal.walkSteps == goal)
        #expect(zoomGoal.tankSteps == walk.tankSteps, "the close-up grows nothing")
        let closing = try #require(start(.walk, .zoomGoal))
        #expect(closing.walkSteps == goal / 2)
        #expect(PaywallShowcaseBeat.zoomGoal.meetsGoal)
        #expect(PaywallShowcaseBeat.allCases.filter(\.meetsGoal) == [.zoomGoal])
        #expect(PaywallShowcaseBeat.zoomGoal.countDelay + PaywallShowcaseCount.duration < PaywallShowcaseBeat.zoomGoal.hold, "the goal is met inside its beat")
        #expect(start(.zoomSky, .zoomWidget) == nil, "a move between beats of one day counts nothing")
        #expect(start(.daysLater, .zoomWidget) == nil)
        #expect(start(.teaser, .teaserArriving) == nil, "the completed screen counts nothing")
        #expect(start(.teaserGrown, .arrive) == nil, "the story going back to Day 1 counts nothing")
        #expect(start(.teaserArriving, .teaserGrown) == nil)
        #expect(start(.teaserGrown, .reminder) == nil, "a skip back counts nothing")
        #expect(start(.offstage, .teaser) == nil)
    }

    /// A count eases out from where it started to the beat's own numbers, in whole steps and
    /// days, and stands at them once it is over.
    @Test("a count runs from its start to the beat's numbers and stands there")
    func countsRunToTheBeat() {
        let from = CompanionTankProgress(tankSteps: 9_000, walkSteps: 0, walkGoal: 4_800, dayNumber: 1)
        let to = CompanionTankProgress(tankSteps: 9_000, walkSteps: 3_600, walkGoal: 4_800, dayNumber: 8)
        #expect(PaywallShowcaseCount.progress(from: from, to: to, fraction: 0) == from)
        #expect(PaywallShowcaseCount.progress(from: from, to: to, fraction: 1) == to)
        #expect(PaywallShowcaseCount.progress(from: from, to: to, fraction: 2) == to)
        let halfway = PaywallShowcaseCount.progress(from: from, to: to, fraction: 0.5)
        #expect(halfway.walkSteps > 1_800, "eased out: past halfway at half the time")
        #expect(halfway.walkSteps < 3_600)
        #expect((1...8).contains(halfway.dayNumber))
    }

    /// The bubbles start below the stage, cover it at the middle of their rise, where the page
    /// cuts, and are gone over the top by the end.
    @Test("the bubbles cover the stage where the cut is, and clear it either side")
    func bubblesCoverTheCut() {
        typealias Wipe = PaywallShowcaseBubbleWipe
        #expect(PaywallShowcaseScene.cut == Wipe.cover)
        let starts = Wipe.bubbles.map(\.start)
        let lowest = starts.min() ?? 0
        let highest = starts.max() ?? 0
        // In stage heights from the top: below the stage at the start, above it at the end.
        #expect(lowest - Wipe.rise(at: 0) >= 1)
        #expect(highest - Wipe.rise(at: Wipe.duration) <= 0)
        // At the cut the curtain spans the stage.
        let atCut = starts.map { $0 - Wipe.rise(at: Wipe.cover) }
        #expect(atCut.contains { $0 < 0.25 })
        #expect(atCut.contains { $0 > 0.75 && $0 < 1 })
    }
}

/// A week of step counts, oldest first, ending just before a fixed moment. Only the counts
/// matter here; the days are there because `DayCount` carries one.
private func stepWeek(_ counts: [Int]) -> [DayCount] {
    let end = Date(timeIntervalSince1970: 1_789_000_000)
    return counts.enumerated().map { offset, count in
        let day = end.addingTimeInterval(Double(offset - counts.count) * 86_400)
        return DayCount(day: DayKey(day), count: count)
    }
}
