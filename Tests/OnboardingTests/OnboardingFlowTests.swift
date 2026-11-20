import Models
import Testing

@testable import Onboarding

/// The tour's pages and paths (`OnboardingFlow`), the shell's top band - its chrome and the
/// companion's disc - and its backdrop: the rules the pages are built on, which no single page's
/// test would notice changing.
struct OnboardingFlowTests {

    typealias Step = OnboardingFeature.Step

    /// The answers of a reader past the obstacles page, which puts the page answering them
    /// on the path.
    static let obstaclesKept = OnboardingProfile(obstacles: [.busy])

    /// The answers of a reader past the obstacles page who answered yes on the other-apps page,
    /// which puts the question after a yes on the path as well: every page shown only after an
    /// answer that is built so far.
    static let yesKept = OnboardingProfile(obstacles: [.busy], triedOtherApps: .yes)

    /// The same reader, answering no: Pixfin is their first app of the kind.
    static let noKept = OnboardingProfile(obstacles: [.busy], triedOtherApps: .no)

    /// The reader who answered yes, with a time to walk kept as well, which puts the reminders
    /// page on the path: a reminder needs a time to be at.
    static let timeKept = OnboardingProfile(
        obstacles: [.busy],
        triedOtherApps: .yes,
        walkTime: OnboardingProfile.WalkTime(option: .lunch, hour: 12, minute: 30)
    )

    /// `Step` declares the tour's order, which an arrival's `direction` reads, and the flow
    /// lists its pages in the same order. A page added to one and not the other, or at a
    /// different place, is a page the funnel reports moving the wrong way to.
    @Test("the flow lists every page, in the order Step declares them")
    func pagesFollowTheDeclaredOrder() {
        #expect(OnboardingFlow.pages == Step.allCases)
    }

    /// The Settings replay is there to reach Apple's Health sheet for someone who never saw
    /// it and to re-read the plan, not to pitch the app to somebody already using it - and it
    /// asks no questions, so the companion, naming and meet pages, the goal, activity,
    /// obstacles, other-apps, other-apps-reason, source, placement and walk-time questions and
    /// the pages handing their answers back are not on it either, whatever the answers hold,
    /// and the plan follows Health directly. It sets no reminder either, so the reminders page
    /// is not on it, and it builds no plan from answers it never asked for, so neither is the
    /// loader. Nor does it reach the commit page's tricks and rating, so the plan is its last page.
    /// The different, source, placement and walk-time pages, the loader and the commit page are on
    /// every first launch: after a yes, after a no, and before either.
    @Test("a first launch walks every page its answers put on it, ending on the commit page; the Settings replay skips the companion, naming, meet, diver, goal, activity, obstacles, how-it-helps, other-apps, other-apps-reason, different, source, placement, walk-time, reminders and commit pages and the loader, and keeps the weather page")
    func paths() {
        #expect(OnboardingFlow.path(isReplay: false, answers: Self.yesKept)
            == [.concept, .companion, .naming, .meet, .diver, .goal, .activity, .obstacles, .howItHelps, .otherApps, .otherAppsReason, .different, .source, .placement, .healthKit, .walkTime, .weather, .building, .plan, .commit])
        // A no on the other-apps page leaves the question asked after a yes off the path.
        #expect(OnboardingFlow.path(isReplay: false, answers: Self.noKept)
            == [.concept, .companion, .naming, .meet, .diver, .goal, .activity, .obstacles, .howItHelps, .otherApps, .different, .source, .placement, .healthKit, .walkTime, .weather, .building, .plan, .commit])
        // So does no answer yet, which is where every reader choosing on that page stands.
        #expect(OnboardingFlow.path(isReplay: false, answers: Self.obstaclesKept)
            == [.concept, .companion, .naming, .meet, .diver, .goal, .activity, .obstacles, .howItHelps, .otherApps, .different, .source, .placement, .healthKit, .walkTime, .weather, .building, .plan, .commit])
        // Before the obstacles are kept, the page that answers them is not on the path.
        #expect(OnboardingFlow.path(isReplay: false)
            == [.concept, .companion, .naming, .meet, .diver, .goal, .activity, .obstacles, .otherApps, .different, .source, .placement, .healthKit, .walkTime, .weather, .building, .plan, .commit])
        // A time kept puts the reminders page on the path, between the walk-time page and the
        // loader, and "It changes day to day" keeps none and leaves the path as it was. A time or
        // none keeps the walk-time page and the loader on it: every new reader is asked, and
        // every new reader's plan is built.
        #expect(OnboardingFlow.path(isReplay: false, answers: OnboardingProfile(obstacles: [.busy], triedOtherApps: .no, walkTime: OnboardingProfile.WalkTime(option: .evening, hour: 19, minute: 30)))
            == [.concept, .companion, .naming, .meet, .diver, .goal, .activity, .obstacles, .howItHelps, .otherApps, .different, .source, .placement, .healthKit, .walkTime, .weather, .reminders, .building, .plan, .commit])
        #expect(OnboardingFlow.path(isReplay: false, answers: OnboardingProfile(obstacles: [.busy], triedOtherApps: .no, walkTime: OnboardingProfile.WalkTime(option: .varies)))
            == OnboardingFlow.path(isReplay: false, answers: Self.noKept))
        #expect(OnboardingFlow.path(isReplay: true) == [.concept, .healthKit, .weather, .plan])
        #expect(OnboardingFlow.path(isReplay: true, answers: Self.yesKept) == [.concept, .healthKit, .weather, .plan])
        #expect(OnboardingFlow.path(isReplay: true, answers: Self.timeKept) == [.concept, .healthKit, .weather, .plan])

        // Exploring growth inserts sharing between meet and the diving buddy's page; the default
        // paths above keep the direct route. Replays and returning subscribers never gain that page.
        let sharing = OnboardingFlow.path(isReplay: false, answers: Self.yesKept, includesCompanionShare: true)
        #expect(OnboardingFlow.page(after: .meet, on: sharing) == .companionShare)
        #expect(OnboardingFlow.page(after: .companionShare, on: sharing) == .diver)
        #expect(OnboardingFlow.page(before: .diver, on: sharing) == .companionShare)
        #expect(OnboardingFlow.page(before: .companionShare, on: sharing) == .meet)
        #expect(!OnboardingFlow.path(isReplay: true, includesCompanionShare: true).contains(.companionShare))
        #expect(!OnboardingFlow.path(isReplay: false, isReturningSubscriber: true, includesCompanionShare: true).contains(.companionShare))
    }

    /// The how-it-helps page hands back each obstacle the reader kept, so it is on the path
    /// once there is one to hand back, and with none - unanswered, or an empty answer, which
    /// the obstacles page's Continue never keeps - it has nothing to say.
    @Test("the how-it-helps page is on the path once an obstacle is kept")
    func howItHelpsWaitsForTheObstacles() {
        #expect(!OnboardingFlow.isOnPath(.howItHelps, answers: OnboardingProfile()))
        #expect(!OnboardingFlow.isOnPath(.howItHelps, answers: OnboardingProfile(obstacles: [])))
        #expect(OnboardingFlow.isOnPath(.howItHelps, answers: Self.obstaclesKept))
        #expect(OnboardingFlow.isOnPath(.howItHelps, answers: OnboardingProfile(obstacles: Set(OnboardingProfile.Obstacle.allCases))))
    }

    /// The other-apps-reason page asks what made the reader stop using the apps they tried, so
    /// it is on the path once a yes is kept, and a no - or no answer yet - leaves it off. A
    /// reason kept before a no does not put it back: it is the yes that counts.
    @Test("the other-apps-reason page is on the path once a yes is kept, and never after a no")
    func otherAppsReasonWaitsForAYes() {
        #expect(!OnboardingFlow.isOnPath(.otherAppsReason, answers: OnboardingProfile()))
        #expect(OnboardingFlow.isOnPath(.otherAppsReason, answers: OnboardingProfile(triedOtherApps: .yes)))
        #expect(!OnboardingFlow.isOnPath(.otherAppsReason, answers: OnboardingProfile(triedOtherApps: .no)))
        #expect(!OnboardingFlow.isOnPath(.otherAppsReason, answers: OnboardingProfile(triedOtherApps: .no, otherAppsReasons: [.streak])))
        #expect(!OnboardingFlow.isOnPath(.otherAppsReason, answers: OnboardingProfile(otherAppsReasons: [.streak])))
    }

    /// The reminders page says when the reader will be reminded, so it is on the path once the
    /// walk-time page has kept a time, and "It changes day to day" - or no answer yet - leaves it
    /// off. It is the time that counts: an option stored without one, which the walk-time page
    /// never keeps, has nothing to remind the reader at.
    @Test("the reminders page is on the path once a time is kept, and never after \"It changes day to day\"")
    func remindersWaitsForATime() {
        #expect(!OnboardingFlow.isOnPath(.reminders, answers: OnboardingProfile()))
        #expect(OnboardingFlow.isOnPath(.reminders, answers: OnboardingProfile(walkTime: .suggested(.morning))))
        #expect(OnboardingFlow.isOnPath(.reminders, answers: OnboardingProfile(walkTime: OnboardingProfile.WalkTime(option: .lunch, hour: 13, minute: 5))))
        #expect(!OnboardingFlow.isOnPath(.reminders, answers: OnboardingProfile(walkTime: .suggested(.varies))))
        #expect(!OnboardingFlow.isOnPath(.reminders, answers: OnboardingProfile(walkTime: OnboardingProfile.WalkTime(option: .morning, hour: 8))))
    }

    /// The commit page is where a new reader holds for their companion's tricks and is asked for a
    /// rating before they meet a price, so it follows the plan - the tour's payoff - on every new
    /// reader's path, whatever the answers hold, and is their last page: its Let's go finishes the
    /// tour, into the paywall. The Settings replay and a returning subscriber have both paid
    /// already, meet no paywall, and meet it on no path. It draws no back arrow and no progress
    /// bar: the plan behind it is not a page to go back to.
    @Test("the commit page follows the plan on every new reader's path and ends it, is on neither the replay's path nor a returning subscriber's, and draws no top chrome")
    func commitFollowsThePlanAndEndsThePath() {
        for answers in [OnboardingProfile(), Self.obstaclesKept, Self.yesKept, Self.noKept, Self.timeKept] {
            let path = OnboardingFlow.path(isReplay: false, answers: answers)
            #expect(OnboardingFlow.page(after: .plan, on: path) == .commit)
            #expect(OnboardingFlow.page(after: .commit, on: path) == nil)
            #expect(path.last == .commit)
            #expect(!OnboardingFlow.path(isReplay: true, answers: answers).contains(.commit))
            #expect(!OnboardingFlow.path(isReplay: false, isReturningSubscriber: true, answers: answers).contains(.commit))
        }
        #expect(OnboardingFlow.path(isReplay: true).last == .plan)
        #expect(!OnboardingFlow.replayPages.contains(.commit))
        #expect(!OnboardingFlow.returningPages.contains(.commit))
        #expect(!OnboardingFlow.showsTopChrome(on: .commit))
    }

    /// The diving buddy's page introduces a new reader to the diver who will celebrate their
    /// companion's milestones, right after they meet the companion: after the meet page, or after
    /// the sharing page when exploring the growth bar put that on the path, and before the first
    /// question either way, whatever the answers hold. The Settings replay and a returning
    /// subscriber are introduced to nothing, so it is on neither of their paths. It draws the top
    /// chrome, as the pages around it do, and no companion's disc, since it asks nothing.
    @Test("the diving buddy's page follows the meet page, or the sharing page after it, on every new reader's path, before the first question, and is on neither the replay's path nor a returning subscriber's")
    func diverFollowsTheCompanionsMeeting() {
        for answers in [OnboardingProfile(), Self.obstaclesKept, Self.yesKept, Self.noKept, Self.timeKept] {
            let direct = OnboardingFlow.path(isReplay: false, answers: answers)
            #expect(OnboardingFlow.page(after: .meet, on: direct) == .diver)
            #expect(OnboardingFlow.page(before: .diver, on: direct) == .meet)
            #expect(OnboardingFlow.page(after: .diver, on: direct) == .goal)
            #expect(OnboardingFlow.page(before: .goal, on: direct) == .diver)
            #expect(!direct.contains(.companionShare))

            let sharing = OnboardingFlow.path(isReplay: false, answers: answers, includesCompanionShare: true)
            #expect(OnboardingFlow.page(after: .meet, on: sharing) == .companionShare)
            #expect(OnboardingFlow.page(after: .companionShare, on: sharing) == .diver)
            #expect(OnboardingFlow.page(before: .diver, on: sharing) == .companionShare)
            #expect(OnboardingFlow.page(after: .diver, on: sharing) == .goal)
            #expect(OnboardingFlow.page(before: .goal, on: sharing) == .diver)
            #expect(sharing.count == direct.count + 1)

            for includesCompanionShare in [false, true] {
                #expect(!OnboardingFlow.path(isReplay: true, answers: answers, includesCompanionShare: includesCompanionShare).contains(.diver))
                #expect(!OnboardingFlow.path(isReplay: false, isReturningSubscriber: true, answers: answers, includesCompanionShare: includesCompanionShare).contains(.diver))
            }
        }
        #expect(!OnboardingFlow.replayPages.contains(.diver))
        #expect(!OnboardingFlow.returningPages.contains(.diver))
        #expect(OnboardingFlow.isOnPath(.diver, answers: OnboardingProfile()))
        #expect(OnboardingFlow.isOnPath(.diver, answers: OnboardingProfile(), includesCompanionShare: true))
        #expect(OnboardingFlow.showsTopChrome(on: .diver))
        #expect(!OnboardingFlow.showsCompanionBadge(on: .diver))
        // In the declared order too, which an arrival's direction is read from.
        #expect(Step.allCases.firstIndex(of: .diver) == Step.allCases.firstIndex(of: .companionShare).map { $0 + 1 })
        #expect(Step.allCases.firstIndex(of: .goal) == Step.allCases.firstIndex(of: .diver).map { $0 + 1 })
    }

    /// Apart from sharing after an explored preview and the three pages shown only after an
    /// answer, every page is on the path whatever the answers
    /// say - the different page among them, which leads with the page's first three when there
    /// is no reason to answer, the source, placement and walk-time pages, which every new
    /// reader is asked, the loader, which builds every new reader's plan, and the commit page, where
    /// every new reader holds for their companion's tricks and is asked for a rating.
    @Test("no other page waits on an answer")
    func noOtherPageWaitsOnAnAnswer() {
        for step in Step.allCases where step != .companionShare && step != .howItHelps && step != .otherAppsReason && step != .reminders {
            #expect(OnboardingFlow.isOnPath(step, answers: OnboardingProfile()), "\(step)")
            #expect(OnboardingFlow.isOnPath(step, answers: Self.yesKept), "\(step)")
            #expect(OnboardingFlow.isOnPath(step, answers: Self.noKept), "\(step)")
        }
    }

    /// Somebody who already pays gets out in three taps: page one's Skip ahead
    /// link, Health's Continue and Apple's sheet. Health is the last page of their path, so
    /// leaving it finishes the tour, and the progress bar reads it as the last step.
    @Test("a returning subscriber walks page one and Health, and Health is their last page")
    func returningSubscriberPath() throws {
        let returning = OnboardingFlow.path(isReplay: false, isReturningSubscriber: true)
        #expect(returning == [.concept, .healthKit])
        #expect(OnboardingFlow.page(after: .concept, on: returning) == .healthKit)
        #expect(OnboardingFlow.page(after: .healthKit, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .healthKit, on: returning) == .concept)

        let health = try #require(OnboardingFlow.progress(of: .healthKit, on: returning))
        #expect(health.position == 2)
        #expect(health.count == 2)

        // The replay omits page one's Skip ahead link, so it is never a returning path.
        #expect(OnboardingFlow.path(isReplay: true, isReturningSubscriber: true) == OnboardingFlow.path(isReplay: true))

        // And a subscriber is asked nothing, so answers kept before they took the path - a
        // reinstall that walked the questions, then skipped ahead - put nothing back on it.
        #expect(OnboardingFlow.path(isReplay: false, isReturningSubscriber: true, answers: Self.yesKept) == returning)
        #expect(OnboardingFlow.path(isReplay: false, isReturningSubscriber: true, answers: Self.timeKept) == returning)
    }

    @Test("each page's neighbours on a path, and none past either end or off the path")
    func neighbours() {
        let firstLaunch = OnboardingFlow.path(isReplay: false, answers: Self.yesKept)
        #expect(OnboardingFlow.page(after: .concept, on: firstLaunch) == .companion)
        #expect(OnboardingFlow.page(after: .companion, on: firstLaunch) == .naming)
        #expect(OnboardingFlow.page(after: .naming, on: firstLaunch) == .meet)
        #expect(OnboardingFlow.page(after: .meet, on: firstLaunch) == .diver)
        #expect(OnboardingFlow.page(after: .diver, on: firstLaunch) == .goal)
        #expect(OnboardingFlow.page(after: .goal, on: firstLaunch) == .activity)
        #expect(OnboardingFlow.page(after: .activity, on: firstLaunch) == .obstacles)
        #expect(OnboardingFlow.page(after: .obstacles, on: firstLaunch) == .howItHelps)
        #expect(OnboardingFlow.page(after: .howItHelps, on: firstLaunch) == .otherApps)
        #expect(OnboardingFlow.page(after: .otherApps, on: firstLaunch) == .otherAppsReason)
        #expect(OnboardingFlow.page(after: .otherAppsReason, on: firstLaunch) == .different)
        #expect(OnboardingFlow.page(after: .different, on: firstLaunch) == .source)
        #expect(OnboardingFlow.page(after: .source, on: firstLaunch) == .placement)
        #expect(OnboardingFlow.page(after: .placement, on: firstLaunch) == .healthKit)
        #expect(OnboardingFlow.page(after: .healthKit, on: firstLaunch) == .walkTime)
        #expect(OnboardingFlow.page(after: .walkTime, on: firstLaunch) == .weather)
        #expect(OnboardingFlow.page(after: .weather, on: firstLaunch) == .building)
        #expect(OnboardingFlow.page(after: .building, on: firstLaunch) == .plan)
        #expect(OnboardingFlow.page(after: .plan, on: firstLaunch) == .commit)
        #expect(OnboardingFlow.page(after: .commit, on: firstLaunch) == nil)
        #expect(OnboardingFlow.page(before: .concept, on: firstLaunch) == nil)
        #expect(OnboardingFlow.page(before: .companion, on: firstLaunch) == .concept)
        #expect(OnboardingFlow.page(before: .naming, on: firstLaunch) == .companion)
        #expect(OnboardingFlow.page(before: .meet, on: firstLaunch) == .naming)
        #expect(OnboardingFlow.page(before: .diver, on: firstLaunch) == .meet)
        #expect(OnboardingFlow.page(before: .goal, on: firstLaunch) == .diver)
        #expect(OnboardingFlow.page(before: .activity, on: firstLaunch) == .goal)
        #expect(OnboardingFlow.page(before: .obstacles, on: firstLaunch) == .activity)
        #expect(OnboardingFlow.page(before: .howItHelps, on: firstLaunch) == .obstacles)
        #expect(OnboardingFlow.page(before: .otherApps, on: firstLaunch) == .howItHelps)
        #expect(OnboardingFlow.page(before: .otherAppsReason, on: firstLaunch) == .otherApps)
        #expect(OnboardingFlow.page(before: .different, on: firstLaunch) == .otherAppsReason)
        #expect(OnboardingFlow.page(before: .source, on: firstLaunch) == .different)
        #expect(OnboardingFlow.page(before: .placement, on: firstLaunch) == .source)
        #expect(OnboardingFlow.page(before: .healthKit, on: firstLaunch) == .placement)
        #expect(OnboardingFlow.page(before: .walkTime, on: firstLaunch) == .healthKit)
        #expect(OnboardingFlow.page(before: .weather, on: firstLaunch) == .walkTime)
        #expect(OnboardingFlow.page(before: .building, on: firstLaunch) == .weather)
        #expect(OnboardingFlow.page(before: .plan, on: firstLaunch) == .building)
        #expect(OnboardingFlow.page(before: .commit, on: firstLaunch) == .plan)
        // No time is kept yet, so the reminders page is off the path.
        #expect(OnboardingFlow.page(after: .reminders, on: firstLaunch) == nil)
        #expect(OnboardingFlow.page(before: .reminders, on: firstLaunch) == nil)

        // Once one is, the reminders page sits between the weather page and the loader.
        let withATime = OnboardingFlow.path(isReplay: false, answers: Self.timeKept)
        #expect(OnboardingFlow.page(after: .walkTime, on: withATime) == .weather)
        #expect(OnboardingFlow.page(after: .weather, on: withATime) == .reminders)
        #expect(OnboardingFlow.page(after: .reminders, on: withATime) == .building)
        #expect(OnboardingFlow.page(before: .reminders, on: withATime) == .weather)
        #expect(OnboardingFlow.page(before: .weather, on: withATime) == .walkTime)
        #expect(OnboardingFlow.page(before: .building, on: withATime) == .reminders)
        #expect(OnboardingFlow.page(after: .building, on: withATime) == .plan)
        #expect(OnboardingFlow.page(before: .plan, on: withATime) == .building)
        #expect(OnboardingFlow.page(after: .plan, on: withATime) == .commit)

        // After a no, the question asked after a yes is off the path, and the other-apps page
        // and the different page lead to each other.
        let answeredNo = OnboardingFlow.path(isReplay: false, answers: Self.noKept)
        #expect(OnboardingFlow.page(after: .otherApps, on: answeredNo) == .different)
        #expect(OnboardingFlow.page(before: .different, on: answeredNo) == .otherApps)
        #expect(OnboardingFlow.page(after: .different, on: answeredNo) == .source)
        #expect(OnboardingFlow.page(after: .otherAppsReason, on: answeredNo) == nil)
        #expect(OnboardingFlow.page(before: .otherAppsReason, on: answeredNo) == nil)

        // Before the obstacles are kept, the page answering them is off the path, and the
        // obstacles page's neighbour on the way on is the other-apps page.
        let unanswered = OnboardingFlow.path(isReplay: false)
        #expect(OnboardingFlow.page(after: .obstacles, on: unanswered) == .otherApps)
        #expect(OnboardingFlow.page(before: .otherApps, on: unanswered) == .obstacles)
        #expect(OnboardingFlow.page(after: .howItHelps, on: unanswered) == nil)
        #expect(OnboardingFlow.page(before: .howItHelps, on: unanswered) == nil)
        #expect(OnboardingFlow.page(after: .otherApps, on: unanswered) == .different)

        // The replay asks no questions, so the plan follows Health and the weather page, and it
        // never reaches the commit page, so the plan is its last page.
        let replay = OnboardingFlow.path(isReplay: true)
        #expect(OnboardingFlow.page(after: .concept, on: replay) == .healthKit)
        #expect(OnboardingFlow.page(before: .healthKit, on: replay) == .concept)
        #expect(OnboardingFlow.page(after: .healthKit, on: replay) == .weather)
        #expect(OnboardingFlow.page(after: .weather, on: replay) == .plan)
        #expect(OnboardingFlow.page(before: .weather, on: replay) == .healthKit)
        #expect(OnboardingFlow.page(before: .plan, on: replay) == .weather)
        #expect(OnboardingFlow.page(after: .plan, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .commit, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .commit, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .walkTime, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .walkTime, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .reminders, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .reminders, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .building, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .building, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .placement, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .placement, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .companion, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .naming, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .naming, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .meet, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .meet, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .diver, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .diver, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .goal, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .goal, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .activity, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .activity, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .obstacles, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .obstacles, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .howItHelps, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .howItHelps, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .otherApps, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .otherApps, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .otherAppsReason, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .otherAppsReason, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .different, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .different, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .source, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .source, on: replay) == nil)

        // Nor does a returning subscriber's: somebody who already pays is asked nothing.
        let returning = OnboardingFlow.path(isReplay: false, isReturningSubscriber: true)
        #expect(OnboardingFlow.page(after: .diver, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .diver, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .goal, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .goal, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .activity, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .activity, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .obstacles, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .obstacles, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .howItHelps, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .howItHelps, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .otherApps, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .otherApps, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .otherAppsReason, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .otherAppsReason, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .different, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .different, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .source, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .source, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .placement, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .placement, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .walkTime, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .weather, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .weather, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .walkTime, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .reminders, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .reminders, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .building, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .building, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .commit, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .commit, on: returning) == nil)
    }

    /// The bar counts the reader's own path, so a replay is four steps and a first launch
    /// nineteen once the obstacles are kept, and it reads its numbers out as "Step 2 of 19".
    @Test("the progress bar counts the reader's own path, and fills on its last page")
    func progress() throws {
        let firstLaunch = OnboardingFlow.path(isReplay: false, answers: Self.obstaclesKept)
        let companion = try #require(OnboardingFlow.progress(of: .companion, on: firstLaunch))
        #expect(companion.position == 2)
        #expect(companion.count == 19)
        let naming = try #require(OnboardingFlow.progress(of: .naming, on: firstLaunch))
        #expect(naming.position == 3)
        #expect(naming.count == 19)
        let meet = try #require(OnboardingFlow.progress(of: .meet, on: firstLaunch))
        #expect(meet.position == 4)
        #expect(meet.count == 19)
        // The diving buddy's page follows the meet page.
        let diver = try #require(OnboardingFlow.progress(of: .diver, on: firstLaunch))
        #expect(diver.position == 5)
        #expect(diver.count == 19)
        let goal = try #require(OnboardingFlow.progress(of: .goal, on: firstLaunch))
        #expect(goal.position == 6)
        #expect(goal.count == 19)
        let activity = try #require(OnboardingFlow.progress(of: .activity, on: firstLaunch))
        #expect(activity.position == 7)
        #expect(activity.count == 19)
        let obstacles = try #require(OnboardingFlow.progress(of: .obstacles, on: firstLaunch))
        #expect(obstacles.position == 8)
        #expect(obstacles.count == 19)
        let howItHelps = try #require(OnboardingFlow.progress(of: .howItHelps, on: firstLaunch))
        #expect(howItHelps.position == 9)
        #expect(howItHelps.count == 19)
        let otherApps = try #require(OnboardingFlow.progress(of: .otherApps, on: firstLaunch))
        #expect(otherApps.position == 10)
        #expect(otherApps.count == 19)
        let different = try #require(OnboardingFlow.progress(of: .different, on: firstLaunch))
        #expect(different.position == 11)
        #expect(different.count == 19)
        let source = try #require(OnboardingFlow.progress(of: .source, on: firstLaunch))
        #expect(source.position == 12)
        #expect(source.count == 19)
        let placement = try #require(OnboardingFlow.progress(of: .placement, on: firstLaunch))
        #expect(placement.position == 13)
        #expect(placement.count == 19)
        let healthKit = try #require(OnboardingFlow.progress(of: .healthKit, on: firstLaunch))
        #expect(healthKit.position == 14)
        #expect(healthKit.count == 19)
        let walkTime = try #require(OnboardingFlow.progress(of: .walkTime, on: firstLaunch))
        #expect(walkTime.position == 15)
        #expect(walkTime.count == 19)
        // The weather page follows it whatever the answers.
        let weather = try #require(OnboardingFlow.progress(of: .weather, on: firstLaunch))
        #expect(weather.position == 16)
        #expect(weather.count == 19)
        // The loader draws no bar, but counts, so the bar's numbers match the tour's.
        let building = try #require(OnboardingFlow.progress(of: .building, on: firstLaunch))
        #expect(building.position == 17)
        #expect(building.count == 19)
        // Nor does the plan page, or the commit page after it, the new reader's last.
        let plan = try #require(OnboardingFlow.progress(of: .plan, on: firstLaunch))
        #expect(plan.position == 18)
        #expect(plan.count == 19)
        let commit = try #require(OnboardingFlow.progress(of: .commit, on: firstLaunch))
        #expect(commit.position == 19)
        #expect(commit.count == 19)

        let replay = OnboardingFlow.path(isReplay: true)
        let health = try #require(OnboardingFlow.progress(of: .healthKit, on: replay))
        #expect(health.position == 2)
        #expect(health.count == 4)
        let replayWeather = try #require(OnboardingFlow.progress(of: .weather, on: replay))
        #expect(replayWeather.position == 3)
        #expect(replayWeather.count == 4)

        #expect(OnboardingFlow.progress(of: .placement, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .meet, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .diver, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .goal, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .activity, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .obstacles, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .howItHelps, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .otherApps, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .otherAppsReason, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .different, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .source, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .walkTime, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .reminders, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .building, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .commit, on: replay) == nil)
        // A page off the reader's own path has no place on it: here, the question asked after a
        // yes, for a reader who has not answered yes, and the reminders page, for a reader who
        // has kept no time.
        #expect(OnboardingFlow.progress(of: .otherAppsReason, on: firstLaunch) == nil)
        #expect(OnboardingFlow.progress(of: .reminders, on: firstLaunch) == nil)

        // A yes and a time kept put both pages that follow an answer on the path.
        let withATime = OnboardingFlow.path(isReplay: false, answers: Self.timeKept)
        let reminders = try #require(OnboardingFlow.progress(of: .reminders, on: withATime))
        #expect(reminders.position == 18)
        #expect(reminders.count == 21)

        let last = try #require(OnboardingFlow.progress(of: .commit, on: firstLaunch))
        let full = OnboardingTopBar.Model(showsChrome: false, position: last.position, count: last.count, isBackEnabled: true)
        #expect(full.fraction == 1.0)
    }

    /// The page answering the obstacles joins the path when the obstacles page's Continue
    /// keeps them: the obstacles page reads "Step 8 of 18" while the reader ticks, and the
    /// page it leads to "Step 9 of 19". The bar fills further on the way, never back.
    @Test("keeping the obstacles adds the page answering them to the bar's count, and moving on to it fills the bar further")
    func keepingTheObstaclesAddsThePageAfterThem() throws {
        let ticking = try #require(OnboardingFlow.progress(of: .obstacles, on: OnboardingFlow.path(isReplay: false)))
        #expect(ticking.position == 8)
        #expect(ticking.count == 18)

        let kept = try #require(OnboardingFlow.progress(of: .howItHelps, on: OnboardingFlow.path(isReplay: false, answers: Self.obstaclesKept)))
        #expect(kept.position == 9)
        #expect(kept.count == 19)

        let before = OnboardingTopBar.Model(showsChrome: true, position: ticking.position, count: ticking.count, isBackEnabled: true)
        let after = OnboardingTopBar.Model(showsChrome: true, position: kept.position, count: kept.count, isBackEnabled: true)
        #expect(after.fraction > before.fraction)
    }

    /// The question asked after a yes joins the path when the other-apps page's Continue keeps
    /// the yes: that page reads "Step 10 of 19" while the reader chooses, and the page it leads to
    /// "Step 11 of 20". A no leaves the count as it was, and the different page follows at "Step
    /// 11 of 19". Either way the bar fills further, never back - and so it does for a reader who
    /// comes back to the page with a yes kept, where it reads "Step 10 of 20", and changes it.
    @Test("a yes adds the question after it to the bar's count and a no does not; moving on fills the bar further either way")
    func answeringOtherAppsSetsTheBarsCount() throws {
        let choosing = try #require(OnboardingFlow.progress(of: .otherApps, on: OnboardingFlow.path(isReplay: false, answers: Self.obstaclesKept)))
        #expect(choosing.position == 10)
        #expect(choosing.count == 19)

        let afterYes = try #require(OnboardingFlow.progress(of: .otherAppsReason, on: OnboardingFlow.path(isReplay: false, answers: Self.yesKept)))
        #expect(afterYes.position == 11)
        #expect(afterYes.count == 20)

        let afterNo = try #require(OnboardingFlow.progress(of: .different, on: OnboardingFlow.path(isReplay: false, answers: Self.noKept)))
        #expect(afterNo.position == 11)
        #expect(afterNo.count == 19)

        // Back on the page with a yes kept. With a no kept it reads as it did before any answer.
        let backWithAYes = try #require(OnboardingFlow.progress(of: .otherApps, on: OnboardingFlow.path(isReplay: false, answers: Self.yesKept)))
        #expect(backWithAYes.position == 10)
        #expect(backWithAYes.count == 20)
        let backWithANo = try #require(OnboardingFlow.progress(of: .otherApps, on: OnboardingFlow.path(isReplay: false, answers: Self.noKept)))
        #expect(backWithANo.position == choosing.position)
        #expect(backWithANo.count == choosing.count)

        for leaving in [choosing, backWithAYes] {
            #expect(Self.fill(afterYes) > Self.fill(leaving), "a yes from step \(leaving.position) of \(leaving.count)")
            #expect(Self.fill(afterNo) > Self.fill(leaving), "a no from step \(leaving.position) of \(leaving.count)")
        }
    }

    /// The reminders page joins the path when the walk-time page's Continue keeps a time: that
    /// page reads "Step 16 of 20" while the reader chooses, and the reminders page after the
    /// weather page "Step 18 of 21". The bar fills further on the way, never back. After "It
    /// changes day to day" the weather page leads to the loader, which draws no bar.
    @Test("keeping a time adds the reminders page to the bar's count, and moving on to it fills the bar further")
    func keepingATimeAddsTheRemindersPage() throws {
        let choosing = try #require(OnboardingFlow.progress(of: .walkTime, on: OnboardingFlow.path(isReplay: false, answers: Self.yesKept)))
        #expect(choosing.position == 16)
        #expect(choosing.count == 20)

        let kept = try #require(OnboardingFlow.progress(of: .reminders, on: OnboardingFlow.path(isReplay: false, answers: Self.timeKept)))
        #expect(kept.position == 18)
        #expect(kept.count == 21)

        #expect(Self.fill(kept) > Self.fill(choosing))
    }

    /// How far the progress bar fills at a place on a path.
    private static func fill(_ progress: (position: Int, count: Int)) -> Double {
        OnboardingTopBar.Model(showsChrome: true, position: progress.position, count: progress.count, isBackEnabled: true).fraction
    }

    /// A page shown only after an answer joins the path ahead of the reader when the answer
    /// is given. The bar must still only fill as the reader moves on: their place and the
    /// path's length each gain one, and the fill that gives can never be smaller.
    @Test("a page joining the path just ahead never makes the bar go back as the reader moves on to it")
    func joiningPageNeverEmptiesTheBar() {
        for count in 2...24 {
            for position in 1..<count {
                let before = OnboardingTopBar.Model(showsChrome: true, position: position, count: count, isBackEnabled: true)
                let after = OnboardingTopBar.Model(showsChrome: true, position: position + 1, count: count + 1, isBackEnabled: true)
                #expect(after.fraction >= before.fraction, "step \(position) of \(count)")
            }
        }
    }

    /// The reference app's own first screen, loader and results page draw neither the back
    /// arrow nor the progress bar, and neither do the tour's: nothing is behind the first page,
    /// the loader moves on by itself, and the plan page is the tour's results page. Nor does the
    /// commit page after it, which follows the payoff with no way back to it, on the way to the
    /// price. The walk-time and reminders pages before the loader
    /// draw both, like every question.
    @Test("the back arrow and the progress bar are on the pages between the first and the loader")
    func topChrome() {
        #expect(!OnboardingFlow.showsTopChrome(on: .concept))
        #expect(OnboardingFlow.showsTopChrome(on: .companion))
        #expect(OnboardingFlow.showsTopChrome(on: .naming))
        #expect(OnboardingFlow.showsTopChrome(on: .meet))
        #expect(OnboardingFlow.showsTopChrome(on: .diver))
        #expect(OnboardingFlow.showsTopChrome(on: .goal))
        #expect(OnboardingFlow.showsTopChrome(on: .activity))
        #expect(OnboardingFlow.showsTopChrome(on: .obstacles))
        #expect(OnboardingFlow.showsTopChrome(on: .howItHelps))
        #expect(OnboardingFlow.showsTopChrome(on: .otherApps))
        #expect(OnboardingFlow.showsTopChrome(on: .otherAppsReason))
        #expect(OnboardingFlow.showsTopChrome(on: .different))
        #expect(OnboardingFlow.showsTopChrome(on: .source))
        #expect(OnboardingFlow.showsTopChrome(on: .placement))
        #expect(OnboardingFlow.showsTopChrome(on: .healthKit))
        #expect(OnboardingFlow.showsTopChrome(on: .walkTime))
        #expect(OnboardingFlow.showsTopChrome(on: .weather))
        #expect(OnboardingFlow.showsTopChrome(on: .reminders))
        #expect(!OnboardingFlow.showsTopChrome(on: .building))
        #expect(!OnboardingFlow.showsTopChrome(on: .plan))
        #expect(!OnboardingFlow.showsTopChrome(on: .commit))
    }

    /// The companion's disc keeps the reader company on the questions alone: the goal, activity,
    /// obstacles, other-apps, other-apps-reason, source and walk-time pages. Not the placement
    /// page, whose picture already is the companion, nor any page showing something rather than
    /// asking for it - the pages before the questions, where the companion is chosen, named and
    /// met at full size, the pages answering the reader, Health's and the reminders' permissions,
    /// the loader, the plan and the commit page.
    @Test("the companion's disc is on the seven question pages, and on no other")
    func companionBadge() {
        let questions: [Step] = [.goal, .activity, .obstacles, .otherApps, .otherAppsReason, .source, .walkTime]
        for step in Step.allCases {
            #expect(OnboardingFlow.showsCompanionBadge(on: step) == questions.contains(step), "\(step)")
        }
        #expect(!OnboardingFlow.showsCompanionBadge(on: .placement))
        #expect(!OnboardingFlow.showsCompanionBadge(on: .meet))
        #expect(!OnboardingFlow.showsCompanionBadge(on: .diver))
        #expect(!OnboardingFlow.showsCompanionBadge(on: .plan))
    }

    /// The disc sits at the end of the top band, in room the band keeps beside the progress bar,
    /// which is only drawn with the chrome - so a page that drew the disc without the chrome
    /// would silently draw nothing.
    @Test("every page that draws the companion's disc draws the top chrome too")
    func companionBadgeSitsInTheChrome() {
        for step in Step.allCases where OnboardingFlow.showsCompanionBadge(on: step) {
            #expect(OnboardingFlow.showsTopChrome(on: step), "\(step)")
        }
    }

    /// Analytics names a page in snake_case and accessibility ids use kebab-case, the one
    /// difference between the two, so a page's ids can be read off its analytics name.
    @Test("a page's accessibility name is its analytics name, hyphenated")
    func accessibilityNames() {
        #expect(Step.allCases.map(\.accessibilityName) == ["concept", "companion", "naming", "meet", "companion-share", "diver", "goal", "activity", "obstacles", "how-it-helps", "other-apps", "other-apps-reason", "different", "source", "placement", "health-kit", "walk-time", "weather", "reminders", "building", "plan", "commit"])
        #expect(Step.allCases.map(\.analyticsName) == ["concept", "companion", "naming", "meet", "companion_share", "diver", "goal", "activity", "obstacles", "how_it_helps", "other_apps", "other_apps_reason", "different", "source", "placement", "health_kit", "walk_time", "weather", "reminders", "building", "plan", "commit"])
    }

    /// Still Water is saturated in both appearances, so the text over it stays white. A
    /// companion's journey decides for itself, and an id the catalog does not know falls
    /// back to Still Water rather than to a guess.
    @Test("the backdrop's text is white over Still Water and follows a companion's journey")
    @MainActor
    func backdropBrightness() {
        #expect(!OnboardingBackdrop.isBrightInLightMode(journeyID: nil))
        #expect(OnboardingBackdrop.isBrightInLightMode(journeyID: "freshwater-drift"))
        #expect(!OnboardingBackdrop.isBrightInLightMode(journeyID: "deep-sea-descent"))
        #expect(!OnboardingBackdrop.isBrightInLightMode(journeyID: "not-a-journey"))
    }
}
