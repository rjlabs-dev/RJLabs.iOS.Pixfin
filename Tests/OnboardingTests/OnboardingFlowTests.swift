import Testing

@testable import Onboarding

/// The tour's pages and paths (`OnboardingFlow`), the shell's top band and its backdrop:
/// the rules the pages are built on, which no single page's test would notice changing.
struct OnboardingFlowTests {

    typealias Step = OnboardingFeature.Step

    /// `Step` declares the tour's order, which an arrival's `direction` reads, and the flow
    /// lists its pages in the same order. A page added to one and not the other, or at a
    /// different place, is a page the funnel reports moving the wrong way to.
    @Test("the flow lists every page, in the order Step declares them")
    func pagesFollowTheDeclaredOrder() {
        #expect(OnboardingFlow.pages == Step.allCases)
    }

    /// The Settings replay is there to reach Apple's Health sheet for someone who never saw
    /// it and to re-read the plan, not to pitch the app to somebody already using it - and it
    /// asks no questions, so the companion, naming and meet pages and the goal, activity and
    /// obstacles questions are not on it either.
    @Test("a first launch walks every page; the Settings replay skips the companion, naming, meet, goal, activity, obstacles and widget pages")
    func paths() {
        #expect(OnboardingFlow.path(isReplay: false) == [.concept, .companion, .naming, .meet, .goal, .activity, .obstacles, .surface, .healthKit, .pace])
        #expect(OnboardingFlow.path(isReplay: true) == [.concept, .healthKit, .pace])
    }

    /// Somebody who already pays gets out in three taps: page one's restore or skip-ahead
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

        // The replay draws neither of page one's links, so it is never a returning path.
        #expect(OnboardingFlow.path(isReplay: true, isReturningSubscriber: true) == OnboardingFlow.path(isReplay: true))
    }

    @Test("each page's neighbours on a path, and none past either end or off the path")
    func neighbours() {
        let firstLaunch = OnboardingFlow.path(isReplay: false)
        #expect(OnboardingFlow.page(after: .concept, on: firstLaunch) == .companion)
        #expect(OnboardingFlow.page(after: .companion, on: firstLaunch) == .naming)
        #expect(OnboardingFlow.page(after: .naming, on: firstLaunch) == .meet)
        #expect(OnboardingFlow.page(after: .meet, on: firstLaunch) == .goal)
        #expect(OnboardingFlow.page(after: .goal, on: firstLaunch) == .activity)
        #expect(OnboardingFlow.page(after: .activity, on: firstLaunch) == .obstacles)
        #expect(OnboardingFlow.page(after: .obstacles, on: firstLaunch) == .surface)
        #expect(OnboardingFlow.page(after: .surface, on: firstLaunch) == .healthKit)
        #expect(OnboardingFlow.page(after: .healthKit, on: firstLaunch) == .pace)
        #expect(OnboardingFlow.page(after: .pace, on: firstLaunch) == nil)
        #expect(OnboardingFlow.page(before: .concept, on: firstLaunch) == nil)
        #expect(OnboardingFlow.page(before: .companion, on: firstLaunch) == .concept)
        #expect(OnboardingFlow.page(before: .naming, on: firstLaunch) == .companion)
        #expect(OnboardingFlow.page(before: .meet, on: firstLaunch) == .naming)
        #expect(OnboardingFlow.page(before: .goal, on: firstLaunch) == .meet)
        #expect(OnboardingFlow.page(before: .activity, on: firstLaunch) == .goal)
        #expect(OnboardingFlow.page(before: .obstacles, on: firstLaunch) == .activity)
        #expect(OnboardingFlow.page(before: .surface, on: firstLaunch) == .obstacles)
        #expect(OnboardingFlow.page(before: .pace, on: firstLaunch) == .healthKit)

        let replay = OnboardingFlow.path(isReplay: true)
        #expect(OnboardingFlow.page(after: .concept, on: replay) == .healthKit)
        #expect(OnboardingFlow.page(before: .healthKit, on: replay) == .concept)
        #expect(OnboardingFlow.page(after: .surface, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .surface, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .companion, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .naming, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .naming, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .meet, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .meet, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .goal, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .goal, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .activity, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .activity, on: replay) == nil)
        #expect(OnboardingFlow.page(after: .obstacles, on: replay) == nil)
        #expect(OnboardingFlow.page(before: .obstacles, on: replay) == nil)

        // Nor does a returning subscriber's: somebody who already pays is asked nothing.
        let returning = OnboardingFlow.path(isReplay: false, isReturningSubscriber: true)
        #expect(OnboardingFlow.page(after: .goal, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .goal, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .activity, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .activity, on: returning) == nil)
        #expect(OnboardingFlow.page(after: .obstacles, on: returning) == nil)
        #expect(OnboardingFlow.page(before: .obstacles, on: returning) == nil)
    }

    /// The bar counts the reader's own path, so a replay is three steps and a first launch
    /// ten, and it reads its numbers out as "Step 2 of 10".
    @Test("the progress bar counts the reader's own path, and fills on its last page")
    func progress() throws {
        let firstLaunch = OnboardingFlow.path(isReplay: false)
        let companion = try #require(OnboardingFlow.progress(of: .companion, on: firstLaunch))
        #expect(companion.position == 2)
        #expect(companion.count == 10)
        let naming = try #require(OnboardingFlow.progress(of: .naming, on: firstLaunch))
        #expect(naming.position == 3)
        #expect(naming.count == 10)
        let meet = try #require(OnboardingFlow.progress(of: .meet, on: firstLaunch))
        #expect(meet.position == 4)
        #expect(meet.count == 10)
        let goal = try #require(OnboardingFlow.progress(of: .goal, on: firstLaunch))
        #expect(goal.position == 5)
        #expect(goal.count == 10)
        let activity = try #require(OnboardingFlow.progress(of: .activity, on: firstLaunch))
        #expect(activity.position == 6)
        #expect(activity.count == 10)
        let obstacles = try #require(OnboardingFlow.progress(of: .obstacles, on: firstLaunch))
        #expect(obstacles.position == 7)
        #expect(obstacles.count == 10)
        let surface = try #require(OnboardingFlow.progress(of: .surface, on: firstLaunch))
        #expect(surface.position == 8)
        #expect(surface.count == 10)

        let replay = OnboardingFlow.path(isReplay: true)
        let health = try #require(OnboardingFlow.progress(of: .healthKit, on: replay))
        #expect(health.position == 2)
        #expect(health.count == 3)

        #expect(OnboardingFlow.progress(of: .surface, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .meet, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .goal, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .activity, on: replay) == nil)
        #expect(OnboardingFlow.progress(of: .obstacles, on: replay) == nil)

        let last = try #require(OnboardingFlow.progress(of: .pace, on: firstLaunch))
        let full = OnboardingTopBar.Model(showsChrome: false, position: last.position, count: last.count, isBackEnabled: true)
        #expect(full.fraction == 1.0)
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

    /// The reference app's own first screen and results page draw neither the back arrow
    /// nor the progress bar, and neither do the tour's: nothing is behind the first page,
    /// and the pace page is the tour's plan page.
    @Test("the back arrow and the progress bar are on the pages between the first and the plan")
    func topChrome() {
        #expect(!OnboardingFlow.showsTopChrome(on: .concept))
        #expect(OnboardingFlow.showsTopChrome(on: .companion))
        #expect(OnboardingFlow.showsTopChrome(on: .naming))
        #expect(OnboardingFlow.showsTopChrome(on: .meet))
        #expect(OnboardingFlow.showsTopChrome(on: .goal))
        #expect(OnboardingFlow.showsTopChrome(on: .activity))
        #expect(OnboardingFlow.showsTopChrome(on: .obstacles))
        #expect(OnboardingFlow.showsTopChrome(on: .surface))
        #expect(OnboardingFlow.showsTopChrome(on: .healthKit))
        #expect(!OnboardingFlow.showsTopChrome(on: .pace))
    }

    /// Analytics names a page in snake_case and accessibility ids use kebab-case, the one
    /// difference between the two, so a page's ids can be read off its analytics name.
    @Test("a page's accessibility name is its analytics name, hyphenated")
    func accessibilityNames() {
        #expect(Step.allCases.map(\.accessibilityName) == ["concept", "companion", "naming", "meet", "goal", "activity", "obstacles", "surface", "health-kit", "pace"])
        #expect(Step.allCases.map(\.analyticsName) == ["concept", "companion", "naming", "meet", "goal", "activity", "obstacles", "surface", "health_kit", "pace"])
    }

    /// Still Water is saturated in both appearances, so the text over it stays white. A
    /// companion's journey decides for itself, and an id the catalog does not know falls
    /// back to Still Water rather than to a guess.
    @Test("the backdrop's text is white over Still Water and follows a companion's journey")
    func backdropBrightness() {
        #expect(!OnboardingBackdrop.isBrightInLightMode(journeyID: nil))
        #expect(OnboardingBackdrop.isBrightInLightMode(journeyID: "freshwater-drift"))
        #expect(!OnboardingBackdrop.isBrightInLightMode(journeyID: "deep-sea-descent"))
        #expect(!OnboardingBackdrop.isBrightInLightMode(journeyID: "not-a-journey"))
    }
}
