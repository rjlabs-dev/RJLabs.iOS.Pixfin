import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import CreatureCarousel
import CreatureSimulation
import Foundation
import Models
import Progression
import SharedUI
import Testing
import WalkReminders

@testable import Onboarding

// Each test wires a `RecordingAnalyticsProvider` into a real
// `AnalyticsServiceImpl` so the `.analytics { ... }` modifier on
// `OnboardingFeature` actually drives the recorder. `await store.finish()`
// before reading `recorder.commands` ensures the modifier's fire-and-forget
// `.run { await analyticsService.send(...) }` effect has completed.
//
// Asserting analytics inline with state means a feature change that drops or
// renames a tracking event surfaces in the test that exercises the action,
// not in a separate analytics-only suite.

@MainActor
struct OnboardingFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    /// Any fixed moment - the plan page reads the week before it.
    fileprivate static let fixedNow = Date(timeIntervalSince1970: 1_789_000_000)

    /// Six recorded days averaging 4,300 and one with nothing on it: about nine days
    /// to a first tank's 40,000 steps.
    fileprivate static let ordinaryWeek = stepWeek([4_200, 4_400, 0, 4_300, 4_250, 4_350, 4_300])

    /// Page one for a reader StoreKit has not said pays. Pinned rather than read off the
    /// ambient entitlement slice, since the page offers Skip ahead only to subscribers.
    fileprivate static func freeReader() -> OnboardingFeature.State {
        let state = OnboardingFeature.State()
        state.$entitlement = Shared(value: .notSubscribed)
        return state
    }

    // MARK: - Linear advancement (screens 1-3)

    /// Get started leads to the companion page, whose way on is its own Continue - it waits
    /// for a choice - so a Next arriving there moves nobody and is not a funnel step.
    @Test("nextTapped on page one leads to the companion page, where a stray one moves nothing; tracks the one that moved")
    func nextTappedLeadsToTheCompanionPage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped) { $0.step = .companion }
        await store.send(.nextTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingNextTapped, properties: [
                .step: .string("concept"), .slidesSeen: .int(1), .isReplay: .bool(false),
            ])),
        ])
    }

    /// The Health page's way on is its Connect or its Continue, so a Next arriving there moves
    /// nobody. It is still reported, as it always has been: the analytics map lets a Next on
    /// the Health and plan pages through. (It used to arrive from the widget page's Next, the
    /// one pitch page before Health, which the placement page's question replaced.)
    @Test("nextTapped on the Health page moves nobody; the tap still reports itself with the page")
    func nextTappedOnTheHealthPageMovesNobody() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("health_kit"), .isReplay: .bool(false)])),
        ])
    }

    // MARK: - Page one's wheel

    /// The page's view starts the wheel, and it turns a slide every `interval` for as long as
    /// that task runs: nothing lands a moment short of an interval, and past the last slide it
    /// carries on forward onto the first, as the reference's wheel does.
    @Test("page one's wheel turns a slide every interval, always forward, noting each slide as seen; not tracked")
    func conceptCarouselTurnsEveryInterval() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.continuousClock = clock
        }
        let interval = OnboardingConceptCarousel.interval

        let task = await store.send(.conceptCarouselStarted)
        // A moment short of the first turn, nothing has turned. The store is exhaustive, so
        // this send fails if a turn has already arrived; page one has no back arrow, so the
        // tap itself changes nothing.
        await clock.advance(by: interval - .milliseconds(1))
        await store.send(.backTapped)
        await clock.advance(by: .milliseconds(1))
        await store.receive(\.conceptSlideAdvanced) {
            $0.conceptTurns = 1
            $0.conceptSlidesSeen = [.tank, .plan]
        }
        await clock.advance(by: interval)
        await store.receive(\.conceptSlideAdvanced) {
            $0.conceptTurns = 2
            $0.conceptSlidesSeen = [.tank, .plan, .collection]
        }
        // Round again, still forward: the turn count only grows, and the slide wraps.
        await clock.advance(by: interval)
        await store.receive(\.conceptSlideAdvanced) { $0.conceptTurns = 3 }
        #expect(store.state.conceptSlide == .tank)
        await clock.advance(by: interval)
        await store.receive(\.conceptSlideAdvanced) { $0.conceptTurns = 4 }
        #expect(store.state.conceptSlide == .plan)

        await task.cancel()
        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The task is the page's view's, so it ends as the app goes to the background, as
    /// VoiceOver comes on and as the page goes, and the wheel stops with it.
    @Test("page one's wheel stops when the task that started it ends")
    func conceptCarouselStopsWithItsTask() async {
        let clock = TestClock()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.continuousClock = clock
        }

        let task = await store.send(.conceptCarouselStarted)
        await clock.advance(by: OnboardingConceptCarousel.interval)
        await store.receive(\.conceptSlideAdvanced) {
            $0.conceptTurns = 1
            $0.conceptSlidesSeen = [.tank, .plan]
        }

        await task.cancel()
        // The store is exhaustive, so a turn landing now fails the test.
        await clock.advance(by: OnboardingConceptCarousel.interval * 3)
        await store.finish()
    }

    /// Every way off page one.
    enum PageOneExit: String, CaseIterable, Sendable {
        case getStarted, skipAhead
    }

    /// The reducer stops the wheel as the page is left rather than waiting for the view's task
    /// to end: the page slides away over about a third of a second, and a turn landing in it
    /// would move the phone on a page on its way out.
    @Test("page one's wheel stops the moment the reader leaves the page, however they leave it",
          arguments: PageOneExit.allCases)
    func conceptCarouselStopsWhenPageOneIsLeft(exit: PageOneExit) async {
        let clock = TestClock()
        let initial = Self.freeReader()
        // Skip ahead is drawn only for a reader StoreKit already knows pays.
        if exit == .skipAhead { initial.$entitlement = Shared(value: .lifetime) }
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.continuousClock = clock
        }

        await store.send(.conceptCarouselStarted)
        switch exit {
        case .getStarted:
            await store.send(.nextTapped) { $0.step = .companion }
        case .skipAhead:
            await store.send(.skipAheadTapped) {
                $0.isReturningSubscriber = true
                $0.step = .healthKit
            }
        }

        // The store is exhaustive, so a turn landing now fails the test.
        await clock.advance(by: OnboardingConceptCarousel.interval * 3)
        await store.finish()
    }

    /// The view starts the wheel again each time the app comes back to the foreground, and a
    /// start replaces the loop already running, so the wheel never turns twice a beat: the
    /// next turn is a whole interval after the latest start.
    @Test("starting page one's wheel again replaces the turning one, and counts from the new start")
    func conceptCarouselRestartReplacesTheLoop() async {
        let clock = TestClock()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.continuousClock = clock
        }
        let interval = OnboardingConceptCarousel.interval

        await store.send(.conceptCarouselStarted)
        await clock.advance(by: interval / 2)
        let task = await store.send(.conceptCarouselStarted)

        // Where the first start would have turned the wheel, nothing does. The store is
        // exhaustive, so this send fails if a turn has arrived; page one has no back arrow.
        await clock.advance(by: interval / 2)
        await store.send(.backTapped)

        await clock.advance(by: interval / 2)
        await store.receive(\.conceptSlideAdvanced) {
            $0.conceptTurns = 1
            $0.conceptSlidesSeen = [.tank, .plan]
        }

        await task.cancel()
        await store.finish()
    }

    /// Only page one draws the wheel. A start, a turn or a VoiceOver step anywhere else - one
    /// sent as the page slid away - moves nothing, and a turn landing there ends the loop.
    @Test("off page one, a start, a turn or a VoiceOver step changes nothing",
          arguments: [OnboardingFeature.Step.companion, .healthKit, .plan])
    func conceptCarouselOnlyOnPageOne(step: OnboardingFeature.Step) async {
        let clock = TestClock()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: step)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
            $0.continuousClock = clock
        }

        await store.send(.conceptCarouselStarted)
        // Nothing was started, so the store has no turn to receive however long it waits.
        await clock.advance(by: OnboardingConceptCarousel.interval * 2)
        await store.send(.conceptSlideAdvanced)
        await store.send(.conceptSlideStepped(forward: true))
        await store.send(.conceptSlideStepped(forward: false))

        await store.finish()
    }

    /// Under VoiceOver the wheel does not turn by itself: the reader swipes up and down on its
    /// words, one slide at a time, and back from the first slide is the last.
    @Test("a VoiceOver step turns page one's wheel a slide either way, wrapping round; not tracked")
    func conceptSlideSteppedUnderVoiceOver() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.conceptSlideStepped(forward: false)) {
            $0.conceptTurns = -1
            $0.conceptSlidesSeen = [.tank, .collection]
        }
        #expect(store.state.conceptSlide == .collection)
        await store.send(.conceptSlideStepped(forward: true)) { $0.conceptTurns = 0 }
        #expect(store.state.conceptSlide == .tank)
        await store.send(.conceptSlideStepped(forward: true)) {
            $0.conceptTurns = 1
            $0.conceptSlidesSeen = [.tank, .plan, .collection]
        }
        #expect(store.state.conceptSlide == .plan)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The page's view is new on every arrival, and so is the turning it starts, so the wheel
    /// starts again on the tank with only that slide seen. Get started's count is this visit's.
    @Test("an arrival back at page one starts its wheel on the tank, with only the tank seen")
    func conceptArrivalStartsOnTheFirstSlide() async {
        var initial = OnboardingFeature.State(startingOn: .companion)
        initial.conceptTurns = 5
        initial.conceptSlidesSeen = [.tank, .plan, .collection]
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.backTapped) {
            $0.step = .concept
            $0.moveDirection = .back
            $0.conceptTurns = 0
            $0.conceptSlidesSeen = [.tank]
        }

        await store.finish()
    }

    /// `slides_seen` counts the slides that had been on screen by the tap, the first included
    /// and a slide seen twice counted once, so it says whether anybody watches the wheel turn
    /// before moving on. The Settings replay's Get started reports it too.
    @Test("Get started reports how many of page one's slides were on screen, each counted once",
          arguments: [
              Set<OnboardingConceptSlide>([.tank]),
              [.tank, .plan],
              [.tank, .collection],
              [.tank, .plan, .collection],
          ], [false, true])
    func getStartedReportsSlidesSeen(seen: Set<OnboardingConceptSlide>, isReplay: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(showsCloseButton: isReplay)
        initial.conceptSlidesSeen = seen
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // The replay's path has neither the companion page nor any question, so its first
        // page leads to Health.
        await store.send(.nextTapped) { $0.step = isReplay ? .healthKit : .companion }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingNextTapped, properties: [
                .step: .string("concept"), .slidesSeen: .int(seen.count), .isReplay: .bool(isReplay),
            ])),
        ])
    }

    // MARK: - The returning subscriber's path

    /// A recognized subscriber can skip ahead to Apple's Health sheet. Health is the last
    /// page of their path, so its answer finishes the tour without a plan page or a read of
    /// their week. The result carries whatever Health said.
    @Test("Skip ahead goes to Health on the returning path, and Health's answer finishes the tour",
          arguments: [true, false])
    func skipAheadAndHealthFinishTheTour(stepsReadable: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let initial = Self.freeReader()
        initial.$entitlement = Shared(value: .lifetime)
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            // Apple's sheet shows either way; whether steps come back after it is the answer.
            $0.healthKitService = StubHealthKitService(
                result: .success(true),
                cumulativeStepsValue: stepsReadable ? 5_000 : 0
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.skipAheadTapped) {
            $0.isReturningSubscriber = true
            $0.step = .healthKit
        }
        #expect(store.state.path == [.concept, .healthKit])
        #expect(store.state.healthKitEndsTheTour)

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.healthKitConnected = stepsReadable
        }
        await store.receive(\.delegate.completed, OnboardingFeature.OnboardingResult(healthKitGranted: stepsReadable))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingSkipAheadTapped, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingHealthKitPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingHealthKitResolved, properties: [
                .granted: .bool(stepsReadable), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(stepsReadable), .isReplay: .bool(false),
            ])),
        ])
    }

    /// Once StoreKit has said the reader pays - the launch reconcile usually answers while
    /// this page is up - there is nothing left to ask, so the link offers the way out
    /// directly. Health is still next when steps are not readable: a reinstall is exactly
    /// when Health may never have been asked on this device.
    @Test("Skip ahead takes a reader StoreKit already knows pays to Health, on the returning path")
    func skipAheadTakesTheReturningPath() async {
        let recorder = RecordingAnalyticsProvider()
        let initial = OnboardingFeature.State()
        initial.$entitlement = Shared(value: .lifetime)
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(store.state.canSkipAhead)

        await store.send(.skipAheadTapped) {
            $0.isReturningSubscriber = true
            $0.step = .healthKit
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingSkipAheadTapped, properties: [.isReplay: .bool(false)])),
        ])
    }

    @Test("Skip ahead finishes the tour at once when steps are already readable")
    func skipAheadWithStepsReadableFinishesTheTour() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State()
        initial.$entitlement = Shared(value: Entitlement(status: .trialActive(until: .distantFuture)))
        initial.healthKitConnected = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.skipAheadTapped) {
            $0.isReturningSubscriber = true
        }
        await store.receive(\.delegate.completed, OnboardingFeature.OnboardingResult(healthKitGranted: true))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingSkipAheadTapped, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(true), .isReplay: .bool(false),
            ])),
        ])
    }

    /// Skip ahead appears only for recognized subscribers outside the Settings replay.
    @Test("page one offers Skip ahead only to a recognized subscriber outside the replay")
    func skipAheadFollowsTheEntitlement() {
        let state = OnboardingFeature.State()
        state.$entitlement = Shared(value: .notSubscribed)
        #expect(!state.canSkipAhead)

        reseat(&state.$entitlement) { $0 = .lifetime }
        #expect(state.canSkipAhead)

        let replay = OnboardingFeature.State(showsCloseButton: true)
        replay.$entitlement = Shared(value: .notSubscribed)
        #expect(!replay.canSkipAhead)
        reseat(&replay.$entitlement) { $0 = .lifetime }
        #expect(!replay.canSkipAhead)
    }

    /// Skip ahead requires a recognized subscription and is unavailable in the Settings replay.
    /// A tap that did nothing is not counted.
    @Test("Skip ahead for a free reader or in the replay changes nothing and reports nothing")
    func skipAheadNeedsItsLink() async {
        let recorder = RecordingAnalyticsProvider()
        let free = OnboardingFeature.State()
        free.$entitlement = Shared(value: .notSubscribed)
        let freeStore = TestStore(initialState: free) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await freeStore.send(.skipAheadTapped)
        await freeStore.finish()

        let replay = OnboardingFeature.State(showsCloseButton: true)
        replay.$entitlement = Shared(value: .lifetime)
        let replayStore = TestStore(initialState: replay) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await replayStore.send(.skipAheadTapped)
        await replayStore.finish()

        #expect(await recorder.commands == [])
    }

    /// The returning path sticks: going back to page one does not turn somebody who pays into
    /// a new reader, so Get started leads to Health again rather than into the questions.
    @Test("back from Health on the returning path is page one, and Get started goes straight back to Health")
    func returningPathSticksAcrossBack() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.isReturningSubscriber = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.backTapped) {
            $0.step = .concept
            $0.moveDirection = .back
        }
        await store.send(.nextTapped) {
            $0.step = .healthKit
            $0.moveDirection = .forward
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingNextTapped, properties: [
                .step: .string("concept"), .slidesSeen: .int(1), .isReplay: .bool(false),
            ])),
        ])
    }

    /// Health's Continue, when access is already granted, finishes the returning path rather
    /// than opening the plan page: the steps probe answered after the reader had already left
    /// page one.
    @Test("Continue on an already-connected Health page finishes the returning path, with no read of the week")
    func continueOnTheReturningPathFinishes() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.isReturningSubscriber = true
        initial.healthKitConnected = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.receive(\.delegate.completed, OnboardingFeature.OnboardingResult(healthKitGranted: true))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingHealthKitContinued, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(true), .isReplay: .bool(false),
            ])),
        ])
    }

    // MARK: - HealthKit screen

    /// The sheet resolving moves the tour on, and for a new reader the walk-time page is next,
    /// which needs nothing from Health: the week is read later, on the way to the plan page.
    /// What Health said is noted in the same update that moves the tour - the spinner and the
    /// connected flag change with the page - so the Health page does not swap its buttons in the
    /// moment before it slides away.
    @Test("connectHealthTapped → steps readable: leads on to the walk-time page, connected, with no read of the week; tracks prompted, resolved(true)")
    func connectHealthGrantedLeadsToTheWalkTimePage() async {
        let recorder = RecordingAnalyticsProvider()
        // Sheet completes (result) AND steps are readable (cumulativeSteps>0) → healthKitConnected
        // = true. Readable steps are the connection signal, not the request's own return value.
        // `dailySteps` would answer, and the assertion below says nothing asked it.
        let history = StubHealthKitService(
            result: .success(true),
            cumulativeStepsValue: 5_000,
            dailyStepsValue: Self.ordinaryWeek
        )
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = history
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.healthKitConnected = true
            $0.step = .walkTime
        }

        await store.finish()
        #expect(history.requestedWindows.value.isEmpty)
        let recorded = await recorder.commands
        // No completion: the tour ends on the plan page, not on the sheet.
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingHealthKitResolved, properties: [.granted: .bool(true), .isReplay: .bool(false)])),
        ])
    }

    /// Steps readable, but no week to speak of - a phone that stayed on a desk, or a new one: the
    /// plan page the loader leads to after "It changes day to day" sets the plan from what the
    /// reader said about their days, where the pace page used to say they were all set.
    @Test("steps readable but no week to speak of: the loader after the walk-time page leads to the plan page's plan from the answers")
    func readableWithoutAWeekShowsThePlanFromTheAnswers() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = TestStore(initialState: Self.walkTimePage(chosen: .suggested(.varies))) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = StubLocationService()
            $0.healthKitService = StubHealthKitService(cumulativeStepsValue: 5_000)
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.walkTime = .suggested(.varies) }
            $0.isLoadingLocation = true
        }
        // Location is already allowed, so the weather page's Continue moves on with no prompt.
        await store.receive(\.weatherLoaded) {
            $0.isLoadingLocation = false
            $0.locationAuthorization = .allowed
            $0.step = .weather
        }
        await store.send(.continueTapped) {
            $0.locationGranted = true
            $0.planLoader = OnboardingFeature.PlanLoader(rows: [.health, .pace, .goal, .tank])
            $0.isLoadingPace = true
            $0.step = .building
        }
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
        }
        await Self.walkThePlanLoader(store, on: clock)
        #expect(store.state.planContent == .noWeek)
        // `walkTimePage` kept "Some walking" on the activity page, which starts the plan at
        // 5,000 - the tank's starting goal for that answer - and the energy goal it hands back.
        #expect(store.state.plan.dailyGoal == 5_000)
        #expect(store.state.plan.basis == .answers)
        #expect(store.state.plan.usualSteps == nil)
        #expect(store.state.plan.goals == [.energy])

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("walk_time"), .answer: .string("varies"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingLocationContinued, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// The reason the page exists: the reader's own week, projected onto the tank they
    /// start next, on the screen before the paywall. And the one thing it must not do is
    /// report any of it - a step average is a HealthKit-derived measurement of the user.
    /// Health's answer leads to the walk-time page, and the loader that page's Continue opens
    /// after "It changes day to day" reads the week; after a time, the reminders page comes
    /// first, which the happy path walks.
    @Test("a week of steps comes back: the plan page shows the reader's plan, usual steps and days, and reports none of it")
    func connectHealthGrantedWithAWeekShowsThePlan() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let history = StubHealthKitService(
            result: .success(true),
            cumulativeStepsValue: 5_000,
            dailyStepsValue: Self.ordinaryWeek
        )
        // Value-backed, so the walk time kept below reaches no other test.
        let initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.$profile = Shared(value: OnboardingProfile())
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = StubLocationService()
            $0.healthKitService = history
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.healthKitConnected = true
            $0.step = .walkTime
        }
        #expect(history.requestedWindows.value.isEmpty)
        await store.send(.walkTimeTapped(.varies)) {
            $0.walkTime = .suggested(.varies)
            $0.companionNudge = 1
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.walkTime = .suggested(.varies) }
            $0.isLoadingLocation = true
        }
        // Location is already allowed, so the weather page's Continue moves on with no prompt.
        await store.receive(\.weatherLoaded) {
            $0.isLoadingLocation = false
            $0.locationAuthorization = .allowed
            $0.step = .weather
        }
        await store.send(.continueTapped) {
            $0.locationGranted = true
            $0.planLoader = OnboardingFeature.PlanLoader(rows: [.health, .pace, .goal, .tank])
            $0.isLoadingPace = true
            $0.step = .building
        }
        // 25,800 steps over the six days that recorded any is 4,300 a day, which plans
        // 4,800; a first tank's 40,000 steps at that plan is about eight days.
        let pace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
            $0.stepPace = pace
        }
        await Self.walkThePlanLoader(store, on: clock)
        #expect(store.state.planContent == .week(pace))
        #expect(store.state.plan.dailyGoal == 4_800)
        #expect(store.state.plan.usualSteps == 4_300)
        #expect(store.state.plan.basis == .week)
        #expect(store.state.plan.daysToGrowUp == 8)

        await store.finish()
        // The seven whole days before today, read once: today is only partway through.
        let window = StepPace.window(endingBefore: Self.fixedNow, calendar: .current)
        #expect(history.requestedWindows.value.map { $0.from } == [window.from])
        #expect(history.requestedWindows.value.map { $0.to } == [window.to])
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingHealthKitResolved, properties: [.granted: .bool(true), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("walk_time"), .answer: .string("varies"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingLocationContinued, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// Somebody who has raised creatures before is about to start a later tank, and a
    /// later tank asks for more steps - so the days the page promises have to be that
    /// tank's, exactly as the paywall's prices page will say a moment later.
    ///
    /// One test walking the cases in turn rather than a parameterized one: the budget is
    /// read from a persisted counter, and the cases of a parameterized test share
    /// persisted references, so they would race each other for it.
    @Test("the plan page projects onto the budget of the tank the reader starts next, and counts three creatures only before the first")
    func planUsesTheNextTanksBudget() async {
        @Shared(.lifetimeTanksStarted) var lifetimeTanksStarted: Int
        // 40,000, 50,000 and then 60,000 steps for every tank from the third on, at the
        // 4,800 a day that a 4,300 average plans. "Your first three creatures" is true only of a
        // reader who has started none: 150,000 steps at 4,800 rising is about four weeks.
        for (tanksStarted, days, firstThreeWeeks) in [(0, 8, 4), (1, 10, nil), (2, 13, nil), (7, 13, nil)] {
            $lifetimeTanksStarted.withLock { $0 = tanksStarted }
            // The walk-time page, whose Continue reads the week after "It changes day to day".
            // Value-backed, so the walk time it keeps reaches no other test.
            var initial = OnboardingFeature.State(startingOn: .walkTime)
            initial.$profile = Shared(value: OnboardingProfile())
            initial.healthKitConnected = true
            initial.walkTime = .suggested(.varies)
            let store = TestStore(initialState: initial) {
                OnboardingFeature()
            } withDependencies: {
                $0.healthKitService = StubHealthKitService(dailyStepsValue: Self.ordinaryWeek)
                $0.locationService = StubLocationService()
                $0.date.now = Self.fixedNow
                // The loader the Continue opens waits on the clock; an immediate one lets it
                // run straight through to the plan.
                $0.continuousClock = ImmediateClock()
                // A real service over no providers rather than the inert one, whose flush
                // never returns and would hold `finish()` for its whole timeout per case.
                $0.analyticsService = AnalyticsServiceImpl(providers: [])
            }
            store.exhaustivity = .off(showSkippedAssertions: false)

            await store.send(.continueTapped)
            // The weather page, location already allowed, whose Continue opens the loader.
            await store.receive(\.weatherLoaded)
            await store.send(.continueTapped)
            await store.receive(\.paceLoaded)
            #expect(store.state.stepPace == StepPace(dailyAverage: 4_300, daysToGrowUp: days))
            #expect(store.state.plan.daysToGrowUp == days)
            #expect(store.state.plan.firstThreeWeeks == firstThreeWeeks)
            await store.finish()
        }
    }

    /// Declining is a valid choice and still never blocks the tour - but it does not go
    /// straight to the paywall either. It leads on to the walk-time page, which needs nothing
    /// from Health, and from there through the loader - with no Health row, since nothing is
    /// read - to the plan page, which shows the plan the reader would get, says what they are
    /// missing and offers the Health app, with "Not now" beside it.
    @Test("connectHealthTapped → declined: leads on to the walk-time page marked blocked, and through a loader with no Health row to the plan page's Open Health ask with nothing read; tracks prompted, resolved(false)")
    func connectHealthDeclinedLandsOnTheAsk() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        // `dailySteps` would answer, but a declined read has nothing to read: the stub
        // records the window if asked, and the assertion below says it was not.
        let history = StubHealthKitService(result: .success(false), dailyStepsValue: Self.ordinaryWeek)
        // Value-backed, so the walk time kept below reaches no other test.
        let initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.$profile = Shared(value: OnboardingProfile())
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = StubLocationService()
            $0.healthKitService = history
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
            // Decided and not readable: a step back to the Health page finds the Open
            // Health route rather than a request that would return without a sheet.
            $0.healthKitAccessBlocked = true
            $0.step = .walkTime
        }
        await store.send(.walkTimeTapped(.varies)) {
            $0.walkTime = .suggested(.varies)
            $0.companionNudge = 1
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.walkTime = .suggested(.varies) }
            $0.isLoadingLocation = true
        }
        // Location is already allowed, so the weather page's Continue moves on with no prompt.
        await store.receive(\.weatherLoaded) {
            $0.isLoadingLocation = false
            $0.locationAuthorization = .allowed
            $0.step = .weather
        }
        await store.send(.continueTapped) {
            $0.locationGranted = true
            $0.planLoader = OnboardingFeature.PlanLoader(rows: [.pace, .goal, .tank])
            $0.isLoadingPace = true
            $0.step = .building
        }
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
        }
        await Self.walkThePlanLoader(store, on: clock)
        #expect(store.state.planContent == .noSteps)
        // Nothing read and nothing said about the reader's days: a typical day's 5,000, shown as
        // what they would get.
        #expect(store.state.plan.dailyGoal == 5_000)
        #expect(store.state.plan.basis == .typical)

        await store.finish()
        #expect(history.requestedWindows.value.isEmpty)
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingHealthKitResolved, properties: [.granted: .bool(false), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("walk_time"), .answer: .string("varies"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingLocationContinued, properties: [.isReplay: .bool(false)])),
        ])
    }

    @Test("connectHealthTapped → failure: stays on the Health step behind the alert; tracks prompted then failed (no resolved)")
    func connectHealthFailureSurfacesError() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(authorizationError: ForeignDomainError())
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.failure) {
            $0.isRequestingPermission = false
            $0.advancesAfterErrorAlert = true
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(title: OnboardingFeature.errorTitle, message: OnboardingFeature.healthKitErrorMessage)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(
                id: .onboardingHealthKitFailed,
                properties: [.errorCode: .string("nscocoaerrordomain_4097"), .isReplay: .bool(false)]
            )),
        ])
    }

    @Test("connectHealthTapped → HealthKit-domain failure: the tracked error_code names the actual cause, not `unknown`")
    func connectHealthFailureCarriesHealthKitErrorCode() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            // errorHealthDataRestricted - Health disabled by MDM / Screen Time,
            // the likeliest cause on a managed device. The point of the code is
            // that this arrives distinguishable from every other throw; before
            // it, both App Review sessions recorded a bare "it failed".
            $0.healthKitService = StubHealthKitService(
                authorizationError: HealthKitDomainError(errorCode: 2)
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.failure) {
            $0.isRequestingPermission = false
            $0.advancesAfterErrorAlert = true
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(title: OnboardingFeature.errorTitle, message: OnboardingFeature.healthKitErrorMessage)
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(
                id: .onboardingHealthKitFailed,
                properties: [.errorCode: .string("health_data_restricted"), .isReplay: .bool(false)]
            )),
        ])
    }

    @Test("a sheet that never presents does not trap the user on the Health step")
    func presentationFailureAdvancesRatherThanTrapping() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        // Value-backed, so the walk time kept below reaches no other test.
        let initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.$profile = Shared(value: OnboardingProfile())
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = StubLocationService()
            $0.healthKitService = StubHealthKitService(authorizationError: ViewServiceHostSessionError())
            $0.reviewPromptService = RecordingReviewPromptService()
            $0.hapticsService = RecordingHapticsService()
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        // The failure holds the user here so the alert is read against the screen the
        // tap happened on - it must NOT advance yet.
        await store.receive(\.healthAuthResponse.failure) {
            $0.isRequestingPermission = false
            $0.advancesAfterErrorAlert = true
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(title: OnboardingFeature.errorTitle, message: OnboardingFeature.healthKitErrorMessage)
        }
        #expect(store.state.step == .healthKit)

        // ...and the whole point of the regression: acknowledging the alert is what
        // moves them on. `.healthKit` is the one step with no skip affordance, so a
        // dismissal that left them here would be a dead end. It leads on, as every way off
        // the page does: to the walk-time page, which needs nothing from Health.
        await store.send(.errorAlert(.alert(.presented(.ok)))) {
            $0.errorAlert.alert = nil
            $0.advancesAfterErrorAlert = false
            $0.healthKitAccessBlocked = true
            $0.step = .walkTime
        }
        // Health is reported ungranted rather than quietly assumed - moving on is
        // about not stranding the user, never about pretending the grant happened.
        #expect(store.state.healthKitConnected == false)

        // The walk-time page asks nothing of Health either, and after "It changes day to day"
        // its Continue opens the loader, which reads nothing, since nothing is readable, and
        // leads on to the plan page by itself.
        await store.send(.walkTimeTapped(.varies)) {
            $0.walkTime = .suggested(.varies)
            $0.companionNudge = 1
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.walkTime = .suggested(.varies) }
            $0.isLoadingLocation = true
        }
        // Location is already allowed, so the weather page's Continue moves on with no prompt.
        await store.receive(\.weatherLoaded) {
            $0.isLoadingLocation = false
            $0.locationAuthorization = .allowed
            $0.step = .weather
        }
        await store.send(.continueTapped) {
            $0.locationGranted = true
            $0.planLoader = OnboardingFeature.PlanLoader(rows: [.pace, .goal, .tank])
            $0.isLoadingPace = true
            $0.step = .building
        }
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
        }
        await Self.walkThePlanLoader(store, on: clock)
        #expect(store.state.planContent == .noSteps)

        // The plan page's Not now is the rest of the way out, and it needs nothing Health
        // can refuse: this is the path App Review's managed devices take, where Health is
        // restricted and Open Health cannot help. It leads on to the rating page, whose
        // Continue asks for nothing either, and the commit page, whose hold neither.
        await Self.leaveThePlanThroughTheLastPages(store, on: clock, by: .skipTapped)
        await store.receive(\.delegate.completed, OnboardingFeature.OnboardingResult(healthKitGranted: false, locationGranted: true))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(
                id: .onboardingHealthKitFailed,
                // Pinned to the string App Review's sessions actually produced, so
                // this test stays tied to the failure it was written for.
                properties: [
                    .errorCode: .string("uiviewservicehostsessionerrordomain_0"),
                    .isReplay: .bool(false),
                ]
            )),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("walk_time"), .answer: .string("varies"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingLocationContinued, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingHealthKitSkipped, properties: [
                .step: .string("plan"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingReviewRequested, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("rating"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingCommitStarted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingCommitCompleted, properties: [.attempts: .int(1), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(false), .locationGranted: .bool(true), .isReplay: .bool(false),
            ])),
        ])
    }

    /// "Not now" beside Open Health on the plan page leads where the page's Continue does. In the
    /// Settings replay the plan is the last page, so it closes the replay, asking for no rating;
    /// `step` says which of the two screens offering the pair the reader turned the Health app
    /// down from. For a new reader it leads on to the rating page (`planControlsOpenTheRatingPage`).
    @Test("skipTapped on the plan page in the Settings replay: completes without calling the service or asking for a rating; tracks skipped with the step, then completed")
    func skipOnThePlanPageCompletesTheReplay() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(showsCloseButton: true)
        initial.step = .plan
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.reviewPromptService = UnimplementedReviewPromptService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.skipTapped)
        await store.receive(\.delegate.completed, OnboardingFeature.OnboardingResult(healthKitGranted: false))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitSkipped, properties: [
                .step: .string("plan"), .isReplay: .bool(true),
            ])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(false), .isReplay: .bool(true),
            ])),
        ])
    }

    /// "Not now" beside Open Health on the Health page, whose access was decided before the
    /// tour. It used to finish the tour; it leads on now, as every way off the page does, to
    /// the walk-time page, which needs nothing from Health - and from there to the plan page,
    /// which reads nothing, since nothing is readable, and asks with a way past of its own.
    @Test("skipTapped on the blocked Health page leads on to the walk-time page without reading the week; tracks skipped with the page, and nothing completes")
    func skipOnTheHealthPageLeadsOn() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.healthKitAccessBlocked = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            // Nothing is readable, so nothing is asked of Health: any call fails the test.
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.skipTapped) {
            $0.step = .walkTime
        }
        #expect(store.state.healthKitAccessBlocked)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingHealthKitSkipped, properties: [
                .step: .string("health_kit"), .isReplay: .bool(false),
            ])),
        ])
    }

    /// The Health page's Not now waits out the request and the week's read, the rule its
    /// Continue keeps: either one leads on by itself, and a second way off would start a second
    /// read. A refused tap moved nobody, so it is not counted either.
    @Test("skipTapped on the Health page while the request or the week's read is under way changes nothing and reports nothing",
          arguments: [false, true])
    func skipWhileBusyDoesNothing(readingTheWeek: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.healthKitAccessBlocked = true
        if readingTheWeek {
            initial.isLoadingPace = true
        } else {
            initial.isRequestingPermission = true
        }
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.skipTapped)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// A second tap that lands while Apple's Health request is still out presents nothing: the
    /// reducer refuses it, so it is not a prompt either. Only the tap that started the request
    /// reports `onboarding_health_kit_prompted`.
    @Test("connectHealthTapped while the request is out changes nothing and reports nothing")
    func connectHealthWhileRequestingDoesNothing() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.isRequestingPermission = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("OK on the Health error alert dismisses it and leads on to the walk-time page; the dismissal reports nothing of its own")
    func errorAlertOKDismisses() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(authorizationError: ForeignDomainError())
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.failure) {
            $0.isRequestingPermission = false
            $0.advancesAfterErrorAlert = true
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(title: OnboardingFeature.errorTitle, message: OnboardingFeature.healthKitErrorMessage)
        }
        await store.send(.errorAlert(.alert(.presented(.ok)))) {
            $0.errorAlert.alert = nil
            $0.advancesAfterErrorAlert = false
            $0.healthKitAccessBlocked = true
            $0.step = .walkTime
        }

        await store.finish()
        let recorded = await recorder.commands
        // No completion: the tour ends on the plan page, not on the alert.
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(
                id: .onboardingHealthKitFailed,
                properties: [.errorCode: .string("nscocoaerrordomain_4097"), .isReplay: .bool(false)]
            )),
        ])
    }

    /// Health is the returning subscriber's last page, so the ways off it that now lead on for
    /// everyone else - the blocked state's Not now, and OK on a failed request's alert - still
    /// finish the tour there, as Apple's answer and Continue do.
    @Test("on the returning subscriber's path, Not now on the blocked Health page still finishes the tour")
    func skipOnTheReturningPathFinishes() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.isReturningSubscriber = true
        initial.healthKitAccessBlocked = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(store.state.healthKitEndsTheTour)

        await store.send(.skipTapped)
        await store.receive(\.delegate.completed, OnboardingFeature.OnboardingResult(healthKitGranted: false))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingHealthKitSkipped, properties: [
                .step: .string("health_kit"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(false), .isReplay: .bool(false),
            ])),
        ])
    }

    @Test("on the returning subscriber's path, OK on a failed request's alert still finishes the tour at Health")
    func errorAlertOnTheReturningPathFinishes() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.isReturningSubscriber = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(authorizationError: ForeignDomainError())
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.failure) {
            $0.isRequestingPermission = false
            $0.advancesAfterErrorAlert = true
        }
        await store.receive(\.errorAlert.show) {
            $0.errorAlert.alert = expectedErrorAlert(title: OnboardingFeature.errorTitle, message: OnboardingFeature.healthKitErrorMessage)
        }
        await store.send(.errorAlert(.alert(.presented(.ok)))) {
            $0.errorAlert.alert = nil
            $0.advancesAfterErrorAlert = false
        }
        await store.receive(\.delegate.completed, OnboardingFeature.OnboardingResult(healthKitGranted: false))
        #expect(store.state.step == .healthKit)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingHealthKitPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(
                id: .onboardingHealthKitFailed,
                properties: [.errorCode: .string("nscocoaerrordomain_4097"), .isReplay: .bool(false)]
            )),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(false), .isReplay: .bool(false),
            ])),
        ])
    }

    // MARK: - The Health page's name

    /// A tank the Settings replay can find running, or finished, under `name`.
    fileprivate static func tank(named name: String, completed: Bool = false) -> Tank {
        Tank(
            startedAt: Date(timeIntervalSince1970: 0),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 2,
            companionSpecies: Self.betta,
            companionName: name,
            completedAt: completed ? Date(timeIntervalSince1970: 86_400) : nil
        )
    }

    /// "Let Pip see your steps": on a first launch the page says the name the naming page kept,
    /// read back from the answers, and without one it says what it said before the tour had a
    /// companion to name. A tank on the device changes nothing here - the tour's companion is
    /// the one the purchase starts, and a first launch has none anyway.
    @Test("the Health page says the name the tour kept, and has no name to say without one")
    func healthKitSaysTheKeptName() {
        let state = OnboardingFeature.State(startingOn: .healthKit)
        state.$profile = Shared(value: OnboardingProfile(companionSpeciesID: "jellyfish", companionName: "Pip"))
        state.$currentTank = Shared<Tank?>(value: nil)
        #expect(state.readersCompanionName == "Pip")

        state.$currentTank = Shared<Tank?>(value: Self.tank(named: "Sunny"))
        #expect(state.readersCompanionName == "Pip")

        state.$profile = Shared(value: OnboardingProfile(companionSpeciesID: "jellyfish"))
        #expect(state.readersCompanionName == nil)
    }

    /// The Settings replay keeps no answers of its own, so its Health page says the name of the
    /// creature in the running tank - the one the steps would grow - and never the tour's,
    /// which may be months and several creatures old. A finished tank's creature has grown up
    /// already, so the page promises to grow nobody by name, nor with no tank at all.
    @Test("in the Settings replay the Health page says the running tank's name, and none with no tank running")
    func replaySaysTheRunningTanksName() {
        var replay = OnboardingFeature.State(showsCloseButton: true)
        replay.step = .healthKit
        replay.$profile = Shared(value: OnboardingProfile(companionSpeciesID: "jellyfish", companionName: "Pip"))

        replay.$currentTank = Shared<Tank?>(value: Self.tank(named: "Sunny"))
        #expect(replay.readersCompanionName == "Sunny")
        // The weather page draws the same creature's tank, never the tour's jellyfish.
        #expect(replay.readersCompanion?.id == Self.betta.id)

        replay.$currentTank = Shared<Tank?>(value: Self.tank(named: "  Sunny  "))
        #expect(replay.readersCompanionName == "Sunny")

        replay.$currentTank = Shared<Tank?>(value: Self.tank(named: "Sunny", completed: true))
        #expect(replay.readersCompanionName == nil)
        #expect(replay.readersCompanion == nil)

        replay.$currentTank = Shared<Tank?>(value: Self.tank(named: " "))
        #expect(replay.readersCompanionName == nil)

        replay.$currentTank = Shared<Tank?>(value: nil)
        #expect(replay.readersCompanionName == nil)
    }

    // MARK: - View lifecycle

    /// The reason the funnel is built on arrivals rather than on the buttons that cause them.
    ///
    /// The tour moves from several places, and not all of them are buttons: the Health sheet
    /// resolving moves it on, its error alert completes it on dismissal, and the back arrow
    /// moves it the other way. `stepAppeared` is what the view sends for every one of those,
    /// so counting unique users per `step` gives drop-off that does not depend on how the
    /// reader moved.
    @Test("a forward step arrival is tracked however the reader got there, with no via",
          arguments: OnboardingFeature.Step.allCases.dropFirst())
    func stepArrivalIsTracked(step: OnboardingFeature.Step) async throws {
        let from = try #require(OnboardingFeature.Step.allCases.before(step))
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Navigation already moved; the arrival only remembers which impression it counted.
        await store.send(.stepAppeared(from: from, to: step)) {
            $0.lastReportedStep = step
        }
        // Repeated view callbacks must neither change state nor report another impression.
        await store.send(.stepAppeared(from: from, to: step))

        await store.finish()
        let recorded = await recorder.commands
        // Exactly these properties: `via` is retired with the pager whose swipe it counted.
        #expect(recorded == [
            .track(.init(
                id: .onboardingStepViewed,
                properties: [
                    .step:      .string(step.analyticsName),
                    .direction: .string("forward"),
                    .isReplay:  .bool(false),
                ]
            )),
        ])
    }

    /// The back arrow moves the tour backwards, and an arrival from behind is not a funnel
    /// stage. One `onChange` still stands in for every route, which is the whole point of
    /// reporting arrival rather than taps; the direction is what stops that generality from
    /// turning a step back into a stage.
    @Test("a backward arrival says so, so a step back is not read as a funnel stage",
          arguments: OnboardingFeature.Step.allCases.dropLast())
    func backwardStepArrivalIsMarked(step: OnboardingFeature.Step) async throws {
        let from = try #require(OnboardingFeature.Step.allCases.after(step))
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepAppeared(from: from, to: step)) {
            $0.lastReportedStep = step
        }
        await store.send(.stepAppeared(from: from, to: step))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .onboardingStepViewed,
                properties: [
                    .step:      .string(step.analyticsName),
                    .direction: .string("back"),
                    .isReplay:  .bool(false),
                ]
            )),
        ])
    }

    /// The Settings replay skips every page between the first and Health, so its arrival at
    /// the Health page comes straight from the first page - still forward, read off the tour's order rather than
    /// off a neighbour in the enum.
    @Test("an arrival that skips a page reads its direction off the tour's order")
    func arrivalSkippingAPageKeepsItsDirection() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(showsCloseButton: true)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepAppeared(from: .concept, to: .healthKit)) {
            $0.lastReportedStep = .healthKit
        }
        await store.send(.stepAppeared(from: .healthKit, to: .concept)) {
            $0.lastReportedStep = .concept
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingStepViewed, properties: [
                .step: .string("health_kit"), .direction: .string("forward"), .isReplay: .bool(true),
            ])),
            .track(.init(id: .onboardingStepViewed, properties: [
                .step: .string("concept"), .direction: .string("back"), .isReplay: .bool(true),
            ])),
        ])
    }

    // MARK: - The shell's back arrow

    /// Back to the page before, noted as a step back so the page transition slides the right
    /// way; the next move forward notes forward again. The arrival itself is reported by the
    /// view, so the tap tracks nothing of its own.
    @Test("backTapped returns to the page before and marks the move as back; the next move forward marks forward; not tracked")
    func backTappedReturnsToThePreviousPage() async {
        let recorder = RecordingAnalyticsProvider()
        // A reader past the obstacles page and the other-apps page, whose kept obstacles put
        // the page answering them on the path, and whose kept yes the question after it.
        // Value-backed, so the answers reach no other test.
        let initial = OnboardingFeature.State(startingOn: .walkTime)
        initial.$profile = Shared(value: OnboardingProfile(obstacles: [.busy], triedOtherApps: .yes))
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.backTapped) {
            $0.step = .healthKit
            $0.moveDirection = .back
        }
        await store.send(.backTapped) {
            $0.step = .placement
        }
        await store.send(.backTapped) {
            $0.step = .source
        }
        await store.send(.backTapped) {
            $0.step = .different
        }
        await store.send(.backTapped) {
            $0.step = .otherAppsReason
        }
        await store.send(.backTapped) {
            $0.step = .otherApps
        }
        await store.send(.backTapped) {
            $0.step = .howItHelps
        }
        await store.send(.backTapped) {
            $0.step = .obstacles
        }
        await store.send(.backTapped) {
            $0.step = .activity
        }
        await store.send(.backTapped) {
            $0.step = .goal
        }
        await store.send(.backTapped) {
            $0.step = .meet
        }
        await store.send(.backTapped) {
            $0.step = .naming
        }
        await store.send(.backTapped) {
            $0.step = .companion
        }
        await store.send(.backTapped) {
            $0.step = .concept
        }
        await store.send(.nextTapped) {
            $0.step = .companion
            $0.moveDirection = .forward
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingNextTapped, properties: [
                .step: .string("concept"), .slidesSeen: .int(1), .isReplay: .bool(false),
            ])),
        ])
    }

    /// The first page has nothing behind it, the loader moves on by itself, and the plan page -
    /// the tour's plan page - has the loader behind it, which nobody goes back to. The rating
    /// page follows the plan with no way back to it either, and the commit page follows the
    /// rating page on the way to the price. None of them draws the arrow, and a stray tap there
    /// moves nothing.
    @Test("backTapped on a page without the arrow changes nothing",
          arguments: [OnboardingFeature.Step.concept, .building, .plan, .rating, .commit])
    func backTappedWithoutTheArrowDoesNothing(step: OnboardingFeature.Step) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: step)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.backTapped)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// Apple's sheet leads off the Health page by itself, and in the Settings replay the week's
    /// read after it lands on the plan page. A reader taken back in the middle of either would
    /// have the answer land behind them, so the arrow waits them out. The walk-time page's own
    /// read is its section's.
    @Test("backTapped on the Health page while the sheet or the week's read is under way changes nothing",
          arguments: [false, true])
    func backTappedWhileBusyDoesNothing(readingTheWeek: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .healthKit)
        if readingTheWeek {
            initial.healthKitConnected = true
            initial.isLoadingPace = true
        } else {
            initial.isRequestingPermission = true
        }
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.backTapped)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// Going back never undoes a system answer. A reader who allowed Health, went back and
    /// came forward again finds the page confirming the connection - its Continue leads on
    /// with no second sheet - rather than a request.
    @Test("a Health page gone back to and returned to keeps what Health answered")
    func goingBackKeepsTheHealthAnswer() async {
        // A reader who kept a place on the page before Health, whose ticks it shows again.
        // Value-backed, so the answer reaches no other test.
        var initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.$profile = Shared(value: OnboardingProfile(placements: [.homeScreen]))
        initial.placements = OnboardingSelection([.homeScreen])
        initial.healthKitConnected = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.backTapped) {
            $0.step = .placement
            $0.moveDirection = .back
        }
        await store.send(.continueTapped) {
            $0.step = .healthKit
            $0.moveDirection = .forward
        }
        #expect(store.state.healthKitConnected)

        await store.finish()
    }

    // MARK: - The Settings replay

    /// The replay reaches the Health sheet for someone who never saw it, and re-reads the
    /// plan. It asks nothing of somebody already using the app, so none of the pages between
    /// the first and Health - the placement page among them - is on its path, going forward
    /// or back.
    @Test("the Settings replay goes from the first page straight to the Health page, and back")
    func replaySkipsToTheHealthPage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(showsCloseButton: true)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped) {
            $0.step = .healthKit
        }
        await store.send(.backTapped) {
            $0.step = .concept
            $0.moveDirection = .back
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingNextTapped, properties: [
                .step: .string("concept"), .slidesSeen: .int(1), .isReplay: .bool(true),
            ])),
        ])
    }

    /// The tour runs twice from one install: on first launch, and again from Settings then
    /// Replay. Both emit the identical stream, so before this flag `onboarding_completed`
    /// could exceed installs, a replaying user was counted twice at every funnel stage, and
    /// the completion's permission booleans read as onboarding's own outcome when a replay
    /// only reports whatever the app holds by then.
    ///
    /// Conditional in both directions, because a flag that is always true is the same bug
    /// wearing a property. `.nextTapped` stands in for the whole family: every onboarding
    /// event is built by one helper, so if the stamp is wrong it is wrong everywhere - and
    /// `SettingsFeatureTests` covers the real replay path end to end on the completion.
    @Test("every onboarding event says whether it came from the Settings replay",
          arguments: [false, true])
    func eventsCarryTheReplayFlag(isReplay: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(showsCloseButton: isReplay)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // The replay's path has neither the companion page nor any question, so its first
        // page leads to Health.
        await store.send(.nextTapped) { $0.step = isReplay ? .healthKit : .companion }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .onboardingNextTapped,
                properties: [.step: .string("concept"), .slidesSeen: .int(1), .isReplay: .bool(isReplay)]
            )),
        ])
    }

    /// The first arrival rides `.onLoad`, and it reads the live step rather than assuming
    /// `concept` - a tour replayed from Settings can open further in. It also has to land
    /// *after* the screen event, or the replay's first stage is attributed to `settings`.
    @Test("onLoad reports the step it actually opened on, after the screen")
    func onLoadReportsTheOpeningStep() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(true), cumulativeStepsValue: 0)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.didLoad = true
            $0.lastReportedStep = .healthKit
        }
        await store.receive(\.permissionStatusResolved)
        // Recreating the view must not reload permissions or repeat the opening impression.
        await store.send(.onLoad)

        await store.finish()
        let recorded = await recorder.commands
        // Exact and ordered: the pairing is the contract on both counts.
        #expect(recorded == [
            .screen(.onboarding),
            .track(.init(
                id: .onboardingStepViewed,
                properties: [.step: .string("health_kit"), .isReplay: .bool(false)]
            )),
        ])
    }

    @Test("onLoad records the opening impression and probes permissions; ungranted leaves permission state untouched")
    func onLoadTracksScreen() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            // Not granted: no steps readable (cumulativeSteps 0 → hasReadableSteps false)
            // → permissionStatusResolved(connected: false, blocked: false).
            $0.healthKitService = StubHealthKitService(result: .success(true), cumulativeStepsValue: 0)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.didLoad = true
            $0.lastReportedStep = .concept
        }
        await store.receive(\.permissionStatusResolved) // not granted → no state change

        await store.finish()
        let recorded = await recorder.commands
        // `.onLoad` reports the screen *and* the step it opened on - the funnel's first
        // stage, which nothing else emits.
        #expect(recorded == [
            .screen(.onboarding),
            .track(.init(id: .onboardingStepViewed, properties: [.step: .string("concept"), .isReplay: .bool(false)])),
        ])
    }

    // MARK: - Already-granted (replayed tour)

    @Test("onLoad with Health readable seeds the connected flag; still tracks only screen(.onboarding)")
    func onLoadSeedsAlreadyGrantedStatus() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(true), cumulativeStepsValue: 5_000)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.didLoad = true
            $0.lastReportedStep = .concept
        }
        await store.receive(\.permissionStatusResolved) {
            $0.healthKitConnected = true
        }

        await store.finish()
        let recorded = await recorder.commands
        // `.onLoad` reports the screen *and* the step it opened on - the funnel's first
        // stage, which nothing else emits.
        #expect(recorded == [
            .screen(.onboarding),
            .track(.init(id: .onboardingStepViewed, properties: [.step: .string("concept"), .isReplay: .bool(false)])),
        ])
    }

    @Test("permissionStatusResolved keeps an in-session HealthKit grant (only upgrades false→true)")
    func permissionStatusResolvedKeepsHealthGrant() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.healthKitConnected = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // A late probe reporting Health not-readable must not clear a grant the user just
        // completed in-session (`true || false`).
        await store.send(.permissionStatusResolved(healthKitConnected: false, healthBlocked: false))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("onLoad with Health decided-but-not-readable seeds healthKitAccessBlocked (drives the Open Health CTA)")
    func onLoadSeedsBlockedHealth() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            // Decided (.unnecessary) + no readable steps → the Connect sheet won't show, so the
            // screen must offer "Open Health" instead of a no-op Connect.
            $0.healthKitService = StubHealthKitService(result: .success(true), cumulativeStepsValue: 0, requestStatus: .unnecessary)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.onLoad) {
            $0.didLoad = true
            $0.lastReportedStep = .concept
        }
        await store.receive(\.permissionStatusResolved) {
            $0.healthKitAccessBlocked = true
        }

        await store.finish()
        let recorded = await recorder.commands
        // `.onLoad` reports the screen *and* the step it opened on - the funnel's first
        // stage, which nothing else emits.
        #expect(recorded == [
            .screen(.onboarding),
            .track(.init(id: .onboardingStepViewed, properties: [.step: .string("concept"), .isReplay: .bool(false)])),
        ])
    }

    /// A return from the Health app with Steps on, to the blocked Health page. That page
    /// had offered the Health app, so this is a change of mind and is counted as one -
    /// but the Health page reads no week: that is the plan page's, further on.
    @Test("refreshPermissionStatus on the blocked Health page: steps readable now clears the block and counts a recovery")
    func refreshClearsBlockedWhenHealthReadable() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.healthKitAccessBlocked = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            // Now readable → connected; the blocked state clears and the user can advance.
            // leaves the status where it was — only the Health fields move.
            $0.healthKitService = StubHealthKitService(result: .success(true), cumulativeStepsValue: 5_000, requestStatus: .unnecessary)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshPermissionStatus)
        await store.receive(\.permissionStatusResolved) {
            $0.healthKitConnected = true
            $0.healthKitAccessBlocked = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitRecovered, properties: [
                .step: .string("health_kit"), .isReplay: .bool(false),
            ])),
        ])
    }

    /// The plan page's reason for asking: the reader went to the Health app, turned Steps
    /// on and came back. The page reads their week then and there, trading its ask - and the
    /// plan from their answers - for the plan their week sets, and stays put, since the reader
    /// is already on it.
    @Test("refreshPermissionStatus on the plan page: steps readable now reads the week into the page; counts a recovery")
    func recoveryOnThePlanPageReadsTheWeek() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .plan)
        initial.healthKitAccessBlocked = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(
                cumulativeStepsValue: 5_000,
                requestStatus: .unnecessary,
                dailyStepsValue: Self.ordinaryWeek
            )
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(store.state.planContent == .noSteps)

        await store.send(.refreshPermissionStatus)
        await store.receive(\.permissionStatusResolved) {
            $0.healthKitConnected = true
            $0.healthKitAccessBlocked = false
            $0.isLoadingPace = true
        }
        // Mid-read, the page keeps its ask rather than trading it for Continue for the moment
        // before the week's plan replaces it.
        #expect(store.state.planContent == .noSteps)
        let pace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
            $0.stepPace = pace
        }
        #expect(store.state.step == .plan)
        #expect(store.state.planContent == .week(pace))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitRecovered, properties: [
                .step: .string("plan"), .isReplay: .bool(false),
            ])),
        ])
    }

    /// A return that finds Steps still off changes nothing and counts nothing: the reader
    /// came back without turning anything on.
    @Test("refreshPermissionStatus on the plan page with steps still unreadable: no read, no recovery")
    func refreshWithoutStepsLeavesThePageAsItWas() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .plan)
        initial.healthKitAccessBlocked = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(requestStatus: .unnecessary)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshPermissionStatus)
        await store.receive(\.permissionStatusResolved)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("openHealthSettingsTapped puts up the Health access guide, opens nothing yet and tracks the event with the step",
          arguments: [OnboardingFeature.Step.healthKit, .plan])
    func openHealthSettingsPutsUpTheGuide(step: OnboardingFeature.Step) async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: step)) {
            OnboardingFeature()
        } withDependencies: {
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.openHealthSettingsTapped) {
            $0.showsHealthAccessGuide = true
        }

        await store.finish()
        #expect(captured.value == [])
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .onboardingHealthKitSettingsOpened, properties: [
            .step: .string(step.analyticsName), .isReplay: .bool(false),
        ]))])
    }

    @Test("the guide's Go to Settings takes it down, opens Pixfin's page in Settings and tracks the step; does not complete the tour",
          arguments: [OnboardingFeature.Step.healthKit, .plan])
    func healthAccessGuideGoToSettingsOpensSettings(step: OnboardingFeature.Step) async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        var initial = OnboardingFeature.State(startingOn: step)
        initial.showsHealthAccessGuide = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.healthAccessGuideGoToSettingsTapped) {
            $0.showsHealthAccessGuide = false
        }

        await store.finish()
        #expect(captured.value == [HealthAccessGuideSheet.settingsURL].compactMap { $0 })
        #expect(!captured.value.isEmpty)
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .onboardingHealthGuideSettingsTapped, properties: [
            .step: .string(step.analyticsName), .isReplay: .bool(false),
        ]))])
    }

    /// The first probe on load is not a recovery, even when it finds steps readable: the
    /// tour has offered the Health app to nobody yet, so a replay that finds access
    /// already on reports no change of mind.
    @Test("refreshPermissionStatus re-probes (granted in the Health app, then returned); the first probe of a tour that offered nothing is not a recovery")
    func refreshUpdatesHealthStatus() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            // Readable now - the user turned Steps on in the Health app and came back.
            $0.healthKitService = StubHealthKitService(result: .success(true), cumulativeStepsValue: 5_000)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshPermissionStatus)
        await store.receive(\.permissionStatusResolved) {
            $0.healthKitConnected = true
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == []) // refresh, unlike onLoad, does not emit screen(.onboarding)
    }

    /// A reinstall that kept its grant: there is no sheet to show, so Continue leads straight
    /// on to the walk-time page, with nothing read - the week is read on the way to the pace
    /// page, from the page before it.
    @Test("continueTapped on healthKit (already connected) leads on to the walk-time page with no read; tracks the already-granted advance")
    func continueFromHealthKitLeadsToTheWalkTimePage() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.healthKitConnected = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            // No sheet and no read: any call fails the test.
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.step = .walkTime
        }

        await store.finish()
        let recorded = await recorder.commands
        // Not silent: this is the third way to leave the Health step, and the one a
        // returning user takes. Without it they pass the screen leaving no trace.
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitContinued, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// The Settings replay asks no questions, so Health leads to the weather page - the replay is
    /// the only way back to its prompt inside the app - and that page to the plan: Continue on a
    /// Health page already connected reads whether location is allowed and opens the weather page;
    /// its Continue, location already allowed, reads the reader's week and opens the plan page
    /// when the read lands.
    @Test("in the Settings replay, continueTapped on healthKit (already connected) opens the weather page, whose Continue opens the plan page with the reader's week")
    func replayContinueFromHealthKitOpensThePlanPage() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(showsCloseButton: true)
        initial.step = .healthKit
        initial.healthKitConnected = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(dailyStepsValue: Self.ordinaryWeek)
            $0.locationService = StubLocationService()
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.isLoadingLocation = true
        }
        await store.receive(\.weatherLoaded) {
            $0.isLoadingLocation = false
            $0.locationAuthorization = .allowed
            $0.step = .weather
        }
        await store.send(.continueTapped) {
            $0.locationGranted = true
            $0.isLoadingPace = true
        }
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
            $0.stepPace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
            $0.step = .plan
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingHealthKitContinued, properties: [.isReplay: .bool(true)])),
            .track(.init(id: .onboardingLocationContinued, properties: [.isReplay: .bool(true)])),
        ])
    }

    /// In the Settings replay the button shows a spinner and is disabled while the week is read,
    /// but the reducer holds the line too, so a second tap cannot start a second read.
    @Test("continueTapped on healthKit while the week is being read changes nothing; the tap still reports itself")
    func continueWhileReadingDoesNothing() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(showsCloseButton: true)
        initial.step = .healthKit
        initial.healthKitConnected = true
        initial.isLoadingPace = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingHealthKitContinued, properties: [.isReplay: .bool(true)])),
        ])
    }

    /// Continue on the plan page is the Settings replay's last control. It reports nothing of its
    /// own there; the completion says everything, including whether steps were readable by the
    /// end. For a new reader it leads on to the rating page instead
    /// (`planControlsOpenTheRatingPage`).
    @Test("continueTapped on the plan page in the Settings replay completes it, asking for no rating; tracks only the completion")
    func continueOnThePlanPageCompletesTheReplay() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(showsCloseButton: true)
        initial.step = .plan
        initial.healthKitConnected = true
        initial.stepPace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.reviewPromptService = UnimplementedReviewPromptService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.receive(\.delegate.completed, OnboardingFeature.OnboardingResult(healthKitGranted: true))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(true), .isReplay: .bool(true),
            ])),
        ])
    }

    /// A read only moves the tour from the page it started on: the page before the plan page on
    /// the reader's path, which is the Health page in the Settings replay - a new reader's read
    /// runs on the loader, which moves the tour itself. The back arrow is held while one is under
    /// way, so the reader should never be elsewhere when it lands - but if they are, it keeps its
    /// numbers for the plan page and leaves them where they are. For a new reader the Health page
    /// is one such place, whose answer leads to the walk-time page, and so is the walk-time page,
    /// whose Continue used to read the week before the loader did.
    @Test("paceLoaded with the reader off the page the read started from keeps them where they are; not tracked",
          arguments: [OnboardingFeature.Step.placement, .healthKit, .walkTime])
    func paceLoadedOffTheReadingPageDoesNotMoveTheReader(step: OnboardingFeature.Step) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: step)
        initial.isRequestingPermission = true
        initial.isLoadingPace = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let pace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        await store.send(.paceLoaded(stepsReadable: true, pace: pace)) {
            $0.isRequestingPermission = false
            $0.isLoadingPace = false
            $0.healthKitConnected = true
            $0.stepPace = pace
        }
        #expect(store.state.step == step)

        await store.finish()
        // The week never leaves the device, on its way in or anywhere else.
        #expect(await recorder.commands == [])
    }

    /// Which plan the page draws follows from what is known - and it never claims access is off,
    /// since a reader who allowed access on a device with no steps looks the same.
    @Test("planContent: the week's plan when a week came back, the answers' when connected without one, the ask otherwise")
    func planContentFollowsWhatIsKnown() {
        var state = OnboardingFeature.State(startingOn: .plan)
        #expect(state.planContent == .noSteps)

        state.healthKitConnected = true
        #expect(state.planContent == .noWeek)

        // Reading the week after a return: keep the ask until the week's plan lands.
        state.isLoadingPace = true
        #expect(state.planContent == .noSteps)

        state.isLoadingPace = false
        let pace = StepPace(dailyAverage: 1_500, daysToGrowUp: nil)
        state.stepPace = pace
        #expect(state.planContent == .week(pace))
    }

    // MARK: - The plan page

    /// A plan for every reader. Without a week to read, the plan is the goal the tank sets from
    /// how active the reader said their days are - the tank's own `DailyWalkGoal.starterSteps` -
    /// so the plan before the price and the goal under the bar the next day cannot disagree. A
    /// reader never asked starts at a typical day's 5,000. With no steps at all the plan is the
    /// same, shown as what the reader would get.
    @Test("without a week, the plan is the starting goal for the activity answer, and 5,000 without one",
          arguments: [
            (OnboardingProfile.Activity?.some(.sitting), 3_500),
            (OnboardingProfile.Activity?.some(.someWalking), 5_000),
            (OnboardingProfile.Activity?.some(.onFeet), 7_500),
            (OnboardingProfile.Activity?.some(.very), 10_000),
            (OnboardingProfile.Activity?.none, 5_000),
          ])
    func planWithoutAWeekStartsFromTheAnswer(activity: OnboardingProfile.Activity?, goal: Int) {
        var state = OnboardingFeature.State(startingOn: .plan)
        state.$profile = Shared(value: OnboardingProfile(activity: activity))
        state.healthKitConnected = true
        #expect(state.planContent == .noWeek)
        #expect(state.plan.dailyGoal == goal)
        #expect(state.plan.usualSteps == nil)
        let basis: OnboardingFeature.Plan.Basis = activity == nil ? .typical : .answers
        #expect(state.plan.basis == basis)

        state.healthKitConnected = false
        #expect(state.planContent == .noSteps)
        #expect(state.plan.dailyGoal == goal)
    }

    /// A week wins over the answer, as it does on the tank: the plan is the week's average plus
    /// about five minutes of walking, whatever the reader said about their days.
    @Test("with a week, the plan is the week's, whatever the activity answer says")
    func planWithAWeekIsTheWeeks() {
        var state = OnboardingFeature.State(startingOn: .plan)
        state.$profile = Shared(value: OnboardingProfile(activity: .very))
        state.healthKitConnected = true
        state.stepPace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        #expect(state.plan.dailyGoal == 4_800)
        #expect(state.plan.usualSteps == 4_300)
        #expect(state.plan.basis == .week)
    }

    /// The companion's card: how soon the creature grows up walking the plan - `StepPace`'s rule,
    /// on the budget of the tank the reader starts next - and, on a first run, how soon the first
    /// three would. Past two weeks there is no number to say, and no three creatures either.
    @Test("the companion grows up in the plan's days and the first three in weeks, and neither is said past two weeks")
    func planProjectsTheCompanion() {
        var state = OnboardingFeature.State(startingOn: .plan)
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: "jellyfish",
            companionName: "Pip",
            activity: .someWalking
        ))
        state.$lifetimeTanksStarted = Shared(value: 0)
        state.healthKitConnected = true
        state.stepPace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        #expect(state.plan.name == "Pip")
        #expect(state.plan.companion?.id == "jellyfish")
        // 40,000 at 4,800 is about eight days; 150,000 at 4,800 rising 500 a week, about four
        // weeks.
        #expect(state.plan.daysToGrowUp == 8)
        #expect(state.plan.firstThreeWeeks == 4)

        // From the answers: a sitting reader's 3,500 is about eleven days, and five weeks.
        state.stepPace = nil
        reseat(&state.$profile) { $0.activity = .sitting }
        #expect(state.plan.daysToGrowUp == 11)
        #expect(state.plan.firstThreeWeeks == 5)

        // 1,500 a day plans 2,000: twenty days, past two weeks, so neither number.
        state.stepPace = StepPace(dailyAverage: 1_500, daysToGrowUp: nil)
        #expect(state.plan.daysToGrowUp == nil)
        #expect(state.plan.firstThreeWeeks == nil)
    }

    /// Where it goes: a plan short of 8,000 a day names the day it gets there, and one already at
    /// it or past it names none - the page draws it against the target on a scale instead, and
    /// says it is already there.
    @Test("the plan's target day for a plan short of 8,000 a day, and none for one already there")
    func planNamesTheTargetDay() {
        var state = OnboardingFeature.State(startingOn: .plan)
        state.$profile = Shared(value: OnboardingProfile(activity: .someWalking))
        state.healthKitConnected = true
        state.stepPace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        #expect(state.plan.daysToTarget == 45)
        #expect(!state.plan.hasReachedTarget)

        // 9,800 a day plans 10,300: past the target already.
        state.stepPace = StepPace(dailyAverage: 9_800, daysToGrowUp: 4)
        #expect(state.plan.dailyGoal == 10_300)
        #expect(state.plan.daysToTarget == nil)
        #expect(state.plan.hasReachedTarget)

        // 7,500 a day plans exactly 8,000: on the target, with nowhere to rise either.
        state.stepPace = StepPace(dailyAverage: 7_500, daysToGrowUp: 5)
        #expect(state.plan.dailyGoal == 8_000)
        #expect(state.plan.hasReachedTarget)

        // A very active reader with no week starts at 10,000: past it from the start.
        state.stepPace = nil
        reseat(&state.$profile) { $0.activity = .very }
        #expect(state.plan.dailyGoal == 10_000)
        #expect(state.plan.daysToTarget == nil)
        #expect(state.plan.hasReachedTarget)
    }

    /// The page's "8,000 steps a day by …" is the sentence the Progress tab's Your plan card says,
    /// from `SharedUI`: the plan's days to the target, counted from the day the page is drawn and
    /// written as the shared sentence writes it. The opening plan's 45 days from the baseline day,
    /// Thursday 24 September 2026, are Sunday, 8 November. (How the day is written, tied to its
    /// month, is `WalkPlanWordsTests`'.)
    @Test("the page's target day is the shared sentence's, counted from the day it is drawn")
    func planTargetDayIsTheSharedSentences() throws {
        var state = OnboardingFeature.State(startingOn: .plan)
        state.$profile = Shared(value: OnboardingProfile(activity: .someWalking))
        state.healthKitConnected = true
        state.stepPace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let baseline = Date(timeIntervalSince1970: 1_790_251_200)
        let arrival = try #require(
            WalkPlanWords.arrival(daysToTarget: state.plan.daysToTarget, from: baseline, calendar: calendar)
        )
        #expect(arrival == Date(timeIntervalSince1970: 1_794_139_200))
        #expect(WalkPlanWords.arrivalDay(arrival, locale: Locale(identifier: "en_US"), calendar: calendar)
                == "Sunday, November\u{00A0}8")

        // Already past the target: no day, so the sentence says the plan is already there.
        state.stepPace = StepPace(dailyAverage: 9_800, daysToGrowUp: 4)
        #expect(WalkPlanWords.arrival(daysToTarget: state.plan.daysToTarget, from: baseline, calendar: calendar) == nil)
    }

    /// The answers the page hands back: the goals in the goal page's order, however they were
    /// ticked, and the reminder only when the reminders page set one in this run of the tour - a
    /// time kept is not a reminder set, since notifications may have been declined.
    @Test("the plan hands back the goals in the page's order, and the reminder only when one was set")
    func planHandsBackTheAnswers() {
        var state = OnboardingFeature.State(startingOn: .plan)
        state.$profile = Shared(value: OnboardingProfile(
            goals: [.outside, .energy, .mood],
            walkTime: OnboardingProfile.WalkTime(option: .lunch, hour: 12, minute: 30)
        ))
        #expect(state.plan.goals == [.energy, .mood, .outside])
        #expect(state.plan.reminderTime == nil)

        state.remindersGranted = false
        #expect(state.plan.reminderTime == nil)

        state.remindersGranted = true
        #expect(state.plan.reminderTime == OnboardingWalkTimeClock.date(hour: 12, minute: 30))

        // "It changes day to day" keeps no time, so there is nothing to remind at.
        reseat(&state.$profile) { $0.walkTime = .suggested(.varies) }
        #expect(state.plan.reminderTime == nil)
    }

    /// In the Settings replay the page names the running tank's creature and says how soon it
    /// grows up from what its tank has left to walk, not from a whole next tank - and says nothing
    /// of a first three, which the reader has raised already. With no tank running it takes the
    /// no-name copy, projected onto the tank the reader starts next.
    @Test("in the replay the plan names the running tank's creature and counts what its tank has left; with none, a whole next tank")
    func replayPlanNamesTheRunningTank() {
        var state = OnboardingFeature.State(showsCloseButton: true)
        state.step = .plan
        state.$profile = Shared(value: OnboardingProfile(activity: .someWalking))
        state.$lifetimeTanksStarted = Shared(value: 2)
        // A second tank asks 50,000 steps: 30,000 walked leaves 20,000, four days at 5,000.
        state.$currentTank = Shared<Tank?>(value: Self.tank(named: " Goldie "))
        state.$currentLifetimeSteps = Shared(value: 30_000)
        state.healthKitConnected = true
        #expect(state.plan.name == "Goldie")
        #expect(state.plan.companion?.id == Self.betta.id)
        #expect(state.plan.daysToGrowUp == 4)
        #expect(state.plan.firstThreeWeeks == nil)

        // A finished tank's creature has grown up: no name and no creature, and the tank the
        // reader starts next - their third, 60,000 steps - is twelve days at 5,000.
        state.$currentTank = Shared<Tank?>(value: Self.tank(named: "Goldie", completed: true))
        #expect(state.plan.name == nil)
        #expect(state.plan.companion == nil)
        #expect(state.plan.daysToGrowUp == 12)
    }

    /// "How we set it" opens and closes on the page and reports nothing: the page's events are
    /// the pace page's, unchanged.
    @Test("How we set it opens and closes; not tracked")
    func howWeSetItOpensAndCloses() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .plan)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.binding(.set(\.showsHowWeSetIt, true))) { $0.showsHowWeSetIt = true }
        await store.send(.binding(.set(\.showsHowWeSetIt, false))) { $0.showsHowWeSetIt = false }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    @Test("continueTapped on a pitch screen is a no-op (the button only appears on granted permission screens); not tracked")
    func continueOnPitchScreenIsNoop() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .concept)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - End-to-end happy path

    @Test("full happy-path: 21 screens with a companion chosen, named and met, a goal ticked, an activity chosen, obstacles ticked and answered, other apps tried and a reason for stopping given and answered, a source given, a place ticked, Health granted, a time to walk chosen and moved, location allowed in its prompt, notifications allowed with the reminder set, the plan built, the week's plan on the plan page, Apple's rating dialog asked for on the rating page, and the tank filled on the commit page, whose Let's go ends in delegate(.completed); tracks the full event sequence")
    func fullHappyPathCompletes() async {
        let recorder = RecordingAnalyticsProvider()
        let notifications = StubNotificationsService()
        let reviewPrompt = RecordingReviewPromptService()
        let haptics = RecordingHapticsService()
        let clock = TestClock()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(
                result: .success(true),
                cumulativeStepsValue: 5_000,
                dailyStepsValue: Self.ordinaryWeek
            )
            $0.notificationsService = notifications
            // Never asked: the weather page's Continue presents the prompt, and it is allowed.
            $0.locationService = StubLocationService(status: .notDetermined, answer: .allowed)
            $0.reviewPromptService = reviewPrompt
            $0.hapticsService = haptics
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let expectedResult = OnboardingFeature.OnboardingResult(
            healthKitGranted: true,
            remindersGranted: true,
            locationGranted: true
        )

        await store.send(.nextTapped) { $0.step = .companion }
        await store.send(.companionChosen(Self.jellyfish)) { $0.companion = Self.jellyfish }
        await store.send(.continueTapped) {
            $0.$profile.withLock {
                $0.companionSpeciesID = "jellyfish"
                $0.companionJourneyID = CreatureCarouselRoster.journeyID(of: "jellyfish")
            }
            // The naming page opens on an empty field, with the jellyfish's suggestion in it.
            $0.step = .naming
        }
        await store.send(.binding(.set(\.companionName, "Pip"))) { $0.companionName = "Pip" }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.companionName = "Pip" }
            $0.step = .meet
        }
        #expect(store.state.keptCompanion == Self.jellyfish)
        #expect(store.state.keptCompanionName == "Pip")
        // Let's go asks whether a watch is paired, for the placement page's rows; the test
        // service has none.
        await store.send(.nextTapped) {
            $0.step = .goal
            $0.watchPairing = .asking
        }
        await store.receive(\.watchPairingResolved) { $0.watchPairing = .notPaired }
        // Every answer changed on a question page hops the companion's disc.
        await store.send(.goalTapped(.energy)) {
            $0.goals = OnboardingSelection([.energy])
            $0.companionNudge = 1
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.goals = [.energy] }
            $0.step = .activity
        }
        await store.send(.activityTapped(.someWalking)) {
            $0.activity = OnboardingSelection([.someWalking])
            $0.companionNudge = 2
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.activity = .someWalking }
            $0.step = .obstacles
        }
        await store.send(.obstacleTapped(.busy)) {
            $0.obstacles = OnboardingSelection([.busy])
            $0.companionNudge = 3
        }
        await store.send(.obstacleTapped(.forget)) {
            $0.obstacles = OnboardingSelection([.busy, .forget])
            $0.companionNudge = 4
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.obstacles = [.busy, .forget] }
            $0.step = .howItHelps
        }
        #expect(store.state.keptObstacles == [.forget, .busy])
        await store.send(.nextTapped) { $0.step = .otherApps }
        await store.send(.otherAppsTapped(.yes)) {
            $0.otherApps = OnboardingSelection([.yes])
            $0.companionNudge = 5
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.triedOtherApps = .yes }
            $0.step = .otherAppsReason
        }
        await store.send(.otherAppsReasonTapped(.streak)) {
            $0.otherAppsReason = OnboardingSelection([.streak])
            $0.companionNudge = 6
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.otherAppsReasons = [.streak] }
            $0.step = .different
        }
        #expect(store.state.keptOtherAppsReasons == [.streak])
        await store.send(.nextTapped) { $0.step = .source }
        await store.send(.sourceTapped(.tiktok)) {
            $0.source = OnboardingSelection([.tiktok])
            $0.companionNudge = 7
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.source = .tiktok }
            $0.step = .placement
        }
        #expect(store.state.placementOptions == [.homeScreen, .lockScreen, .appOnly])
        // The placement page draws no disc, so its answer hops nothing.
        await store.send(.placementTapped(.homeScreen)) { $0.placements = OnboardingSelection([.homeScreen]) }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.placements = [.homeScreen] }
            $0.step = .healthKit
        }
        // "Let Pip see your steps".
        #expect(store.state.readersCompanionName == "Pip")
        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.healthKitConnected = true
            $0.step = .walkTime
        }
        // "Pip will nudge you then."
        #expect(store.state.keptCompanionName == "Pip")
        await store.send(.walkTimeTapped(.lunch)) {
            $0.walkTime = .suggested(.lunch)
            $0.companionNudge = 8
        }
        await store.send(.walkTimeChanged(hour: 13, minute: 0)) {
            $0.walkTime = OnboardingProfile.WalkTime(option: .lunch, hour: 13, minute: 0)
            $0.companionNudge = 9
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.walkTime = OnboardingProfile.WalkTime(option: .lunch, hour: 13, minute: 0) }
            $0.isLoadingLocation = true
        }
        // Never asked, so the weather page arrives offering the system prompt.
        await store.receive(\.weatherLoaded) {
            $0.isLoadingLocation = false
            $0.locationAuthorization = .notDetermined
            $0.step = .weather
        }
        // "Pip will know when it's dry", over the sky with the reader's 1:00 PM in it.
        #expect(store.state.readersCompanionName == "Pip")
        await store.send(.continueTapped) {
            $0.isRequestingLocation = true
        }
        await store.receive(\.locationAuthResponse.success) {
            $0.isRequestingLocation = false
            $0.locationGranted = true
            $0.isLoadingNotifications = true
        }
        // Never asked, so the reminders page arrives offering Apple's prompt. Steps are readable,
        // so it arrives with today's too, for its picture of a reminder.
        await store.receive(\.remindersLoaded) {
            $0.isLoadingNotifications = false
            $0.notificationAuthorization = .notDetermined
            $0.todaySteps = 5_000
            $0.step = .reminders
        }
        // "Pip will remind you at 1:00 PM".
        #expect(store.state.keptCompanionName == "Pip")
        #expect(store.state.keptWalkTimeOfDay?.hour == 13)
        #expect(store.state.keptWalkTimeOfDay?.minute == 0)
        await store.send(.continueTapped) {
            $0.isRequestingNotifications = true
        }
        await store.receive(\.remindersAuthResponse.success) {
            $0.isRequestingNotifications = false
            $0.remindersGranted = true
            $0.$reminderSchedule.withLock { $0 = [Self.tourReminder] }
            $0.planLoader = OnboardingFeature.PlanLoader(rows: [.health, .pace, .goal, .reminder, .tank])
            $0.isLoadingPace = true
            $0.step = .building
        }
        // "Building Pip's plan", with the reminder the page just set among its rows.
        #expect(store.state.keptCompanionName == "Pip")
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
            $0.stepPace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        }
        await Self.walkThePlanLoader(store, on: clock)
        // The plan's Continue leads on to the rating page, which asks for Apple's rating dialog a
        // second after it arrives, and whose Continue leads on to the commit page, where a hold
        // fills the tank and Let's go finishes the tour: it is the last page.
        await Self.leaveThePlanThroughTheLastPages(store, on: clock)
        await store.receive(\.delegate.completed, expectedResult)

        await store.finish()
        // The reminder reached the schedule the tank's reminders sheet keeps, and was queued.
        #expect(notifications.scheduled.value.last?.reminderIDs == [Self.tourReminder.id])
        // Asked for once, before any price.
        #expect(await reviewPrompt.requests == 1)
        // The payoff once, as the tank filled.
        #expect(await haptics.calls == [.dailyWalkMet])
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingNextTapped, properties: [
                .step: .string("concept"), .slidesSeen: .int(1), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingCompanionChosen, properties: [
                .chosenSpeciesId: .string("jellyfish"), .position: .int(1), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingCompanionNamed, properties: [.usedSuggestion: .bool(false), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("meet"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("goal"), .answerCount: .int(1), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("activity"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("obstacles"), .answer: .string("forget,busy"), .answerCount: .int(2),
                .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("how_it_helps"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("other_apps"), .answer: .string("yes"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("other_apps_reason"), .answer: .string("streak"), .answerCount: .int(1),
                .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("different"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("source"), .answer: .string("tiktok"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("placement"), .answer: .string("home_screen"), .answerCount: .int(1),
                .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingHealthKitPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingHealthKitResolved, properties: [.granted: .bool(true), .isReplay: .bool(false)])),
            // The option alone: the time the picker moved it to stays on the device.
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("walk_time"), .answer: .string("lunch"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingLocationPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingLocationResolved, properties: [.granted: .bool(true), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingRemindersPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingRemindersResolved, properties: [.granted: .bool(true), .isReplay: .bool(false)])),
            // The plan's Continue, moving on to the rating page, and the rating page's, moving on to
            // the commit page; the commit page's Let's go, finishing the tour, reports nothing of
            // its own.
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("plan"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingReviewRequested, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("rating"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingCommitStarted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingCommitCompleted, properties: [.attempts: .int(1), .isReplay: .bool(false)])),
            .track(.init(
                id: .onboardingCompleted,
                properties: [
                    .isReplay: .bool(false),
                    .healthKitGranted: .bool(true),
                    .remindersGranted: .bool(true),
                    .locationGranted: .bool(true),
                    .acquisitionSource: .string("tiktok"),
                ]
            )),
        ])
    }

    // MARK: - The companion page

    /// Resolved through the carousel rather than built by hand, so a choice's `position` is
    /// the place the loop really gives the creature and its water is the tank drawn there.
    fileprivate static let jellyfish = CreatureCarouselRoster.species(id: "jellyfish")!
    fileprivate static let betta = CreatureCarouselRoster.species(id: "betta")!
    fileprivate static let poisonFrog = CreatureCarouselRoster.species(id: "poison-frog")!
    fileprivate static let riverDolphin = CreatureCarouselRoster.species(id: "river-dolphin")!

    /// Nothing is preselected: a seed would be an answer the app gave on the reader's
    /// behalf. So the page opens with no creature chosen, and its Continue - disabled on
    /// screen - moves nobody and writes nothing until one is.
    @Test("the companion page opens with nothing chosen, and Continue moves nobody until a tank is chosen")
    func companionContinueWaitsForAChoice() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .companion)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(store.state.companion == nil)

        await store.send(.continueTapped)

        await store.finish()
        #expect(store.state.profile.companionSpeciesID == nil)
        #expect(await recorder.commands == [])
    }

    /// Every choice reports, changes of mind included, with the creature's place in the
    /// loop; the chosen tank tapped again is not a choice, so it reports nothing and changes
    /// nothing.
    @Test("tapping a tank chooses its creature, and another changes the choice; each reports with its place in the loop")
    func choosingACompanion() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .companion)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Nothing tapped yet: Still Water.
        #expect(store.state.backdropJourneyID == nil)
        await store.send(.companionChosen(Self.jellyfish)) { $0.companion = Self.jellyfish }
        // The water follows the tap, before anything is kept.
        #expect(store.state.backdropJourneyID == CreatureCarouselRoster.journeyID(of: "jellyfish"))
        await store.send(.companionChosen(Self.jellyfish))
        await store.send(.companionChosen(Self.betta)) { $0.companion = Self.betta }
        #expect(store.state.backdropJourneyID == CreatureCarouselRoster.journeyID(of: "betta"))

        await store.finish()
        // Held on the page until Continue: the profile waits for it, though the water has not.
        #expect(store.state.profile.companionSpeciesID == nil)
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingCompanionChosen, properties: [
                .chosenSpeciesId: .string("jellyfish"), .position: .int(1), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingCompanionChosen, properties: [
                .chosenSpeciesId: .string("betta"), .position: .int(2), .isReplay: .bool(false),
            ])),
        ])
    }

    /// Continue keeps the choice: the creature and the water its carousel tank is drawn in,
    /// which the backdrop has drawn since the tap - so the next page swims on in that water,
    /// and so does the rest of the tour. Continue reports nothing of its own: the choice
    /// already did.
    @Test("Continue keeps the companion and the water its tap already brought in, and moves on to naming it")
    func continueKeepsTheCompanion() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .companion)
        initial.companion = Self.poisonFrog
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        // Tapped, not kept: the answers wait for Continue, while the water has followed the tap
        // already - the frog's flooded forest, bright in Light mode, so the chrome over the page
        // is dark there.
        #expect(store.state.profile.companionJourneyID == nil)
        #expect(store.state.backdropJourneyID == "flooded-forest")
        #expect(OnboardingBackdrop.isBrightInLightMode(journeyID: store.state.backdropJourneyID))

        await store.send(.continueTapped) {
            $0.$profile.withLock {
                $0.companionSpeciesID = "poison-frog"
                $0.companionJourneyID = CreatureCarouselRoster.journeyID(of: "poison-frog")
            }
            // The naming page opens on an empty field, for the reader to name the frog.
            $0.step = .naming
        }

        await store.finish()
        // Kept now, and the naming page draws the water the tap brought in: the move changes
        // nothing behind the page.
        #expect(store.state.profile.companionJourneyID == "flooded-forest")
        #expect(store.state.backdropJourneyID == "flooded-forest")
        #expect(await recorder.commands == [])
    }

    /// A reader who chose a creature and goes back to page one without Continue has not kept
    /// it, but it is still their choice, so page one swims in its water too; forward again, the
    /// companion page opens on it, in the same water.
    @Test("a choice made on the companion page is page one's water as well when the reader goes back, before Continue keeps it")
    func goingBackKeepsTheChosenWater() async {
        var initial = OnboardingFeature.State(startingOn: .companion)
        initial.companion = Self.betta
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        let bettasWater = CreatureCarouselRoster.journeyID(of: "betta")
        #expect(store.state.backdropJourneyID == bettasWater)

        await store.send(.backTapped) {
            $0.step = .concept
            $0.moveDirection = .back
        }
        // Not kept, and still the water.
        #expect(store.state.profile.companionJourneyID == nil)
        #expect(store.state.backdropJourneyID == bettasWater)

        await store.send(.nextTapped) {
            $0.step = .companion
            $0.moveDirection = .forward
        }
        #expect(store.state.companion == Self.betta)
        #expect(store.state.backdropJourneyID == bettasWater)

        await store.finish()
    }

    /// Where the creature chosen is the one kept, the water is the kept one, which is what the
    /// tank the purchase starts swims in, even when that creature's carousel tank is drawn in
    /// other water - one kept by an earlier release. Another creature tapped takes its own
    /// carousel water until Continue keeps it.
    @Test("the kept companion keeps its kept water, and another creature tapped brings in its own")
    func keptCompanionKeepsItsKeptWater() {
        var state = OnboardingFeature.State(startingOn: .concept)
        reseat(&state.$profile) {
            $0.companionSpeciesID = "betta"
            $0.companionJourneyID = "night-lilies"
        }
        state.companion = Self.betta
        #expect(CreatureCarouselRoster.journeyID(of: "betta") != "night-lilies")
        #expect(state.backdropJourneyID == "night-lilies")

        state.companion = Self.jellyfish
        #expect(state.backdropJourneyID == CreatureCarouselRoster.journeyID(of: "jellyfish"))
    }

    /// A reader who goes back finds the choice they made, ready to keep or change, rather
    /// than a page asking again from nothing.
    @Test("going back to the companion page finds the choice made there")
    func backToTheCompanionPageKeepsTheChoice() async {
        var initial = OnboardingFeature.State(startingOn: .companion)
        initial.companion = Self.betta
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock {
                $0.companionSpeciesID = "betta"
                $0.companionJourneyID = CreatureCarouselRoster.journeyID(of: "betta")
            }
            $0.step = .naming
        }
        await store.send(.backTapped) {
            $0.step = .companion
            $0.moveDirection = .back
        }
        #expect(store.state.companion == Self.betta)

        await store.finish()
    }

    /// Only the companion page draws the carousel, so a choice arriving anywhere else is
    /// stale - a tap landing as the page slid away - and changes nothing.
    @Test("a choice arriving off the companion page changes nothing; not tracked")
    func choiceOffTheCompanionPageIsIgnored() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .placement)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.companionChosen(Self.jellyfish))

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// A tour relaunched after its companion page opens on a profile that already holds the
    /// choice, and on that choice's water. The page opens on it too, since it is the reader's
    /// own answer - not a seed the app supplied - and a page disagreeing with the water
    /// behind it would read as the choice having been lost.
    @Test("a tour opened on a profile that holds a companion opens its companion page on that choice")
    func storedCompanionIsTheReadersChoice() {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock {
            $0.companionSpeciesID = "river-dolphin"
            $0.companionJourneyID = CreatureCarouselRoster.journeyID(of: "river-dolphin")
        }
        #expect(OnboardingFeature.State().companion == Self.riverDolphin)

        // An id the carousel no longer carries reads as no choice.
        $profile.withLock { $0.companionSpeciesID = "not-a-creature" }
        #expect(OnboardingFeature.State().companion == nil)
    }

    // MARK: - The naming page

    fileprivate static let goldfish = CreatureCarouselRoster.species(id: "goldfish")!
    fileprivate static let guppy = CreatureCarouselRoster.species(id: "guppy")!

    /// The naming page as the companion page's Continue leaves it: the creature chosen and
    /// kept, and the field holding `name`.
    fileprivate static func namingPage(_ companion: Species, name: String) -> OnboardingFeature.State {
        var state = OnboardingFeature.State(startingOn: .naming)
        state.companion = companion
        state.companionName = name
        return state
    }

    /// Continue keeps the name the field shows, trimmed - it is what a purchase starts the tank under
    /// and what every later page says - and reports that it was kept, with whether it is the
    /// suggestion the empty field showed. The name itself never rides the event: it is the reader's
    /// own text.
    @Test("Continue keeps the name, trimmed, and moves on; reports whether it is the suggestion, never the name")
    func namingContinueKeepsTheName() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.namingPage(Self.jellyfish, name: "  Pip  ")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.companionName = "Pip" }
            $0.step = .meet
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingCompanionNamed, properties: [.usedSuggestion: .bool(false), .isReplay: .bool(false)])),
        ])
    }

    /// The field opens empty, with the creature's suggested name greyed out in it. A reader who
    /// types the suggestion out has taken it, whatever its case, and that is what the event says:
    /// whether the suggestions are names people keep.
    @Test("typing the suggestion out keeps it and reports used_suggestion true")
    func namingContinueWithTheSuggestion() async throws {
        let recorder = RecordingAnalyticsProvider()
        let suggestion = try #require(Self.jellyfish.suggestedName)
        let typed = suggestion.lowercased()
        let store = TestStore(initialState: Self.namingPage(Self.jellyfish, name: typed)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.companionName = typed }
            $0.step = .meet
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingCompanionNamed, properties: [.usedSuggestion: .bool(true), .isReplay: .bool(false)])),
        ])
    }

    /// A blank name is no name: Continue is disabled on screen, and refused here as well, so
    /// nothing is kept, nobody moves and nothing is reported.
    @Test("Continue moves nobody and keeps nothing while the name is blank", arguments: ["", "   "])
    func namingContinueRefusedWhileBlank(name: String) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.namingPage(Self.jellyfish, name: name)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(store.state.committedCompanionName == nil)

        await store.send(.continueTapped)

        await store.finish()
        #expect(store.state.profile.companionName == nil)
        #expect(await recorder.commands == [])
    }

    /// The new-tank flow's rules for the field, in the reducer's half: a name past the cap,
    /// or with the newline the wrapping field's Return inserts, is let into state and made
    /// into a name one turn later - two transactions, so the field is never mutated under its
    /// own setter. A name within the rules is left alone.
    @Test("a name past the cap, or with a newline, is made into a name one turn after the field wrote it")
    func namingFieldIsMadeIntoANameATurnLater() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.namingPage(Self.jellyfish, name: "")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        let tooLong = String(repeating: "a", count: Tank.companionNameMaxLength + 8)

        await store.send(.binding(.set(\.companionName, tooLong))) { $0.companionName = tooLong }
        await store.receive(\.enforceNameLimit) {
            $0.companionName = String(repeating: "a", count: Tank.companionNameMaxLength)
        }
        await store.send(.binding(.set(\.companionName, "Pi\np"))) { $0.companionName = "Pi\np" }
        await store.receive(\.enforceNameLimit) {
            // Removed rather than replaced with a space: Return reads as a no-op.
            $0.companionName = "Pip"
        }
        // Within the rules, so nothing follows.
        await store.send(.binding(.set(\.companionName, "Pip!"))) { $0.companionName = "Pip!" }

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The field's shortening lands a turn after the write, so a paste followed straight away
    /// by Continue can arrive first. Continue makes the name itself, so what is kept is never
    /// past the cap. Seeded over-long rather than typed, which reproduces that window without
    /// an effect in flight.
    @Test("Continue makes the name itself, so a paste kept before the field's shortening lands is bounded")
    func namingContinueBoundsAPaste() async {
        let clamped = String(repeating: "a", count: Tank.companionNameMaxLength)
        let store = TestStore(initialState: Self.namingPage(Self.jellyfish, name: clamped + "overflow")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.companionName = clamped }
            $0.step = .meet
        }

        await store.finish()
    }

    /// Nothing is named for the reader: the field is empty when the companion page leads on to
    /// it, and stays empty when they go back and choose another creature. The placeholder
    /// follows the creature, since it is the creature's suggestion; the field holds only what the
    /// reader typed.
    @Test("choosing another creature leaves an empty field empty")
    func anotherCompanionLeavesTheFieldEmpty() async {
        var initial = OnboardingFeature.State(startingOn: .companion)
        initial.companion = Self.betta
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock {
                $0.companionSpeciesID = "betta"
                $0.companionJourneyID = CreatureCarouselRoster.journeyID(of: "betta")
            }
            $0.step = .naming
        }
        #expect(store.state.companionName == "")
        await store.send(.backTapped) {
            $0.step = .companion
            $0.moveDirection = .back
        }
        await store.send(.companionChosen(Self.goldfish)) { $0.companion = Self.goldfish }
        await store.send(.continueTapped) {
            $0.$profile.withLock {
                $0.companionSpeciesID = "goldfish"
                $0.companionJourneyID = CreatureCarouselRoster.journeyID(of: "goldfish")
            }
            $0.step = .naming
            $0.moveDirection = .forward
        }
        #expect(store.state.companionName == "")

        await store.finish()
    }

    /// A name the reader typed is theirs, and stays whichever creature it goes to.
    @Test("choosing another creature keeps a name the reader typed")
    func anotherCompanionKeepsATypedName() async {
        var initial = OnboardingFeature.State(startingOn: .companion)
        initial.companion = Self.betta
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock {
                $0.companionSpeciesID = "betta"
                $0.companionJourneyID = CreatureCarouselRoster.journeyID(of: "betta")
            }
            $0.step = .naming
        }
        await store.send(.binding(.set(\.companionName, "Pip"))) { $0.companionName = "Pip" }
        await store.send(.backTapped) {
            $0.step = .companion
            $0.moveDirection = .back
        }
        await store.send(.companionChosen(Self.goldfish)) { $0.companion = Self.goldfish }
        await store.send(.continueTapped) {
            $0.$profile.withLock {
                $0.companionSpeciesID = "goldfish"
                $0.companionJourneyID = CreatureCarouselRoster.journeyID(of: "goldfish")
            }
            $0.step = .naming
            $0.moveDirection = .forward
        }
        #expect(store.state.companionName == "Pip")

        await store.finish()
    }

    /// A tour relaunched after its naming page opens with the name the reader kept, as the
    /// companion page opens on the creature they chose; one relaunched before it opens on an
    /// empty field.
    @Test("a tour opened on a profile holding a name opens its naming page on that name")
    func storedNameIsTheReadersOwn() {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock {
            $0.companionSpeciesID = "betta"
            $0.companionJourneyID = CreatureCarouselRoster.journeyID(of: "betta")
            $0.companionName = "Ember"
        }
        #expect(OnboardingFeature.State().companionName == "Ember")

        $profile.withLock { $0.companionName = nil }
        #expect(OnboardingFeature.State().companionName == "")
    }

    /// Every name the answers hold was typed by the reader, so a tour reopens on it as it is,
    /// whatever creature it went to - another creature's species name included. While the field
    /// opened filled in with the species' name, a kept species name could be a seed the creature
    /// before had left behind, and the tour cleared it; with nothing seeded there is nothing left
    /// behind to clear.
    @Test("a tour opened on a profile holding a name opens on it as it is, whatever creature it holds")
    func storedNameOpensAsItIs() {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock {
            $0.companionSpeciesID = "jellyfish"
            $0.companionJourneyID = CreatureCarouselRoster.journeyID(of: "jellyfish")
            $0.companionName = Self.guppy.displayName
        }
        #expect(OnboardingFeature.State().companionName == Self.guppy.displayName)

        $profile.withLock { $0.companionName = "Pip" }
        #expect(OnboardingFeature.State().companionName == "Pip")
    }

    /// The companion page's Continue keeps the creature and only the naming page's keeps the
    /// name, so a reader who named the guppy, went back, chose the jellyfish and closed the tour
    /// before naming it reopens on the jellyfish and the name they typed - as they would have met
    /// it had they stayed.
    @Test("a tour closed after choosing another creature and reopened opens on the name the reader typed")
    func reopenedTourKeepsTheTypedName() async {
        var initial = OnboardingFeature.State(startingOn: .companion)
        initial.companion = Self.guppy
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock {
                $0.companionSpeciesID = "guppy"
                $0.companionJourneyID = CreatureCarouselRoster.journeyID(of: "guppy")
            }
            $0.step = .naming
        }
        await store.send(.binding(.set(\.companionName, "Pip"))) { $0.companionName = "Pip" }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.companionName = "Pip" }
            $0.step = .meet
        }
        await store.send(.backTapped) {
            $0.step = .naming
            $0.moveDirection = .back
        }
        await store.send(.backTapped) { $0.step = .companion }
        await store.send(.companionChosen(Self.jellyfish)) { $0.companion = Self.jellyfish }
        await store.send(.continueTapped) {
            $0.$profile.withLock {
                $0.companionSpeciesID = "jellyfish"
                $0.companionJourneyID = CreatureCarouselRoster.journeyID(of: "jellyfish")
            }
            $0.step = .naming
            $0.moveDirection = .forward
        }
        await store.finish()
        // Closed here, before the naming page kept a name for the jellyfish.
        #expect(store.state.profile.companionName == "Pip")

        let reopened = OnboardingFeature.State()
        #expect(reopened.companion == Self.jellyfish)
        #expect(reopened.companionName == "Pip")
    }

    /// The companion answers a tap and a double tap as the tank's creature does, and the touches
    /// count as the meet page's do, with this page's step and the stage it is drawn at: grown up,
    /// as the carousel drew it.
    @Test("a touch on the naming page's companion changes no state; tracks tapped or double_tapped with the page and the last stage")
    func namingCreatureTouchesAreCounted() async throws {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.namingPage(Self.jellyfish, name: "Pip")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        let creature = try #require(OnboardingShowcase.namingCreature(for: Self.jellyfish))
        let grownUp = try #require(Self.jellyfish.growthStages.last)
        #expect(creature.species == Self.jellyfish)
        #expect(creature.stage == grownUp)

        // No state closure: the reaction plays in the scene, and the reducer only counts.
        await store.send(.pitchCreatureTouched(species: creature.species, stage: creature.stage, gesture: .tap))
        await store.send(.pitchCreatureTouched(species: creature.species, stage: creature.stage, gesture: .doubleTap))

        await store.finish()
        let properties: [AnalyticsParameterId: AnalyticsValue] = [
            .step: .string("naming"),
            .speciesId: .string(Self.jellyfish.id),
            .creatureStage: .string(grownUp.id),
            .creatureStageIndex: .int(Self.jellyfish.growthStages.count - 1),
            .isReplay: .bool(false),
        ]
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingCreatureTapped, properties: properties)),
            .track(.init(id: .onboardingCreatureDoubleTapped, properties: properties)),
        ])
    }

    /// The naming page's only forward control is its Continue, and it has no way past, so a
    /// stray Next or Not now is not a step and moves nobody.
    @Test("a stray Next or Not now on the naming page moves nothing and reports nothing")
    func namingIgnoresOtherControls() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.namingPage(Self.jellyfish, name: "Pip")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped)
        await store.send(.skipTapped)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: - The meet page

    /// The meet page as the naming page's Continue leaves it: the creature and its water kept
    /// in the answers, and the name, when one was kept. Value-backed, so the answers written
    /// here reach no other test.
    fileprivate static func meetPage(_ companion: Species, name: String?) -> OnboardingFeature.State {
        var state = OnboardingFeature.State(startingOn: .meet)
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: companion.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: companion.id),
            companionName: name
        ))
        state.companion = companion
        state.companionName = name ?? ""
        return state
    }

    /// The page takes no answer, so Let's go is the page's forward tap, reported as the pitch
    /// pages report theirs. It leads into the questions, which open on the goal page, and asks
    /// whether a watch is paired on the way, for the placement page's rows - nine pages ahead,
    /// so the answer is in long before that page is.
    @Test("Let's go on the meet page moves on to the goal page and asks whether a watch is paired; tracks onboarding_next_tapped with the page")
    func meetLetsGoMovesOn() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.meetPage(Self.jellyfish, name: "Pip")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped) {
            $0.step = .goal
            $0.watchPairing = .asking
        }
        // The test service has no watch.
        await store.receive(\.watchPairingResolved) { $0.watchPairing = .notPaired }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("meet"), .isReplay: .bool(false)])),
        ])
    }

    /// The page says the name the naming page kept and draws the companion the companion page
    /// kept, both read back from the answers: the field keeps whatever the reader typed, spaces
    /// and all, and `companion` whatever the companion page last had tapped, where the answers
    /// hold what Continue kept - and the water behind the page follows the answers too.
    @Test("the meet page says the name the tour kept and draws the companion it kept, read from the answers")
    func meetReadsTheKeptAnswers() {
        var state = Self.meetPage(Self.poisonFrog, name: "Hopper")
        state.companionName = "  Hopper  "
        state.companion = Self.betta
        #expect(state.keptCompanionName == "Hopper")
        #expect(state.keptCompanion == Self.poisonFrog)

        // No name kept: the page's copy says "your companion" instead.
        #expect(Self.meetPage(Self.poisonFrog, name: nil).keptCompanionName == nil)
        #expect(Self.meetPage(Self.poisonFrog, name: "").keptCompanionName == nil)

        // A companion the carousel no longer carries reads as none, and the page draws none.
        let stale = OnboardingFeature.State(startingOn: .meet)
        stale.$profile = Shared(value: OnboardingProfile(companionSpeciesID: "not-a-creature", companionName: "Pip"))
        #expect(stale.keptCompanion == nil)
    }

    /// The companion answers a tap and a double tap as the tank's creature does, and the
    /// touches count with this page's step and the stage it is drawn at: its first, which is
    /// what its tank shows on day one.
    @Test("a touch on the meet page's companion changes no state; tracks tapped or double_tapped with the page and the first stage")
    func meetCreatureTouchesAreCounted() async throws {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.meetPage(Self.jellyfish, name: "Pip")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        let creature = try #require(OnboardingShowcase.meetCreature(for: Self.jellyfish))
        let firstStage = try #require(Self.jellyfish.growthStages.first)
        #expect(creature.species == Self.jellyfish)
        #expect(creature.stage == firstStage)

        // No state closure: the reaction plays in the scene, and the reducer only counts.
        await store.send(.pitchCreatureTouched(species: creature.species, stage: creature.stage, gesture: .tap))
        await store.send(.pitchCreatureTouched(species: creature.species, stage: creature.stage, gesture: .doubleTap))

        await store.finish()
        let properties: [AnalyticsParameterId: AnalyticsValue] = [
            .step: .string("meet"),
            .speciesId: .string("jellyfish"),
            .creatureStage: .string(firstStage.id),
            .creatureStageIndex: .int(0),
            .isReplay: .bool(false),
        ]
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingCreatureTapped, properties: properties)),
            .track(.init(id: .onboardingCreatureDoubleTapped, properties: properties)),
        ])
    }

    /// The meet page draws the back arrow, which leads to the naming page with the name still
    /// in its field, to change or to keep again. The arrival is the view's to report.
    @Test("back from the meet page is the naming page, with the name still in its field; not tracked")
    func backFromTheMeetPage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.meetPage(Self.jellyfish, name: "Pip")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.backTapped) {
            $0.step = .naming
            $0.moveDirection = .back
        }
        #expect(store.state.companionName == "Pip")

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// Let's go is the page's only control, so a stray Continue or Not now is not a step and
    /// moves nobody.
    @Test("a stray Continue or Not now on the meet page moves nothing and reports nothing")
    func meetIgnoresOtherControls() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.meetPage(Self.jellyfish, name: "Pip")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.send(.skipTapped)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    // MARK: - The meet page's bar

    /// The first drag on the bar, as the meet page reports it: the page and the companion being
    /// grown.
    fileprivate static func growthDragged(_ species: Species) -> AnalyticsCommand {
        .track(.init(id: .onboardingGrowthDragged, properties: [
            .step: .string("meet"),
            .speciesId: .string(species.id),
            .isReplay: .bool(false),
        ]))
    }

    /// The companion takes its last stage on the meet page, reported with this page's step.
    fileprivate static func creatureGrown(_ species: Species) -> AnalyticsCommand {
        let last = species.stageCount - 1
        return .track(.init(id: .onboardingCreatureGrown, properties: [
            .step: .string("meet"),
            .speciesId: .string(species.id),
            .creatureStage: .string(species.growthStage(at: last).id),
            .creatureStageIndex: .int(last),
            .isReplay: .bool(false),
        ]))
    }

    /// The companion chases the fill a stage at a time: a drag straight to the third line steps it
    /// to its second stage at once, plays the stage-up there, holds for it, and only then takes
    /// the next - the tank's rule that its bar stops at every stage it bought. Each stage-up gives
    /// the tank's own haptic for one. The first touch on the bar is counted, once.
    @Test("a drag across three lines walks the companion up a stage per stage-up, with a haptic each; the first drag is counted once")
    func meetGrowthWalksAStageAtATime() async {
        let recorder = RecordingAnalyticsProvider()
        let haptics = RecordingHapticsService()
        let clock = TestClock()
        let store = TestStore(initialState: Self.meetPage(Self.jellyfish, name: "Pip")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = haptics
            $0.continuousClock = clock
        }
        let hold = OnboardingFeature.MeetGrowth.stageUpHold

        await store.send(.meetGrowthDragBegan) { $0.meetGrowth.hasDragged = true }
        // A second touch on the bar is the same reader trying it: not counted again.
        await store.send(.meetGrowthDragBegan)

        await store.send(.meetGrowthSegmentReached(3)) {
            $0.meetGrowth.targetStage = 3
            $0.meetGrowth.drawnStage = 1
            $0.meetGrowth.isGrowing = true
        }
        // Held for the whole stage-up: a moment short of it, the companion has not moved on.
        // The store is exhaustive, so this send fails if the hold has already ended.
        await clock.advance(by: hold - .milliseconds(1))
        await store.send(.meetGrowthDragBegan)
        await clock.advance(by: .milliseconds(1))
        await store.receive(\.meetGrowthStageUpFinished) { $0.meetGrowth.drawnStage = 2 }
        await clock.advance(by: hold)
        await store.receive(\.meetGrowthStageUpFinished) { $0.meetGrowth.drawnStage = 3 }
        // Caught up with the fill: the last hold ends and nothing follows it.
        await clock.advance(by: hold)
        await store.receive(\.meetGrowthStageUpFinished) { $0.meetGrowth.isGrowing = false }

        await store.finish()
        #expect(await haptics.calls == [.stageAdvanced, .stageAdvanced, .stageAdvanced])
        #expect(await recorder.commands == [Self.growthDragged(Self.jellyfish)])
    }

    /// Going back is not an event: dragging below a line draws the earlier stage straight away,
    /// with no stage-up and no haptic, and the stage-up playing - with the hold that would have
    /// stepped the companion on - is called off.
    @Test("a drag back below a line draws the earlier stage at once, and calls off the stage-up playing")
    func meetGrowthGoesBackAtOnce() async {
        let recorder = RecordingAnalyticsProvider()
        let haptics = RecordingHapticsService()
        let clock = TestClock()
        let store = TestStore(initialState: Self.meetPage(Self.jellyfish, name: "Pip")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = haptics
            $0.continuousClock = clock
        }
        let hold = OnboardingFeature.MeetGrowth.stageUpHold

        await store.send(.meetGrowthDragBegan) { $0.meetGrowth.hasDragged = true }
        await store.send(.meetGrowthSegmentReached(2)) {
            $0.meetGrowth.targetStage = 2
            $0.meetGrowth.drawnStage = 1
            $0.meetGrowth.isGrowing = true
        }
        await clock.advance(by: hold)
        await store.receive(\.meetGrowthStageUpFinished) { $0.meetGrowth.drawnStage = 2 }

        // Back to the empty bar while the stage-up to the second stage still plays.
        await store.send(.meetGrowthSegmentReached(0)) {
            $0.meetGrowth.targetStage = 0
            $0.meetGrowth.drawnStage = 0
            $0.meetGrowth.isGrowing = false
        }
        // Its hold is gone: nothing arrives, however long the page is left.
        await clock.advance(by: hold * 3)

        await store.finish()
        #expect(await haptics.calls == [.stageAdvanced, .stageAdvanced])
        #expect(await recorder.commands == [Self.growthDragged(Self.jellyfish)])
    }

    /// The companion growing up is counted as it takes its last stage: once a visit, however
    /// often the reader drags it back and up again.
    @Test("the companion taking its last stage reports onboarding_creature_grown once, not again after a drag back and up")
    func meetGrowthReportsGrowingUpOnce() async {
        let recorder = RecordingAnalyticsProvider()
        let haptics = RecordingHapticsService()
        let clock = TestClock()
        let store = TestStore(initialState: Self.meetPage(Self.jellyfish, name: "Pip")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = haptics
            $0.continuousClock = clock
        }
        let hold = OnboardingFeature.MeetGrowth.stageUpHold
        let last = Self.jellyfish.stageCount - 1

        await store.send(.meetGrowthDragBegan) { $0.meetGrowth.hasDragged = true }
        // A fast swipe to the end plays every stage in turn.
        await store.send(.meetGrowthSegmentReached(last)) {
            $0.meetGrowth.targetStage = last
            $0.meetGrowth.drawnStage = 1
            $0.meetGrowth.isGrowing = true
        }
        for stage in 2..<last {
            await clock.advance(by: hold)
            await store.receive(\.meetGrowthStageUpFinished) { $0.meetGrowth.drawnStage = stage }
        }
        await clock.advance(by: hold)
        await store.receive(\.meetGrowthStageUpFinished) {
            $0.meetGrowth.drawnStage = last
            $0.meetGrowth.hasGrownUp = true
        }
        await clock.advance(by: hold)
        await store.receive(\.meetGrowthStageUpFinished) { $0.meetGrowth.isGrowing = false }

        // Back a stage and up again: the stage-up plays, and nothing more is counted.
        await store.send(.meetGrowthSegmentReached(last - 1)) {
            $0.meetGrowth.targetStage = last - 1
            $0.meetGrowth.drawnStage = last - 1
        }
        await store.send(.meetGrowthSegmentReached(last)) {
            $0.meetGrowth.targetStage = last
            $0.meetGrowth.drawnStage = last
            $0.meetGrowth.isGrowing = true
        }
        await clock.advance(by: hold)
        await store.receive(\.meetGrowthStageUpFinished) { $0.meetGrowth.isGrowing = false }

        await store.finish()
        #expect(await haptics.calls == Array(repeating: RecordingHapticsService.Call.stageAdvanced, count: last + 1))
        #expect(await recorder.commands == [
            Self.growthDragged(Self.jellyfish),
            Self.creatureGrown(Self.jellyfish),
        ])
    }

    /// Every arrival at the meet page starts its growth afresh, as its bar's fill starts afresh
    /// with the page: back from the sharing page, the bar is empty again, the companion at its first
    /// stage, and a drag counts as the first of a new visit.
    @Test("each visit to the meet page starts the growth afresh, and counts its own first drag")
    func meetGrowthStartsAfreshEachVisit() async {
        let recorder = RecordingAnalyticsProvider()
        let haptics = RecordingHapticsService()
        let clock = TestClock()
        let store = TestStore(initialState: Self.meetPage(Self.jellyfish, name: "Pip")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = haptics
            $0.continuousClock = clock
        }
        let hold = OnboardingFeature.MeetGrowth.stageUpHold

        await store.send(.meetGrowthDragBegan) { $0.meetGrowth.hasDragged = true }
        await store.send(.meetGrowthSegmentReached(1)) {
            $0.meetGrowth.targetStage = 1
            $0.meetGrowth.drawnStage = 1
            $0.meetGrowth.isGrowing = true
        }
        await clock.advance(by: hold)
        await store.receive(\.meetGrowthStageUpFinished) { $0.meetGrowth.isGrowing = false }

        // An explored preview leads to sharing. The growth is left as it was, so the meet
        // page slides away as the reader left it, and the introduction keeps their companion.
        await store.send(.nextTapped) {
            $0.step = .companionShare
            $0.companionIntroduction = CompanionIntroductionShareData(
                name: "Pip",
                species: Self.jellyfish,
                scene: BundledJourneyRepository().scene(
                    journeyID: "bioluminescent-drift",
                    theme: Self.jellyfish.theme,
                    progress: 0
                )
            )
            $0.watchPairing = .asking
        }
        await store.receive(\.watchPairingResolved) { $0.watchPairing = .notPaired }

        // And back: a new visit.
        await store.send(.backTapped) {
            $0.step = .meet
            $0.moveDirection = .back
            $0.meetGrowth = OnboardingFeature.MeetGrowth()
        }
        await store.send(.meetGrowthDragBegan) { $0.meetGrowth.hasDragged = true }

        await store.finish()
        #expect(await recorder.commands == [
            Self.growthDragged(Self.jellyfish),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("meet"), .isReplay: .bool(false)])),
            Self.growthDragged(Self.jellyfish),
        ])
    }

    /// VoiceOver moves the bar with a swipe up or down, a stage line at a time, and the companion
    /// follows as it would a drag across that line: a stage-up forward, a swap back. A swipe is a
    /// reader trying the bar, so the first one is counted as a drag.
    @Test("VoiceOver's swipe moves the fill a stage at a time, the companion following; the first one counts as a drag")
    func meetGrowthAdjustsAStageAtATime() async {
        let recorder = RecordingAnalyticsProvider()
        let haptics = RecordingHapticsService()
        let clock = TestClock()
        let store = TestStore(initialState: Self.meetPage(Self.jellyfish, name: "Pip")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = haptics
            $0.continuousClock = clock
        }
        let hold = OnboardingFeature.MeetGrowth.stageUpHold

        await store.send(.meetGrowthAdjusted(.increment)) {
            $0.meetGrowth.hasDragged = true
            $0.meetGrowth.targetStage = 1
            $0.meetGrowth.drawnStage = 1
            $0.meetGrowth.isGrowing = true
        }
        // A second swipe during the stage-up moves the fill on, and the companion waits for it.
        await store.send(.meetGrowthAdjusted(.increment)) { $0.meetGrowth.targetStage = 2 }
        // And one back to where the companion is: nothing to swap.
        await store.send(.meetGrowthAdjusted(.decrement)) { $0.meetGrowth.targetStage = 1 }
        await clock.advance(by: hold)
        await store.receive(\.meetGrowthStageUpFinished) { $0.meetGrowth.isGrowing = false }

        await store.send(.meetGrowthAdjusted(.decrement)) {
            $0.meetGrowth.targetStage = 0
            $0.meetGrowth.drawnStage = 0
        }
        // The empty bar is as low as it goes.
        await store.send(.meetGrowthAdjusted(.decrement))

        await store.finish()
        #expect(await haptics.calls == [.stageAdvanced])
        #expect(await recorder.commands == [Self.growthDragged(Self.jellyfish)])
    }

    /// A swipe up at the full bar has nowhere to go: the companion is grown up already.
    @Test("a swipe up at the full bar changes nothing")
    func meetGrowthAdjustStopsAtTheLastStage() async {
        let last = Self.jellyfish.stageCount - 1
        var state = Self.meetPage(Self.jellyfish, name: "Pip")
        state.meetGrowth = OnboardingFeature.MeetGrowth(
            targetStage: last,
            drawnStage: last,
            isGrowing: false,
            hasDragged: true,
            hasGrownUp: true
        )
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: state) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = UnimplementedHapticsService()
        }

        await store.send(.meetGrowthAdjusted(.increment))

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The walk stops with the page, whichever way the reader leaves it: a stage-up's hold ending
    /// after the page has gone moves nothing, and gives no haptic.
    @Test("leaving the meet page mid-walk calls the walk off, by Let's go or by the back arrow", arguments: [true, false])
    func leavingTheMeetPageStopsTheWalk(byLetsGo: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let haptics = RecordingHapticsService()
        let clock = TestClock()
        let store = TestStore(initialState: Self.meetPage(Self.jellyfish, name: "Pip")) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = haptics
            $0.continuousClock = clock
        }
        let hold = OnboardingFeature.MeetGrowth.stageUpHold

        await store.send(.meetGrowthSegmentReached(4)) {
            $0.meetGrowth.targetStage = 4
            $0.meetGrowth.drawnStage = 1
            $0.meetGrowth.isGrowing = true
        }
        if byLetsGo {
            await store.send(.nextTapped) {
                $0.step = .goal
                $0.watchPairing = .asking
            }
            await store.receive(\.watchPairingResolved) { $0.watchPairing = .notPaired }
        } else {
            await store.send(.backTapped) {
                $0.step = .naming
                $0.moveDirection = .back
            }
        }
        // Nothing arrives: the store is exhaustive, so a stage-up finishing off the page fails here.
        await clock.advance(by: hold * 4)

        await store.finish()
        #expect(await haptics.calls == [.stageAdvanced])
        // Let's go reports itself as ever; the back arrow's arrival is the view's to report.
        let leaving: [AnalyticsCommand] = byLetsGo
            ? [.track(.init(id: .onboardingNextTapped, properties: [.step: .string("meet"), .isReplay: .bool(false)]))]
            : []
        #expect(await recorder.commands == leaving)
    }

    /// The bar is drawn only on the meet page, over a companion, so a growth action arriving
    /// anywhere else - one landing as the page slid away - or on a page with no companion kept
    /// is stale, and changes nothing.
    @Test("growth actions off the meet page, or with no companion kept, change nothing and report nothing")
    func meetGrowthIgnoresStaleActions() async {
        let recorder = RecordingAnalyticsProvider()
        var goal = Self.meetPage(Self.jellyfish, name: "Pip")
        goal.step = .goal
        let offThePage = TestStore(initialState: goal) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = UnimplementedHapticsService()
        }
        await offThePage.send(.meetGrowthDragBegan)
        await offThePage.send(.meetGrowthSegmentReached(2))
        await offThePage.send(.meetGrowthAdjusted(.increment))
        await offThePage.send(.meetGrowthStageUpFinished)
        await offThePage.finish()

        let noCompanion = OnboardingFeature.State(startingOn: .meet)
        noCompanion.$profile = Shared(value: OnboardingProfile())
        let withoutACompanion = TestStore(initialState: noCompanion) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = UnimplementedHapticsService()
        }
        await withoutACompanion.send(.meetGrowthDragBegan)
        await withoutACompanion.send(.meetGrowthSegmentReached(2))
        await withoutACompanion.finish()

        #expect(await recorder.commands == [])
    }

    // MARK: - The goal page

    /// The goal page as the meet page's Let's go leaves it: the companion and its name kept in
    /// the answers, and `goals` ticked. Value-backed, so the answers written here reach no
    /// other test.
    fileprivate static func goalPage(ticked goals: Set<OnboardingProfile.Goal> = []) -> OnboardingFeature.State {
        var state = Self.meetPage(Self.jellyfish, name: "Pip")
        state.step = .goal
        state.goals = OnboardingSelection(goals)
        return state
    }

    /// Nothing is ticked for the reader: a goal the app ticked would be an answer it gave on
    /// their behalf. So the page opens with none, and its Continue - disabled on screen -
    /// moves nobody, keeps nothing and reports nothing until one is.
    @Test("the goal page opens with nothing ticked, and Continue moves nobody until a goal is")
    func goalContinueWaitsForAnAnswer() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.goalPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(!store.state.goals.isAnswered)

        await store.send(.continueTapped)

        await store.finish()
        #expect(store.state.profile.goals == nil)
        #expect(await recorder.commands == [])
    }

    /// Several goals may be ticked, and a ticked one tapped again is unticked. The answer is
    /// held on the page until Continue, and a tap reports nothing: the answer reports once,
    /// when it is kept. Every tap here changes the answer, an untick included, so each hops the
    /// companion's disc.
    @Test("tapping a goal ticks it, another adds to it, and a ticked one tapped again unticks it; each hops the disc, and nothing is kept or reported until Continue")
    func tickingGoals() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.goalPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.goalTapped(.mood)) {
            $0.goals = OnboardingSelection([.mood])
            $0.companionNudge = 1
        }
        await store.send(.goalTapped(.outside)) {
            $0.goals = OnboardingSelection([.mood, .outside])
            $0.companionNudge = 2
        }
        await store.send(.goalTapped(.mood)) {
            $0.goals = OnboardingSelection([.outside])
            $0.companionNudge = 3
        }
        await store.send(.goalTapped(.outside)) {
            $0.goals = OnboardingSelection()
            $0.companionNudge = 4
        }

        await store.finish()
        #expect(store.state.profile.goals == nil)
        #expect(await recorder.commands == [])
    }

    /// Continue keeps the goals - what the plan page names back to the reader - and moves on
    /// to the activity question. It reports that the question was answered and how many goals
    /// were ticked, never which: a weight goal is health data, and stays on the device.
    @Test("Continue keeps the goals ticked and moves on to the activity page; reports the question and how many, never which")
    func goalContinueKeepsTheGoals() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.goalPage(ticked: [.weight, .outside])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.goals = [.weight, .outside] }
            $0.step = .activity
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("goal"), .answerCount: .int(2), .isReplay: .bool(false),
            ])),
        ])
    }

    /// A reader who comes back to the page finds the goals they ticked, ready to keep or
    /// change, and a change is theirs until they leave with Continue again. The arrow before
    /// the page leads to the meet page.
    @Test("back to the goal page finds the goals ticked there, and back from it is the meet page; not tracked")
    func goingBackKeepsTheGoals() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.goalPage(ticked: [.energy])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.goals = [.energy] }
            $0.step = .activity
        }
        await store.send(.backTapped) {
            $0.step = .goal
            $0.moveDirection = .back
        }
        #expect(store.state.goals.chosen == [.energy])
        await store.send(.backTapped) {
            $0.step = .meet
        }

        await store.finish()
        // Only the Continue that kept the answer reports: going back is the view's to report.
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("goal"), .answerCount: .int(1), .isReplay: .bool(false),
            ])),
        ])
    }

    /// Only the goal page draws its rows, so a tap arriving anywhere else is stale - one
    /// landing as the page slid away - and changes nothing.
    @Test("a goal tapped off the goal page changes nothing; not tracked")
    func goalTapOffTheGoalPageIsIgnored() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .placement)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.goalTapped(.energy))

        await store.finish()
        #expect(!store.state.goals.isAnswered)
        #expect(await recorder.commands == [])
    }

    /// A tour relaunched after its goal page opens on the goals the reader kept, as the
    /// companion and naming pages open on theirs; one relaunched before it opens with none.
    @Test("a tour opened on a profile holding goals opens its goal page on them")
    func storedGoalsAreTheReadersOwn() {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0.goals = [.mood, .habit] }
        #expect(OnboardingFeature.State().goals.chosen == [.mood, .habit])

        $profile.withLock { $0.goals = nil }
        #expect(!OnboardingFeature.State().goals.isAnswered)
    }

    /// The page's only forward control is its Continue, and it has no way past, so a stray
    /// Next or Not now is not a step and moves nobody.
    @Test("a stray Next or Not now on the goal page moves nothing and reports nothing")
    func goalIgnoresOtherControls() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.goalPage(ticked: [.fitness])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped)
        await store.send(.skipTapped)

        await store.finish()
        #expect(store.state.profile.goals == nil)
        #expect(await recorder.commands == [])
    }

    // MARK: - The activity page

    /// The activity page as the goal page's Continue leaves it: the companion, its name and a
    /// goal kept in the answers, and `activity` chosen. Value-backed, so the answers written
    /// here reach no other test.
    fileprivate static func activityPage(chosen activity: OnboardingProfile.Activity? = nil) -> OnboardingFeature.State {
        var state = Self.goalPage(ticked: [.energy])
        reseat(&state.$profile) { $0.goals = [.energy] }
        state.step = .activity
        state.activity = OnboardingSelection(activity)
        return state
    }

    /// Nothing is chosen for the reader: a row the app chose would start their plan on its own
    /// guess. So the page opens with none, and its Continue - disabled on screen - moves nobody,
    /// keeps nothing and reports nothing until one is.
    @Test("the activity page opens with nothing chosen, and Continue moves nobody until an answer is")
    func activityContinueWaitsForAnAnswer() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.activityPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(!store.state.activity.isAnswered)

        await store.send(.continueTapped)

        await store.finish()
        #expect(store.state.step == .activity)
        #expect(store.state.profile.activity == nil)
        #expect(await recorder.commands == [])
    }

    /// One answer: a row tapped replaces the one chosen before it, and the chosen row tapped
    /// again stays chosen - there is no way to un-answer a question that takes one answer. Held
    /// on the page until Continue, and a tap reports nothing. The companion's disc hops at each
    /// answer chosen, and not at the chosen one tapped again, which changes nothing.
    @Test("tapping an answer chooses it, another replaces it, and the chosen one tapped again stays chosen and hops no disc; nothing is kept or reported until Continue")
    func choosingAnActivity() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.activityPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.activityTapped(.sitting)) {
            $0.activity = OnboardingSelection([.sitting])
            $0.companionNudge = 1
        }
        await store.send(.activityTapped(.onFeet)) {
            $0.activity = OnboardingSelection([.onFeet])
            $0.companionNudge = 2
        }
        await store.send(.activityTapped(.onFeet))

        await store.finish()
        #expect(store.state.profile.activity == nil)
        #expect(await recorder.commands == [])
    }

    /// Continue keeps the answer - where the plan starts, and the tank's daily goal until
    /// Health has a week to set one from - and moves on to the obstacles question. It reports
    /// that the question was answered and nothing else: an activity level is fitness data, and
    /// a page taking one answer has no count worth sending.
    @Test("Continue keeps the answer and moves on to the obstacles page; reports the question alone, never the answer")
    func activityContinueKeepsTheAnswer() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.activityPage(chosen: .very)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.activity = .very }
            $0.step = .obstacles
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("activity"), .isReplay: .bool(false),
            ])),
        ])
    }

    /// A reader who comes back to the page finds the answer they chose, ready to keep or
    /// change, and a change is theirs until they leave with Continue again - which keeps the
    /// new answer in place of the old. The arrow before the page leads to the goal page.
    @Test("back to the activity page finds the answer chosen there, a changed answer replaces it, and back from it is the goal page")
    func goingBackKeepsTheActivity() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.activityPage(chosen: .sitting)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.activity = .sitting }
            $0.step = .obstacles
        }
        await store.send(.backTapped) {
            $0.step = .activity
            $0.moveDirection = .back
        }
        #expect(store.state.activity.chosenOption == .sitting)
        await store.send(.activityTapped(.someWalking)) {
            $0.activity = OnboardingSelection([.someWalking])
            $0.companionNudge = 1
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.activity = .someWalking }
            $0.step = .obstacles
            $0.moveDirection = .forward
        }
        await store.send(.backTapped) {
            $0.step = .activity
            $0.moveDirection = .back
        }
        await store.send(.backTapped) {
            $0.step = .goal
        }

        await store.finish()
        // Each Continue that kept an answer reports; going back is the view's to report.
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("activity"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("activity"), .isReplay: .bool(false),
            ])),
        ])
    }

    /// Only the activity page draws its rows, so a tap arriving anywhere else is stale - one
    /// landing as the page slid away - and changes nothing. The goal page's rows are the
    /// likeliest neighbour for one to land on.
    @Test("an answer tapped off the activity page changes nothing; not tracked")
    func activityTapOffTheActivityPageIsIgnored() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.goalPage(ticked: [.energy])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.activityTapped(.very))

        await store.finish()
        #expect(!store.state.activity.isAnswered)
        #expect(await recorder.commands == [])
    }

    /// A tour relaunched after its activity page opens on the answer the reader kept, as the
    /// goal page opens on its goals; one relaunched before it opens with none.
    @Test("a tour opened on a profile holding an activity opens its activity page on it")
    func storedActivityIsTheReadersOwn() {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0.activity = .onFeet }
        #expect(OnboardingFeature.State().activity.chosenOption == .onFeet)

        $profile.withLock { $0.activity = nil }
        #expect(!OnboardingFeature.State().activity.isAnswered)
    }

    /// The page's only forward control is its Continue, and it has no way past, so a stray
    /// Next or Not now is not a step and moves nobody.
    @Test("a stray Next or Not now on the activity page moves nothing and reports nothing")
    func activityIgnoresOtherControls() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.activityPage(chosen: .onFeet)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped)
        await store.send(.skipTapped)

        await store.finish()
        #expect(store.state.step == .activity)
        #expect(store.state.profile.activity == nil)
        #expect(await recorder.commands == [])
    }

    // MARK: - The obstacles page

    /// The obstacles page as the activity page's Continue leaves it: the companion, its name, a
    /// goal and an activity kept in the answers, and `obstacles` ticked. Value-backed, so the
    /// answers written here reach no other test.
    fileprivate static func obstaclesPage(ticked obstacles: Set<OnboardingProfile.Obstacle> = []) -> OnboardingFeature.State {
        var state = Self.activityPage(chosen: .someWalking)
        reseat(&state.$profile) { $0.activity = .someWalking }
        state.step = .obstacles
        state.obstacles = OnboardingSelection(obstacles)
        return state
    }

    /// Nothing is ticked for the reader: an obstacle the app ticked would put words in their
    /// mouth, and the page after this one answers every obstacle ticked. So the page opens with
    /// none, and its Continue - disabled on screen - moves nobody, keeps nothing and reports
    /// nothing until one is.
    @Test("the obstacles page opens with nothing ticked, and Continue moves nobody until an obstacle is")
    func obstaclesContinueWaitsForAnAnswer() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.obstaclesPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(!store.state.obstacles.isAnswered)

        await store.send(.continueTapped)

        await store.finish()
        #expect(store.state.step == .obstacles)
        #expect(store.state.profile.obstacles == nil)
        #expect(await recorder.commands == [])
    }

    /// Several obstacles may be ticked, and a ticked one tapped again is unticked. The answer
    /// is held on the page until Continue, and a tap reports nothing: the answer reports once,
    /// when it is kept.
    @Test("tapping an obstacle ticks it, another adds to it, and a ticked one tapped again unticks it; nothing is kept or reported until Continue")
    func tickingObstacles() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.obstaclesPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.obstacleTapped(.weather)) {
            $0.obstacles = OnboardingSelection([.weather])
            $0.companionNudge = 1
        }
        await store.send(.obstacleTapped(.boring)) {
            $0.obstacles = OnboardingSelection([.weather, .boring])
            $0.companionNudge = 2
        }
        await store.send(.obstacleTapped(.weather)) {
            $0.obstacles = OnboardingSelection([.boring])
            $0.companionNudge = 3
        }
        await store.send(.obstacleTapped(.boring)) {
            $0.obstacles = OnboardingSelection()
            $0.companionNudge = 4
        }

        await store.finish()
        #expect(store.state.profile.obstacles == nil)
        #expect(await recorder.commands == [])
    }

    /// Continue keeps the obstacles - what the page after this one answers, one at a time - and
    /// moves on to that page, which the kept obstacles have just put on the reader's path. It
    /// reports the question, which obstacles were ticked, in the page's order whatever order
    /// they were tapped in, and how many: what gets in the way of walking is not data about the
    /// reader's body, so the answer may leave the device.
    @Test("Continue keeps the obstacles ticked and moves on to the how-it-helps page; reports the question, the obstacles in the page's order and how many")
    func obstaclesContinueKeepsTheObstacles() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.obstaclesPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.obstacleTapped(.start)) {
            $0.obstacles = OnboardingSelection([.start])
            $0.companionNudge = 1
        }
        await store.send(.obstacleTapped(.motivation)) {
            $0.obstacles = OnboardingSelection([.start, .motivation])
            $0.companionNudge = 2
        }
        await store.send(.obstacleTapped(.busy)) {
            $0.obstacles = OnboardingSelection([.start, .motivation, .busy])
            $0.companionNudge = 3
        }
        #expect(!store.state.path.contains(.howItHelps))
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.obstacles = [.busy, .motivation, .start] }
            $0.step = .howItHelps
        }
        #expect(store.state.keptObstacles == [.busy, .motivation, .start])

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("obstacles"),
                .answer: .string("busy,motivation,start"),
                .answerCount: .int(3),
                .isReplay: .bool(false),
            ])),
        ])
    }

    /// A reader who comes back to the page finds the obstacles they ticked, ready to keep or
    /// change, and a change is theirs until they leave with Continue again - which keeps the
    /// new ticks in place of the old. The arrow before the page leads to the activity page.
    @Test("back to the obstacles page finds the obstacles ticked there, a change replaces them, and back from it is the activity page")
    func goingBackKeepsTheObstacles() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.obstaclesPage(ticked: [.forget])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.obstacles = [.forget] }
            $0.step = .howItHelps
        }
        await store.send(.backTapped) {
            $0.step = .obstacles
            $0.moveDirection = .back
        }
        #expect(store.state.obstacles.chosen == [.forget])
        await store.send(.obstacleTapped(.weather)) {
            $0.obstacles = OnboardingSelection([.forget, .weather])
            $0.companionNudge = 1
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.obstacles = [.forget, .weather] }
            $0.step = .howItHelps
            $0.moveDirection = .forward
        }
        // The page after it answers the new ticks, not the old.
        #expect(store.state.keptObstacles == [.forget, .weather])
        await store.send(.backTapped) {
            $0.step = .obstacles
            $0.moveDirection = .back
        }
        await store.send(.backTapped) {
            $0.step = .activity
        }

        await store.finish()
        // Each Continue that kept an answer reports; going back is the view's to report.
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("obstacles"), .answer: .string("forget"), .answerCount: .int(1),
                .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("obstacles"), .answer: .string("forget,weather"), .answerCount: .int(2),
                .isReplay: .bool(false),
            ])),
        ])
    }

    /// Only the obstacles page draws its rows, so a tap arriving anywhere else is stale - one
    /// landing as the page slid away - and changes nothing. The activity page's rows are the
    /// likeliest neighbour for one to land on.
    @Test("an obstacle tapped off the obstacles page changes nothing; not tracked")
    func obstacleTapOffTheObstaclesPageIsIgnored() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.activityPage(chosen: .very)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.obstacleTapped(.busy))

        await store.finish()
        #expect(!store.state.obstacles.isAnswered)
        #expect(await recorder.commands == [])
    }

    /// A tour relaunched after its obstacles page opens on the obstacles the reader kept, as
    /// the goal page opens on its goals; one relaunched before it opens with none.
    @Test("a tour opened on a profile holding obstacles opens its obstacles page on them")
    func storedObstaclesAreTheReadersOwn() {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0.obstacles = [.weather, .start] }
        #expect(OnboardingFeature.State().obstacles.chosen == [.weather, .start])

        $profile.withLock { $0.obstacles = nil }
        #expect(!OnboardingFeature.State().obstacles.isAnswered)
    }

    /// The page's only forward control is its Continue, and it has no way past, so a stray
    /// Next or Not now is not a step and moves nobody.
    @Test("a stray Next or Not now on the obstacles page moves nothing and reports nothing")
    func obstaclesIgnoreOtherControls() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.obstaclesPage(ticked: [.boring])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped)
        await store.send(.skipTapped)

        await store.finish()
        #expect(store.state.step == .obstacles)
        #expect(store.state.profile.obstacles == nil)
        #expect(await recorder.commands == [])
    }

    // MARK: - The how-it-helps page

    /// The how-it-helps page as the obstacles page's Continue leaves it: the companion, a goal,
    /// an activity and `obstacles` kept in the answers, the obstacles page still ticked the
    /// same, and `name` kept - or none, for the page's no-name copy. Value-backed, so the
    /// answers written here reach no other test.
    fileprivate static func howItHelpsPage(
        kept obstacles: Set<OnboardingProfile.Obstacle> = [.forget, .weather],
        name: String? = "Pip"
    ) -> OnboardingFeature.State {
        var state = Self.obstaclesPage(ticked: obstacles)
        reseat(&state.$profile) {
            $0.obstacles = obstacles
            $0.companionName = name
        }
        state.step = .howItHelps
        return state
    }

    /// The page takes no answer, so its Continue is the page's forward tap, reported as the
    /// meet page reports its Let's go. It leads on to the other-apps question.
    @Test("Continue on the how-it-helps page moves on to the other-apps page; tracks onboarding_next_tapped with the page")
    func howItHelpsContinueMovesOn() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.howItHelpsPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped) { $0.step = .otherApps }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("how_it_helps"), .isReplay: .bool(false)])),
        ])
    }

    /// The page answers the obstacles the obstacles page kept, in that page's order however
    /// they were ticked, and says the name the naming page kept - both read back from the
    /// answers rather than from the obstacles page's ticks, which a reader who went back may
    /// have changed without keeping.
    @Test("the how-it-helps page answers the obstacles the tour kept, in the obstacle page's order, under the name it kept")
    func howItHelpsReadsTheKeptAnswers() {
        var state = Self.howItHelpsPage(kept: [.start, .weather, .forget])
        state.obstacles = OnboardingSelection([.boring])
        #expect(state.keptObstacles == [.forget, .weather, .start])
        #expect(state.keptCompanionName == "Pip")

        // Every obstacle kept is a card for each, in the page's order.
        let every = Self.howItHelpsPage(kept: Set(OnboardingProfile.Obstacle.allCases))
        #expect(every.keptObstacles == OnboardingProfile.Obstacle.allCases)

        // No name kept: the page says "Pixfin" and "your companion" instead.
        #expect(Self.howItHelpsPage(name: nil).keptCompanionName == nil)
    }

    /// With no obstacles kept the page would have nothing to hand back, so it is off the
    /// reader's path, and the pages either side of it lead to each other. The obstacles page's
    /// Continue never keeps an empty answer, so this is a tour that never asked - one opened
    /// on the other-apps page here - rather than one that met an empty page.
    @Test("with no obstacles kept the how-it-helps page is off the path: back from the other-apps page is the obstacles page")
    func howItHelpsIsSkippedWithoutObstacles() async {
        var initial = Self.obstaclesPage()
        initial.step = .otherApps
        #expect(initial.keptObstacles.isEmpty)
        #expect(!initial.path.contains(.howItHelps))
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.backTapped) {
            $0.step = .obstacles
            $0.moveDirection = .back
        }

        await store.finish()
    }

    /// The page draws the back arrow, which leads to the obstacles page with its ticks, to
    /// change or keep again. The arrival is the view's to report.
    @Test("back from the how-it-helps page is the obstacles page, with the obstacles still ticked; not tracked")
    func backFromTheHowItHelpsPage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.howItHelpsPage(kept: [.busy])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.backTapped) {
            $0.step = .obstacles
            $0.moveDirection = .back
        }
        #expect(store.state.obstacles.chosen == [.busy])

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The page's Continue sends Next, since the page asks for nothing, so a question page's
    /// Continue arriving here, or a Not now, is not a step and moves nobody.
    @Test("a stray question-page Continue or Not now on the how-it-helps page moves nothing and reports nothing")
    func howItHelpsIgnoresOtherControls() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.howItHelpsPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.send(.skipTapped)

        await store.finish()
        #expect(store.state.step == .howItHelps)
        #expect(await recorder.commands == [])
    }

    /// Each card leads with the answer's symbol rather than the obstacle's - a bell where the
    /// obstacle's row had a bell struck through - so none repeats its row on the page before,
    /// and no two cards share one. Each card is named for XCUITest by the obstacle it answers,
    /// the same way that obstacle's row is named.
    @Test("each card has a symbol of its own, never its obstacle's, and an id naming the obstacle")
    func howItHelpsCards() {
        let obstacles = OnboardingProfile.Obstacle.allCases
        #expect(Set(obstacles.map(\.helpSymbol)).count == obstacles.count)
        for obstacle in obstacles {
            #expect(obstacle.helpSymbol != obstacle.symbol, "\(obstacle)")
        }
        #expect(obstacles.map(\.helpCardAccessibilityID) == [
            "onboarding.how-it-helps.card.forget",
            "onboarding.how-it-helps.card.busy",
            "onboarding.how-it-helps.card.scrolling",
            "onboarding.how-it-helps.card.weather",
            "onboarding.how-it-helps.card.boring",
            "onboarding.how-it-helps.card.motivation",
            "onboarding.how-it-helps.card.start",
        ])
    }

    // MARK: - The other-apps page

    /// The other-apps page as the how-it-helps page's Continue leaves it: the companion, its
    /// name, a goal, an activity and two obstacles kept in the answers, and `answer` chosen.
    /// Value-backed, so the answers written here reach no other test.
    fileprivate static func otherAppsPage(chosen answer: OnboardingProfile.OtherApps? = nil) -> OnboardingFeature.State {
        var state = Self.howItHelpsPage()
        state.step = .otherApps
        state.otherApps = OnboardingSelection(answer)
        return state
    }

    /// Nothing is chosen for the reader: either answer the app chose would be a guess about their
    /// past. So the page opens with none, and its Continue - disabled on screen - moves nobody,
    /// keeps nothing and reports nothing until one is.
    @Test("the other-apps page opens with nothing chosen, and Continue moves nobody until an answer is")
    func otherAppsContinueWaitsForAnAnswer() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.otherAppsPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(!store.state.otherApps.isAnswered)

        await store.send(.continueTapped)

        await store.finish()
        #expect(store.state.step == .otherApps)
        #expect(store.state.profile.triedOtherApps == nil)
        #expect(await recorder.commands == [])
    }

    /// One answer: the other row tapped replaces the one chosen, and the chosen row tapped again
    /// stays chosen - there is no way to un-answer a question that takes one answer. Held on the
    /// page until Continue, and a tap reports nothing.
    @Test("tapping an answer chooses it, the other replaces it, and the chosen one tapped again stays chosen; nothing is kept or reported until Continue")
    func choosingWhetherOtherAppsWereTried() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.otherAppsPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.otherAppsTapped(.yes)) {
            $0.otherApps = OnboardingSelection([.yes])
            $0.companionNudge = 1
        }
        await store.send(.otherAppsTapped(.no)) {
            $0.otherApps = OnboardingSelection([.no])
            $0.companionNudge = 2
        }
        // No change, so the companion's disc does not hop.
        await store.send(.otherAppsTapped(.no))

        await store.finish()
        #expect(store.state.profile.triedOtherApps == nil)
        #expect(await recorder.commands == [])
    }

    /// Continue keeps the answer and moves on: after a yes to the question asking what made the
    /// reader stop, and after a no past it, to the page on how Pixfin works differently. It
    /// reports the question and the answer, since whether somebody has used other apps is not
    /// data about their body, and no count, which on a page taking one answer would always be 1.
    @Test("Continue keeps the answer and moves on - a yes to the question after it, a no to the different page; reports the question and the answer, with no count",
          arguments: OnboardingProfile.OtherApps.allCases)
    func otherAppsContinueKeepsTheAnswer(answer: OnboardingProfile.OtherApps) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.otherAppsPage(chosen: answer)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.triedOtherApps = answer }
            $0.step = answer == .yes ? .otherAppsReason : .different
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("other_apps"), .answer: .string(answer.rawValue), .isReplay: .bool(false),
            ])),
        ])
    }

    /// A reader who comes back to the page finds the answer they chose, ready to keep or change,
    /// and a change is theirs until they leave with Continue again - which keeps the new answer
    /// in place of the old. A yes changed to a no takes the question asked after a yes off the
    /// path, so the different page's arrow leads straight back here. The arrow before the page
    /// leads to the how-it-helps page, which the obstacles kept put on the path.
    @Test("back to the other-apps page finds the answer chosen there, a changed answer replaces it, and back from it is the how-it-helps page")
    func goingBackKeepsTheOtherAppsAnswer() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.otherAppsPage(chosen: .yes)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.triedOtherApps = .yes }
            $0.step = .otherAppsReason
        }
        await store.send(.backTapped) {
            $0.step = .otherApps
            $0.moveDirection = .back
        }
        #expect(store.state.otherApps.chosenOption == .yes)
        await store.send(.otherAppsTapped(.no)) {
            $0.otherApps = OnboardingSelection([.no])
            $0.companionNudge = 1
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.triedOtherApps = .no }
            $0.step = .different
            $0.moveDirection = .forward
        }
        await store.send(.backTapped) {
            $0.step = .otherApps
            $0.moveDirection = .back
        }
        await store.send(.backTapped) {
            $0.step = .howItHelps
        }

        await store.finish()
        // Each Continue that kept an answer reports; going back is the view's to report.
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("other_apps"), .answer: .string("yes"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("other_apps"), .answer: .string("no"), .isReplay: .bool(false),
            ])),
        ])
    }

    /// Only the other-apps page draws its rows, so a tap arriving anywhere else is stale - one
    /// landing as the page slid away - and changes nothing. The how-it-helps page is the page it
    /// would slide in over.
    @Test("an answer tapped off the other-apps page changes nothing; not tracked")
    func otherAppsTapOffTheOtherAppsPageIsIgnored() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.howItHelpsPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.otherAppsTapped(.yes))

        await store.finish()
        #expect(!store.state.otherApps.isAnswered)
        #expect(await recorder.commands == [])
    }

    /// A tour relaunched after its other-apps page opens on the answer the reader kept, as the
    /// activity page opens on its answer; one relaunched before it opens with none.
    @Test("a tour opened on a profile holding the other-apps answer opens its page on it")
    func storedOtherAppsAnswerIsTheReadersOwn() {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0.triedOtherApps = .no }
        #expect(OnboardingFeature.State().otherApps.chosenOption == .no)

        $profile.withLock { $0.triedOtherApps = nil }
        #expect(!OnboardingFeature.State().otherApps.isAnswered)
    }

    /// The page's only forward control is its Continue, and it has no way past, so a stray
    /// Next or Not now is not a step and moves nobody.
    @Test("a stray Next or Not now on the other-apps page moves nothing and reports nothing")
    func otherAppsIgnoresOtherControls() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.otherAppsPage(chosen: .yes)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped)
        await store.send(.skipTapped)

        await store.finish()
        #expect(store.state.step == .otherApps)
        #expect(store.state.profile.triedOtherApps == nil)
        #expect(await recorder.commands == [])
    }

    // MARK: - The other-apps-reason page

    /// The other-apps-reason page as the other-apps page's Continue leaves it after a yes: the
    /// companion, its name, a goal, an activity, two obstacles and the yes kept in the answers,
    /// and `reasons` ticked. Value-backed, so the answers written here reach no other test.
    fileprivate static func otherAppsReasonPage(chosen reasons: Set<OnboardingProfile.OtherAppsReason> = []) -> OnboardingFeature.State {
        var state = Self.otherAppsPage(chosen: .yes)
        reseat(&state.$profile) { $0.triedOtherApps = .yes }
        state.step = .otherAppsReason
        state.otherAppsReason = OnboardingSelection(reasons)
        return state
    }

    /// Nothing is chosen for the reader: a reason the app chose would be words put in their
    /// mouth. So the page opens with none, and its Continue - disabled on screen - moves nobody,
    /// keeps nothing and reports nothing until one is.
    @Test("the other-apps-reason page opens with nothing chosen, and Continue moves nobody until a reason is")
    func otherAppsReasonContinueWaitsForAReason() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.otherAppsReasonPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(!store.state.otherAppsReason.isAnswered)

        await store.send(.continueTapped)

        await store.finish()
        #expect(store.state.step == .otherAppsReason)
        #expect(store.state.profile.otherAppsReasons == nil)
        #expect(await recorder.commands == [])
    }

    /// Several answers: another row tapped joins the ones ticked, and a ticked row tapped again
    /// comes off. Held on the page until Continue, and a tap reports nothing.
    @Test("tapping a reason ticks it, another joins it, and a ticked one tapped again comes off; nothing is kept or reported until Continue")
    func choosingWhatMadeTheReaderStop() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.otherAppsReasonPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.otherAppsReasonTapped(.streak)) {
            $0.otherAppsReason = OnboardingSelection([.streak])
            $0.companionNudge = 1
        }
        await store.send(.otherAppsReasonTapped(.effort)) {
            $0.otherAppsReason = OnboardingSelection([.streak, .effort])
            $0.companionNudge = 2
        }
        await store.send(.otherAppsReasonTapped(.streak)) {
            $0.otherAppsReason = OnboardingSelection([.effort])
            $0.companionNudge = 3
        }

        await store.finish()
        #expect(store.state.profile.otherAppsReasons == nil)
        #expect(await recorder.commands == [])
    }

    /// Continue keeps the reasons and moves on to the page that answers them, on how Pixfin works
    /// differently. It reports the question, the reasons in the page's order and how many, since
    /// why somebody gave up an app is not data about their body.
    @Test("Continue keeps the reason and moves on to the different page; reports the question, the reason and a count",
          arguments: OnboardingProfile.OtherAppsReason.allCases)
    func otherAppsReasonContinueKeepsTheReason(reason: OnboardingProfile.OtherAppsReason) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.otherAppsReasonPage(chosen: [reason])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.otherAppsReasons = [reason] }
            $0.step = .different
        }
        // The page it leads to leads with that reason.
        #expect(store.state.keptOtherAppsReasons == [reason])

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("other_apps_reason"), .answer: .string(reason.rawValue), .answerCount: .int(1),
                .isReplay: .bool(false),
            ])),
        ])
    }

    /// Several reasons are kept together, and the page after reads them back in the reason
    /// page's order however they were ticked.
    @Test("Continue keeps every reason ticked, which the different page reads in the page's order")
    func otherAppsReasonContinueKeepsEveryReason() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.otherAppsReasonPage(chosen: [.boring, .meaning])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.otherAppsReasons = [.boring, .meaning] }
            $0.step = .different
        }
        #expect(store.state.keptOtherAppsReasons == [.meaning, .boring])

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("other_apps_reason"), .answer: .string("meaning,boring"), .answerCount: .int(2),
                .isReplay: .bool(false),
            ])),
        ])
    }

    /// A reader who comes back to the page finds the reasons they ticked, ready to keep or change,
    /// and a change is theirs until they leave with Continue again - which keeps the new reasons
    /// in place of the old. The arrow before the page leads to the other-apps page, with the yes
    /// that put this page on the path still chosen.
    @Test("back to the other-apps-reason page finds the reasons ticked there, changed reasons replace them, and back from it is the other-apps page with its yes")
    func goingBackKeepsTheOtherAppsReason() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.otherAppsReasonPage(chosen: [.streak])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.otherAppsReasons = [.streak] }
            $0.step = .different
        }
        await store.send(.backTapped) {
            $0.step = .otherAppsReason
            $0.moveDirection = .back
        }
        #expect(store.state.otherAppsReason.chosen == [.streak])
        await store.send(.otherAppsReasonTapped(.boring)) {
            $0.otherAppsReason = OnboardingSelection([.streak, .boring])
            $0.companionNudge = 1
        }
        await store.send(.otherAppsReasonTapped(.streak)) {
            $0.otherAppsReason = OnboardingSelection([.boring])
            $0.companionNudge = 2
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.otherAppsReasons = [.boring] }
            $0.step = .different
            $0.moveDirection = .forward
        }
        // The page after it answers the new reason, not the old.
        #expect(store.state.keptOtherAppsReasons == [.boring])
        await store.send(.backTapped) {
            $0.step = .otherAppsReason
            $0.moveDirection = .back
        }
        await store.send(.backTapped) {
            $0.step = .otherApps
        }
        #expect(store.state.otherApps.chosenOption == .yes)

        await store.finish()
        // Each Continue that kept a reason reports; going back is the view's to report.
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("other_apps_reason"), .answer: .string("streak"), .answerCount: .int(1),
                .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("other_apps_reason"), .answer: .string("boring"), .answerCount: .int(1),
                .isReplay: .bool(false),
            ])),
        ])
    }

    /// The page is on the reader's path only after a yes, and the progress bar counts it only
    /// then. A reader who gave a reason, went back and answered no moves on past the page to the
    /// different page, the bar's count losing the page they no longer see; one who then answers
    /// yes again finds it back, with the reason they gave still chosen. Each page writes only its
    /// own answer, so the no leaves the reason in the answers - which is why the different page
    /// reads it only while the yes stands.
    @Test("the page is on the path after a yes and off it after a no, the bar's count following; a no leaves the reason kept")
    func otherAppsReasonFollowsTheYes() async throws {
        let recorder = RecordingAnalyticsProvider()
        let initial = Self.otherAppsReasonPage(chosen: [.meaning])
        reseat(&initial.$profile) { $0.otherAppsReasons = [.meaning] }
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        let onThePage = try #require(OnboardingFlow.progress(of: .otherAppsReason, on: store.state.path))
        #expect(onThePage.position == 10)
        #expect(onThePage.count == 20)

        await store.send(.backTapped) {
            $0.step = .otherApps
            $0.moveDirection = .back
        }
        await store.send(.otherAppsTapped(.no)) {
            $0.otherApps = OnboardingSelection([.no])
            $0.companionNudge = 1
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.triedOtherApps = .no }
            $0.step = .different
            $0.moveDirection = .forward
        }
        #expect(!store.state.path.contains(.otherAppsReason))
        let pastIt = try #require(OnboardingFlow.progress(of: .different, on: store.state.path))
        #expect(pastIt.position == 10)
        #expect(pastIt.count == 19)
        #expect(store.state.profile.otherAppsReasons == [.meaning])
        // The reason kept before the no does not lead the page after it.
        #expect(store.state.keptOtherAppsReasons == [])

        // The different page's arrow leads straight back to the other-apps page.
        await store.send(.backTapped) {
            $0.step = .otherApps
            $0.moveDirection = .back
        }
        await store.send(.otherAppsTapped(.yes)) {
            $0.otherApps = OnboardingSelection([.yes])
            $0.companionNudge = 2
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.triedOtherApps = .yes }
            $0.step = .otherAppsReason
            $0.moveDirection = .forward
        }
        #expect(store.state.otherAppsReason.chosen == [.meaning])
        let backOnIt = try #require(OnboardingFlow.progress(of: .otherAppsReason, on: store.state.path))
        #expect(backOnIt.position == 10)
        #expect(backOnIt.count == 20)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("other_apps"), .answer: .string("no"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("other_apps"), .answer: .string("yes"), .isReplay: .bool(false),
            ])),
        ])
    }

    /// Only the other-apps-reason page draws its rows, so a tap arriving anywhere else is stale -
    /// one landing as the page slid away - and changes nothing. The other-apps page is the page it
    /// would slide in over.
    @Test("a reason tapped off the other-apps-reason page changes nothing; not tracked")
    func otherAppsReasonTapOffThePageIsIgnored() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.otherAppsPage(chosen: .yes)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.otherAppsReasonTapped(.streak))

        await store.finish()
        #expect(!store.state.otherAppsReason.isAnswered)
        #expect(await recorder.commands == [])
    }

    /// A tour relaunched after its other-apps-reason page opens on the reason the reader kept,
    /// as the activity page opens on its answer; one relaunched before it opens with none.
    @Test("a tour opened on a profile holding reasons opens its page on them")
    func storedOtherAppsReasonIsTheReadersOwn() {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0.otherAppsReasons = [.effort, .forgot] }
        #expect(OnboardingFeature.State().otherAppsReason.chosen == [.effort, .forgot])

        $profile.withLock { $0.otherAppsReasons = nil }
        #expect(!OnboardingFeature.State().otherAppsReason.isAnswered)
    }

    /// The page's only forward control is its Continue, and it has no way past, so a stray
    /// Next or Not now is not a step and moves nobody.
    @Test("a stray Next or Not now on the other-apps-reason page moves nothing and reports nothing")
    func otherAppsReasonIgnoresOtherControls() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.otherAppsReasonPage(chosen: [.forgot])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped)
        await store.send(.skipTapped)

        await store.finish()
        #expect(store.state.step == .otherAppsReason)
        #expect(store.state.profile.otherAppsReasons == nil)
        #expect(await recorder.commands == [])
    }

    // MARK: - The different page

    /// The different page as the other-apps-reason page's Continue leaves it after a yes: the
    /// companion, a goal, an activity, two obstacles, the yes and `reasons` kept in the answers,
    /// and `name` kept - or none, for the page's no-name copy. Value-backed, so the answers
    /// written here reach no other test.
    fileprivate static func differentPage(
        reasons: Set<OnboardingProfile.OtherAppsReason>? = [.streak],
        name: String? = "Pip"
    ) -> OnboardingFeature.State {
        var state = Self.otherAppsReasonPage(chosen: reasons ?? [])
        reseat(&state.$profile) {
            $0.otherAppsReasons = reasons
            $0.companionName = name
        }
        state.step = .different
        return state
    }

    /// The different page as the other-apps page's Continue leaves it after a no: the question
    /// asked after a yes never came, so there is no reason to lead with. Value-backed, as above.
    fileprivate static func differentPageAfterANo() -> OnboardingFeature.State {
        var state = Self.otherAppsPage(chosen: .no)
        reseat(&state.$profile) { $0.triedOtherApps = .no }
        state.step = .different
        return state
    }

    /// The page takes no answer, so its Continue is the page's forward tap, reported as the
    /// how-it-helps page reports its own. It leads on to the source page, after a yes and after
    /// a no alike.
    @Test("Continue on the different page moves on to the source page; tracks onboarding_next_tapped with the page",
          arguments: [true, false])
    func differentContinueMovesOn(afterAYes: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let initial = afterAYes ? Self.differentPage() : Self.differentPageAfterANo()
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped) { $0.step = .source }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("different"), .isReplay: .bool(false)])),
        ])
    }

    /// Which pairs the page draws: every reason the reader gave first, then the first others in
    /// the page's order until there are three; and without one, the first three.
    @Test("the different page's pairs lead with the reader's reasons, topped up in order to three; the first three without one")
    func differentRowsLeadWithTheReason() {
        typealias Reason = OnboardingProfile.OtherAppsReason
        #expect(Reason.differentRows(leadingWith: [.streak]) == [.streak, .meaning, .forgot])
        #expect(Reason.differentRows(leadingWith: [.meaning]) == [.meaning, .streak, .forgot])
        #expect(Reason.differentRows(leadingWith: [.forgot]) == [.forgot, .streak, .meaning])
        #expect(Reason.differentRows(leadingWith: [.effort]) == [.effort, .streak, .meaning])
        #expect(Reason.differentRows(leadingWith: [.boring]) == [.boring, .streak, .meaning])
        #expect(Reason.differentRows(leadingWith: [.forgot, .boring]) == [.forgot, .boring, .streak])
        #expect(Reason.differentRows(leadingWith: [.meaning, .effort, .boring]) == [.meaning, .effort, .boring])
        #expect(Reason.differentRows(leadingWith: Reason.allCases) == Reason.allCases)
        #expect(Reason.differentRows(leadingWith: []) == [.streak, .meaning, .forgot])
    }

    /// The page reads the reason the other-apps-reason page kept, whichever it was, and the name
    /// the naming page kept - both from the answers, as the how-it-helps page reads its own.
    @Test("the different page leads with the reason the tour kept after a yes, under the name it kept",
          arguments: OnboardingProfile.OtherAppsReason.allCases)
    func differentReadsTheKeptReason(reason: OnboardingProfile.OtherAppsReason) {
        let state = Self.differentPage(reasons: [reason])
        #expect(state.keptOtherAppsReasons == [reason])
        #expect(state.keptCompanionName == "Pip")
    }

    /// Without a reason to answer the page leads with its first three: after a no, the question
    /// asking why was never shown. **A reason kept before a no does not lead it either.** Each
    /// page writes only its own answer, so a reader who gave a reason, went back and answered no
    /// keeps the reason in the answers, and the page must not answer it for somebody who has
    /// just said they never used another app. A yes with no reason kept - which the reason
    /// page's Continue never leaves - leads with nothing too. No name kept: the page says "your
    /// companion".
    @Test("after a no the different page has no reason to lead with, even one kept before the no; nor has a yes with none kept")
    func differentWithoutAReason() {
        #expect(Self.differentPageAfterANo().keptOtherAppsReasons == [])

        let changedToNo = Self.differentPage(reasons: [.effort])
        reseat(&changedToNo.$profile) { $0.triedOtherApps = .no }
        #expect(changedToNo.profile.otherAppsReasons == [.effort])
        #expect(changedToNo.keptOtherAppsReasons == [])

        #expect(Self.differentPage(reasons: nil).keptOtherAppsReasons == [])
        #expect(Self.differentPage(name: nil).keptCompanionName == nil)
    }

    /// Every new reader walks the page, and the bar counts it: "Step 11 of 20" after a yes and a
    /// reason, "Step 10 of 19" after a no.
    @Test("the different page is on the path after a yes and after a no, and the bar counts it")
    func differentIsOnEveryPath() throws {
        let afterAYes = try #require(OnboardingFlow.progress(of: .different, on: Self.differentPage().path))
        #expect(afterAYes.position == 11)
        #expect(afterAYes.count == 20)

        let afterANo = try #require(OnboardingFlow.progress(of: .different, on: Self.differentPageAfterANo().path))
        #expect(afterANo.position == 10)
        #expect(afterANo.count == 19)
    }

    /// The page draws the back arrow, which leads to the question before it on the reader's own
    /// path: the reason page after a yes, with the reason still chosen, and the other-apps page
    /// after a no, with the no still chosen. The arrival is the view's to report.
    @Test("back from the different page is the reason page after a yes and the other-apps page after a no; not tracked")
    func backFromTheDifferentPage() async {
        let recorder = RecordingAnalyticsProvider()
        let afterAYes = TestStore(initialState: Self.differentPage(reasons: [.forgot])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await afterAYes.send(.backTapped) {
            $0.step = .otherAppsReason
            $0.moveDirection = .back
        }
        #expect(afterAYes.state.otherAppsReason.chosen == [.forgot])
        await afterAYes.finish()

        let afterANo = TestStore(initialState: Self.differentPageAfterANo()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await afterANo.send(.backTapped) {
            $0.step = .otherApps
            $0.moveDirection = .back
        }
        #expect(afterANo.state.otherApps.chosenOption == .no)
        await afterANo.finish()

        #expect(await recorder.commands == [])
    }

    /// The page's Continue sends Next, since the page asks for nothing, so a question page's
    /// Continue arriving here, or a Not now, is not a step and moves nobody.
    @Test("a stray question-page Continue or Not now on the different page moves nothing and reports nothing")
    func differentIgnoresOtherControls() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.differentPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.send(.skipTapped)

        await store.finish()
        #expect(store.state.step == .different)
        #expect(await recorder.commands == [])
    }

    // MARK: - The source page

    /// The source page as the different page's Continue leaves it after a yes and a reason: the
    /// companion, its name, a goal, an activity, two obstacles, the yes and the streak kept in the
    /// answers, and `source` chosen. Value-backed, so the answers written here reach no other test.
    fileprivate static func sourcePage(chosen source: OnboardingProfile.Source? = nil) -> OnboardingFeature.State {
        var state = Self.differentPage()
        state.step = .source
        state.source = OnboardingSelection(source)
        return state
    }

    /// Nothing is chosen for the reader: a channel the app chose would credit the wrong one with
    /// bringing them, which is the one thing the answer exists to say. So the page opens with
    /// none, and its Continue - disabled on screen - moves nobody, keeps nothing and reports
    /// nothing until one is.
    @Test("the source page opens with nothing chosen, and Continue moves nobody until a source is")
    func sourceContinueWaitsForASource() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.sourcePage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(!store.state.source.isAnswered)

        await store.send(.continueTapped)

        await store.finish()
        #expect(store.state.step == .source)
        #expect(store.state.profile.source == nil)
        #expect(await recorder.commands == [])
    }

    /// One answer: another row tapped replaces the one chosen, and the chosen row tapped again
    /// stays chosen - there is no way to un-answer a question that takes one answer. Held on the
    /// page until Continue, and a tap reports nothing.
    @Test("tapping a source chooses it, another replaces it, and the chosen one tapped again stays chosen; nothing is kept or reported until Continue")
    func choosingWhereTheReaderHeard() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.sourcePage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.sourceTapped(.instagram)) {
            $0.source = OnboardingSelection([.instagram])
            $0.companionNudge = 1
        }
        await store.send(.sourceTapped(.appStore)) {
            $0.source = OnboardingSelection([.appStore])
            $0.companionNudge = 2
        }
        // No change, so the companion's disc does not hop.
        await store.send(.sourceTapped(.appStore))

        await store.finish()
        #expect(store.state.profile.source == nil)
        #expect(await recorder.commands == [])
    }

    /// Continue keeps the source and moves on to the placement page. It reports the question and
    /// the source by its stored value, since where somebody heard about an app is not data about
    /// their body, and no count, which on a page taking one answer would always be 1.
    @Test("Continue keeps the source and moves on to the placement page; reports the question and the source, with no count",
          arguments: OnboardingProfile.Source.allCases)
    func sourceContinueKeepsTheSource(source: OnboardingProfile.Source) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.sourcePage(chosen: source)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.source = source }
            $0.step = .placement
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("source"), .answer: .string(source.rawValue), .isReplay: .bool(false),
            ])),
        ])
    }

    /// A reader who comes back to the page finds the source they chose, ready to keep or change,
    /// and a change is theirs until they leave with Continue again - which keeps the new source in
    /// place of the old. The arrow before the page leads to the different page.
    @Test("back to the source page finds the source chosen there, a changed source replaces it, and back from it is the different page")
    func goingBackKeepsTheSource() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.sourcePage(chosen: .friend)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.source = .friend }
            $0.step = .placement
        }
        await store.send(.backTapped) {
            $0.step = .source
            $0.moveDirection = .back
        }
        #expect(store.state.source.chosenOption == .friend)
        await store.send(.sourceTapped(.x)) {
            $0.source = OnboardingSelection([.x])
            $0.companionNudge = 1
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.source = .x }
            $0.step = .placement
            $0.moveDirection = .forward
        }
        await store.send(.backTapped) {
            $0.step = .source
            $0.moveDirection = .back
        }
        await store.send(.backTapped) {
            $0.step = .different
        }

        await store.finish()
        // Each Continue that kept a source reports; going back is the view's to report.
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("source"), .answer: .string("friend"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("source"), .answer: .string("x"), .isReplay: .bool(false),
            ])),
        ])
    }

    /// Every new reader is asked, and the bar counts the page: "Step 12 of 20" after a yes and a
    /// reason, "Step 11 of 19" after a no. The Settings replay and a returning subscriber are asked
    /// nothing, so it is on neither of their paths.
    @Test("the source page is on the path after a yes and after a no, and the bar counts it; not on the replay's or a subscriber's")
    func sourceIsOnEveryNewReadersPath() throws {
        var afterAYes = Self.differentPage()
        afterAYes.step = .source
        let yes = try #require(OnboardingFlow.progress(of: .source, on: afterAYes.path))
        #expect(yes.position == 12)
        #expect(yes.count == 20)

        var afterANo = Self.differentPageAfterANo()
        afterANo.step = .source
        let no = try #require(OnboardingFlow.progress(of: .source, on: afterANo.path))
        #expect(no.position == 11)
        #expect(no.count == 19)

        #expect(!OnboardingFlow.path(isReplay: true).contains(.source))
        #expect(!OnboardingFlow.path(isReplay: false, isReturningSubscriber: true).contains(.source))
    }

    /// Only the source page draws its rows, so a tap arriving anywhere else is stale - one landing
    /// as the page slid away - and changes nothing. The different page is the page it would slide
    /// in over.
    @Test("a source tapped off the source page changes nothing; not tracked")
    func sourceTapOffThePageIsIgnored() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.differentPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.sourceTapped(.tiktok))

        await store.finish()
        #expect(!store.state.source.isAnswered)
        #expect(await recorder.commands == [])
    }

    /// A tour relaunched after its source page opens on the source the reader kept, as the
    /// activity page opens on its answer; one relaunched before it opens with none.
    @Test("a tour opened on a profile holding a source opens its page on it")
    func storedSourceIsTheReadersOwn() {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0.source = .appStore }
        #expect(OnboardingFeature.State().source.chosenOption == .appStore)

        $profile.withLock { $0.source = nil }
        #expect(!OnboardingFeature.State().source.isAnswered)
    }

    /// The page's only forward control is its Continue, and it has no way past, so a stray
    /// Next or Not now is not a step and moves nobody.
    @Test("a stray Next or Not now on the source page moves nothing and reports nothing")
    func sourceIgnoresOtherControls() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.sourcePage(chosen: .other)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped)
        await store.send(.skipTapped)

        await store.finish()
        #expect(store.state.step == .source)
        #expect(store.state.profile.source == nil)
        #expect(await recorder.commands == [])
    }

    /// The source is handed back on no page: it rides the tour's completion, as
    /// `acquisition_source`, so completion can be read per channel without person profiles. The
    /// Settings replay reports the answer its install gave, since where somebody heard about the
    /// app does not change, and `is_replay` already sets the replay apart. A tour that never
    /// reached the page - here, one whose answers hold no source - reports none, never a blank.
    @Test("the tour's completion carries where the reader heard about Pixfin, a replay's included, and nothing when the page never asked")
    func completionCarriesTheSource() async {
        let recorder = RecordingAnalyticsProvider()
        // Value-backed, so the answers written here reach no other test. A new reader's tour
        // ends on the commit page, its tank filled, the Settings replay's on the plan page.
        var answered = OnboardingFeature.State(startingOn: .commit)
        answered.$profile = Shared(value: OnboardingProfile(source: .x))
        answered.commitHold.isFull = true
        let newReader = TestStore(initialState: answered) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await newReader.send(.nextTapped)
        await newReader.receive(\.delegate.completed, OnboardingFeature.OnboardingResult(healthKitGranted: false))
        await newReader.finish()

        var replayed = OnboardingFeature.State(showsCloseButton: true)
        replayed.$profile = Shared(value: OnboardingProfile(source: .friend))
        replayed.step = .plan
        let replay = TestStore(initialState: replayed) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await replay.send(.continueTapped)
        await replay.receive(\.delegate.completed, OnboardingFeature.OnboardingResult(healthKitGranted: false))
        await replay.finish()

        var unasked = OnboardingFeature.State(startingOn: .commit)
        unasked.$profile = Shared(value: OnboardingProfile())
        unasked.commitHold.isFull = true
        let neverAsked = TestStore(initialState: unasked) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await neverAsked.send(.nextTapped)
        await neverAsked.receive(\.delegate.completed, OnboardingFeature.OnboardingResult(healthKitGranted: false))
        await neverAsked.finish()

        #expect(await recorder.commands == [
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(false), .acquisitionSource: .string("x"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(false), .acquisitionSource: .string("friend"), .isReplay: .bool(true),
            ])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(false), .isReplay: .bool(false),
            ])),
        ])
    }

    // MARK: - The placement page

    /// The placement page as the source page's Continue leaves it after a yes and a reason: the
    /// companion, its name, a goal, an activity, two obstacles, the yes, the streak and a source
    /// kept in the answers, the watch question answered `pairing`, and `ticked` ticked.
    /// Value-backed, so the answers written here reach no other test.
    fileprivate static func placementPage(
        ticked placements: Set<OnboardingProfile.Placement> = [],
        pairing: OnboardingFeature.WatchPairing = .notPaired
    ) -> OnboardingFeature.State {
        var state = Self.sourcePage(chosen: .tiktok)
        reseat(&state.$profile) { $0.source = .tiktok }
        state.step = .placement
        state.watchPairing = pairing
        state.placements = OnboardingSelection(placements)
        return state
    }

    /// Nothing is ticked for the reader: a place the app ticked would promise a how-to they never
    /// asked for. So the page opens with none, and its Continue - disabled on screen - moves
    /// nobody, keeps nothing and reports nothing until one is.
    @Test("the placement page opens with nothing ticked, and Continue moves nobody until a place is")
    func placementContinueWaitsForAPlace() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.placementPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(!store.state.offeredPlacements.isAnswered)

        await store.send(.continueTapped)

        await store.finish()
        #expect(store.state.step == .placement)
        #expect(store.state.profile.placements == nil)
        #expect(await recorder.commands == [])
    }

    /// Several answers: a row toggles, so ticks gather and a tick tapped again comes off. "Just in
    /// the app" contradicts every other row, so it stands alone - ticking it clears the rest, and
    /// ticking another clears it. Held on the page until Continue, and a tap reports nothing. And
    /// none of them hops the companion's disc: the page draws none, its picture being the
    /// companion already, so `companionNudge` stays where it was.
    @Test("places tick and untick, several at once; Just in the app stands alone, clearing the others and cleared by them; no disc hops, and nothing is kept or reported until Continue")
    func tickingPlaces() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.placementPage(pairing: .paired)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.placementTapped(.homeScreen)) { $0.placements = OnboardingSelection([.homeScreen]) }
        await store.send(.placementTapped(.watch)) { $0.placements = OnboardingSelection([.homeScreen, .watch]) }
        await store.send(.placementTapped(.homeScreen)) { $0.placements = OnboardingSelection([.watch]) }
        await store.send(.placementTapped(.appOnly)) { $0.placements = OnboardingSelection([.appOnly]) }
        await store.send(.placementTapped(.lockScreen)) { $0.placements = OnboardingSelection([.lockScreen]) }
        await store.send(.placementTapped(.lockScreen)) { $0.placements = OnboardingSelection() }

        await store.finish()
        #expect(store.state.profile.placements == nil)
        #expect(await recorder.commands == [])
    }

    /// Continue keeps the place and moves on to the Health page. Where somebody wants their
    /// companion to live is not data about their body, so the answer rides the event by its
    /// stored value, with the count a page taking several answers reports.
    @Test("Continue keeps a lone place and moves on to the Health page; reports the question, the place and a count of one",
          arguments: OnboardingProfile.Placement.allCases)
    func placementContinueKeepsAPlace(placement: OnboardingProfile.Placement) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.placementPage(ticked: [placement], pairing: .paired)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.placements = [placement] }
            $0.step = .healthKit
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("placement"), .answer: .string(placement.rawValue), .answerCount: .int(1),
                .isReplay: .bool(false),
            ])),
        ])
    }

    /// Several places are reported in the page's order however they were ticked, so one answer
    /// always reads the same.
    @Test("Continue with several places reports them in the page's order, with how many")
    func placementContinueReportsThePageOrder() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.placementPage(pairing: .paired)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.placementTapped(.watch)) { $0.placements = OnboardingSelection([.watch]) }
        await store.send(.placementTapped(.lockScreen)) { $0.placements = OnboardingSelection([.watch, .lockScreen]) }
        await store.send(.placementTapped(.homeScreen)) {
            $0.placements = OnboardingSelection([.watch, .lockScreen, .homeScreen])
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.placements = [.homeScreen, .lockScreen, .watch] }
            $0.step = .healthKit
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("placement"), .answer: .string("home_screen,lock_screen,watch"),
                .answerCount: .int(3), .isReplay: .bool(false),
            ])),
        ])
    }

    /// A reader who comes back to the page finds the places they ticked, ready to keep or change,
    /// and a change is theirs until they leave with Continue again - which keeps the new answer in
    /// place of the old. The arrow before the page leads to the source page.
    @Test("back to the placement page finds the places ticked there, a change replaces them, and back from it is the source page")
    func goingBackKeepsThePlaces() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.placementPage(ticked: [.lockScreen])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.placements = [.lockScreen] }
            $0.step = .healthKit
        }
        await store.send(.backTapped) {
            $0.step = .placement
            $0.moveDirection = .back
        }
        #expect(store.state.offeredPlacements.chosen == [.lockScreen])
        await store.send(.placementTapped(.homeScreen)) {
            $0.placements = OnboardingSelection([.lockScreen, .homeScreen])
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.placements = [.homeScreen, .lockScreen] }
            $0.step = .healthKit
            $0.moveDirection = .forward
        }
        await store.send(.backTapped) {
            $0.step = .placement
            $0.moveDirection = .back
        }
        await store.send(.backTapped) {
            $0.step = .source
        }

        await store.finish()
        // Each Continue that kept an answer reports; going back is the view's to report.
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("placement"), .answer: .string("lock_screen"), .answerCount: .int(1),
                .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("placement"), .answer: .string("home_screen,lock_screen"),
                .answerCount: .int(2), .isReplay: .bool(false),
            ])),
        ])
    }

    /// The Apple Watch's row is drawn only once the phone has said a watch is paired: a watch
    /// pictured for somebody who has none would be a promise the page cannot keep. So until then
    /// - the question not yet asked, still out, or answered no - the page offers three rows, and
    /// a tap on the watch, which it is not drawing, changes nothing.
    @Test("with no watch paired, or no answer yet, the page offers no watch, and a tap on one changes nothing; not tracked",
          arguments: [OnboardingFeature.WatchPairing.unknown, .asking, .notPaired])
    func noWatchRowWithoutAPairedWatch(pairing: OnboardingFeature.WatchPairing) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.placementPage(pairing: pairing)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(store.state.placementOptions == [.homeScreen, .lockScreen, .appOnly])

        await store.send(.placementTapped(.watch))

        await store.finish()
        #expect(!store.state.placements.isAnswered)
        #expect(await recorder.commands == [])
    }

    /// With a watch paired the page offers every row, the watch third, in the order the question
    /// lists them.
    @Test("with a watch paired the page offers all four rows, in the question's order")
    func watchRowWithAPairedWatch() {
        let state = Self.placementPage(pairing: .paired)
        #expect(state.placementOptions == [.homeScreen, .lockScreen, .watch, .appOnly])
        #expect(state.placementOptions == OnboardingProfile.Placement.allCases)
    }

    /// A tour relaunched on a phone whose watch has gone since the page was answered opens on the
    /// answers it kept, less the watch it can no longer offer: the tick is not drawn, does not
    /// enable Continue and is not kept again. A kept watch alone leaves the page unanswered.
    @Test("a watch kept on an earlier run, with no watch paired now, shows no tick and is not kept again; the rest of the answer is")
    func placementKeepsOnlyTheRowsOnOffer() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.placementPage(ticked: [.homeScreen, .watch])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(store.state.offeredPlacements.chosen == [.homeScreen])

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.placements = [.homeScreen] }
            $0.step = .healthKit
        }

        let watchOnly = Self.placementPage(ticked: [.watch])
        #expect(!watchOnly.offeredPlacements.isAnswered)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("placement"), .answer: .string("home_screen"), .answerCount: .int(1),
                .isReplay: .bool(false),
            ])),
        ])
    }

    /// Only the placement page draws its rows, so a tap arriving anywhere else is stale - one
    /// landing as the page slid away - and changes nothing. The source page is the page it would
    /// slide in over.
    @Test("a place tapped off the placement page changes nothing; not tracked")
    func placementTapOffThePageIsIgnored() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.sourcePage(chosen: .tiktok)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.placementTapped(.homeScreen))

        await store.finish()
        #expect(!store.state.placements.isAnswered)
        #expect(await recorder.commands == [])
    }

    /// A tour relaunched after its placement page opens on the places the reader kept, as the
    /// goal page opens on its goals; one relaunched before it opens with none.
    @Test("a tour opened on a profile holding places opens its page on them")
    func storedPlacementsAreTheReadersOwn() {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        $profile.withLock { $0.placements = [.homeScreen, .lockScreen] }
        #expect(OnboardingFeature.State().placements.chosen == [.homeScreen, .lockScreen])

        $profile.withLock { $0.placements = nil }
        #expect(!OnboardingFeature.State().placements.isAnswered)
    }

    /// The page's only forward control is its Continue, and it has no way past, so a stray Next or
    /// Not now is not a step and moves nobody.
    @Test("a stray Next or Not now on the placement page moves nothing and reports nothing")
    func placementIgnoresOtherControls() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.placementPage(ticked: [.homeScreen])) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped)
        await store.send(.skipTapped)

        await store.finish()
        #expect(store.state.step == .placement)
        #expect(store.state.profile.placements == nil)
        #expect(await recorder.commands == [])
    }

    /// Every new reader is asked, and the bar counts the page: "Step 13 of 20" after a yes and a
    /// reason, "Step 12 of 19" after a no. The Settings replay and a returning subscriber are asked
    /// nothing, so it is on neither of their paths.
    @Test("the placement page is on the path after a yes and after a no, and the bar counts it; not on the replay's or a subscriber's")
    func placementIsOnEveryNewReadersPath() throws {
        let afterAYes = Self.placementPage()
        let yes = try #require(OnboardingFlow.progress(of: .placement, on: afterAYes.path))
        #expect(yes.position == 13)
        #expect(yes.count == 20)

        var afterANo = Self.differentPageAfterANo()
        afterANo.step = .placement
        let no = try #require(OnboardingFlow.progress(of: .placement, on: afterANo.path))
        #expect(no.position == 12)
        #expect(no.count == 19)

        #expect(!OnboardingFlow.path(isReplay: true).contains(.placement))
        #expect(!OnboardingFlow.path(isReplay: false, isReturningSubscriber: true).contains(.placement))
    }

    /// Whether a watch is paired is asked at the meet page's Let's go, well clear of launch - the
    /// watch link's activation stalls a launch - and nine pages before the answer is needed. It is
    /// asked once: a reader who goes back to the meet page and on again asks nothing twice.
    @Test("Let's go asks once whether a watch is paired, and a paired watch puts the Apple Watch among the placement page's rows")
    func watchPairingIsAskedOnce() async {
        let sync = RecordingWatchSyncService(watchPaired: true)
        let store = TestStore(initialState: Self.meetPage(Self.jellyfish, name: "Pip")) {
            OnboardingFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.nextTapped) {
            $0.step = .goal
            $0.watchPairing = .asking
        }
        await store.receive(\.watchPairingResolved) { $0.watchPairing = .paired }
        #expect(store.state.placementOptions == OnboardingProfile.Placement.allCases)

        await store.send(.backTapped) {
            $0.step = .meet
            $0.moveDirection = .back
        }
        await store.send(.nextTapped) {
            $0.step = .goal
            $0.moveDirection = .forward
        }

        await store.finish()
        #expect(sync.calls == [.isWatchPaired])
    }

    /// The Settings replay and a returning subscriber never reach the meet page, so neither asks:
    /// their tours have no placement page for the answer to serve.
    @Test("the Settings replay's first page leads on without asking whether a watch is paired")
    func replayNeverAsksAboutAWatch() async {
        let sync = RecordingWatchSyncService(watchPaired: true)
        let store = TestStore(initialState: OnboardingFeature.State(showsCloseButton: true)) {
            OnboardingFeature()
        } withDependencies: {
            $0.watchSyncService = sync
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }

        await store.send(.nextTapped) { $0.step = .healthKit }

        await store.finish()
        #expect(store.state.watchPairing == .unknown)
        #expect(sync.calls == [])
    }

    // MARK: - The walk-time page

    /// The walk-time page as the Health page leaves it after a yes, a reason and a place: every
    /// answer before it kept, Health answered - steps readable, or not, which is the blocked
    /// state - and `walkTime` chosen. Value-backed, so the answers written here reach no other
    /// test.
    fileprivate static func walkTimePage(
        chosen walkTime: OnboardingProfile.WalkTime? = nil,
        connected: Bool = true
    ) -> OnboardingFeature.State {
        var state = Self.placementPage(ticked: [.homeScreen])
        reseat(&state.$profile) { $0.placements = [.homeScreen] }
        state.step = .walkTime
        state.healthKitConnected = connected
        state.healthKitAccessBlocked = !connected
        state.walkTime = walkTime
        return state
    }

    /// Nothing is chosen for the reader: a time the app chose would remind them at an hour they
    /// never gave. So the page opens with none, and its Continue - disabled on screen - moves
    /// nobody, keeps nothing, reads nothing and reports nothing until one is.
    @Test("the walk-time page opens with nothing chosen, and Continue moves nobody until a time of day is")
    func walkTimeContinueWaitsForAnAnswer() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.walkTimePage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(!store.state.walkTimeSelection.isAnswered)

        await store.send(.continueTapped)

        await store.finish()
        #expect(store.state.step == .walkTime)
        #expect(store.state.profile.walkTime == nil)
        #expect(await recorder.commands == [])
    }

    /// One answer, and a time with it. A tap chooses a row at the time it suggests, which is where
    /// its picker opens; another row replaces the answer at its own suggestion, and "It changes
    /// day to day" holds no time at all. The chosen row tapped again keeps the time the reader set
    /// on its picker rather than putting the suggestion back. Held on the page until Continue, and
    /// a tap reports nothing. Every change hops the companion's disc, the picker's included, and
    /// the chosen row tapped again, which changes nothing, does not.
    @Test("a tap chooses a row at its suggested time, another replaces it at its own, and the chosen one tapped again keeps the time set on its picker and hops no disc; nothing is kept or reported until Continue")
    func choosingAWalkTime() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.walkTimePage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.walkTimeTapped(.morning)) {
            $0.walkTime = OnboardingProfile.WalkTime(option: .morning, hour: 8, minute: 0)
            $0.companionNudge = 1
        }
        await store.send(.walkTimeChanged(hour: 7, minute: 15)) {
            $0.walkTime = OnboardingProfile.WalkTime(option: .morning, hour: 7, minute: 15)
            $0.companionNudge = 2
        }
        await store.send(.walkTimeTapped(.morning))
        await store.send(.walkTimeTapped(.evening)) {
            $0.walkTime = OnboardingProfile.WalkTime(option: .evening, hour: 19, minute: 30)
            $0.companionNudge = 3
        }
        await store.send(.walkTimeTapped(.varies)) {
            $0.walkTime = OnboardingProfile.WalkTime(option: .varies)
            $0.companionNudge = 4
        }
        await store.send(.walkTimeTapped(.afterWork)) {
            $0.walkTime = OnboardingProfile.WalkTime(option: .afterWork, hour: 17, minute: 30)
            $0.companionNudge = 5
        }
        #expect(store.state.walkTimeSelection.chosenOption == .afterWork)

        await store.finish()
        #expect(store.state.profile.walkTime == nil)
        #expect(await recorder.commands == [])
    }

    /// Only the chosen row draws the picker, and only a row with a time, so a time arriving with
    /// nothing chosen, on "It changes day to day", or outside a clock's range is stale, and
    /// changes nothing. The picker hands a time over as its wheel settles, so the companion's disc
    /// hops once for each time it settles on, and not for the one it already holds.
    @Test("the picker moves the chosen row's time, hopping the disc once per time it settles on, and a time with no row to move, one no clock shows or the one it holds changes nothing; not tracked")
    func movingTheWalkTime() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.walkTimePage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.walkTimeChanged(hour: 9, minute: 0))
        await store.send(.walkTimeTapped(.varies)) {
            $0.walkTime = OnboardingProfile.WalkTime(option: .varies)
            $0.companionNudge = 1
        }
        await store.send(.walkTimeChanged(hour: 9, minute: 0))
        await store.send(.walkTimeTapped(.lunch)) {
            $0.walkTime = OnboardingProfile.WalkTime(option: .lunch, hour: 12, minute: 30)
            $0.companionNudge = 2
        }
        await store.send(.walkTimeChanged(hour: 24, minute: 0))
        await store.send(.walkTimeChanged(hour: 12, minute: 60))
        await store.send(.walkTimeChanged(hour: 12, minute: 45)) {
            $0.walkTime = OnboardingProfile.WalkTime(option: .lunch, hour: 12, minute: 45)
            $0.companionNudge = 3
        }
        // Settling on the time it already holds is no change.
        await store.send(.walkTimeChanged(hour: 12, minute: 45))

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// Without step access nothing is read on the way to the reminders page - a denied read
    /// answers zero, which the picture would draw as the reader's own count - so the picture keeps
    /// its stand-in number.
    @Test("without step access the reminders page reads no steps for its picture")
    func remindersPageWithoutStepAccessReadsNoSteps() async {
        let walkTime = OnboardingProfile.WalkTime(option: .lunch, hour: 13, minute: 0)
        let store = TestStore(initialState: Self.walkTimePage(chosen: walkTime, connected: false)) {
            OnboardingFeature()
        } withDependencies: {
            // Any Health call fails the test.
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = StubNotificationsService(status: .notDetermined)
            $0.locationService = StubLocationService()
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [])
        }
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.continueTapped)
        await store.receive(\.weatherLoaded)
        await store.send(.continueTapped)
        await store.receive(\.remindersLoaded)
        await store.finish()

        #expect(store.state.step == .reminders)
        #expect(store.state.todaySteps == nil)
    }

    /// Continue after a time keeps the answer - the option, and the time the picker holds - and
    /// moves on to the reminders page, which never arrives without knowing what it can offer:
    /// whether notifications are allowed is read first, and the tour moves when the read lands.
    /// When somebody can walk is not data about their body, so the option rides the event by its
    /// stored value; the time is theirs, and never does.
    @Test("Continue after a time keeps the option and its time, reads whether notifications are allowed and moves on to the reminders page; reports the question and the option, never the time",
          arguments: OnboardingProfile.WalkTime.Option.allCases.filter { $0 != .varies })
    func walkTimeContinueKeepsTheAnswer(option: OnboardingProfile.WalkTime.Option) async throws {
        let recorder = RecordingAnalyticsProvider()
        // A time row's picker moved off its suggestion, so the time kept is the reader's own.
        let walkTime = try #require(OnboardingProfile.WalkTime.suggested(option).at(hour: 6, minute: 45))
        let health = StubHealthKitService(cumulativeStepsValue: 2_340)
        let store = TestStore(initialState: Self.walkTimePage(chosen: walkTime)) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = StubLocationService()
            // Today's steps are read on the way to the reminders page, for its picture; the week is
            // read later, on the way off it (`requestedWindows` stays empty).
            $0.healthKitService = health
            $0.notificationsService = StubNotificationsService(status: .notDetermined)
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.walkTime = walkTime }
            $0.isLoadingLocation = true
        }
        // Location is already allowed, so the weather page's Continue moves on with no prompt.
        await store.receive(\.weatherLoaded) {
            $0.isLoadingLocation = false
            $0.locationAuthorization = .allowed
            $0.step = .weather
        }
        await store.send(.continueTapped) {
            $0.locationGranted = true
            $0.isLoadingNotifications = true
        }
        await store.receive(\.remindersLoaded) {
            $0.isLoadingNotifications = false
            $0.notificationAuthorization = .notDetermined
            $0.todaySteps = 2_340
            $0.step = .reminders
        }
        #expect(health.requestedWindows.value.isEmpty)
        // The reminder the page offers is at the reader's own time.
        #expect(store.state.keptWalkTimeOfDay?.hour == 6)
        #expect(store.state.keptWalkTimeOfDay?.minute == 45)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("walk_time"), .answer: .string(option.rawValue), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingLocationContinued, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// "It changes day to day" keeps no time, so there is nothing to remind the reader at and no
    /// reminders page on their path: Continue asks nothing about notifications and opens the
    /// loader at once, with no reminder row, reading the reader's week while its rows tick. The
    /// loader moves on to the plan page by itself, the read landed.
    @Test("Continue after \"It changes day to day\" asks nothing about notifications and opens the loader, which reads the week and moves on to the plan page")
    func walkTimeVariesLeadsToThePlan() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = TestStore(initialState: Self.walkTimePage(chosen: .suggested(.varies))) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = StubLocationService()
            $0.healthKitService = StubHealthKitService(dailyStepsValue: Self.ordinaryWeek)
            // No reminder to set, so nothing is asked about notifications: any call fails the test.
            $0.notificationsService = UnimplementedNotificationsService()
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.walkTime = .suggested(.varies) }
            $0.isLoadingLocation = true
        }
        // Location is already allowed, so the weather page's Continue moves on with no prompt.
        await store.receive(\.weatherLoaded) {
            $0.isLoadingLocation = false
            $0.locationAuthorization = .allowed
            $0.step = .weather
        }
        await store.send(.continueTapped) {
            $0.locationGranted = true
            $0.planLoader = OnboardingFeature.PlanLoader(rows: [.health, .pace, .goal, .tank])
            $0.isLoadingPace = true
            $0.step = .building
        }
        let pace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
            $0.stepPace = pace
        }
        await Self.walkThePlanLoader(store, on: clock)
        #expect(store.state.planContent == .week(pace))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("walk_time"), .answer: .string("varies"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingLocationContinued, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// With nothing readable - Health declined, or never answered - the page's Continue asks
    /// nothing of Health: after "It changes day to day" the loader it opens has no Health row and
    /// reads nothing, and leads on to the plan page's ask, whose Not now is the rest of the way
    /// out. After a time the reminders page comes first, and leaving it reads nothing either
    /// (`remindersLeaveWithoutStepsReadsNothing`).
    @Test("with nothing readable, Continue opens a loader with no Health row, which reads nothing and leads on to the plan page's ask")
    func walkTimeContinueWithoutStepsReadsNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = TestStore(initialState: Self.walkTimePage(chosen: .suggested(.varies), connected: false)) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = StubLocationService()
            // Nothing is readable, so nothing is asked of Health: any call fails the test.
            $0.healthKitService = UnimplementedHealthKitService()
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.walkTime = .suggested(.varies) }
            $0.isLoadingLocation = true
        }
        // Location is already allowed, so the weather page's Continue moves on with no prompt.
        await store.receive(\.weatherLoaded) {
            $0.isLoadingLocation = false
            $0.locationAuthorization = .allowed
            $0.step = .weather
        }
        await store.send(.continueTapped) {
            $0.locationGranted = true
            $0.planLoader = OnboardingFeature.PlanLoader(rows: [.pace, .goal, .tank])
            $0.isLoadingPace = true
            $0.step = .building
        }
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
        }
        await Self.walkThePlanLoader(store, on: clock)
        #expect(store.state.planContent == .noSteps)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("walk_time"), .answer: .string("varies"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingLocationContinued, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// The read after Continue - whether location is allowed, for the weather page - moves the
    /// tour by itself when it lands, with the answer already kept. So until then the page holds still:
    /// its Continue cannot start a second read, its rows and picker cannot change an answer the
    /// page is leaving with, and its back arrow cannot take the reader away from under the read.
    /// None of it is reported.
    @Test("while the page's read is out, its Continue, rows, picker and back arrow change nothing and report nothing")
    func walkTimeHoldsStillWhileReading() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.walkTimePage(chosen: .suggested(.lunch))
        reseat(&initial.$profile) { $0.walkTime = .suggested(.lunch) }
        initial.isLoadingLocation = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.locationService = UnimplementedLocationService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.send(.walkTimeTapped(.evening))
        await store.send(.walkTimeChanged(hour: 13, minute: 0))
        await store.send(.backTapped)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// Back from the page is the Health page, and it keeps what Health answered: connected, whose
    /// Continue leads on with no second sheet, or blocked, whose Not now does. Either way the
    /// reader comes back to the walk-time page with the answer they chose still chosen, at the
    /// time they set.
    @Test("back from the walk-time page is the Health page, still answered, and its way on returns to the page with the answer still chosen",
          arguments: [true, false])
    func walkTimeBackToHealthAndOnAgain(connected: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let chosen = OnboardingProfile.WalkTime(option: .evening, hour: 20, minute: 15)
        let store = TestStore(initialState: Self.walkTimePage(chosen: chosen, connected: connected)) {
            OnboardingFeature()
        } withDependencies: {
            // No sheet and no read on the way back or on again: any call fails the test.
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.backTapped) {
            $0.step = .healthKit
            $0.moveDirection = .back
        }
        #expect(store.state.healthKitConnected == connected)
        #expect(store.state.healthKitAccessBlocked == !connected)
        let wayOn: OnboardingFeature.Action = connected ? .continueTapped : .skipTapped
        await store.send(wayOn) {
            $0.step = .walkTime
            $0.moveDirection = .forward
        }
        #expect(store.state.walkTime == chosen)

        await store.finish()
        // Health's own way on reports itself, as it does on the way forward the first time.
        let reported: AnalyticsCommand = connected
            ? .track(.init(id: .onboardingHealthKitContinued, properties: [.isReplay: .bool(false)]))
            : .track(.init(id: .onboardingHealthKitSkipped, properties: [
                .step: .string("health_kit"), .isReplay: .bool(false),
            ]))
        #expect(await recorder.commands == [reported])
    }

    /// Only the walk-time page draws its rows and its picker, so a tap or a time arriving anywhere
    /// else is stale - one landing as the page slid away - and changes nothing. The Health page is
    /// the page it slides in over, and the reminders page and the loader the ones it slides away
    /// to; the plan page is where the tour goes after that.
    @Test("a row or a time arriving off the walk-time page changes nothing; not tracked",
          arguments: [OnboardingFeature.Step.healthKit, .weather, .reminders, .building, .plan])
    func walkTimeOffThePageIsIgnored(step: OnboardingFeature.Step) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.walkTimePage(chosen: .suggested(.lunch))
        initial.step = step
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.walkTimeTapped(.morning))
        await store.send(.walkTimeChanged(hour: 13, minute: 0))

        await store.finish()
        #expect(store.state.walkTime == OnboardingProfile.WalkTime.suggested(.lunch))
        #expect(await recorder.commands == [])
    }

    /// A tour relaunched after its walk-time page opens on the answer the reader kept, the time
    /// with it, as the goal page opens on its goals; one relaunched before it opens with none.
    @Test("a tour opened on a profile holding a walk time opens its page on it")
    func storedWalkTimeIsTheReadersOwn() {
        @Shared(.onboardingProfile) var profile: OnboardingProfile
        let kept = OnboardingProfile.WalkTime(option: .afterWork, hour: 18, minute: 5)
        $profile.withLock { $0.walkTime = kept }
        #expect(OnboardingFeature.State().walkTime == kept)
        #expect(OnboardingFeature.State().walkTimeSelection.chosenOption == .afterWork)

        $profile.withLock { $0.walkTime = nil }
        #expect(OnboardingFeature.State().walkTime == nil)
        #expect(!OnboardingFeature.State().walkTimeSelection.isAnswered)
    }

    /// The page's only forward control is its Continue, and it has no way past, so a stray Next or
    /// Not now is not a step and moves nobody.
    @Test("a stray Next or Not now on the walk-time page moves nothing and reports nothing")
    func walkTimeIgnoresOtherControls() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.walkTimePage(chosen: .suggested(.morning))) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped)
        await store.send(.skipTapped)

        await store.finish()
        #expect(store.state.step == .walkTime)
        #expect(store.state.profile.walkTime == nil)
        #expect(await recorder.commands == [])
    }

    /// Every new reader is asked, whatever Health answered, and the bar counts the page: "Step 15
    /// of 20" after a yes and a reason, "Step 14 of 19" after a no - one more on each once a time
    /// is kept, for the reminders page it puts on the path (`remindersIsOnThePathAfterATime`).
    /// The Settings replay and a returning subscriber are asked nothing, so it is on neither of
    /// their paths: the replay's plan follows Health directly, and Health is a subscriber's last
    /// page.
    @Test("the walk-time page is on the path after a yes and after a no, and the bar counts it; not on the replay's or a subscriber's")
    func walkTimeIsOnEveryNewReadersPath() throws {
        let afterAYes = Self.walkTimePage()
        let yes = try #require(OnboardingFlow.progress(of: .walkTime, on: afterAYes.path))
        #expect(yes.position == 15)
        #expect(yes.count == 20)

        var afterANo = Self.differentPageAfterANo()
        afterANo.step = .walkTime
        let no = try #require(OnboardingFlow.progress(of: .walkTime, on: afterANo.path))
        #expect(no.position == 14)
        #expect(no.count == 19)

        #expect(!OnboardingFlow.path(isReplay: true).contains(.walkTime))
        #expect(!OnboardingFlow.path(isReplay: false, isReturningSubscriber: true).contains(.walkTime))
    }

    // MARK: - The weather page

    /// The weather page as the walk-time page's Continue leaves it: every answer before it kept,
    /// Health answered, a time kept - lunch moved to 13:00, which puts the reminders page after
    /// it - and whether location is allowed read. Value-backed, answers and schedule both, so
    /// what these tests write reaches no other test.
    fileprivate static func weatherPage(
        _ authorization: LocationAuthorization? = .notDetermined,
        connected: Bool = true
    ) -> OnboardingFeature.State {
        let walkTime = OnboardingProfile.WalkTime(option: .lunch, hour: 13, minute: 0)
        var state = Self.walkTimePage(chosen: walkTime, connected: connected)
        reseat(&state.$profile) { $0.walkTime = walkTime }
        state.$reminderSchedule = Shared(value: [])
        state.locationAuthorization = authorization
        state.step = .weather
        return state
    }

    /// The reminders page arriving after the weather page, with notifications never asked and
    /// today's 2,340 steps read for its picture.
    fileprivate static func arriveOnTheRemindersPage(_ store: TestStoreOf<OnboardingFeature>) async {
        await store.receive(\.remindersLoaded) {
            $0.isLoadingNotifications = false
            $0.notificationAuthorization = .notDetermined
            $0.todaySteps = 2_340
            $0.step = .reminders
        }
    }

    /// Never asked: Continue is the page's one control, and it presents the system prompt with
    /// nothing in front of it. Allowed, the tour leads on - here to the reminders page, a time
    /// being kept - and nothing about the location itself is reported, only that it was allowed.
    @Test("never asked: Continue presents the location prompt, and allowed leads on to the reminders page; tracks prompted, resolved(true)")
    func weatherPromptAllowedLeadsOn() async {
        let recorder = RecordingAnalyticsProvider()
        let location = StubLocationService(status: .notDetermined, answer: .allowed)
        let store = TestStore(initialState: Self.weatherPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = location
            $0.notificationsService = StubNotificationsService(status: .notDetermined)
            $0.healthKitService = StubHealthKitService(cumulativeStepsValue: 2_340)
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.isRequestingLocation = true
        }
        await store.receive(\.locationAuthResponse.success) {
            $0.isRequestingLocation = false
            $0.locationGranted = true
            $0.isLoadingNotifications = true
        }
        await Self.arriveOnTheRemindersPage(store)

        await store.finish()
        #expect(location.requests.value == 1)
        #expect(store.state.makeResult().locationGranted == true)
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingLocationPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingLocationResolved, properties: [.granted: .bool(true), .isReplay: .bool(false)])),
        ])
    }

    /// Declined in the prompt - or restricted, which the reader may not be able to change - the
    /// reader stays: the page now offers Pixfin's Settings page and Not now, since iOS will not
    /// ask again. Nothing is decided yet, so the completion would carry no answer.
    @Test("declined or restricted in the prompt: the reader stays on the page, now offering Settings and Not now; tracks prompted, resolved(false)",
          arguments: [LocationAuthorization.denied, .restricted])
    func weatherPromptDeclinedStays(answer: LocationAuthorization) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.weatherPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = StubLocationService(status: .notDetermined, answer: answer)
            $0.notificationsService = UnimplementedNotificationsService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.isRequestingLocation = true
        }
        await store.receive(\.locationAuthResponse.success) {
            $0.isRequestingLocation = false
            $0.locationAuthorization = answer
        }

        await store.finish()
        #expect(store.state.step == .weather)
        #expect(store.state.locationGranted == nil)
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingLocationPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingLocationResolved, properties: [.granted: .bool(false), .isReplay: .bool(false)])),
        ])
    }

    /// Allowed before the page - a reinstall that kept the grant, or the Settings replay - so
    /// there is nothing to ask: Continue presents nothing and leads on.
    @Test("allowed before the page: Continue presents nothing and leads on; tracks continued")
    func weatherAlreadyAllowedLeadsOn() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.weatherPage(.allowed)) {
            OnboardingFeature()
        } withDependencies: {
            // Nothing is asked: any call fails the test.
            $0.locationService = UnimplementedLocationService()
            $0.notificationsService = StubNotificationsService(status: .notDetermined)
            $0.healthKitService = StubHealthKitService(cumulativeStepsValue: 2_340)
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.locationGranted = true
            $0.isLoadingNotifications = true
        }
        await Self.arriveOnTheRemindersPage(store)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingLocationContinued, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// The page never arrives without knowing what it can offer: the walk-time page's Continue
    /// reads whether location is allowed, and the tour moves when the read lands. Declined before
    /// the page, it arrives offering Settings and Not now, and a stray Continue asks iOS for a
    /// prompt it will not show again - so it asks nothing, moves nobody and reports nothing.
    @Test("declined before the page: it arrives offering Settings, and a stray Continue asks nothing and reports nothing",
          arguments: [LocationAuthorization.denied, .restricted])
    func weatherDeclinedBeforeThePage(standing: LocationAuthorization) async {
        let recorder = RecordingAnalyticsProvider()
        let location = StubLocationService(status: standing)
        let walkTime = OnboardingProfile.WalkTime(option: .lunch, hour: 13, minute: 0)
        let store = TestStore(initialState: Self.walkTimePage(chosen: walkTime)) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = location
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.walkTime = walkTime }
            $0.isLoadingLocation = true
        }
        await store.receive(\.weatherLoaded) {
            $0.isLoadingLocation = false
            $0.locationAuthorization = standing
            $0.step = .weather
        }
        await store.send(.continueTapped)

        await store.finish()
        #expect(location.requests.value == 0)
        #expect(store.state.step == .weather)
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("walk_time"), .answer: .string("lunch"), .isReplay: .bool(false),
            ])),
        ])
    }

    /// A request that cannot be made at all - Location Services off for the whole device, where
    /// iOS shows its own alert and reports nothing - never blocks the tour: it leads on with
    /// location off, and the event carries a code so a failure never reads as a reader who said no.
    @Test("a request that throws leads on with location off; tracks resolved(false) with the error's code",
          arguments: [true, false])
    func weatherRequestThrowsLeadsOn(servicesDisabled: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let error: any Error & Sendable = servicesDisabled
            ? LocationServiceError.servicesDisabled as any Error & Sendable
            : StubError.boom as any Error & Sendable
        let store = TestStore(initialState: Self.weatherPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = StubLocationService(status: .notDetermined, requestError: error)
            $0.notificationsService = StubNotificationsService(status: .notDetermined)
            $0.healthKitService = StubHealthKitService(cumulativeStepsValue: 2_340)
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.isRequestingLocation = true
        }
        await store.receive(\.locationAuthResponse.failure) {
            $0.isRequestingLocation = false
            $0.locationGranted = false
            $0.isLoadingNotifications = true
        }
        await Self.arriveOnTheRemindersPage(store)

        await store.finish()
        let code = OnboardingFeature.locationFailureCode(for: error)
        if servicesDisabled { #expect(code == "services_disabled") }
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingLocationPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingLocationResolved, properties: [
                .granted: .bool(false), .errorCode: .string(code), .isReplay: .bool(false),
            ])),
        ])
    }

    /// Open Settings, drawn once iOS has declined, opens Pixfin's page in iOS Settings and moves
    /// nobody: the reader's return is what decides, re-read on the way back.
    @Test("Open Settings opens Pixfin's page in iOS Settings and moves nobody; tracks settings_opened",
          arguments: [LocationAuthorization.denied, .restricted])
    func weatherOpenSettings(standing: LocationAuthorization) async {
        let recorder = RecordingAnalyticsProvider()
        let opened = LockIsolated<[URL]>([])
        let store = TestStore(initialState: Self.weatherPage(standing)) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = UnimplementedLocationService()
            $0.openURL = OpenURLEffect { url in
                opened.withValue { $0.append(url) }
                return true
            }
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.openLocationSettingsTapped)

        await store.finish()
        #expect(opened.value.count == 1)
        #expect(store.state.step == .weather)
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingLocationSettingsOpened, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// Not now beside Open Settings is the way past, which keeps the page from being a lock: it
    /// leads on with location off, and the completion says so.
    @Test("Not now on the declined page leads on with location off; tracks skipped",
          arguments: [LocationAuthorization.denied, .restricted])
    func weatherNotNowLeadsOn(standing: LocationAuthorization) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.weatherPage(standing)) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = UnimplementedLocationService()
            $0.notificationsService = StubNotificationsService(status: .notDetermined)
            $0.healthKitService = StubHealthKitService(cumulativeStepsValue: 2_340)
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.skipTapped) {
            $0.locationGranted = false
            $0.isLoadingNotifications = true
        }
        await Self.arriveOnTheRemindersPage(store)

        await store.finish()
        #expect(store.state.makeResult().locationGranted == false)
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingLocationSkipped, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// Back in the foreground while the page offers Settings: whether location is allowed is read
    /// again, after Health's probe. Turned on, the tour leads on; still off, the reader stays,
    /// and Not now is still the way past. Neither is reported: the completion says what the
    /// reader decided.
    @Test("a return to the foreground re-reads location: turned on leads on, still off stays; not tracked",
          arguments: [true, false])
    func weatherForegroundReRead(turnedOn: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let location = StubLocationService(status: .denied)
        let store = TestStore(initialState: Self.weatherPage(.denied)) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = location
            $0.notificationsService = StubNotificationsService(status: .notDetermined)
            // Readable, as the page found it: the probe changes nothing.
            $0.healthKitService = StubHealthKitService(cumulativeStepsValue: 2_340)
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        if turnedOn { location.status.setValue(.allowed) }
        await store.send(.refreshPermissionStatus)
        await store.receive(\.permissionStatusResolved)
        if turnedOn {
            await store.receive(\.locationStatusRefreshed) {
                $0.locationGranted = true
                $0.isLoadingNotifications = true
            }
            await Self.arriveOnTheRemindersPage(store)
        } else {
            await store.receive(\.locationStatusRefreshed)
            #expect(store.state.step == .weather)
        }

        await store.finish()
        #expect(location.requests.value == 0)
        #expect(await recorder.commands == [])
    }

    /// The re-read is for a page offering Settings and nothing else: a return to the foreground
    /// with the prompt still to show, or with the prompt up - which takes the app inactive and
    /// back by itself - reads Health as every return does, and asks nothing about location.
    @Test("a return to the foreground with the prompt still to show, or up, asks nothing about location",
          arguments: [false, true])
    func weatherForegroundIgnoredWhenNotDeclined(promptUp: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.weatherPage(promptUp ? .denied : .notDetermined)
        initial.isRequestingLocation = promptUp
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = UnimplementedLocationService()
            $0.healthKitService = StubHealthKitService(cumulativeStepsValue: 2_340)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshPermissionStatus)
        await store.receive(\.permissionStatusResolved)

        await store.finish()
        #expect(store.state.step == .weather)
        #expect(await recorder.commands == [])
    }

    /// In the Settings replay the weather page follows Health, and Health's answer is noted in
    /// the update that lands on the weather page, so the Health page does not swap its buttons in
    /// front of the reader before it slides away.
    @Test("in the Settings replay, Health's answer leads on to the weather page, noted only as it arrives; tracks prompted, resolved")
    func replayHealthAnswerLeadsToTheWeatherPage() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(showsCloseButton: true)
        initial.step = .healthKit
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(false))
            $0.locationService = StubLocationService(status: .notDetermined)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isLoadingLocation = true
        }
        await store.receive(\.weatherLoaded) {
            $0.isLoadingLocation = false
            $0.locationAuthorization = .notDetermined
            $0.isRequestingPermission = false
            $0.healthKitAccessBlocked = true
            $0.step = .weather
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingHealthKitPrompted, properties: [.isReplay: .bool(true)])),
            .track(.init(id: .onboardingHealthKitResolved, properties: [.granted: .bool(false), .isReplay: .bool(true)])),
        ])
    }

    /// While the prompt is up, or the read onto the page is out, each leads on by itself: the
    /// page's Continue cannot ask twice, and its back arrow cannot take the reader from under it.
    @Test("while the prompt is up, Continue and the back arrow change nothing and report nothing")
    func weatherHoldsStillWhileAsking() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.weatherPage()
        initial.isRequestingLocation = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = UnimplementedLocationService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.send(.backTapped)

        await store.finish()
        #expect(store.state.step == .weather)
        #expect(await recorder.commands == [])
    }

    /// Only the declined state draws Open Settings and Not now, and the page has no Next, so each
    /// arriving where the page does not draw it is stale: it asks nothing and moves nobody.
    @Test("a Next, or a Not now or Open Settings the page does not draw, moves nothing and reports nothing",
          arguments: [LocationAuthorization.notDetermined, .allowed])
    func weatherIgnoresOtherControls(authorization: LocationAuthorization) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.weatherPage(authorization)) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = UnimplementedLocationService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped)
        await store.send(.skipTapped)
        await store.send(.openLocationSettingsTapped)

        await store.finish()
        #expect(store.state.step == .weather)
        #expect(store.state.locationGranted == nil)
        #expect(await recorder.commands == [])
    }

    /// Each of the page's answers lands where it was asked, so one landing anywhere else is stale:
    /// it moves nobody, decides nothing and reports nothing, and Open Settings opens nothing.
    @Test("an answer or a control of the weather page arriving on another page moves nobody; not tracked",
          arguments: [OnboardingFeature.Step.reminders, .building, .plan])
    func weatherOffThePageIsIgnored(step: OnboardingFeature.Step) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.weatherPage(.denied)
        initial.step = step
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = UnimplementedLocationService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.openLocationSettingsTapped)
        await store.send(.locationAuthResponse(.success(.allowed)))
        await store.send(.locationAuthResponse(.failure(StubError.boom)))
        await store.send(.locationStatusRefreshed(.allowed))
        await store.send(.weatherLoaded(.allowed)) {
            $0.locationAuthorization = .allowed
        }

        await store.finish()
        #expect(store.state.step == step)
        #expect(store.state.locationGranted == nil)
        #expect(await recorder.commands == [])
    }

    /// The completion carries the weather page's answer, a Not now included, and never anything
    /// read from a location: none is read.
    @Test("the completion carries location_granted where the weather page was left")
    func completionCarriesTheLocationAnswer() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .commit)
        initial.$profile = Shared(value: OnboardingProfile())
        initial.commitHold.isFull = true
        initial.locationGranted = false
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped)
        await store.receive(\.delegate.completed, OnboardingFeature.OnboardingResult(healthKitGranted: false, locationGranted: false))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(false), .locationGranted: .bool(false), .isReplay: .bool(false),
            ])),
        ])
    }

    // MARK: - The reminders page

    /// The reminders page as the walk-time page's Continue leaves it: every answer before it
    /// kept, Health answered - steps readable, or not, which is the blocked state - a time of day
    /// kept, lunch moved to 13:00 on its picker, and whether notifications are allowed read.
    /// Value-backed, answers and schedule both, so what these tests write reaches no other test.
    fileprivate static func remindersPage(
        _ authorization: NotificationAuthorization = .notDetermined,
        connected: Bool = true,
        schedule: [WalkReminder] = []
    ) -> OnboardingFeature.State {
        let walkTime = OnboardingProfile.WalkTime(option: .lunch, hour: 13, minute: 0)
        var state = Self.walkTimePage(chosen: walkTime, connected: connected)
        reseat(&state.$profile) { $0.walkTime = walkTime }
        state.$reminderSchedule = Shared(value: schedule)
        state.notificationAuthorization = authorization
        state.step = .reminders
        return state
    }

    /// The reminder the page sets for the time `remindersPage` keeps: on, under the tour's own id.
    fileprivate static let tourReminder = WalkReminder(
        id: OnboardingFeature.tourReminderID,
        hour: 13,
        minute: 0,
        isEnabled: true
    )

    /// What the reminders page can be waiting on. Never the reader's week: every way off the page
    /// opens the loader at once, which reads it.
    enum RemindersWait: CaseIterable, Sendable {
        /// Apple's prompt, up over the page.
        case prompt
        /// Whether notifications are on, read on the return from Settings.
        case settingsReturn
    }

    /// Never asked: Continue is the page's one control, and it presents Apple's prompt with
    /// nothing in front of it. A yes sets the reminder at the time the walk-time page kept, in the
    /// schedule the tank's reminders sheet keeps, and queues it through the one function that
    /// queues a reminder: the reminders' own title, and, since the tank has read no goal yet, the
    /// body that says what every step does. Then the tour moves on to the loader, whose rows
    /// include the reminder just set, and from there to the plan page.
    @Test("never asked: Continue presents Apple's prompt, and a yes sets and queues the reminder at the time kept, then moves on through the loader, a reminder row among its rows; tracks prompted, resolved(true)")
    func remindersPromptGrantedSetsTheReminder() async {
        let recorder = RecordingAnalyticsProvider()
        let notifications = StubNotificationsService(status: .notDetermined, granted: true)
        let clock = TestClock()
        let store = TestStore(initialState: Self.remindersPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = notifications
            $0.healthKitService = StubHealthKitService(dailyStepsValue: Self.ordinaryWeek)
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.isRequestingNotifications = true
        }
        await store.receive(\.remindersAuthResponse.success) {
            $0.isRequestingNotifications = false
            $0.remindersGranted = true
            $0.$reminderSchedule.withLock { $0 = [Self.tourReminder] }
            $0.planLoader = OnboardingFeature.PlanLoader(rows: [.health, .pace, .goal, .reminder, .tank])
            $0.isLoadingPace = true
            $0.step = .building
        }
        // The page's controls keep what they drew as it slides away, rather than swapping for
        // anything in the moment before.
        #expect(store.state.notificationAuthorization == .notDetermined)
        let pace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
            $0.stepPace = pace
        }
        await Self.walkThePlanLoader(store, on: clock)

        await store.finish()
        #expect(notifications.requests.value == 1)
        // Queued first with the goal the answers give, then again with the goal the week gives,
        // if the week moved it: the last one is what the reader gets, the plan page's goal.
        #expect(notifications.scheduled.value.last == StubNotificationsService.Scheduled(
            reminderIDs: [Self.tourReminder.id],
            title: WalkReminderPlan.title(companion: store.state.reminderCompanion),
            body: WalkReminderPlan.body(
                goal: store.state.plan.dailyGoal,
                companion: store.state.reminderCompanion,
                projection: nil,
                now: Self.fixedNow
            )
        ))
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingRemindersPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingRemindersResolved, properties: [
                .granted: .bool(true), .isReplay: .bool(false),
            ])),
        ])
    }

    /// A no is the reader's answer, and the page takes it: nothing is set or queued, and the tour
    /// moves on through the loader to the plan page all the same, the loader drawing no reminder
    /// row, since none was set. The reminders sheet on the tank asks again whenever they want
    /// reminders.
    @Test("never asked: a no at Apple's prompt sets nothing and moves on through a loader with no reminder row; tracks prompted, resolved(false)")
    func remindersPromptDeclinedSetsNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let notifications = StubNotificationsService(status: .notDetermined, granted: false)
        let clock = TestClock()
        let store = TestStore(initialState: Self.remindersPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = notifications
            $0.healthKitService = StubHealthKitService(dailyStepsValue: Self.ordinaryWeek)
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.isRequestingNotifications = true
        }
        await store.receive(\.remindersAuthResponse.success) {
            $0.isRequestingNotifications = false
            $0.remindersGranted = false
            $0.planLoader = OnboardingFeature.PlanLoader(rows: [.health, .pace, .goal, .tank])
            $0.isLoadingPace = true
            $0.step = .building
        }
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
            $0.stepPace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        }
        await Self.walkThePlanLoader(store, on: clock)

        await store.finish()
        #expect(store.state.reminderSchedule.isEmpty)
        #expect(notifications.scheduled.value.isEmpty)
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingRemindersPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingRemindersResolved, properties: [
                .granted: .bool(false), .isReplay: .bool(false),
            ])),
        ])
    }

    /// A request that could not be made at all is nothing the reader can fix, so it leads on as a
    /// no does - nothing set, and no alert in the way - and the event carries the error's code,
    /// so a failure never reads as a reader who said no.
    @Test("never asked: a request that throws sets nothing, shows no alert and moves on through the loader to the plan page; tracks prompted, resolved(false) with the error's code")
    func remindersPromptFailureLeadsOn() async {
        let recorder = RecordingAnalyticsProvider()
        let notifications = StubNotificationsService(status: .notDetermined, requestError: ForeignDomainError())
        let clock = TestClock()
        let store = TestStore(initialState: Self.remindersPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = notifications
            $0.healthKitService = StubHealthKitService(dailyStepsValue: Self.ordinaryWeek)
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.isRequestingNotifications = true
        }
        await store.receive(\.remindersAuthResponse.failure) {
            $0.isRequestingNotifications = false
            $0.remindersGranted = false
            $0.planLoader = OnboardingFeature.PlanLoader(rows: [.health, .pace, .goal, .tank])
            $0.isLoadingPace = true
            $0.step = .building
        }
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
            $0.stepPace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        }
        await Self.walkThePlanLoader(store, on: clock)
        #expect(store.state.errorAlert.alert == nil)

        await store.finish()
        #expect(store.state.reminderSchedule.isEmpty)
        #expect(notifications.scheduled.value.isEmpty)
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingRemindersPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingRemindersResolved, properties: [
                .granted: .bool(false),
                .errorCode: .string("nscocoaerrordomain_4097"),
                .isReplay: .bool(false),
            ])),
        ])
    }

    /// Allowed before the page - iOS keeps the permission across a delete-and-reinstall inside
    /// its grace window, and a tour relaunched after a yes finds its own - so there is no prompt
    /// to show: Continue sets the reminder and moves on, and reports a continue rather than a
    /// prompt nobody saw. The relaunched tour is the case here: it moves the reminder it set the
    /// first time rather than adding a second, and leaves the reader's own as it was. And the body
    /// states the day's goal when the tank has read one, as the tank's own re-queue does.
    @Test("already allowed: Continue sets and queues the reminder with no prompt, moving the one an earlier run set, and moves on; tracks continued")
    func remindersAlreadyAllowedSetsTheReminder() async {
        let recorder = RecordingAnalyticsProvider()
        @Shared(.dailyWalkGoal) var dailyWalkGoal: Int
        $dailyWalkGoal.withLock { $0 = 4_800 }
        let earlierRun = WalkReminder(id: OnboardingFeature.tourReminderID, hour: 8, minute: 0, isEnabled: false)
        let own = WalkReminder(
            id: UUID(uuidString: "0C6B4F3A-6E1D-4B6C-9E1A-2F7D5C8B9A01")!,
            hour: 18,
            minute: 30,
            isEnabled: true
        )
        let notifications = StubNotificationsService(status: .authorized)
        let clock = TestClock()
        let store = TestStore(initialState: Self.remindersPage(.authorized, schedule: [earlierRun, own])) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = notifications
            $0.healthKitService = StubHealthKitService(dailyStepsValue: Self.ordinaryWeek)
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) {
            $0.remindersGranted = true
            $0.$reminderSchedule.withLock { $0 = [Self.tourReminder, own] }
            $0.planLoader = OnboardingFeature.PlanLoader(rows: [.health, .pace, .goal, .reminder, .tank])
            $0.isLoadingPace = true
            $0.step = .building
        }
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
            $0.stepPace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        }
        await Self.walkThePlanLoader(store, on: clock)

        await store.finish()
        #expect(notifications.requests.value == 0)
        #expect(notifications.scheduled.value == [
            StubNotificationsService.Scheduled(
                reminderIDs: [Self.tourReminder.id, own.id],
                title: WalkReminderPlan.title(companion: store.state.reminderCompanion),
                body: WalkReminderPlan.body(
                    goal: 4_800,
                    companion: store.state.reminderCompanion,
                    projection: nil,
                    now: Self.fixedNow
                )
            ),
        ])
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingRemindersContinued, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// Declined before the page, and iOS will not show its prompt a second time, so the page draws
    /// Open Settings and Not now in place of a Continue, and a stray Continue asks nothing, moves
    /// nobody and reports nothing.
    @Test("declined before: a stray Continue asks nothing and moves nobody; not tracked")
    func remindersDeclinedIgnoresContinue() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.remindersPage(.denied)) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)

        await store.finish()
        #expect(store.state.step == .reminders)
        #expect(await recorder.commands == [])
    }

    /// Not now, beside Open Settings, is the reader's answer where iOS has already declined for
    /// them: nothing is set, and the tour moves on through the loader to the plan page, the rating
    /// page and the commit page, whose Let's go finishes it with the page's answer. Not the
    /// pre-request skip Guideline 5.1.1(iv) forbids: the permission was decided before the page
    /// drew it.
    @Test("declined before: Not now sets nothing and moves on through the loader to the plan page, and on through the rating and commit pages to finish with reminders not granted; tracks skipped, and reminders_granted false on completion")
    func remindersNotNowLeadsOn() async {
        let recorder = RecordingAnalyticsProvider()
        let notifications = StubNotificationsService(status: .denied)
        let clock = TestClock()
        let store = TestStore(initialState: Self.remindersPage(.denied)) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = notifications
            $0.reviewPromptService = RecordingReviewPromptService()
            $0.hapticsService = RecordingHapticsService()
            $0.healthKitService = StubHealthKitService(dailyStepsValue: Self.ordinaryWeek)
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.skipTapped) {
            $0.remindersGranted = false
            $0.planLoader = OnboardingFeature.PlanLoader(rows: [.health, .pace, .goal, .tank])
            $0.isLoadingPace = true
            $0.step = .building
        }
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
            $0.stepPace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        }
        await Self.walkThePlanLoader(store, on: clock)
        await Self.leaveThePlanThroughTheLastPages(store, on: clock)
        await store.receive(
            \.delegate.completed,
            OnboardingFeature.OnboardingResult(healthKitGranted: true, remindersGranted: false)
        )

        await store.finish()
        #expect(store.state.reminderSchedule.isEmpty)
        #expect(notifications.requests.value == 0)
        #expect(notifications.scheduled.value.isEmpty)
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingRemindersSkipped, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("plan"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingReviewRequested, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("rating"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingCommitStarted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingCommitCompleted, properties: [.attempts: .int(1), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(true),
                .remindersGranted: .bool(false),
                .acquisitionSource: .string("tiktok"),
                .isReplay: .bool(false),
            ])),
        ])
    }

    /// Open Settings sends the reader to Pixfin's notification settings, and their return is their
    /// answer: turned on there, the reminder is set; left off, nothing is. Either way the tour
    /// moves on, as Not now would, since a page that held them would only ask again - through the
    /// loader, which draws the reminder row only when one was set. The return is the foreground's
    /// re-read, which asks Health first, so the loader reads the week from Health's freshest
    /// answer.
    @Test("declined before: Open Settings opens Pixfin's notification settings, and the return leads on through the loader, with the reminder set only when notifications were turned on; tracks settings_opened, and reminders_granted on completion",
          arguments: [true, false])
    func remindersOpenSettingsAndReturn(turnedOn: Bool) async throws {
        let recorder = RecordingAnalyticsProvider()
        let notifications = StubNotificationsService(status: .denied)
        let opened = LockIsolated<[URL]>([])
        let clock = TestClock()
        let store = TestStore(initialState: Self.remindersPage(.denied)) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = notifications
            // Readable, as the page found it: the return's probe changes nothing.
            $0.healthKitService = StubHealthKitService(cumulativeStepsValue: 5_000, dailyStepsValue: Self.ordinaryWeek)
            $0.openURL = OpenURLEffect { url in
                opened.withValue { $0.append(url) }
                return true
            }
            $0.reviewPromptService = RecordingReviewPromptService()
            $0.hapticsService = RecordingHapticsService()
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.openNotificationSettingsTapped) {
            $0.awaitsNotificationSettings = true
        }
        // In Settings, the reader turns notifications on, or leaves them off, and comes back.
        if turnedOn { notifications.status.setValue(.authorized) }
        await store.send(.refreshPermissionStatus) {
            $0.awaitsNotificationSettings = false
            $0.isLoadingNotifications = true
        }
        // The reminder is set by `notificationSettingsReturned`, which the same effect sends right
        // after this one. The store reads the schedule's shared slice by reference, so that write
        // is already there when this action is asserted, and is asserted here.
        if turnedOn {
            await store.receive(\.permissionStatusResolved) {
                $0.$reminderSchedule.withLock { $0 = [Self.tourReminder] }
            }
        } else {
            await store.receive(\.permissionStatusResolved)
        }
        await store.receive(\.notificationSettingsReturned) {
            $0.isLoadingNotifications = false
            $0.remindersGranted = turnedOn
            $0.planLoader = OnboardingFeature.PlanLoader(
                rows: turnedOn ? [.health, .pace, .goal, .reminder, .tank] : [.health, .pace, .goal, .tank]
            )
            $0.isLoadingPace = true
            $0.step = .building
        }
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
            $0.stepPace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        }
        await Self.walkThePlanLoader(store, on: clock)
        await Self.leaveThePlanThroughTheLastPages(store, on: clock)
        await store.receive(
            \.delegate.completed,
            OnboardingFeature.OnboardingResult(healthKitGranted: true, remindersGranted: turnedOn)
        )

        await store.finish()
        let settingsURL = try #require(WalkRemindersFeature.notificationSettingsURL)
        #expect(opened.value == [settingsURL])
        #expect(notifications.requests.value == 0)
        #expect(notifications.scheduled.value.last?.reminderIDs == (turnedOn ? [Self.tourReminder.id] : nil))
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingRemindersSettingsOpened, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("plan"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingReviewRequested, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("rating"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingCommitStarted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingCommitCompleted, properties: [.attempts: .int(1), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(true),
                .remindersGranted: .bool(turnedOn),
                .acquisitionSource: .string("tiktok"),
                .isReplay: .bool(false),
            ])),
        ])
    }

    /// Apple's prompt takes the app inactive and back, and so does any trip away from the app,
    /// so a return to the foreground only leads on from the page when the page sent the reader to
    /// Settings. Any other return reads Health, as it does on every page, and asks nothing about
    /// notifications.
    @Test("a return to the foreground the page did not send the reader on reads Health alone and moves nobody; not tracked")
    func remindersReturnWithoutSettingsReadsHealthAlone() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.remindersPage(.notDetermined)
        initial.isRequestingNotifications = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.healthKitService = StubHealthKitService(cumulativeStepsValue: 5_000)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshPermissionStatus)
        await store.receive(\.permissionStatusResolved)

        await store.finish()
        #expect(store.state.step == .reminders)
        #expect(await recorder.commands == [])
    }

    /// With nothing readable - Health declined - leaving the page asks nothing of Health either:
    /// the loader it opens has no Health row and reads nothing, and the plan page it leads to is
    /// the ask, whose Not now is the rest of the way out.
    @Test("with nothing readable, leaving the reminders page opens a loader with no Health row, which reads nothing and leads on to the plan page's ask")
    func remindersLeaveWithoutStepsReadsNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = TestStore(initialState: Self.remindersPage(.denied, connected: false)) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            // Nothing is readable, so nothing is asked of Health: any call fails the test.
            $0.healthKitService = UnimplementedHealthKitService()
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.skipTapped) {
            $0.remindersGranted = false
            $0.planLoader = OnboardingFeature.PlanLoader(rows: [.pace, .goal, .tank])
            $0.isLoadingPace = true
            $0.step = .building
        }
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
        }
        await Self.walkThePlanLoader(store, on: clock)
        #expect(store.state.planContent == .noSteps)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingRemindersSkipped, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// Apple's prompt, and the read on the return from Settings, lead on by themselves when they
    /// answer. So until then the page holds still: its Continue cannot ask twice, its Not now and
    /// Open Settings cannot move a reader a read is about to move, and its back arrow cannot take
    /// them away from under it. None of it is reported.
    @Test("while the prompt is up or a read is out, the page's controls and back arrow change nothing and report nothing",
          arguments: RemindersWait.allCases)
    func remindersHoldStillWhileWaiting(wait: RemindersWait) async {
        let recorder = RecordingAnalyticsProvider()
        var initial: OnboardingFeature.State
        switch wait {
        case .prompt:
            initial = Self.remindersPage(.notDetermined)
            initial.isRequestingNotifications = true
        case .settingsReturn:
            initial = Self.remindersPage(.denied)
            initial.isLoadingNotifications = true
        }
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            // Nothing is asked and nothing is opened: any call fails the test.
            $0.notificationsService = UnimplementedNotificationsService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.send(.skipTapped)
        await store.send(.openNotificationSettingsTapped)
        await store.send(.backTapped)

        await store.finish()
        #expect(store.state.step == .reminders)
        #expect(store.state.reminderSchedule.isEmpty)
        #expect(await recorder.commands == [])
    }

    /// Back from the page is the weather page, location still allowed. Its Continue moves on with
    /// no prompt and reads notifications afresh - they can have changed meanwhile - returning to
    /// the page and forgetting a Settings visit the page sent the reader on earlier, since only a
    /// return to the page that sent them may lead on.
    @Test("back from the reminders page is the weather page, and its Continue reads notifications afresh and returns; tracks the weather page's continued")
    func remindersBackAndOnAgain() async {
        let recorder = RecordingAnalyticsProvider()
        let notifications = StubNotificationsService(status: .denied)
        var initial = Self.remindersPage(.denied)
        initial.awaitsNotificationSettings = true
        initial.locationAuthorization = .allowed
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = notifications
            // Allowed when the weather page was first reached, so nothing is asked again.
            $0.locationService = UnimplementedLocationService()
            $0.healthKitService = StubHealthKitService(cumulativeStepsValue: 2_340)
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.backTapped) {
            $0.step = .weather
            $0.moveDirection = .back
        }
        // Turned on in Settings since the page read it.
        notifications.status.setValue(.authorized)
        await store.send(.continueTapped) {
            $0.locationGranted = true
            $0.isLoadingNotifications = true
            $0.awaitsNotificationSettings = false
        }
        await store.receive(\.remindersLoaded) {
            $0.isLoadingNotifications = false
            $0.notificationAuthorization = .authorized
            $0.todaySteps = 2_340
            $0.step = .reminders
            $0.moveDirection = .forward
        }
        #expect(store.state.walkTime == OnboardingProfile.WalkTime(option: .lunch, hour: 13, minute: 0))

        await store.finish()
        // The weather page's Continue reports itself; the back arrow and the arrival report
        // nothing of their own.
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingLocationContinued, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// Only the declined state draws Open Settings and Not now, and the page has no Next, so each
    /// arriving where the page does not draw it is stale, and asks nothing and moves nobody.
    @Test("a Next, or a Not now or Open Settings the page does not draw, moves nothing and reports nothing",
          arguments: [NotificationAuthorization.notDetermined, .authorized])
    func remindersIgnoresOtherControls(authorization: NotificationAuthorization) async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.remindersPage(authorization)) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped)
        await store.send(.skipTapped)
        await store.send(.openNotificationSettingsTapped)

        await store.finish()
        #expect(store.state.step == .reminders)
        #expect(store.state.remindersGranted == nil)
        #expect(await recorder.commands == [])
    }

    /// Each of the page's answers lands where it was asked - the prompt's and the return's on the
    /// page, the first read on the walk-time page before it - so one landing anywhere else is
    /// stale: it moves nobody and sets nothing, and Open Settings arriving there opens nothing. The
    /// loader is where the page slides away to, and the plan page where the tour goes after it.
    @Test("a read or a control of the reminders page arriving on another page moves nobody and sets nothing; not tracked",
          arguments: [OnboardingFeature.Step.building, .plan])
    func remindersOffThePageIsIgnored(step: OnboardingFeature.Step) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.remindersPage(.denied)
        initial.step = step
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.notificationsService = UnimplementedNotificationsService()
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.openNotificationSettingsTapped)
        await store.send(.remindersLoaded(.authorized)) {
            $0.notificationAuthorization = .authorized
        }
        await store.send(.notificationSettingsReturned(.authorized))

        await store.finish()
        #expect(store.state.step == step)
        #expect(store.state.remindersGranted == nil)
        #expect(store.state.reminderSchedule.isEmpty)
        #expect(await recorder.commands == [])
    }

    /// The tour's reminder has an id of its own, so a tour run again moves the reminder it set
    /// rather than adding a second, and leaves every reminder the reader set in the sheet as it
    /// was.
    @Test("the tour's reminder is added once: appended to a schedule without it, moved in place and switched back on in one with it, every other reminder left as it was")
    func tourReminderIsAddedOnce() {
        let own = WalkReminder(
            id: UUID(uuidString: "0C6B4F3A-6E1D-4B6C-9E1A-2F7D5C8B9A01")!,
            hour: 8,
            minute: 0,
            isEnabled: false
        )
        let earlierRun = WalkReminder(id: OnboardingFeature.tourReminderID, hour: 7, minute: 30, isEnabled: false)

        #expect(OnboardingFeature.schedule([], withTourReminderAt: 13, 0) == [Self.tourReminder])
        #expect(OnboardingFeature.schedule([own], withTourReminderAt: 13, 0) == [own, Self.tourReminder])
        #expect(OnboardingFeature.schedule([own, earlierRun], withTourReminderAt: 13, 0) == [own, Self.tourReminder])
    }

    /// A reminder needs a time to be at, so the page joins the reader's path once the walk-time
    /// page has kept one, and the bar counts it: "Step 17 of 21" after a yes and a reason, "Step 16
    /// of 20" after a no. "It changes day to day" keeps none and takes the page off again; the
    /// Settings replay and a returning subscriber are asked nothing, so it is on neither of their
    /// paths.
    @Test("the reminders page is on the path once a time is kept, after a yes and after a no, and the bar counts it; not after \"It changes day to day\", nor on the replay's or a subscriber's")
    func remindersIsOnThePathAfterATime() throws {
        let afterAYes = Self.remindersPage()
        let yes = try #require(OnboardingFlow.progress(of: .reminders, on: afterAYes.path))
        #expect(yes.position == 17)
        #expect(yes.count == 21)

        var afterANo = Self.differentPageAfterANo()
        reseat(&afterANo.$profile) { $0.walkTime = OnboardingProfile.WalkTime(option: .evening, hour: 19, minute: 30) }
        afterANo.step = .reminders
        let no = try #require(OnboardingFlow.progress(of: .reminders, on: afterANo.path))
        #expect(no.position == 16)
        #expect(no.count == 20)

        let varies = Self.remindersPage()
        reseat(&varies.$profile) { $0.walkTime = .suggested(.varies) }
        #expect(!varies.path.contains(.reminders))

        #expect(!OnboardingFlow.path(isReplay: true).contains(.reminders))
        #expect(!OnboardingFlow.path(isReplay: false, isReturningSubscriber: true).contains(.reminders))
    }

    // MARK: - The building page

    /// The loader as the walk-time page's Continue opens it after "It changes day to day": every
    /// answer before it kept, Health answered - steps readable, or not, which is the blocked
    /// state - the rows decided for this reader, and the week's read out. Value-backed, so the
    /// answers written here reach no other test.
    fileprivate static func buildingPage(connected: Bool = true) -> OnboardingFeature.State {
        var state = Self.walkTimePage(chosen: .suggested(.varies), connected: connected)
        reseat(&state.$profile) { $0.walkTime = .suggested(.varies) }
        state.step = .building
        state.planLoader = OnboardingFeature.PlanLoader(rows: state.planLoaderRows)
        state.isLoadingPace = true
        return state
    }

    /// Walks the loader on `store` to the plan page on `clock`, the week's read already landed:
    /// the hold at 0, a beat for each row - ticking the row before it and beginning its own - the
    /// beat past the last row, which ticks it, and the hold at 100% before the plan.
    fileprivate static func walkThePlanLoader(
        _ store: TestStoreOf<OnboardingFeature>,
        on clock: TestClock<Duration>
    ) async {
        let rowCount = store.state.planLoader?.rows.count ?? 0
        let loader = OnboardingFeature.PlanLoader.self
        await clock.advance(by: loader.startHold)
        for _ in 0..<rowCount {
            await store.receive(\.planLoaderAdvanced) { $0.planLoader?.advance(readLanded: true) }
            await clock.advance(by: loader.rowDuration(rowCount: rowCount))
        }
        await store.receive(\.planLoaderAdvanced) { $0.planLoader?.advance(readLanded: true) }
        await clock.advance(by: loader.finishHold)
        await store.receive(\.planLoaderFinished) { $0.step = .plan }
    }

    /// Takes a new reader on `store` off the plan page by `action` - its Continue, or the Not now
    /// beside Open Health - onto the rating page, and lets Apple's rating dialog be asked for a
    /// second later on `clock`; then on through the rating page's Continue to the commit page,
    /// where one hold fills the tank (`fillTheTank`), and Let's go finishes the tour as the
    /// reader's last page. The caller receives the completion. The store's review prompt service
    /// must return, as `RecordingReviewPromptService` does, and so must its haptics service, as
    /// `RecordingHapticsService` does.
    fileprivate static func leaveThePlanThroughTheLastPages(
        _ store: TestStoreOf<OnboardingFeature>,
        on clock: TestClock<Duration>,
        by action: OnboardingFeature.Action = .continueTapped
    ) async {
        await store.send(action) { $0.step = .rating }
        await clock.advance(by: OnboardingFeature.reviewPromptDelay)
        await store.receive(\.reviewPromptRequested) { $0.reviewPromptRequested = true }
        await store.send(.nextTapped) { $0.step = .commit }
        await Self.fillTheTank(store)
        await store.send(.nextTapped)
    }

    /// Fills the commit page's tank on `store` with one hold, as the page reports it: the button
    /// going down, then the water reaching the top.
    fileprivate static func fillTheTank(_ store: TestStoreOf<OnboardingFeature>) async {
        await store.send(.commitHoldBegan) {
            $0.commitHold.isHolding = true
            $0.commitHold.presses = 1
        }
        await store.send(.commitFilled) {
            $0.commitHold.isFull = true
            $0.commitHold.isHolding = false
        }
    }

    /// The page's whole life on the clock, row by row: nothing begun through the hold at 0, then
    /// each beat ticking the row before it and beginning the next, the line naming the row being
    /// worked on and the bar filled to its end - short of full on the last - then the beat past
    /// the last row ticking it, the read being in, and the page held at 100% before the plan. The
    /// loader reports nothing of its own: its arrival is the view's to report.
    @Test("the loader ticks its rows on the clock: a hold at 0, a row per beat, the last row once the read is in, a hold at 100%, then the plan; reports nothing of its own")
    func planLoaderTicksItsRows() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = TestStore(initialState: Self.walkTimePage(chosen: .suggested(.varies))) {
            OnboardingFeature()
        } withDependencies: {
            $0.locationService = StubLocationService()
            $0.healthKitService = StubHealthKitService(dailyStepsValue: Self.ordinaryWeek)
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        let loader = OnboardingFeature.PlanLoader.self
        let rows: [OnboardingFeature.PlanLoader.Row] = [.health, .pace, .goal, .tank]
        let rowDuration = loader.rowDuration(rowCount: rows.count)

        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.walkTime = .suggested(.varies) }
            $0.isLoadingLocation = true
        }
        // Location is already allowed, so the weather page's Continue moves on with no prompt.
        await store.receive(\.weatherLoaded) {
            $0.isLoadingLocation = false
            $0.locationAuthorization = .allowed
            $0.step = .weather
        }
        await store.send(.continueTapped) {
            $0.locationGranted = true
            $0.planLoader = OnboardingFeature.PlanLoader(rows: rows)
            $0.isLoadingPace = true
            $0.step = .building
        }
        // Nothing has begun: the bar reads 0, and the line names the first row.
        #expect(store.state.planLoader?.fraction == 0)
        #expect(store.state.planLoader?.currentRow == .health)
        let pace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
            $0.stepPace = pace
        }

        // A moment short of the hold, nothing has begun. The store is exhaustive, so the stray
        // Continue fails if a beat has already arrived; otherwise it changes nothing.
        await clock.advance(by: loader.startHold - .milliseconds(1))
        await store.send(.continueTapped)
        await clock.advance(by: .milliseconds(1))

        for (index, row) in rows.enumerated() {
            await store.receive(\.planLoaderAdvanced) { $0.planLoader?.advance(readLanded: true) }
            let beat = try #require(store.state.planLoader)
            #expect(beat.currentRow == row)
            #expect((0..<index).allSatisfy { beat.progress(ofRowAt: $0) == .done })
            #expect(beat.progress(ofRowAt: index) == .working)
            #expect(((index + 1)..<rows.count).allSatisfy { beat.progress(ofRowAt: $0) == .waiting })
            let share = index == rows.count - 1 ? loader.lastRowShare : 1
            #expect(beat.fraction == (Double(index) + share) / Double(rows.count))
            #expect(!beat.isFinished)
            // Each row holds for its share of the rows' time, and not a moment less.
            await clock.advance(by: rowDuration - .milliseconds(1))
            await store.send(.continueTapped)
            await clock.advance(by: .milliseconds(1))
        }

        // The beat past the last row: the read is in, so the last row ticks, and the bar is full.
        await store.receive(\.planLoaderAdvanced) { $0.planLoader?.advance(readLanded: true) }
        let done = try #require(store.state.planLoader)
        #expect(done.isFinished)
        #expect(done.fraction == 1)
        #expect(done.currentRow == nil)
        #expect(rows.indices.allSatisfy { done.progress(ofRowAt: $0) == .done })

        // Held at 100% for the whole hold, then on to the plan.
        await clock.advance(by: loader.finishHold - .milliseconds(1))
        await store.send(.continueTapped)
        await clock.advance(by: .milliseconds(1))
        await store.receive(\.planLoaderFinished) { $0.step = .plan }
        #expect(store.state.planContent == .week(pace))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("walk_time"), .answer: .string("varies"), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingLocationContinued, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// The loader's last row is the plan's read, and it is never ticked before the read is in:
    /// a read slower than the clock holds the row, its spinner still going and the bar short of
    /// full, however many beats arrive, and the read landing is what ticks it and starts the hold
    /// at 100%.
    @Test("a read slower than the clock holds the last row: the bar stays short of full until the read lands, which ticks it and holds the page before the plan")
    func planLoaderWaitsForTheRead() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = TestStore(initialState: Self.buildingPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        let rows = try #require(store.state.planLoader?.rows)
        #expect(rows == [.health, .pace, .goal, .tank])

        // The clock's beats, as its effect sends them: one for each row, then the one past the
        // last, with the read still out.
        for _ in rows {
            await store.send(.planLoaderAdvanced) { $0.planLoader?.advance(readLanded: false) }
        }
        await store.send(.planLoaderAdvanced) { $0.planLoader?.advance(readLanded: false) }
        let waiting = try #require(store.state.planLoader)
        #expect(!waiting.isFinished)
        #expect(waiting.currentRow == .tank)
        #expect(waiting.progress(ofRowAt: rows.count - 1) == .working)
        #expect(waiting.fraction < 1)

        // The read lands: the last row ticks, the bar fills, and the page holds before the plan.
        let pace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        await store.send(.paceLoaded(stepsReadable: true, pace: pace)) {
            $0.isLoadingPace = false
            $0.stepPace = pace
            $0.planLoader?.readLanded()
        }
        #expect(store.state.planLoader?.isFinished == true)
        #expect(store.state.planLoader?.fraction == 1)
        await clock.advance(by: OnboardingFeature.PlanLoader.finishHold)
        await store.receive(\.planLoaderFinished) { $0.step = .plan }

        await store.finish()
        // The week never leaves the device, on the loader or anywhere else.
        #expect(await recorder.commands == [])
    }

    /// Each row is something the app really does for this reader, so the rows follow what they
    /// answered: the Health row only when steps are readable, since with none nothing is read, and
    /// the reminder row only when the reminders page left notifications allowed with a time kept
    /// to set the reminder at. The others are on every loader, in the order they tick.
    @Test("the loader's rows follow the reader: the Health row with steps readable, the reminder row when a reminder was set")
    func planLoaderRowsFollowTheReader() {
        typealias PlanLoader = OnboardingFeature.PlanLoader
        #expect(PlanLoader.rows(stepsReadable: true, reminderSet: true) == [.health, .pace, .goal, .reminder, .tank])
        #expect(PlanLoader.rows(stepsReadable: true, reminderSet: false) == [.health, .pace, .goal, .tank])
        #expect(PlanLoader.rows(stepsReadable: false, reminderSet: true) == [.pace, .goal, .reminder, .tank])
        #expect(PlanLoader.rows(stepsReadable: false, reminderSet: false) == [.pace, .goal, .tank])

        // A reader who reached the reminders page with steps readable and a time kept.
        var state = Self.remindersPage()
        #expect(state.planLoaderRows == [.health, .pace, .goal, .tank])
        state.remindersGranted = false
        #expect(state.planLoaderRows == [.health, .pace, .goal, .tank])
        state.remindersGranted = true
        #expect(state.planLoaderRows == [.health, .pace, .goal, .reminder, .tank])
        state.healthKitConnected = false
        #expect(state.planLoaderRows == [.pace, .goal, .reminder, .tank])

        // After "It changes day to day" there is no time to set a reminder at.
        let varies = Self.walkTimePage(chosen: .suggested(.varies))
        reseat(&varies.$profile) { $0.walkTime = .suggested(.varies) }
        #expect(varies.planLoaderRows == [.health, .pace, .goal, .tank])
    }

    /// The bar never reads 100% while a row is still being worked on: nothing before the first
    /// row begins, each row's end as it is worked on, a little short of full on the last until it
    /// ticks, and full once every row has. A read landing before the clock is through the last row
    /// ticks nothing - the clock ticks it when it gets there - and nothing moves once every row has
    /// ticked. The rows share one span of time, so the page takes as long with three as with five.
    @Test("the loader's bar and rows: 0 before the first row, each row's end as it is worked on, short of full on the last until it ticks, full once all have")
    func planLoaderBarAndRows() {
        typealias PlanLoader = OnboardingFeature.PlanLoader
        var loader = PlanLoader(rows: [.pace, .goal, .tank])
        #expect(loader.fraction == 0)
        #expect(loader.currentRow == .pace)
        #expect((0..<3).allSatisfy { loader.progress(ofRowAt: $0) == .waiting })

        // A read landing before the clock is through the last row ticks nothing.
        loader.readLanded()
        #expect(loader.fraction == 0)

        loader.advance(readLanded: true)
        #expect(loader.fraction == 1.0 / 3)
        #expect(loader.currentRow == .pace)
        #expect(loader.progress(ofRowAt: 0) == .working)

        loader.advance(readLanded: true)
        #expect(loader.fraction == 2.0 / 3)
        #expect(loader.currentRow == .goal)
        #expect(loader.progress(ofRowAt: 0) == .done)
        #expect(loader.progress(ofRowAt: 1) == .working)
        #expect(loader.progress(ofRowAt: 2) == .waiting)

        loader.advance(readLanded: false)
        let lastRow = (2 + PlanLoader.lastRowShare) / 3
        #expect(loader.fraction == lastRow)
        #expect(loader.currentRow == .tank)

        // Through the last row's time with the read still out, and a stray beat after it: the
        // row keeps working and the bar stays short of full.
        loader.advance(readLanded: false)
        loader.advance(readLanded: false)
        #expect(!loader.isFinished)
        #expect(loader.fraction == lastRow)
        #expect(loader.progress(ofRowAt: 2) == .working)

        loader.readLanded()
        #expect(loader.isFinished)
        #expect(loader.fraction == 1)
        #expect(loader.currentRow == nil)
        #expect((0..<3).allSatisfy { loader.progress(ofRowAt: $0) == .done })

        // Nothing moves once every row has ticked.
        let finished = loader
        loader.advance(readLanded: true)
        loader.readLanded()
        #expect(loader == finished)

        for rowCount in 3...5 {
            #expect(PlanLoader.rowDuration(rowCount: rowCount) * rowCount == .milliseconds(PlanLoader.rowsMilliseconds))
        }
    }

    /// The loader draws no controls - no Continue, no Not now, no back arrow - since it moves on
    /// by itself, and an arrow there could only take the reader away from the read its last row
    /// waits for. So each arriving there is stale, and moves nobody and reports nothing.
    @Test("a Continue, Next, Not now or back tap arriving on the loader moves nobody and reports nothing")
    func planLoaderIgnoresControls() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.buildingPage()) {
            OnboardingFeature()
        } withDependencies: {
            // Nothing is asked and nothing is opened: any call fails the test.
            $0.healthKitService = UnimplementedHealthKitService()
            $0.notificationsService = UnimplementedNotificationsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.send(.nextTapped)
        await store.send(.skipTapped)
        await store.send(.backTapped)

        await store.finish()
        #expect(store.state.step == .building)
        #expect(await recorder.commands == [])
    }

    /// The loader's beats and its finish belong to the loader while it runs, so one arriving
    /// anywhere else, or after every row has ticked, is stale and moves nobody, and a finish
    /// before every row has ticked moves nobody either.
    @Test("a beat or a finish arriving off the loader, a beat once every row has ticked, or a finish before, moves nobody; not tracked")
    func planLoaderBeatsOutOfTurnAreIgnored() async {
        let recorder = RecordingAnalyticsProvider()

        // On the plan page, the loader behind it.
        var onPlan = Self.buildingPage()
        onPlan.step = .plan
        let plan = TestStore(initialState: onPlan) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await plan.send(.planLoaderAdvanced)
        await plan.send(.planLoaderFinished)
        await plan.finish()

        // On the loader, a finish before every row has ticked.
        let early = TestStore(initialState: Self.buildingPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await early.send(.planLoaderFinished)
        await early.finish()

        // On the loader, a beat once every row has ticked.
        var finished = Self.buildingPage()
        finished.isLoadingPace = false
        if var loader = finished.planLoader {
            for _ in 0...loader.rows.count { loader.advance(readLanded: true) }
            finished.planLoader = loader
        }
        #expect(finished.planLoader?.isFinished == true)
        let done = TestStore(initialState: finished) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await done.send(.planLoaderAdvanced)
        await done.finish()

        #expect(await recorder.commands == [])
    }

    /// A reader who left the app while the loader ran, with nothing readable, and turned Steps on
    /// in the Health app: the return reads their week, so the plan page has their week's plan rather
    /// than saying "You're all set" over a week nobody looked at. The loader's last row waits for
    /// that read as it waits for its own. The rows were decided as the page opened, so no Health
    /// row joins it halfway.
    @Test("back from the Health app with Steps turned on while the loader runs: the week is read, and the last row waits for it; counts a recovery")
    func planLoaderReadsTheWeekAfterARecovery() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        // The loader's own read, with nothing readable, answered at once.
        var initial = Self.buildingPage(connected: false)
        initial.isLoadingPace = false
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(
                cumulativeStepsValue: 5_000,
                requestStatus: .unnecessary,
                dailyStepsValue: Self.ordinaryWeek
            )
            $0.date.now = Self.fixedNow
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        let rows = try #require(store.state.planLoader?.rows)
        #expect(rows == [.pace, .goal, .tank])

        // The clock's first beat, then the return.
        await store.send(.planLoaderAdvanced) { $0.planLoader?.advance(readLanded: true) }
        await store.send(.refreshPermissionStatus)
        await store.receive(\.permissionStatusResolved) {
            $0.healthKitConnected = true
            $0.healthKitAccessBlocked = false
            $0.isLoadingPace = true
        }
        let pace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        await store.receive(\.paceLoaded) {
            $0.isLoadingPace = false
            $0.stepPace = pace
        }
        #expect(store.state.planLoader?.rows == rows)

        // The clock's remaining beats: the other two rows, and the one past the last.
        for _ in rows {
            await store.send(.planLoaderAdvanced) { $0.planLoader?.advance(readLanded: true) }
        }
        await clock.advance(by: OnboardingFeature.PlanLoader.finishHold)
        await store.receive(\.planLoaderFinished) { $0.step = .plan }
        #expect(store.state.planContent == .week(pace))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingHealthKitRecovered, properties: [
                .step: .string("building"), .isReplay: .bool(false),
            ])),
        ])
    }

    /// Every new reader's plan is built, whatever they answered, so the loader is on every new
    /// reader's path, between the last question and the plan, and the bar counts it - "Step 18 of
    /// 21" after a time and a reminders page, "Step 17 of 20" after "It changes day to day". The
    /// Settings replay asks for nothing the loader builds from, and a returning subscriber gets no
    /// plan, so it is on neither of their paths.
    @Test("the loader is on every new reader's path, just before the plan, and the bar counts it; not on the replay's or a subscriber's")
    func buildingIsOnEveryNewReadersPath() throws {
        let afterATime = Self.remindersPage()
        let withReminders = try #require(OnboardingFlow.progress(of: .building, on: afterATime.path))
        #expect(withReminders.position == 18)
        #expect(withReminders.count == 21)
        #expect(OnboardingFlow.page(after: .reminders, on: afterATime.path) == .building)
        #expect(OnboardingFlow.page(after: .building, on: afterATime.path) == .plan)

        let afterVaries = Self.buildingPage()
        let withoutReminders = try #require(OnboardingFlow.progress(of: .building, on: afterVaries.path))
        #expect(withoutReminders.position == 17)
        #expect(withoutReminders.count == 20)
        #expect(OnboardingFlow.page(after: .walkTime, on: afterVaries.path) == .weather)
        #expect(OnboardingFlow.page(after: .weather, on: afterVaries.path) == .building)

        #expect(!OnboardingFlow.path(isReplay: true).contains(.building))
        #expect(!OnboardingFlow.path(isReplay: false, isReturningSubscriber: true).contains(.building))
    }

    // MARK: - The rating page

    /// The plan page as the loader leaves it for a new reader: the jellyfish chosen and named
    /// Pip, Health connected and a week read. Value-backed, so the answers written here reach no
    /// other test.
    fileprivate static func planPage() -> OnboardingFeature.State {
        var state = OnboardingFeature.State(startingOn: .plan)
        state.$profile = Shared(value: OnboardingProfile(
            companionSpeciesID: Self.jellyfish.id,
            companionJourneyID: CreatureCarouselRoster.journeyID(of: Self.jellyfish.id),
            companionName: "Pip"
        ))
        state.healthKitConnected = true
        state.stepPace = StepPace(dailyAverage: 4_300, daysToGrowUp: 8)
        return state
    }

    /// The rating page as the plan page's Continue leaves it for that reader, the dialog already
    /// asked for.
    fileprivate static func ratingPage() -> OnboardingFeature.State {
        var state = Self.planPage()
        state.step = .rating
        state.reviewPromptRequested = true
        return state
    }

    /// The plan is no longer a new reader's last page: its Continue, and the Not now beside Open
    /// Health, both lead on to the rating page. The page asks for Apple's rating dialog by
    /// arriving - a second later, so the page registers before the dialog covers it - and reports
    /// the ask once it has been made. Continue reports its move as the pages showing something
    /// do; Not now keeps its own event.
    @Test("the plan's Continue and Not now move a new reader on to the rating page, which asks for Apple's rating dialog a second later, once; tracks the way off the plan, then review_requested",
          arguments: [false, true])
    func planControlsOpenTheRatingPage(byNotNow: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        let reviewPrompt = RecordingReviewPromptService()
        let clock = TestClock()
        let store = TestStore(initialState: Self.planPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.reviewPromptService = reviewPrompt
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(byNotNow ? .skipTapped : .continueTapped) { $0.step = .rating }
        // Not yet: the push onto the page and the star's arrival come first.
        await clock.advance(by: OnboardingFeature.reviewPromptDelay - .milliseconds(1))
        #expect(await reviewPrompt.requests == 0)
        await clock.advance(by: .milliseconds(1))
        await store.receive(\.reviewPromptRequested) { $0.reviewPromptRequested = true }
        #expect(await reviewPrompt.requests == 1)

        await store.finish()
        let wayOff: AnalyticsCommand = byNotNow
            ? .track(.init(id: .onboardingHealthKitSkipped, properties: [.step: .string("plan"), .isReplay: .bool(false)]))
            : .track(.init(id: .onboardingNextTapped, properties: [.step: .string("plan"), .isReplay: .bool(false)]))
        #expect(await recorder.commands == [
            wayOff,
            .track(.init(id: .onboardingReviewRequested, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// A reader already on their way meets no dialog: Continue inside the second cancels the ask,
    /// so nothing is asked and nothing reported, and the Continue leads on to the commit page, as
    /// it does after the dialog.
    @Test("Continue inside the rating page's second cancels the ask and leads on to the commit page: no dialog, and no review_requested")
    func leavingTheRatingPageEarlyAsksNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = TestStore(initialState: Self.planPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            // Proves nothing was asked.
            $0.reviewPromptService = UnimplementedReviewPromptService()
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) { $0.step = .rating }
        await clock.advance(by: .milliseconds(500))
        await store.send(.nextTapped) { $0.step = .commit }
        // Long past the second: the ask is gone, not waiting.
        await clock.advance(by: .seconds(5))

        await store.finish()
        #expect(store.state.reviewPromptRequested == false)
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("plan"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("rating"), .isReplay: .bool(false)])),
        ])
    }

    /// Once per run: a move onto the page with the dialog already asked for asks nothing again.
    @Test("a move onto the rating page after the dialog was asked for asks nothing again; tracks only the move")
    func theRatingPageAsksOncePerRun() async {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        var initial = Self.planPage()
        initial.reviewPromptRequested = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.reviewPromptService = UnimplementedReviewPromptService()
            $0.continuousClock = clock
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped) { $0.step = .rating }
        await clock.advance(by: .seconds(5))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("plan"), .isReplay: .bool(false)])),
        ])
    }

    /// The rating page's Continue leads a new reader on to the commit page, their last, and
    /// reports the move as the pages showing something report theirs. It works whether the dialog
    /// appeared or not - the reducer never knows either way - and the commit page's tank starts
    /// empty, its Let's go not yet drawn.
    @Test("the rating page's Continue leads on to the commit page, its tank empty; tracks next_tapped with the page")
    func ratingContinueLeadsToTheCommitPage() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.ratingPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.reviewPromptService = UnimplementedReviewPromptService()
            $0.hapticsService = UnimplementedHapticsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped) { $0.step = .commit }
        #expect(store.state.commitHold == OnboardingFeature.CommitHold())

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("rating"), .isReplay: .bool(false)])),
        ])
    }

    /// The page draws one control, its Continue, which is `nextTapped`; a question page's
    /// Continue or a Not now arriving there moves nobody and asks nothing.
    @Test("a stray question-page Continue or Not now on the rating page moves nothing and reports nothing")
    func strayControlsOnTheRatingPageDoNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.ratingPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.reviewPromptService = UnimplementedReviewPromptService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.send(.skipTapped)

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The page draws the companion the tour kept, grown up, and a touch on it counts as the meet
    /// page's does, with this page's step and the creature's last stage.
    @Test("the rating page draws the companion the tour kept at its last stage; a touch on it changes no state and tracks tapped or double_tapped with the page and that stage")
    func ratingCreatureTouchesAreCounted() async throws {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.ratingPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        #expect(store.state.keptCompanion == Self.jellyfish)
        let grownUp = try #require(Self.jellyfish.growthStages.last)
        #expect(OnboardingShowcase.ratingCreature(for: Self.jellyfish)?.stage == grownUp)

        await store.send(.pitchCreatureTouched(species: Self.jellyfish, stage: grownUp, gesture: .tap))
        await store.send(.pitchCreatureTouched(species: Self.jellyfish, stage: grownUp, gesture: .doubleTap))

        await store.finish()
        let properties: [AnalyticsParameterId: AnalyticsValue] = [
            .step: .string("rating"),
            .speciesId: .string(Self.jellyfish.id),
            .creatureStage: .string(grownUp.id),
            .creatureStageIndex: .int(Self.jellyfish.growthStages.count - 1),
            .isReplay: .bool(false),
        ]
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingCreatureTapped, properties: properties)),
            .track(.init(id: .onboardingCreatureDoubleTapped, properties: properties)),
        ])
    }

    // MARK: - The commit page

    /// The commit page as the rating page's Continue leaves it for that reader: the jellyfish kept
    /// under Pip, the rating dialog asked for, and the tank empty.
    fileprivate static func commitPage() -> OnboardingFeature.State {
        var state = Self.ratingPage()
        state.step = .commit
        return state
    }

    /// The reducer learns three things of the page's tank - the hold button going down, coming up,
    /// and the water reaching the top - and counts every press, the one that fills the tank
    /// included. The first press on the page reports the hold started; the tank filling plays the
    /// payoff once and reports the presses it took. The water itself is the page's.
    @Test("a press, a release and a press that fills the tank: the presses counted, the payoff played once; tracks commit_started on the first press and commit_completed with the presses")
    func holdingFillsTheTank() async {
        let recorder = RecordingAnalyticsProvider()
        let haptics = RecordingHapticsService()
        let store = TestStore(initialState: Self.commitPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.hapticsService = haptics
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.commitHoldBegan) {
            $0.commitHold.isHolding = true
            $0.commitHold.presses = 1
        }
        await store.send(.commitHoldEnded) {
            $0.commitHold.isHolding = false
        }
        await store.send(.commitHoldBegan) {
            $0.commitHold.isHolding = true
            $0.commitHold.presses = 2
        }
        await store.send(.commitFilled) {
            $0.commitHold.isFull = true
            $0.commitHold.isHolding = false
        }

        await store.finish()
        #expect(await haptics.calls == [.dailyWalkMet])
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingCommitStarted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingCommitCompleted, properties: [.attempts: .int(2), .isReplay: .bool(false)])),
        ])
    }

    /// Let's go is drawn once the tank is full, and refused before: the hold is the page's one
    /// ask. Once full, it finishes the tour - the page is a new reader's last - and reports
    /// nothing of its own, since the completion says so, and the paywall opens on the tank.
    @Test("Let's go moves nobody before the tank is full, and finishes the tour once it is; reports only the hold and the completion")
    func letsGoWaitsForAFullTank() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.commitPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hapticsService = RecordingHapticsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Before the tank is full: nothing moves, and nothing is reported.
        await store.send(.nextTapped)

        await Self.fillTheTank(store)
        await store.send(.nextTapped)
        await store.receive(\.delegate.completed, OnboardingFeature.OnboardingResult(healthKitGranted: true))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingCommitStarted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingCommitCompleted, properties: [.attempts: .int(1), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(true), .isReplay: .bool(false),
            ])),
        ])
    }

    /// VoiceOver, Switch Control, Voice Control and a keyboard fill the tank through the hold
    /// button's default action, which the page plays as a quick rise and reports once the water
    /// is at the top. No press was made, so the hold is not reported started, and the tank took
    /// no attempts. It is full all the same: the payoff plays, and Let's go finishes the tour.
    @Test("the default action fills the tank with no press: the payoff plays; tracks commit_completed with no attempts, and no commit_started")
    func theDefaultActionFillsTheTank() async {
        let recorder = RecordingAnalyticsProvider()
        let haptics = RecordingHapticsService()
        let store = TestStore(initialState: Self.commitPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hapticsService = haptics
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.commitFilled) {
            $0.commitHold.isFull = true
        }
        await store.send(.nextTapped)
        await store.receive(\.delegate.completed, OnboardingFeature.OnboardingResult(healthKitGranted: true))

        await store.finish()
        #expect(store.state.commitHold.presses == 0)
        #expect(await haptics.calls == [.dailyWalkMet])
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingCommitCompleted, properties: [.attempts: .int(0), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(true), .isReplay: .bool(false),
            ])),
        ])
    }

    /// The tank stays full, and the hold button is gone once it is, so a second report of the tank
    /// filling, or a press or a release arriving after it, is stale: no second payoff, no second
    /// event, and no press counted.
    @Test("once the tank is full, another fill, a press or a release changes nothing: the payoff and the events once")
    func aFullTankFillsOnce() async {
        let recorder = RecordingAnalyticsProvider()
        let haptics = RecordingHapticsService()
        let store = TestStore(initialState: Self.commitPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.hapticsService = haptics
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await Self.fillTheTank(store)
        await store.send(.commitFilled)
        await store.send(.commitHoldBegan)
        await store.send(.commitHoldEnded)

        await store.finish()
        #expect(store.state.commitHold == OnboardingFeature.CommitHold(presses: 1, isHolding: false, isFull: true))
        #expect(await haptics.calls == [.dailyWalkMet])
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingCommitStarted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingCommitCompleted, properties: [.attempts: .int(1), .isReplay: .bool(false)])),
        ])
    }

    /// One press reported twice - the button coming down twice in the page's eyes, or the app
    /// leaving the foreground as the finger lifts - is one press and one release: the count moves
    /// once, and the hold is reported started once.
    @Test("a press reported twice counts once, and a release reported twice changes nothing more; tracks commit_started once")
    func aPressReportedTwiceCountsOnce() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.commitPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.hapticsService = UnimplementedHapticsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.commitHoldBegan) {
            $0.commitHold.isHolding = true
            $0.commitHold.presses = 1
        }
        await store.send(.commitHoldBegan)
        await store.send(.commitHoldEnded) {
            $0.commitHold.isHolding = false
        }
        await store.send(.commitHoldEnded)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingCommitStarted, properties: [.isReplay: .bool(false)])),
        ])
    }

    /// Only the commit page draws the hold button, so a press, a release or a fill arriving on any
    /// other page is stale - one landing as a page slid away - and moves nothing, plays nothing
    /// and reports nothing.
    @Test("a press, a release or a fill arriving off the commit page changes nothing and reports nothing")
    func commitActionsOffThePageDoNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.ratingPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.hapticsService = UnimplementedHapticsService()
            $0.reviewPromptService = UnimplementedReviewPromptService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.commitHoldBegan)
        await store.send(.commitHoldEnded)
        await store.send(.commitFilled)

        await store.finish()
        #expect(store.state.commitHold == OnboardingFeature.CommitHold())
        #expect(await recorder.commands == [])
    }

    /// The page's controls are its hold button and, once the tank is full, Let's go, which is
    /// `nextTapped`; it draws no back arrow and no question's Continue or Not now. Each arriving
    /// there, before the tank is full or after, moves nobody and reports nothing.
    @Test("a stray Continue, Not now or back tap on the commit page moves nobody and reports nothing, before the tank is full and after",
          arguments: [false, true])
    func strayControlsOnTheCommitPageDoNothing(full: Bool) async {
        let recorder = RecordingAnalyticsProvider()
        var initial = Self.commitPage()
        initial.commitHold.isFull = full
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.hapticsService = UnimplementedHapticsService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.continueTapped)
        await store.send(.skipTapped)
        await store.send(.backTapped)

        await store.finish()
        #expect(store.state.step == .commit)
        #expect(await recorder.commands == [])
    }

    // MARK: - The companion's disc on the question pages

    /// The top band's disc is the companion the tour kept, on the seven question pages alone:
    /// not the placement page, whose picture already is the companion, and not a page before the
    /// questions or after them. A question page reached with no companion kept draws none, which
    /// the tour never does, since the companion page's Continue waits for one.
    @Test("the disc is the kept companion on the question pages, and nothing on any other page or without a companion kept")
    func discIsTheKeptCompanionOnTheQuestionPages() {
        let questions: Set<OnboardingFeature.Step> = [.goal, .activity, .obstacles, .otherApps, .otherAppsReason, .source, .walkTime]
        var state = Self.meetPage(Self.jellyfish, name: "Pip")
        for step in OnboardingFeature.Step.allCases {
            state.step = step
            let expected: Species? = questions.contains(step) ? Self.jellyfish : nil
            #expect(state.badgeCompanion == expected, "\(step)")
        }

        let noCompanion = OnboardingFeature.State(startingOn: .goal)
        noCompanion.$profile = Shared(value: OnboardingProfile())
        #expect(noCompanion.badgeCompanion == nil)
    }

    /// The disc hops at every answer that changes, and the count it hops to runs on through the
    /// questions rather than starting again on each page: a page arrived on shows the disc still,
    /// and only an answer changed there moves it. A move between pages, the back arrow's
    /// included, is no change, and neither is an answer tapped again that the page already holds.
    @Test("the count runs on across the questions, moved only by an answer that changes, never by a move between pages; not tracked")
    func discCountRunsOnAcrossTheQuestions() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.goalPage()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.goalTapped(.energy)) {
            $0.goals = OnboardingSelection([.energy])
            $0.companionNudge = 1
        }
        await store.send(.continueTapped) {
            $0.$profile.withLock { $0.goals = [.energy] }
            $0.step = .activity
        }
        #expect(store.state.badgeCompanion == Self.jellyfish)
        await store.send(.activityTapped(.sitting)) {
            $0.activity = OnboardingSelection([.sitting])
            $0.companionNudge = 2
        }
        await store.send(.backTapped) {
            $0.step = .goal
            $0.moveDirection = .back
        }
        // The goal kept, tapped again, unticks it: on a page taking several answers every tap is a
        // change.
        await store.send(.goalTapped(.energy)) {
            $0.goals = OnboardingSelection()
            $0.companionNudge = 3
        }
        await store.send(.goalTapped(.energy)) {
            $0.goals = OnboardingSelection([.energy])
            $0.companionNudge = 4
        }
        await store.send(.continueTapped) {
            $0.step = .activity
            $0.moveDirection = .forward
        }
        // The answer the page already holds, tapped again, is none.
        await store.send(.activityTapped(.sitting))

        await store.finish()
        // Only the Continues report, each keeping its answer; a hop is the disc's alone.
        #expect(await recorder.commands == [
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("goal"), .answerCount: .int(1), .isReplay: .bool(false),
            ])),
            .track(.init(id: .onboardingQuestionAnswered, properties: [
                .question: .string("goal"), .answerCount: .int(1), .isReplay: .bool(false),
            ])),
        ])
    }

    // MARK: - Close (replay-only)

    @Test("showsCloseButton defaults to false (first-launch gate); opt-in for the Settings replay")
    func showsCloseButtonDefaultsOff() {
        #expect(OnboardingFeature.State().showsCloseButton == false)
        #expect(OnboardingFeature.State(showsCloseButton: true).showsCloseButton == true)
    }

    @Test("closeTapped → delegate(.dismissed); not tracked")
    func closeTappedEmitsDismissed() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(showsCloseButton: true)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.closeTapped)
        await store.receive(\.delegate.dismissed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }
}

// MARK: - Stub services

/// Stands in for an `HKError`. Onboarding doesn't link HealthKit and `Models`
/// can't (see `HealthAuthorizationFailure`), so the classifier is driven here
/// through the NSError domain and code it actually matches on. `CustomNSError`
/// is what makes the bridge carry them: a plain Swift error would bridge to its
/// own module-derived domain and code 0. The codes are pinned against the real
/// `HKError.Code` in `AppDependenciesTests`, which may import HealthKit.
private struct HealthKitDomainError: Error, CustomNSError, Sendable {
    static var errorDomain: String { "com.apple.healthkit" }
    let errorCode: Int
}

/// A throw from outside HealthKit's domain - the shape the only production
/// failure recorded so far actually took, and the one an XPC drop-out from the
/// Health daemon takes. `CustomNSError` for the same reason as above: an
/// un-annotated Swift error bridges to a domain derived from its own type name,
/// which would make the expected analytics string a fact about this test file
/// rather than about the classifier.
private struct ForeignDomainError: Error, CustomNSError, Sendable {
    static var errorDomain: String { "NSCocoaErrorDomain" }
    var errorCode: Int { 4097 }
}

/// The throw App Review actually hit on 2.1.0, twice, in Cupertino: Apple's
/// Health sheet is hosted out of process, and this domain is that host session
/// failing rather than anything HealthKit itself reported. It means the sheet
/// never appeared, so there was nothing on screen to decline and every retry
/// returned it again - one reviewer tapped Continue six times and never got into
/// the app. `CustomNSError` for the same reason as the stubs above: the domain
/// has to be the real one, because the analytics string under test is derived
/// from it.
private struct ViewServiceHostSessionError: Error, CustomNSError, Sendable {
    static var errorDomain: String { "_UIViewServiceHostSessionErrorDomain" }
    var errorCode: Int { 0 }
}

private struct StubHealthKitService: HealthKitService {
    /// Defaulted so a test that only cares about `authorizationError` doesn't
    /// have to name a success value it will never reach.
    var result: Result<Bool, StubError> = .success(false)
    /// Drives `hasReadableSteps()` — the onboarding "connected" signal post-fix.
    /// `requestAuthorization()`'s return is no longer the connection signal (it
    /// only presents the sheet / may throw), so a positive value here is what
    /// makes `healthKitConnected` true.
    var cumulativeStepsValue: Int = 0
    /// Drives `requestStatusForAuthorization()` — `.unnecessary` (with no readable steps)
    /// is what trips the onboarding "blocked → Open Health" path. Defaults `.shouldRequest`
    /// so existing call sites keep the fresh-prompt behavior.
    var requestStatus: HealthAuthorizationRequestStatus = .shouldRequest
    /// Takes precedence over `result` when set, so a test can throw an error of
    /// its own choosing - specifically one in HealthKit's NSError domain, which
    /// is what `HealthAuthorizationFailure` classifies on. It's a second channel
    /// rather than a widened `Result` because `Result.Failure` can't be
    /// `any Error & Sendable` (that composition doesn't self-conform), and the
    /// stub has to stay `Sendable` to satisfy `HealthKitService`.
    var authorizationError: (any Error & Sendable)?
    /// The week the plan page reads. Empty by default, which says nothing honest, so a
    /// test that wants the reader's pace on the page names the week it walked.
    var dailyStepsValue: [DayCount] = []
    /// Every window the plan page asked for, so a test can pin the week it reads - and
    /// that a declined read asks for nothing at all.
    let requestedWindows = LockIsolated<[(from: Date, to: Date)]>([])
    func requestAuthorization() async throws -> Bool {
        if let authorizationError { throw authorizationError }
        switch result {
        case .success(let granted): return granted
        case .failure(let error):   throw error
        }
    }
    func requestStatusForAuthorization() async -> HealthAuthorizationRequestStatus { requestStatus }
    func cumulativeSteps(since startDate: Date) async throws -> Int { cumulativeStepsValue }
    func dailySteps(from: Date, to: Date) async throws -> [DayCount] {
        requestedWindows.withValue { $0.append((from: from, to: to)) }
        return dailyStepsValue
    }
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { _ in } }
}

/// The reminders page's notification permission, as scripted, and everything asked of it: how
/// many times Apple's prompt was asked for, and every schedule queued. Models all three states
/// rather than the yes / no the protocol's default derives from `isAuthorized()`, which can never
/// answer `.denied` - the state the page's Open Settings exists for. The state can be changed, so a
/// test can turn notifications on in Settings while the reader is away.
private struct StubNotificationsService: NotificationsService {

    /// One call to `scheduleReminders`: the reminders its requests belong to, and the words of
    /// the first - the next to fire. A reminder is queued as a request per day, so the reminders
    /// are a set.
    struct Scheduled: Equatable, Sendable {
        let reminderIDs: Set<UUID>
        let title: String?
        let body: String?
    }

    let status: LockIsolated<NotificationAuthorization>
    /// What Apple's prompt answers.
    let granted: Bool
    /// Takes precedence over `granted` when set, so a test can make the request throw - the
    /// second channel `StubHealthKitService` has, for the same reason.
    let requestError: (any Error & Sendable)?
    let requests = LockIsolated(0)
    let scheduled = LockIsolated<[Scheduled]>([])

    init(
        status: NotificationAuthorization = .notDetermined,
        granted: Bool = true,
        requestError: (any Error & Sendable)? = nil
    ) {
        self.status = LockIsolated(status)
        self.granted = granted
        self.requestError = requestError
    }

    func requestAuthorization() async throws -> Bool {
        requests.withValue { $0 += 1 }
        if let requestError { throw requestError }
        return granted
    }

    func isAuthorized() async -> Bool { status.value == .authorized }

    func authorizationStatus() async -> NotificationAuthorization { status.value }

    func scheduleReminders(_ requests: [WalkReminderRequest]) async throws {
        scheduled.withValue {
            $0.append(Scheduled(
                reminderIDs: Set(requests.map(\.reminderID)),
                title: requests.first?.title,
                body: requests.first?.body
            ))
        }
    }

    func cancelAllReminders() async {}
}

/// A week of step counts, oldest first. Only the counts matter to the reducer; the days
/// are there because `DayCount` carries one. At file scope rather than on the suite so a
/// static stored on it can be built from one.
private func stepWeek(_ counts: [Int]) -> [DayCount] {
    let end = Date(timeIntervalSince1970: 1_789_000_000)
    return counts.enumerated().map { offset, count in
        let day = end.addingTimeInterval(Double(offset - counts.count) * 86_400)
        return DayCount(day: DayKey(day), count: count)
    }
}

private extension Array where Element: Equatable {

    /// The element just before `element`, or `nil` when it is the first or absent.
    func before(_ element: Element) -> Element? {
        guard let index = firstIndex(of: element), index > startIndex else { return nil }
        return self[index - 1]
    }

    /// The element just after `element`, or `nil` when it is the last or absent.
    func after(_ element: Element) -> Element? {
        guard let index = firstIndex(of: element), index + 1 < endIndex else { return nil }
        return self[index + 1]
    }
}

/// Changes a test's starting shared value by seating a new one, never with `withLock`: a lock
/// taken before the TestStore exists is recorded as a change still to assert, so the store's
/// first send would report it as unexpected.
private func reseat<Value>(_ shared: inout Shared<Value>, _ change: (inout Value) -> Void) {
    var value = shared.wrappedValue
    change(&value)
    shared = Shared(value: value)
}

/// Location authorization for the weather page: what iOS says now (`status`, which a test can
/// change between reads to stand for a trip to Settings), and what the system prompt answers -
/// an answer, or a throw. Allowed by default, which moves a reader past the page with no prompt.
private struct StubLocationService: LocationService {
    func approximateLocation() async throws -> ApproximateLocation { throw LocationServiceError.unavailable }


    let status: LockIsolated<LocationAuthorization>
    /// What the system prompt answers.
    let answer: LocationAuthorization
    /// Takes precedence over `answer` when set, so a test can make the request throw - the
    /// second channel the notifications stub has, for the same reason.
    let requestError: (any Error & Sendable)?
    let requests = LockIsolated(0)

    init(
        status: LocationAuthorization = .allowed,
        answer: LocationAuthorization = .allowed,
        requestError: (any Error & Sendable)? = nil
    ) {
        self.status = LockIsolated(status)
        self.answer = answer
        self.requestError = requestError
    }

    func authorizationStatus() async -> LocationAuthorization { status.value }

    func requestWhenInUseAuthorization() async throws -> LocationAuthorization {
        requests.withValue { $0 += 1 }
        if let requestError { throw requestError }
        status.setValue(answer)
        return answer
    }
}
