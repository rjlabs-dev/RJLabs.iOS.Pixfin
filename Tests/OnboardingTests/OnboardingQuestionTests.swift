import Analytics
import Models
import SwiftUI
import Testing

@testable import Onboarding

/// The question pages' shared rules - how a tap changes an answer, how an answer is
/// reported, how a row is named for XCUITest - checked on fixture questions, since the
/// tour's own questions ship one page at a time; and each of the tour's own questions, as
/// its page is built.
struct OnboardingQuestionTests {

    // MARK: Answering

    @Test("a single-choice tap selects the row, replacing any other; tapping it again keeps it")
    func singleChoiceTaps() {
        var selection = OnboardingSelection<QuestionFixture.Single>()
        #expect(!selection.isAnswered)

        selection.tap(.onFeet)
        #expect(selection.chosen == [.onFeet])
        #expect(selection.isAnswered)

        selection.tap(.sitting)
        #expect(selection.chosen == [.sitting])

        selection.tap(.sitting)
        #expect(selection.chosen == [.sitting])
    }

    @Test("a multiple-choice tap toggles the row, and an answer untapped back to nothing is no answer")
    func multipleChoiceTaps() {
        var selection = OnboardingSelection<QuestionFixture.Multiple>()

        selection.tap(.outside)
        selection.tap(.energy)
        #expect(selection.chosen == [.outside, .energy])
        #expect(selection.isAnswered)

        selection.tap(.outside)
        #expect(selection.chosen == [.energy])

        selection.tap(.energy)
        #expect(!selection.isAnswered)
    }

    /// However the rows were ticked, an answer reads in the page's own order, so one answer
    /// is always reported the same way.
    @Test("the chosen options come back in the order the page lists them, not the order they were tapped")
    func orderedFollowsThePage() {
        var selection = OnboardingSelection<QuestionFixture.Multiple>()
        selection.tap(.outside)
        selection.tap(.habit)
        selection.tap(.energy)
        #expect(selection.ordered == [.energy, .habit, .outside])
    }

    @Test("a page seeded with an earlier answer shows it")
    func seededSelection() {
        let selection = OnboardingSelection<QuestionFixture.Multiple>([.mood, .energy])
        #expect(selection.contains(.mood))
        #expect(selection.contains(.energy))
        #expect(!selection.contains(.habit))
        #expect(selection.isAnswered)
    }

    /// A page taking one answer is stored as an optional, and seeded from one: the answer
    /// chosen when there is one, and nothing when the question was never answered.
    @Test("a single-choice page seeded with an optional answer shows it, or nothing for none")
    func seededFromAnOptional() {
        let answered = OnboardingSelection<QuestionFixture.Single>(QuestionFixture.Single.onFeet)
        #expect(answered.chosen == [.onFeet])
        #expect(answered.chosenOption == .onFeet)

        let unanswered = OnboardingSelection<QuestionFixture.Single>(nil)
        #expect(!unanswered.isAnswered)
        #expect(unanswered.chosenOption == nil)
    }

    /// What a single-choice page's Continue keeps: the row chosen last. A page taking several
    /// answers has no one answer, so it offers none rather than an arbitrary one of them.
    @Test("the one answer is the row chosen last on a single-choice page, and none on a multiple-choice page")
    func oneAnswer() {
        var single = OnboardingSelection<QuestionFixture.Single>()
        #expect(single.chosenOption == nil)
        single.tap(.sitting)
        single.tap(.very)
        #expect(single.chosenOption == .very)

        var multiple = OnboardingSelection<QuestionFixture.Multiple>()
        multiple.tap(.mood)
        #expect(multiple.isAnswered)
        #expect(multiple.chosenOption == nil)
    }

    /// A page taking several answers can hold one that contradicts every other - the placement
    /// page's "Just in the app". Ticking it clears the rest, ticking another clears it, and
    /// tapped again it comes off like any tick.
    @Test("an exclusive option stands alone: ticking it clears the others, ticking another clears it, and tapping it again unticks it")
    func exclusiveOptionStandsAlone() {
        var selection = OnboardingSelection<QuestionFixture.Exclusive>()
        selection.tap(.home)
        selection.tap(.lock)
        #expect(selection.chosen == [.home, .lock])

        selection.tap(.alone)
        #expect(selection.chosen == [.alone])

        selection.tap(.home)
        #expect(selection.chosen == [.home])

        selection.tap(.alone)
        selection.tap(.alone)
        #expect(!selection.isAnswered)
    }

    @Test("no option stands alone unless its question says so")
    func optionsAreNotExclusiveByDefault() {
        #expect(QuestionFixture.Single.allCases.allSatisfy { !$0.isExclusive })
        #expect(QuestionFixture.Multiple.allCases.allSatisfy { !$0.isExclusive })
        #expect(QuestionFixture.Exclusive.allCases.filter(\.isExclusive) == [.alone])
    }

    /// A page drawing fewer rows than its question has - the placement page, with no watch
    /// paired - shows and keeps only the rows it draws, so a row it is not drawing can neither
    /// enable its Continue nor be kept by it.
    @Test("an answer restricted to the rows on offer keeps only those")
    func restrictedToTheRowsOnOffer() {
        let selection = OnboardingSelection<QuestionFixture.Multiple>([.energy, .habit])
        #expect(selection.restricted(to: [.energy, .mood]).chosen == [.energy])
        #expect(!selection.restricted(to: [.mood, .outside]).isAnswered)
        #expect(selection.restricted(to: QuestionFixture.Multiple.allCases) == selection)
    }

    // MARK: Reporting

    /// A single-choice answer that may leave the device: the option's id.
    @Test("a single-choice answer reports the question and the option")
    func singleAnswerLeavingTheDevice() {
        var selection = OnboardingSelection<QuestionFixture.Single>()
        selection.tap(.onFeet)
        #expect(OnboardingFeature.questionAnswered(selection, state: OnboardingFeature.State()) == .track(.init(
            id: .onboardingQuestionAnswered,
            properties: [
                .question: .string("fixture_single"),
                .answer: .string("on_feet"),
                .isReplay: .bool(false),
            ]
        )))
    }

    /// Several answers that may leave the device: the ids in the page's order, joined by a
    /// comma, and no count of them.
    @Test("a multiple-choice answer reports the options in the page's order, joined by commas")
    func multipleAnswerLeavingTheDevice() {
        var selection = OnboardingSelection<QuestionFixture.Multiple>()
        selection.tap(.outside)
        selection.tap(.energy)
        #expect(OnboardingFeature.questionAnswered(selection, state: OnboardingFeature.State()) == .track(.init(
            id: .onboardingQuestionAnswered,
            properties: [
                .question: .string("fixture_multiple"),
                .answer: .string("energy,outside"),
                .isReplay: .bool(false),
            ]
        )))
    }

    /// An answer about the reader's body stays on the device. The page still reports that it
    /// was answered, so its drop-off can be read, and nothing about what was chosen - not
    /// even how many, on a page taking several.
    @Test("an answer that stays on the device reports the question alone",
          arguments: [false, true])
    func answerStayingOnTheDevice(multiple: Bool) {
        let state = OnboardingFeature.State(showsCloseButton: true)
        let command: AnalyticsCommand
        var expected: [AnalyticsParameterId: AnalyticsValue] = [.isReplay: .bool(true)]
        if multiple {
            var selection = OnboardingSelection<QuestionFixture.PrivateMultiple>()
            selection.tap(.weight)
            selection.tap(.fitness)
            command = OnboardingFeature.questionAnswered(selection, state: state)
            expected[.question] = .string("fixture_private_multiple")
        } else {
            var selection = OnboardingSelection<QuestionFixture.PrivateSingle>()
            selection.tap(.very)
            command = OnboardingFeature.questionAnswered(selection, state: state)
            expected[.question] = .string("fixture_private_single")
        }
        #expect(command == .track(.init(id: .onboardingQuestionAnswered, properties: expected)))
    }

    // MARK: Naming rows

    @Test("a row's accessibility id names the page and the option in kebab-case")
    func rowAccessibilityIDs() {
        #expect(QuestionFixture.Single.onFeet.accessibilityID == "onboarding.fixture-single.option.on-feet")
        #expect(QuestionFixture.Multiple.energy.accessibilityID == "onboarding.fixture-multiple.option.energy")
    }

    // MARK: The tour's questions

    /// Every question the tour asks, as its page and its options' symbols, in the page's
    /// order. A question page adds itself here when it is built.
    static let tourQuestions: [(page: String, symbols: [String])] = [
        (OnboardingProfile.Goal.questionID, OnboardingProfile.Goal.allCases.map(\.symbol)),
        (OnboardingProfile.Activity.questionID, OnboardingProfile.Activity.allCases.map(\.symbol)),
        (OnboardingProfile.Obstacle.questionID, OnboardingProfile.Obstacle.allCases.map(\.symbol)),
        (OnboardingProfile.OtherApps.questionID, OnboardingProfile.OtherApps.allCases.map(\.symbol)),
        (OnboardingProfile.OtherAppsReason.questionID, OnboardingProfile.OtherAppsReason.allCases.map(\.symbol)),
        (OnboardingProfile.Source.questionID, OnboardingProfile.Source.allCases.map(\.symbol)),
        (OnboardingProfile.Placement.questionID, OnboardingProfile.Placement.allCases.map(\.symbol)),
        (OnboardingProfile.WalkTime.Option.questionID, OnboardingProfile.WalkTime.Option.allCases.map(\.symbol)),
    ]

    /// The mark at the end of a row is what says it is chosen. An option leading with one as
    /// its own symbol would read as chosen before anybody chose it - which the goal page's
    /// habit row was specced to do, with the very check its page puts on a ticked row.
    @Test("no option on any of the tour's questions wears a mark a row uses to say it is chosen")
    func noOptionWearsAMark() {
        #expect(OnboardingQuestionRowMark.all == ["circle.inset.filled", "checkmark.circle.fill", "circle"])
        for question in Self.tourQuestions {
            for symbol in question.symbols {
                #expect(!OnboardingQuestionRowMark.all.contains(symbol), "\(question.page) wears the mark \(symbol)")
            }
        }
    }

    /// The goal page asks what the reader wants from walking and takes several answers, none
    /// of which leaves the device: a weight goal is health data. Its rows are named for
    /// XCUITest in the page's own order, which is the order the profile stores them in.
    @Test("the goal question takes several answers, keeps them on the device, and names its rows")
    func goalQuestion() {
        typealias Goal = OnboardingProfile.Goal
        #expect(Goal.questionID == "goal")
        #expect(Goal.mode == .multiple)
        #expect(!Goal.answersLeaveTheDevice)
        #expect(Goal.allCases.map(\.accessibilityID) == [
            "onboarding.goal.option.energy",
            "onboarding.goal.option.mood",
            "onboarding.goal.option.weight",
            "onboarding.goal.option.fitness",
            "onboarding.goal.option.habit",
            "onboarding.goal.option.outside",
        ])
        #expect(Goal.allCases.map(\.symbol) == [
            "bolt.fill", "sun.max.fill", "scalemass.fill", "figure.walk", "repeat", "leaf.fill",
        ])
    }

    /// Every goal hands back a line on the plan page saying what the plan does for it, which is
    /// the reason the goal page is asked at all. A missing key draws itself, so each line has to
    /// be in every shipped language; the fitness line carries the weekly rise and the target.
    @Test("every goal has a plan-page line in every language")
    func goalPlanLines() throws {
        let keys = [
            "Onboarding.Plan.Goal.Energy",
            "Onboarding.Plan.Goal.Mood",
            "Onboarding.Plan.Goal.Weight",
            "Onboarding.Plan.Goal.Fitness %@ %@",
            "Onboarding.Plan.Goal.Fitness.PastTarget",
            "Onboarding.Plan.Goal.Habit",
            "Onboarding.Plan.Goal.Outside",
        ]
        #expect(keys.count == OnboardingProfile.Goal.allCases.count + 1)
        for localization in OnboardingOneOClockTests.localizations {
            for key in keys {
                let value = try OnboardingOneOClockTests.string(key, in: localization)
                if key.hasSuffix("%@ %@") {
                    #expect(value.contains("%1$@") && value.contains("%2$@"), "\(key) in \(localization) drops a number")
                }
            }
        }
    }

    /// iOS does not fall back from a regional English table to `en` key by key, so a regional
    /// table holding a few keys draws every other onboarding string as its raw key. Either the
    /// table holds every key or it does not exist.
    @Test("a regional English table in the onboarding bundle holds every key or is absent")
    func regionalEnglishIsCompleteOrAbsent() throws {
        func table(_ localization: String) -> [String: Any]? {
            guard let path = Bundle.module.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: localization) else { return nil }
            return NSDictionary(contentsOfFile: path) as? [String: Any]
        }
        let english = try #require(table("en"))
        for regional in ["en-GB", "en-AU", "en-CA", "en-NZ"] {
            guard let keys = table(regional)?.keys else { continue }
            #expect(Set(keys) == Set(english.keys), "\(regional) holds \(keys.count) of \(english.count) keys")
        }
    }

    /// However many goals were ticked, and whichever, the answer reports only the question.
    @Test("a goal answer reports the question, never which goals or how many")
    func goalAnswerStaysOnTheDevice() {
        var selection = OnboardingSelection<OnboardingProfile.Goal>()
        selection.tap(.weight)
        selection.tap(.energy)
        selection.tap(.outside)
        #expect(OnboardingFeature.questionAnswered(selection, state: OnboardingFeature.State()) == .track(.init(
            id: .onboardingQuestionAnswered,
            properties: [
                .question: .string("goal"),
                .isReplay: .bool(false),
            ]
        )))
    }

    /// Every goal ticked reports the question alone. A count used to ride here, and a
    /// count of all six named every goal, the weight goal included.
    @Test("ticking every goal reports nothing that names them")
    func everyGoalStaysOnTheDevice() {
        var selection = OnboardingSelection<OnboardingProfile.Goal>()
        for goal in OnboardingProfile.Goal.allCases { selection.tap(goal) }
        #expect(selection.ordered.count == OnboardingProfile.Goal.allCases.count)
        #expect(OnboardingFeature.questionAnswered(selection, state: OnboardingFeature.State()) == .track(.init(
            id: .onboardingQuestionAnswered,
            properties: [
                .question: .string("goal"),
                .isReplay: .bool(false),
            ]
        )))
    }

    /// The activity page asks how active the reader's days are and takes one answer, which
    /// stays on the device: it is fitness data. Its rows are named for XCUITest by the
    /// answer's stored value, so "some walking" is `some` whatever Swift calls it.
    @Test("the activity question takes one answer, keeps it on the device, and names its rows")
    func activityQuestion() {
        typealias Activity = OnboardingProfile.Activity
        #expect(Activity.questionID == "activity")
        #expect(Activity.mode == .single)
        #expect(!Activity.answersLeaveTheDevice)
        #expect(Activity.allCases.map(\.accessibilityID) == [
            "onboarding.activity.option.sitting",
            "onboarding.activity.option.some",
            "onboarding.activity.option.on-feet",
            "onboarding.activity.option.very",
        ])
        #expect(Activity.allCases.map(\.symbol) == [
            "chair.fill", "figure.walk", "figure.walk.motion", "figure.run",
        ])
    }

    /// Every row says what a day like that holds, so the reader picks the row that looks like
    /// their day.
    @Test("every answer on the activity page carries a caption")
    @MainActor
    func activityRowsHaveCaptions() {
        for activity in OnboardingProfile.Activity.allCases {
            #expect(activity.caption != nil, "\(activity.optionID) has no caption")
        }
    }

    /// Whichever row was chosen, the answer reports only the question: no answer, since it is
    /// fitness data, and no count, which on a page taking one answer would always be 1.
    @Test("an activity answer reports the question alone, never the answer", arguments: OnboardingProfile.Activity.allCases)
    func activityAnswerStaysOnTheDevice(activity: OnboardingProfile.Activity) {
        var selection = OnboardingSelection<OnboardingProfile.Activity>()
        selection.tap(activity)
        #expect(OnboardingFeature.questionAnswered(selection, state: OnboardingFeature.State()) == .track(.init(
            id: .onboardingQuestionAnswered,
            properties: [
                .question: .string("activity"),
                .isReplay: .bool(false),
            ]
        )))
    }

    /// The obstacles page asks what gets in the way of walking more and takes several answers,
    /// which may leave the device: an obstacle is not data about the reader's body. Its rows
    /// are named for XCUITest in the page's own order, which is the order the profile stores
    /// them in and the order the page after it answers them in.
    @Test("the obstacles question takes several answers, lets them leave the device, and names its rows")
    func obstaclesQuestion() {
        typealias Obstacle = OnboardingProfile.Obstacle
        #expect(Obstacle.questionID == "obstacles")
        #expect(Obstacle.mode == .multiple)
        #expect(Obstacle.answersLeaveTheDevice)
        #expect(Obstacle.allCases.map(\.accessibilityID) == [
            "onboarding.obstacles.option.forget",
            "onboarding.obstacles.option.busy",
            "onboarding.obstacles.option.scrolling",
            "onboarding.obstacles.option.weather",
            "onboarding.obstacles.option.boring",
            "onboarding.obstacles.option.motivation",
            "onboarding.obstacles.option.start",
        ])
        #expect(Obstacle.allCases.map(\.symbol) == [
            "bell.slash.fill", "calendar", "iphone", "cloud.rain.fill", "zzz", "battery.25percent", "questionmark.circle.fill",
        ])
    }

    /// The first question whose answer leaves the device reports which obstacles were ticked,
    /// in the page's order however they were tapped, joined by commas.
    @Test("an obstacles answer reports the obstacles in the page's order")
    func obstaclesAnswerLeavesTheDevice() {
        var selection = OnboardingSelection<OnboardingProfile.Obstacle>()
        selection.tap(.start)
        selection.tap(.weather)
        selection.tap(.forget)
        #expect(OnboardingFeature.questionAnswered(selection, state: OnboardingFeature.State()) == .track(.init(
            id: .onboardingQuestionAnswered,
            properties: [
                .question: .string("obstacles"),
                .answer: .string("forget,weather,start"),
                .isReplay: .bool(false),
            ]
        )))
    }

    /// The other-apps page asks whether the reader has tried other step or habit apps and takes
    /// one answer, which may leave the device: it is not data about the reader's body. Its two
    /// rows are named for XCUITest by the answer's stored value, yes first.
    @Test("the other-apps question takes one answer, lets it leave the device, and names its rows")
    func otherAppsQuestion() {
        typealias OtherApps = OnboardingProfile.OtherApps
        #expect(OtherApps.questionID == "other_apps")
        #expect(OtherApps.mode == .single)
        #expect(OtherApps.answersLeaveTheDevice)
        #expect(OtherApps.allCases.map(\.accessibilityID) == [
            "onboarding.other-apps.option.yes",
            "onboarding.other-apps.option.no",
        ])
        #expect(OtherApps.allCases.map(\.symbol) == ["hand.thumbsup.fill", "sparkles"])
    }

    /// Whichever row was chosen, the answer reports the question and that answer, and no count,
    /// which on a page taking one answer would always be 1.
    @Test("an other-apps answer reports the question and the answer, with no count", arguments: OnboardingProfile.OtherApps.allCases)
    func otherAppsAnswerLeavesTheDevice(answer: OnboardingProfile.OtherApps) {
        var selection = OnboardingSelection<OnboardingProfile.OtherApps>()
        selection.tap(answer)
        #expect(OnboardingFeature.questionAnswered(selection, state: OnboardingFeature.State()) == .track(.init(
            id: .onboardingQuestionAnswered,
            properties: [
                .question: .string("other_apps"),
                .answer: .string(answer.rawValue),
                .isReplay: .bool(false),
            ]
        )))
    }

    /// The other-apps-reason page asks what made the reader stop using the apps they tried and
    /// takes one answer, which may leave the device: why somebody gave up an app is not data
    /// about their body. Its rows are named for XCUITest by the reason's stored value, in the
    /// page's own order. Forgetting and boredom wear the obstacles page's own symbols, since they
    /// mean the same thing there.
    @Test("the other-apps-reason question takes several answers, lets them leave the device, and names its rows")
    func otherAppsReasonQuestion() {
        typealias Reason = OnboardingProfile.OtherAppsReason
        #expect(Reason.questionID == "other_apps_reason")
        #expect(Reason.mode == .multiple)
        #expect(Reason.answersLeaveTheDevice)
        #expect(Reason.allCases.map(\.accessibilityID) == [
            "onboarding.other-apps-reason.option.streak",
            "onboarding.other-apps-reason.option.meaning",
            "onboarding.other-apps-reason.option.forgot",
            "onboarding.other-apps-reason.option.effort",
            "onboarding.other-apps-reason.option.boring",
        ])
        #expect(Reason.allCases.map(\.symbol) == [
            "flame.fill", "number", "bell.slash.fill", "list.bullet.clipboard.fill", "zzz",
        ])
        #expect(Reason.forgot.symbol == OnboardingProfile.Obstacle.forget.symbol)
        #expect(Reason.boring.symbol == OnboardingProfile.Obstacle.boring.symbol)
    }

    /// Whichever reason was ticked, the answer reports the question and that reason, as the
    /// obstacles page reports its own.
    @Test("an other-apps-reason answer reports the question and the reason",
          arguments: OnboardingProfile.OtherAppsReason.allCases)
    func otherAppsReasonAnswerLeavesTheDevice(reason: OnboardingProfile.OtherAppsReason) {
        var selection = OnboardingSelection<OnboardingProfile.OtherAppsReason>()
        selection.tap(reason)
        #expect(OnboardingFeature.questionAnswered(selection, state: OnboardingFeature.State()) == .track(.init(
            id: .onboardingQuestionAnswered,
            properties: [
                .question: .string("other_apps_reason"),
                .answer: .string(reason.rawValue),
                .isReplay: .bool(false),
            ]
        )))
    }

    /// Several reasons ticked in any order report in the page's own order.
    @Test("several other-apps reasons report in the page's order")
    func otherAppsReasonsReportInThePagesOrder() {
        var selection = OnboardingSelection<OnboardingProfile.OtherAppsReason>()
        selection.tap(.boring)
        selection.tap(.streak)
        selection.tap(.forgot)
        #expect(OnboardingFeature.questionAnswered(selection, state: OnboardingFeature.State()) == .track(.init(
            id: .onboardingQuestionAnswered,
            properties: [
                .question: .string("other_apps_reason"),
                .answer: .string("streak,forgot,boring"),
                .isReplay: .bool(false),
            ]
        )))
    }

    /// The source page asks where the reader heard about Pixfin and takes one answer, which may
    /// leave the device: where somebody heard about an app is not data about their body, and it
    /// is the only per-reader channel data there is. Its rows are named for XCUITest by the
    /// source's stored value, hyphenated, in the page's own fixed order - so searching the App
    /// Store is `app-store` whatever Swift calls it. The symbols are neutral ones, never a
    /// brand's logo.
    @Test("the source question takes one answer, lets it leave the device, and names its rows")
    func sourceQuestion() {
        typealias Source = OnboardingProfile.Source
        #expect(Source.questionID == "source")
        #expect(Source.mode == .single)
        #expect(Source.answersLeaveTheDevice)
        #expect(Source.allCases.map(\.accessibilityID) == [
            "onboarding.source.option.app-store",
            "onboarding.source.option.web-search",
            "onboarding.source.option.x",
            "onboarding.source.option.facebook",
            "onboarding.source.option.instagram",
            "onboarding.source.option.tiktok",
            "onboarding.source.option.ai",
            "onboarding.source.option.friend",
            "onboarding.source.option.other",
        ])
        #expect(Source.allCases.map(\.symbol) == [
            "magnifyingglass", "globe", "at", "person.3.fill", "camera.fill", "music.note", "wand.and.sparkles",
            "person.2.fill", "ellipsis.circle.fill",
        ])
    }

    /// Whichever source was chosen, the answer reports the question and that source by its
    /// stored value, and no count, which on a page taking one answer would always be 1.
    @Test("a source answer reports the question and the source, with no count",
          arguments: OnboardingProfile.Source.allCases)
    func sourceAnswerLeavesTheDevice(source: OnboardingProfile.Source) {
        var selection = OnboardingSelection<OnboardingProfile.Source>()
        selection.tap(source)
        #expect(OnboardingFeature.questionAnswered(selection, state: OnboardingFeature.State()) == .track(.init(
            id: .onboardingQuestionAnswered,
            properties: [
                .question: .string("source"),
                .answer: .string(source.rawValue),
                .isReplay: .bool(false),
            ]
        )))
    }

    /// The placement page asks where the reader wants their companion to live and takes several
    /// answers, which may leave the device: where somebody keeps an app is not data about their
    /// body. "Just in the app" is the one that stands alone. Its rows are named for XCUITest by
    /// the place's stored value, hyphenated, in the page's own order - the Apple Watch third,
    /// where the page draws it once a watch is paired.
    @Test("the placement question takes several answers, lets them leave the device, stands Just in the app alone, and names its rows")
    func placementQuestion() {
        typealias Placement = OnboardingProfile.Placement
        #expect(Placement.questionID == "placement")
        #expect(Placement.mode == .multiple)
        #expect(Placement.answersLeaveTheDevice)
        #expect(Placement.allCases.filter(\.isExclusive) == [.appOnly])
        #expect(Placement.allCases.map(\.accessibilityID) == [
            "onboarding.placement.option.home-screen",
            "onboarding.placement.option.lock-screen",
            "onboarding.placement.option.watch",
            "onboarding.placement.option.app-only",
        ])
        #expect(Placement.allCases.map(\.symbol) == ["apps.iphone", "lock.fill", "applewatch", "iphone"])
    }

    /// Which places were ticked, in the page's order however they were tapped, joined by commas.
    @Test("a placement answer reports the places in the page's order")
    func placementAnswerLeavesTheDevice() {
        var selection = OnboardingSelection<OnboardingProfile.Placement>()
        selection.tap(.watch)
        selection.tap(.homeScreen)
        #expect(OnboardingFeature.questionAnswered(selection, state: OnboardingFeature.State()) == .track(.init(
            id: .onboardingQuestionAnswered,
            properties: [
                .question: .string("placement"),
                .answer: .string("home_screen,watch"),
                .isReplay: .bool(false),
            ]
        )))
    }

    /// The walk-time page asks when the reader can usually walk and takes one answer, whose
    /// option may leave the device: when somebody can walk is not data about their body. Its
    /// rows are named for XCUITest by the option's stored value, hyphenated, in the page's own
    /// order - so after work is `after-work` whatever Swift calls it.
    @Test("the walk-time question takes one answer, lets its option leave the device, and names its rows")
    func walkTimeQuestion() {
        typealias Option = OnboardingProfile.WalkTime.Option
        #expect(Option.questionID == "walk_time")
        #expect(Option.mode == .single)
        #expect(Option.answersLeaveTheDevice)
        #expect(Option.allCases.allSatisfy { !$0.isExclusive })
        #expect(Option.allCases.map(\.accessibilityID) == [
            "onboarding.walk-time.option.morning",
            "onboarding.walk-time.option.lunch",
            "onboarding.walk-time.option.after-work",
            "onboarding.walk-time.option.evening",
            "onboarding.walk-time.option.varies",
        ])
        #expect(Option.allCases.map(\.symbol) == ["sunrise.fill", "fork.knife", "briefcase.fill", "moon.fill", "shuffle"])
    }

    /// Every row says what choosing it sets: the time it suggests, or no reminder on the row that
    /// suggests none. The chosen row draws its picker in the caption's place instead.
    @Test("every answer on the walk-time page carries a caption")
    @MainActor
    func walkTimeRowsHaveCaptions() {
        for option in OnboardingProfile.WalkTime.Option.allCases {
            #expect(option.caption != nil, "\(option.optionID) has no caption")
        }
    }

    /// Whichever row was chosen, the answer reports the question and the option by its stored
    /// value, and no count, which on a page taking one answer would always be 1. The time is the
    /// reader's own and never rides the event: a selection holds only the option.
    @Test("a walk-time answer reports the question and the option, with no count and no time",
          arguments: OnboardingProfile.WalkTime.Option.allCases)
    func walkTimeAnswerLeavesTheDevice(option: OnboardingProfile.WalkTime.Option) {
        var selection = OnboardingSelection<OnboardingProfile.WalkTime.Option>()
        selection.tap(option)
        #expect(OnboardingFeature.questionAnswered(selection, state: OnboardingFeature.State()) == .track(.init(
            id: .onboardingQuestionAnswered,
            properties: [
                .question: .string("walk_time"),
                .answer: .string(option.rawValue),
                .isReplay: .bool(false),
            ]
        )))
    }

    /// A tap on a row gives its option at the time it suggests: ordinary times for each part of
    /// the day, and none for the row that changes day to day, which sets no reminder.
    @Test("each walk-time row suggests its own time, and the row that changes day to day suggests none")
    func walkTimeSuggestions() {
        typealias WalkTime = OnboardingProfile.WalkTime
        #expect(WalkTime.suggested(.morning) == WalkTime(option: .morning, hour: 8, minute: 0))
        #expect(WalkTime.suggested(.lunch) == WalkTime(option: .lunch, hour: 12, minute: 30))
        #expect(WalkTime.suggested(.afterWork) == WalkTime(option: .afterWork, hour: 17, minute: 30))
        #expect(WalkTime.suggested(.evening) == WalkTime(option: .evening, hour: 19, minute: 30))
        #expect(WalkTime.suggested(.varies) == WalkTime(option: .varies))
        for option in WalkTime.Option.allCases {
            #expect(WalkTime.suggested(option).option == option)
            #expect((WalkTime.suggested(option).timeOfDay == nil) == (option == .varies), "\(option)")
        }
    }

    /// An answer holds a time of day only when it holds both halves of one.
    @Test("an answer's time of day is its hour and minute, and none when either is missing")
    func walkTimeTimeOfDay() throws {
        typealias WalkTime = OnboardingProfile.WalkTime
        let time = try #require(WalkTime(option: .lunch, hour: 13, minute: 5).timeOfDay)
        #expect(time.hour == 13)
        #expect(time.minute == 5)
        #expect(WalkTime(option: .varies).timeOfDay == nil)
        #expect(WalkTime(option: .morning, hour: 8).timeOfDay == nil)
        #expect(WalkTime(option: .morning, minute: 15).timeOfDay == nil)
    }

    /// The picker moves the time and keeps the row: the same option at the new time. It has no
    /// time to move on the row that changes day to day, which draws no picker, and a time no clock
    /// shows is refused rather than kept.
    @Test("moving the picker keeps the option at the new time, and refuses the row without a time or a time no clock shows")
    func walkTimeMovedToAnotherTime() {
        typealias WalkTime = OnboardingProfile.WalkTime
        let lunch = WalkTime.suggested(.lunch)
        #expect(lunch.at(hour: 13, minute: 15) == WalkTime(option: .lunch, hour: 13, minute: 15))
        #expect(lunch.at(hour: 0, minute: 0) == WalkTime(option: .lunch, hour: 0, minute: 0))
        #expect(lunch.at(hour: 23, minute: 59) == WalkTime(option: .lunch, hour: 23, minute: 59))

        #expect(WalkTime.suggested(.varies).at(hour: 9, minute: 0) == nil)
        #expect(lunch.at(hour: 24, minute: 0) == nil)
        #expect(lunch.at(hour: -1, minute: 0) == nil)
        #expect(lunch.at(hour: 12, minute: 60) == nil)
        #expect(lunch.at(hour: 12, minute: -1) == nil)
    }

    /// The page draws a time of day as a date and reads the picker's date back as a time of day.
    /// Every minute of the day comes back as it went in, midnight and a minute before it included.
    @Test("every time of day survives the walk-time page's round trip through a date")
    func walkTimeClockRoundTrip() {
        for hour in 0..<24 {
            for minute in 0..<60 {
                let time = OnboardingWalkTimeClock.time(of: OnboardingWalkTimeClock.date(hour: hour, minute: minute))
                #expect(time.hour == hour && time.minute == minute, "\(hour):\(minute)")
            }
        }
    }

    /// Only the chosen row draws a picker, and only when its answer holds a time, set to that time.
    /// Every other row keeps its caption, so the page never shows two pickers, nor one on the row
    /// that changes day to day.
    @Test("only the chosen row with a time draws a picker, set to the time the answer holds")
    @MainActor
    func walkTimePickerOnlyOnTheChosenRow() throws {
        typealias WalkTime = OnboardingProfile.WalkTime
        let answer = WalkTime(option: .evening, hour: 20, minute: 45)
        let chosen = OnboardingWalkTimePicker(row: .evening, answer: answer) { _, _ in }
        let picker = try #require(chosen)
        #expect(picker.hour == 20)
        #expect(picker.minute == 45)

        for row in WalkTime.Option.allCases where row != .evening {
            let other = OnboardingWalkTimePicker(row: row, answer: answer) { _, _ in }
            #expect(other == nil, "\(row)")
        }
        let unanswered = OnboardingWalkTimePicker(row: .evening, answer: nil) { _, _ in }
        #expect(unanswered == nil)
        let varies = OnboardingWalkTimePicker(row: .varies, answer: WalkTime.suggested(.varies)) { _, _ in }
        #expect(varies == nil)
    }
}

// MARK: - Fixture questions

/// Questions shaped like the tour's own - one answer or several, answers that may leave the
/// device or may not - with labels written out rather than localized, because they belong
/// to no page. Each real page brings its own strings, in every language, and its own
/// snapshot.
enum QuestionFixture {

    /// One answer, with captions, like a page asking how active the reader's days are.
    enum Single: String, OnboardingQuestion {
        case sitting
        case some
        case onFeet = "on_feet"
        case very

        static let questionID = "fixture_single"
        static let mode = OnboardingQuestionMode.single
        static let answersLeaveTheDevice = true

        var symbol: String {
            switch self {
            case .sitting: "chair.fill"
            case .some: "figure.walk"
            case .onFeet: "figure.walk.motion"
            case .very: "figure.run"
            }
        }

        @MainActor var label: Text {
            switch self {
            case .sitting: Text(verbatim: "Mostly sitting")
            case .some: Text(verbatim: "Some walking")
            case .onFeet: Text(verbatim: "On my feet a lot")
            case .very: Text(verbatim: "Very active")
            }
        }

        @MainActor var caption: Text? {
            switch self {
            case .sitting: Text(verbatim: "Desk, car, sofa")
            case .some: Text(verbatim: "A few short walks a day")
            case .onFeet: Text(verbatim: "Errands, kids, a job on my feet")
            case .very: Text(verbatim: "Long walks, runs, sport")
            }
        }
    }

    /// Several answers, without captions, like a page asking what the reader wants from
    /// walking.
    enum Multiple: String, OnboardingQuestion {
        case energy
        case mood
        case habit
        case outside

        static let questionID = "fixture_multiple"
        static let mode = OnboardingQuestionMode.multiple
        static let answersLeaveTheDevice = true

        /// The habit row wears the goal page's `repeat` rather than a check, which is the
        /// mark a ticked row carries on a page like this one.
        var symbol: String {
            switch self {
            case .energy: "bolt.fill"
            case .mood: "sun.max.fill"
            case .habit: "repeat"
            case .outside: "leaf.fill"
            }
        }

        @MainActor var label: Text {
            switch self {
            case .energy: Text(verbatim: "More energy")
            case .mood: Text(verbatim: "A better mood")
            case .habit: Text(verbatim: "A healthy daily habit")
            case .outside: Text(verbatim: "More time outside")
            }
        }
    }

    /// One answer about the reader's body, which stays on the device.
    enum PrivateSingle: String, OnboardingQuestion {
        case some
        case very

        static let questionID = "fixture_private_single"
        static let mode = OnboardingQuestionMode.single
        static let answersLeaveTheDevice = false

        var symbol: String { "figure.walk" }

        @MainActor var label: Text { Text(verbatim: rawValue) }
    }

    /// Several answers, one of which contradicts every other and stands alone, like a page
    /// asking where the reader's companion should live.
    enum Exclusive: String, OnboardingQuestion {
        case home
        case lock
        case alone

        static let questionID = "fixture_exclusive"
        static let mode = OnboardingQuestionMode.multiple
        static let answersLeaveTheDevice = true

        var symbol: String {
            switch self {
            case .home: "apps.iphone"
            case .lock: "lock.fill"
            case .alone: "iphone"
            }
        }

        var isExclusive: Bool { self == .alone }

        @MainActor var label: Text { Text(verbatim: rawValue) }
    }

    /// Several answers about the reader's body, which stay on the device.
    enum PrivateMultiple: String, OnboardingQuestion {
        case weight
        case fitness

        static let questionID = "fixture_private_multiple"
        static let mode = OnboardingQuestionMode.multiple
        static let answersLeaveTheDevice = false

        var symbol: String { "scalemass.fill" }

        @MainActor var label: Text { Text(verbatim: rawValue) }
    }
}
