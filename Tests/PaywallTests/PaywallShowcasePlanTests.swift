import AppDependencies
import CoreGraphics
import CreatureSimulation
import Foundation
import Models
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
            .growsWithSteps(.plain),
            .dailyGoal,
            .planTarget,
            .sky,
            .homeScreen,
            .wrist,
            .reminder(forgetting: false),
            .grownUp,
            .outcome,
        ])
        #expect(scenes[0].beats == [.arrive, .walk])
        #expect(scenes[4].beats == [.widget, .zoomWidget, .widgetLarge, .widgetExtraLarge])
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

    /// Every scene types its sentence and holds it to be read before its picture plays, and
    /// the progress segment covers both.
    @Test("every scene is its sentence and then its picture, longer under Reduce Motion")
    func scenesAreWordsThenPicture() {
        let typing: Double = 2
        let words = PaywallShowcaseScene.handOver + typing + PaywallShowcaseScene.reading
        let seeing: Double = 1.5
        for obstacle: WalkObstacles.Obstacle in [.weather, .other] {
            let obstacles = WalkObstacles(obstacles: obstacle == .weather ? [.weather] : [], prior: [])
            let beats = PaywallShowcaseBeat.sequence(placements: [.watch], obstacle: obstacle)
            for scene in PaywallShowcaseScene.scenes(along: beats, obstacles: obstacles) {
                let pictures = scene.beats.map(\.hold).reduce(0, +)
                #expect(pictures >= seeing, "\(scene.caption)")
                // The end has no words: the stage only hands over to its picture.
                let opening = scene.caption.showsWords ? words : PaywallShowcaseScene.handOver
                #expect(abs(scene.duration(reduceMotion: false, typing: typing) - (opening + pictures)) < 0.001, "\(scene.caption)")
                #expect(scene.duration(reduceMotion: true, typing: 0) > scene.duration(reduceMotion: false, typing: 0))
            }
        }
    }

    /// The loop ends on the tank's completed screen, whose "days to complete" has to be the
    /// number the sentence before it said, and the days before it count up to that one.
    @Test("the completed screen's days are the ones the sentence said, and the days before count up to them", arguments: [3_500, 4_800, 8_000, 12_000, 30_000])
    func grownUpDayMatchesTheSentence(goal: Int) throws {
        let species = try #require(BundledSpeciesRepository().species(id: "goldfish"))
        let budget = ProgressionBudgets.stepsBudget(forTankOrdinal: 1)
        let grownUp = PaywallShowcaseBeat.grownUp.progress(goal: goal, species: species)
        #expect(grownUp.dayNumber == PaywallShowcaseBeat.grownUpDay(goal: goal))
        if let said = StepPace.daysToGrowUp(steps: budget, goal: goal) {
            #expect(grownUp.dayNumber == said)
        }
        #expect(grownUp.tankSteps == budget)
        let before = PaywallShowcaseBeat.daysLater.progress(goal: goal, species: species).dayNumber
        let reminder = PaywallShowcaseBeat.reminder.progress(goal: goal, species: species).dayNumber
        #expect(before <= reminder && reminder <= grownUp.dayNumber)
    }

    /// The last scene's picture fades in on the tank as the reminder left it, so nothing about
    /// it changes while the words are up, then turns into the completed screen with the creature
    /// still a stage short, grows it there once, and spins it once the rings have settled.
    @Test("the last scene goes from the tank to the completed screen, grows once there, then spins")
    func lastScenePlaysTheCompletion() throws {
        let obstacles = WalkObstacles(obstacles: [], prior: [])
        let beats = PaywallShowcaseBeat.sequence(placements: [.homeScreen], obstacle: obstacles.first)
        let last = try #require(PaywallShowcaseScene.scenes(along: beats, obstacles: obstacles).first { $0.caption == .grownUp })
        #expect(last.beats == [.nearlyGrown, .celebrating, .grownUp, .spin])
        #expect(last.beats.map(\.completion) == [nil, .arriving, .grown, .grown])
        #expect(last.beats.map { $0.reaction(reduceMotion: false) } == [nil, nil, nil, .flip])

        let species = try #require(BundledSpeciesRepository().species(id: "goldfish"))
        let goal = 4_800
        let budget = ProgressionBudgets.stepsBudget(forTankOrdinal: 1)
        let reminder = PaywallShowcaseBeat.reminder.progress(goal: goal, species: species)
        let nearlyGrown = PaywallShowcaseBeat.nearlyGrown.progress(goal: goal, species: species)
        #expect(nearlyGrown.tankSteps == reminder.tankSteps, "the bar stands where the reminder left it")
        #expect(nearlyGrown.tankSteps < budget)
        for beat in [PaywallShowcaseBeat.celebrating, .grownUp, .spin] {
            #expect(beat.progress(goal: goal, species: species).tankSteps == budget, "\(beat)")
        }
    }

    /// Each reaction plays its own sound as it starts: the bubbles a second into the tank days
    /// later, not as it fades in, and the spin after the completed screen's rings. The growths'
    /// stage-up is sent ahead of them by the scene player, so no moment plays it. A reader with
    /// Reduce Motion, whose creature plays no reaction, hears none.
    @Test("each reaction sounds as it starts, a growth's moment sounds nothing, and no reaction sound under Reduce Motion")
    func movesStartTheirSounds() {
        typealias Moment = PaywallShowcaseMoment
        func sound(_ old: Moment, _ new: Moment, reduceMotion: Bool = false) -> PaywallShowcaseSound? {
            PaywallShowcaseSound(from: old, to: new, reduceMotion: reduceMotion)
        }
        #expect(sound(Moment(beat: .arrive, inSight: true, reacting: false), Moment(beat: .walk, inSight: true, reacting: false)) == nil)
        #expect(sound(Moment(beat: .celebrating, inSight: true, reacting: false), Moment(beat: .grownUp, inSight: true, reacting: false)) == nil)

        let hidden = Moment(beat: .daysLater, inSight: false, reacting: false)
        let shown = Moment(beat: .daysLater, inSight: true, reacting: false)
        let blowing = Moment(beat: .daysLater, inSight: true, reacting: true)
        #expect(sound(hidden, shown) == nil)
        #expect(sound(shown, blowing) == .reaction(.fart))
        #expect(sound(shown, blowing, reduceMotion: true) == nil)

        let spin = Moment(beat: .spin, inSight: true, reacting: false)
        let spinning = Moment(beat: .spin, inSight: true, reacting: true)
        #expect(sound(spin, spinning) == .reaction(.flip))
    }

    /// The stage-up swells in, so its sound is sent from the beat before the growth: there has
    /// to be one, in the same scene, long enough to send it from.
    @Test("every growth has a beat before it in its scene to send its sound ahead from")
    func growthsSendTheirSoundAhead() {
        let obstacles = WalkObstacles(obstacles: [.weather], prior: [])
        let beats = PaywallShowcaseBeat.sequence(placements: [.homeScreen], obstacle: obstacles.first)
        for scene in PaywallShowcaseScene.scenes(along: beats, obstacles: obstacles) {
            for (index, beat) in scene.beats.enumerated() where beat.growsInSight {
                #expect(index > 0, "\(beat) opens its scene")
                if index > 0 {
                    #expect(scene.beats[index - 1].hold >= PaywallShowcaseBeat.stageUpSoundLead, "\(beat)")
                }
            }
        }
        #expect(Set(PaywallShowcaseBeat.allCases.filter(\.growsInSight)) == [.walk, .grownUp])
    }

    @Test("the bubbles wait a second into their beat, well inside it; the spin starts at once")
    func reactionsWaitTheirMoment() {
        let second: Double = 1
        #expect(PaywallShowcaseBeat.daysLater.reactionDelay == second)
        #expect(PaywallShowcaseBeat.daysLater.reactionDelay < PaywallShowcaseBeat.daysLater.hold)
        #expect(PaywallShowcaseBeat.spin.reactionDelay == 0)
    }

    /// The plan's scene, "Keep up your 10,000 steps a day." or "Then up to 8,000 steps a day by
    /// ...", shows the creature releasing the tank's bubble burst; the end its spin. Nothing else
    /// reacts, and nothing reacts under Reduce Motion.
    @Test("the plan's scene blows bubbles and the end spins, and nothing reacts under Reduce Motion")
    func reactionsOnTheirBeats() {
        #expect(PaywallShowcaseBeat.daysLater.reaction(reduceMotion: false) == .fart)
        #expect(PaywallShowcaseBeat.spin.reaction(reduceMotion: false) == .flip)
        for beat in PaywallShowcaseBeat.allCases {
            #expect(beat.reaction(reduceMotion: true) == nil, "\(beat)")
            if beat != .daysLater && beat != .spin {
                #expect(beat.reaction(reduceMotion: false) == nil, "\(beat)")
            }
        }
        let obstacles = WalkObstacles(obstacles: [], prior: [])
        let beats = PaywallShowcaseBeat.sequence(placements: [.homeScreen], obstacle: obstacles.first)
        let plan = PaywallShowcaseScene.scenes(along: beats, obstacles: obstacles).first { $0.caption == .planTarget }
        #expect(plan?.beats.first == .daysLater, "the bubbles open the plan's picture")
    }

    /// The video ends on the reader, not the creature: the last scene is their outcome, after the
    /// creature's, and alone in its scene, so the loop stops on it over the button.
    @Test("the last scene is the reader's outcome, wordless, after the creature has grown")
    func endsOnTheOutcome() throws {
        for placements: Set<OnboardingProfile.Placement> in [[.homeScreen], [.watch]] {
            let obstacles = WalkObstacles(obstacles: [.weather], prior: [])
            let beats = PaywallShowcaseBeat.sequence(placements: placements, obstacle: obstacles.first)
            let scenes = PaywallShowcaseScene.scenes(along: beats, obstacles: obstacles)
            let last = try #require(scenes.last)
            #expect(last.caption == .outcome)
            #expect(last.beats == [.outcome])
            #expect(!last.caption.showsWords, "the end is told by its picture, not typed")
            #expect(scenes.dropLast().last?.caption == .grownUp)
        }
        #expect(PaywallShowcaseBeat.outcome.reaction(reduceMotion: false) == nil)
    }

    /// Every other scene opens on its sentence; only the end is told by its picture alone, and it
    /// holds long enough for the ride, the landing and a moment on the result.
    @Test("only the end goes without words, and it holds past its ride")
    func onlyTheEndIsWordless() {
        for caption: PaywallShowcaseCaption in [.growsWithSteps(.plain), .dailyGoal, .planTarget, .sky, .homeScreen, .wrist, .reminder(forgetting: false), .grownUp] {
            #expect(caption.showsWords, "\(caption)")
        }
        #expect(!PaywallShowcaseCaption.outcome.showsWords)
        #expect(PaywallShowcaseBeat.outcome.hold > PaywallShowcaseOutcome.lead + PaywallShowcaseOutcome.rideDuration)
    }

    /// The scene ids are analytics property values, frozen once shipped: one per scene, the
    /// obstacle's and the reminder's wordings included, never shared between two.
    @Test("every scene reports under an id of its own, the same whatever its wording")
    func sceneIDsAreFrozenAndDistinct() {
        let captions: [PaywallShowcaseCaption] = [
            .growsWithSteps(.plain), .dailyGoal, .planTarget, .sky, .homeScreen, .wrist,
            .reminder(forgetting: false), .grownUp, .outcome,
        ]
        #expect(captions.map(\.analyticsID) == [
            "grows_with_steps", "daily_goal", "plan_target", "sky", "home_screen", "wrist",
            "reminder", "grown_up", "outcome",
        ])
        #expect(PaywallShowcaseCaption.growsWithSteps(.busy).analyticsID == "grows_with_steps")
        #expect(PaywallShowcaseCaption.reminder(forgetting: true).analyticsID == "reminder")
    }

    /// The reminder lands as a notification does, a moment after the phone has faded in on the
    /// top of its screen - the reminder opens its scene, so the camera is already there - and
    /// well inside its beat so it is read.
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

/// A week of step counts, oldest first, ending just before a fixed moment. Only the counts
/// matter here; the days are there because `DayCount` carries one.
private func stepWeek(_ counts: [Int]) -> [DayCount] {
    let end = Date(timeIntervalSince1970: 1_789_000_000)
    return counts.enumerated().map { offset, count in
        let day = end.addingTimeInterval(Double(offset - counts.count) * 86_400)
        return DayCount(day: DayKey(day), count: count)
    }
}
