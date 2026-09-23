import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import CreatureSimulation
import Foundation
import Models
import SharedUI
import Testing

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

    // MARK: - Linear advancement (screens 1-4)

    @Test("nextTapped advances concept → surface → depth → healthKit, then stops if invoked further on healthKit; tracks one event per tap with the originating step")
    func nextTappedAdvancesPitchScreens() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped) { $0.step = .surface; $0.stepChangedByControl = true }
        await store.send(.nextTapped) { $0.step = .depth; $0.stepChangedByControl = true }
        await store.send(.nextTapped) { $0.step = .healthKit; $0.stepChangedByControl = true }

        // nextTapped on healthKit is a no-op — that screen uses Connect/Skip, not Next.
        // The analytics event still fires (mapping is unconditional on .nextTapped).
        await store.send(.nextTapped)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("concept"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("surface"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("depth"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("health_kit"), .isReplay: .bool(false)])),
        ])
    }

    // MARK: - Pitch-page creatures

    @Test("a creature on a pitch page answering a tap changes no state; tracks tapped or double_tapped with the page, species and stage")
    func pitchCreatureTouchesAreCounted() async throws {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .depth)) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        let octopus = try #require(BundledSpeciesRepository().species(id: "octopus"))
        let adult = try #require(octopus.growthStages.last)
        let adultIndex = octopus.growthStages.count - 1

        // No state closure: the reaction plays in the scene, and the reducer only counts.
        await store.send(.pitchCreatureTouched(species: octopus, stage: adult, gesture: .tap))
        await store.send(.pitchCreatureTouched(species: octopus, stage: adult, gesture: .doubleTap))

        await store.finish()
        let recorded = await recorder.commands
        let properties: [AnalyticsParameterId: AnalyticsValue] = [
            .step: .string("depth"),
            .speciesId: .string("octopus"),
            .creatureStage: .string(adult.id),
            .creatureStageIndex: .int(adultIndex),
            .isReplay: .bool(false),
        ]
        #expect(recorded == [
            .track(.init(id: .onboardingCreatureTapped, properties: properties)),
            .track(.init(id: .onboardingCreatureDoubleTapped, properties: properties)),
        ])
    }

    // MARK: - Page one's growth

    @Test("page one's betta grows once: a hold at its start, a beat to the sub-adult, a stop for its stage-up, a beat to the adult, one stage-up haptic and one event")
    func conceptGrowthRunsOnce() async throws {
        let recorder = RecordingAnalyticsProvider()
        let haptics = RecordingHapticsService()
        let clock = TestClock()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = haptics
            $0.continuousClock = clock
        }
        let betta = try #require(OnboardingShowcase.growthSpecies)
        let adult = try #require(betta.growthStages.last)

        // Nothing moves yet: the bar holds its starting steps.
        await store.send(.conceptGrowthBegan) { $0.conceptGrowth = .holding }
        // The scene reporting ready again, or a second page view, starts nothing.
        await store.send(.conceptGrowthBegan)

        await clock.advance(by: OnboardingFeature.ConceptGrowth.hold)
        await store.receive(\.conceptGrowthAdvanced) { $0.conceptGrowth = .fillingToMiddle }
        await clock.advance(by: OnboardingFeature.ConceptGrowth.beat)
        await store.receive(\.conceptGrowthAdvanced) { $0.conceptGrowth = .growingAtMiddle }
        await clock.advance(by: OnboardingFeature.ConceptGrowth.stageUpHold)
        await store.receive(\.conceptGrowthAdvanced) { $0.conceptGrowth = .fillingToFull }
        await clock.advance(by: OnboardingFeature.ConceptGrowth.beat)
        await store.receive(\.conceptGrowthAdvanced) { $0.conceptGrowth = .grown }

        // A stray advance after it has grown changes nothing: it never goes back.
        await store.send(.conceptGrowthAdvanced)

        await store.finish()
        #expect(await haptics.calls == [.stageAdvanced])
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingCreatureGrown, properties: [
                .step: .string("concept"),
                .speciesId: .string(betta.id),
                .creatureStage: .string(adult.id),
                .creatureStageIndex: .int(betta.growthStages.count - 1),
                .isReplay: .bool(false),
            ])),
        ])
    }

    @Test("a betta that finishes growing after the page was left gives no haptic and reports nothing")
    func conceptGrowthOffThePageIsSilent() async {
        let recorder = RecordingAnalyticsProvider()
        let haptics = RecordingHapticsService()
        let clock = TestClock()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = haptics
            $0.continuousClock = clock
        }

        await store.send(.conceptGrowthBegan) { $0.conceptGrowth = .holding }
        await store.send(.nextTapped) { $0.step = .surface; $0.stepChangedByControl = true }

        await clock.advance(by: OnboardingFeature.ConceptGrowth.hold)
        await store.receive(\.conceptGrowthAdvanced) { $0.conceptGrowth = .fillingToMiddle }
        await clock.advance(by: OnboardingFeature.ConceptGrowth.beat)
        await store.receive(\.conceptGrowthAdvanced) { $0.conceptGrowth = .growingAtMiddle }
        await clock.advance(by: OnboardingFeature.ConceptGrowth.stageUpHold)
        await store.receive(\.conceptGrowthAdvanced) { $0.conceptGrowth = .fillingToFull }
        await clock.advance(by: OnboardingFeature.ConceptGrowth.beat)
        // Still grows, so the page shows the adult if they swipe back.
        await store.receive(\.conceptGrowthAdvanced) { $0.conceptGrowth = .grown }

        await store.finish()
        #expect(await haptics.calls.isEmpty)
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("concept"), .isReplay: .bool(false)])),
        ])
    }

    /// The bar stops at its middle line for the whole of the betta's stage-up there, the
    /// way the tank's bar stops at every line it reaches, and sets off for the full bar
    /// only once the stage-up has played. It used to set off on the very beat that
    /// turned the betta into a sub-adult, so the stage-up played under a bar that was
    /// already moving on.
    @Test("page one's bar waits at its middle line until the betta's stage-up there has played")
    func conceptGrowthWaitsOutTheMiddleStageUp() async throws {
        let recorder = RecordingAnalyticsProvider()
        let clock = TestClock()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
            $0.hapticsService = RecordingHapticsService()
            $0.continuousClock = clock
        }
        let growth = OnboardingFeature.ConceptGrowth.self
        let betta = try #require(OnboardingShowcase.growthSpecies)
        let adult = try #require(betta.growthStages.last)

        await store.send(.conceptGrowthBegan) { $0.conceptGrowth = .holding }
        await clock.advance(by: growth.hold)
        await store.receive(\.conceptGrowthAdvanced) { $0.conceptGrowth = .fillingToMiddle }
        // The bar reaches its middle line, and the betta starts turning into a
        // sub-adult there.
        await clock.advance(by: growth.beat)
        await store.receive(\.conceptGrowthAdvanced) { $0.conceptGrowth = .growingAtMiddle }

        // A moment short of the stage-up's end, nothing has set the bar moving again.
        // The store is exhaustive, so this send fails if an advance has already
        // arrived; otherwise a second begin changes nothing.
        await clock.advance(by: growth.stageUpHold - .milliseconds(1))
        await store.send(.conceptGrowthBegan)

        // Once it has played, the bar climbs on.
        await clock.advance(by: .milliseconds(1))
        await store.receive(\.conceptGrowthAdvanced) { $0.conceptGrowth = .fillingToFull }
        await clock.advance(by: growth.beat)
        await store.receive(\.conceptGrowthAdvanced) { $0.conceptGrowth = .grown }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingCreatureGrown, properties: [
                .step: .string("concept"),
                .speciesId: .string(betta.id),
                .creatureStage: .string(adult.id),
                .creatureStageIndex: .int(betta.growthStages.count - 1),
                .isReplay: .bool(false),
            ])),
        ])
    }

    @Test("an advance before the growth has started changes nothing; not tracked")
    func conceptGrowthWaitsForItsStart() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }
        await store.send(.conceptGrowthAdvanced)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - HealthKit screen

    @Test("connectHealthTapped → steps readable: marks connected and completes the tour; tracks prompted, resolved(true), completed")
    func connectHealthGrantedAdvances() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            // Sheet completes (result) AND steps are readable (cumulativeSteps>0)
            // → healthKitConnected = true. Readable steps are the connection
            // signal, not the request's own return value.
            $0.healthKitService = StubHealthKitService(result: .success(true), cumulativeStepsValue: 5_000)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.healthKitConnected = true
        }
        // Health is the last page, so the sheet resolving is what ends the tour.
        await store.receive(\.delegate.completed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingHealthKitResolved, properties: [.granted: .bool(true), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(true), .isReplay: .bool(false),
            ])),
        ])
    }

    @Test("connectHealthTapped → declined (granted=false): still completes, connected stays false; tracks prompted, resolved(false), completed")
    func connectHealthDeclinedStillAdvances() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(false))
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
        }
        // Declining is a valid choice and never blocks the tour.
        await store.receive(\.delegate.completed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingHealthKitResolved, properties: [.granted: .bool(false), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(false), .isReplay: .bool(false),
            ])),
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
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(authorizationError: ViewServiceHostSessionError())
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
        // dismissal that left them here would be a dead end. Health is the last page
        // now, so what the dismissal owes is the completion itself.
        await store.send(.errorAlert(.alert(.presented(.ok)))) {
            $0.errorAlert.alert = nil
            $0.advancesAfterErrorAlert = false
        }
        await store.receive(\.delegate.completed)
        // Health is reported ungranted rather than quietly assumed - moving on is
        // about not stranding the user, never about pretending the grant happened.
        #expect(store.state.healthKitConnected == false)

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
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(false), .isReplay: .bool(false),
            ])),
        ])
    }

    @Test("skipTapped on healthKit: completes without calling the service; tracks onboarding_health_kit_skipped then completed")
    func skipFromHealthKitDoesNotCallService() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.skipTapped)
        await store.receive(\.delegate.completed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitSkipped, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingCompleted, properties: [
                .healthKitGranted: .bool(false), .isReplay: .bool(false),
            ])),
        ])
    }

    @Test("OK on the Health error alert dismisses it and completes; dismissal itself emits no extra analytics beyond the completion")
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
        }
        await store.receive(\.delegate.completed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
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

    // MARK: - View lifecycle

    /// The reason the funnel is built on arrivals rather than on the buttons that cause them.
    ///
    /// The tour is a paged `TabView` bound to `store.step`, so a swipe moves the user forward
    /// while touching no reducer case at all - `onboarding_next_tapped` never fires. A real
    /// session showed exactly that: taps recorded for `surface` and `depth`, nothing for
    /// `concept`, because the first page was swiped past. Two other advances are also
    /// buttonless: the Health sheet resolving auto-advances, and its error alert advances on
    /// dismissal.
    ///
    /// `stepAppeared` is what the view sends for every one of those, so counting unique users
    /// per `step` gives drop-off that does not depend on how the user moved.
    @Test("a forward step arrival is tracked however the user got there",
          arguments: OnboardingFeature.Step.allCases.dropFirst())
    func stepArrivalIsTracked(step: OnboardingFeature.Step) async throws {
        let from = try #require(OnboardingFeature.Step(rawValue: step.rawValue - 1))
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // No state change: the step has already moved by the time the view reports it, which
        // is what lets one `onChange` stand in for every route into the step.
        await store.send(.stepAppeared(from: from, to: step))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .onboardingStepViewed,
                properties: [
                    .step:      .string(step.analyticsName),
                    .direction: .string("forward"),
                    // Nothing set the control flag, which is exactly what a pager swipe
                    // looks like - and what these cases are standing in for.
                    .via:       .string("swipe"),
                    .isReplay:  .bool(false),
                ]
            )),
        ])
    }

    /// The pager swipes backwards too, and an arrival from behind is not a funnel stage. A
    /// replay in the 2026-09-04 device log ran notifications, health_kit, depth, surface,
    /// depth, health_kit, notifications - so `depth` reported three arrivals and `surface`
    /// two, from someone who had already seen every screen and was only browsing.
    ///
    /// One `onChange` still stands in for every route, which is the whole point of reporting
    /// arrival rather than taps; the direction is what stops that generality from turning a
    /// back-swipe into a stage.
    ///
    /// Every step with a page after it, read off the enum. The Health page lost its
    /// successor when the notifications page went, and the list written out by hand here
    /// kept it anyway.
    @Test("a backward arrival says so, so a back-swipe is not read as a funnel stage",
          arguments: OnboardingFeature.Step.allCases.dropLast())
    func backwardStepArrivalIsMarked(step: OnboardingFeature.Step) async throws {
        let from = try #require(OnboardingFeature.Step(rawValue: step.rawValue + 1))
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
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
                    // Nothing set the control flag, which is exactly what a pager swipe
                    // looks like - and what these cases are standing in for.
                    .via:       .string("swipe"),
                    .isReplay:  .bool(false),
                ]
            )),
        ])
    }

    /// The whole reason `via` exists: a screen crossed by swipe emits **nothing** of its
    /// own - no prompt, no resolve, no skip, no continue - so a page could go unseen with
    /// nothing in the stream to say so. A device log went `step_viewed { health_kit }` →
    /// `step_viewed { notifications }` with no event between them, which left
    /// `onboarding_health_kit_prompted` - the denominator for `resolved` - blind to those
    /// users, and `onboarding_completed { healthKitGranted: false }` indistinguishable from
    /// a decline.
    ///
    /// The pager moves one page at a time, so this arrival names the screen that was left:
    /// a forward arrival at `health_kit` IS a depth screen crossed.
    ///
    /// Note what this can no longer catch. Health is the last page now, so a swipe *past*
    /// it has no arrival to report - a tour abandoned there emits no completion at all,
    /// which is its own readable signal but a different one.
    @Test("a screen crossed by swipe reports itself as a swipe")
    func swipingPastAScreenIsCountable() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // The binding already moved; the view reports the arrival. No control ran.
        await store.send(.stepAppeared(from: .depth, to: .healthKit))

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .onboardingStepViewed,
                properties: [
                    .step:      .string("health_kit"),
                    .direction: .string("forward"),
                    .via:       .string("swipe"),
                    .isReplay:  .bool(false),
                ]
            )),
        ])
    }

    /// The other half: leaving the same screen by its own control reports `control`, so the
    /// two are separable rather than the swipe being inferred from an absence. That inference
    /// was once unsafe because ordering held only within one action; it holds across actions
    /// now, but it would still need every exit event known by name and delivered, which the
    /// property does not.
    @Test("leaving a screen by its own control reports the arrival as a control")
    func leavingByControlReportsAControl() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .depth)) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.nextTapped) {
            $0.step = .healthKit
            $0.stepChangedByControl = true
        }
        // The view's `onChange` follows the binding the reducer just moved.
        await store.send(.stepAppeared(from: .depth, to: .healthKit)) {
            $0.stepChangedByControl = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.contains(.track(.init(
            id: .onboardingStepViewed,
            properties: [
                .step:      .string("health_kit"),
                .direction: .string("forward"),
                .via:       .string("control"),
                .isReplay:  .bool(false),
            ]
        ))))
        // And the flag is spent by the arrival that read it, so a swipe straight afterwards
        // is not mistaken for the control that moved the step before it.
        #expect(store.state.stepChangedByControl == false)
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

        await store.send(.nextTapped) { $0.step = .surface; $0.stepChangedByControl = true }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .onboardingNextTapped,
                properties: [.step: .string("concept"), .isReplay: .bool(isReplay)]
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

        await store.send(.onLoad)
        await store.receive(\.permissionStatusResolved)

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

    @Test("onLoad probes permission status and emits screen(.onboarding); ungranted leaves state untouched")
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

        await store.send(.onLoad)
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

        await store.send(.onLoad)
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

        await store.send(.onLoad)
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

    @Test("refreshPermissionStatus clears healthKitAccessBlocked once steps become readable (granted in Health, returned)")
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
        #expect(recorded == [])
    }

    @Test("openHealthSettingsTapped (blocked state) opens the Health app and tracks the event; does not complete the tour")
    func openHealthSettingsOpensHealthApp() async {
        let recorder = RecordingAnalyticsProvider()
        let captured = LockIsolated<[URL]>([])
        let store = TestStore(initialState: OnboardingFeature.State(startingOn: .healthKit)) {
            OnboardingFeature()
        } withDependencies: {
            $0.openURL = OpenURLEffect { url in
                captured.withValue { $0.append(url) }
                return true
            }
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.openHealthSettingsTapped)

        await store.finish()
        #expect(captured.value == [URL(string: "x-apple-health://")!])
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .onboardingHealthKitSettingsOpened, properties: [.isReplay: .bool(false)]))])
    }

    @Test("refreshPermissionStatus re-probes and clears the blocked state (granted in the Health app, then returned); not tracked")
    func refreshUpdatesHealthStatus() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.healthKitAccessBlocked = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            // Readable now - the user turned Steps on in the Health app and came back.
            $0.healthKitService = StubHealthKitService(result: .success(true), cumulativeStepsValue: 5_000)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshPermissionStatus)
        await store.receive(\.permissionStatusResolved) {
            $0.healthKitConnected = true
            $0.healthKitAccessBlocked = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == []) // refresh, unlike onLoad, does not emit screen(.onboarding)
    }

    @Test("continueTapped on healthKit (already connected) completes; tracks the already-granted advance then the completion")
    func continueFromHealthKitCompletes() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = OnboardingFeature.State(startingOn: .healthKit)
        initial.healthKitConnected = true
        let store = TestStore(initialState: initial) {
            OnboardingFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let expectedResult = OnboardingFeature.OnboardingResult(healthKitGranted: true)

        await store.send(.continueTapped)
        await store.receive(\.delegate.completed, expectedResult)

        await store.finish()
        let recorded = await recorder.commands
        // Not silent: this is the third way to leave the Health step, and the one a
        // returning user takes. Without it they pass the screen leaving no trace.
        #expect(recorded == [
            .track(.init(id: .onboardingHealthKitContinued, properties: [.isReplay: .bool(false)])),
            .track(.init(
                id: .onboardingCompleted,
                properties: [
                    .isReplay: .bool(false),
                    .healthKitGranted: .bool(true),
                ]
            )),
        ])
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

    @Test("full happy-path: 4 screens with Health granted ends in delegate(.completed); tracks the full event sequence")
    func fullHappyPathCompletes() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: OnboardingFeature.State()) {
            OnboardingFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(result: .success(true), cumulativeStepsValue: 5_000)
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let expectedResult = OnboardingFeature.OnboardingResult(healthKitGranted: true)

        await store.send(.nextTapped) { $0.step = .surface; $0.stepChangedByControl = true }
        await store.send(.nextTapped) { $0.step = .depth; $0.stepChangedByControl = true }
        await store.send(.nextTapped) { $0.step = .healthKit; $0.stepChangedByControl = true }
        await store.send(.connectHealthTapped) {
            $0.isRequestingPermission = true
        }
        await store.receive(\.healthAuthResponse.success) {
            $0.isRequestingPermission = false
            $0.healthKitConnected = true
        }
        await store.receive(\.delegate.completed, expectedResult)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("concept"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("surface"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingNextTapped, properties: [.step: .string("depth"), .isReplay: .bool(false)])),
            .track(.init(id: .onboardingHealthKitPrompted, properties: [.isReplay: .bool(false)])),
            .track(.init(id: .onboardingHealthKitResolved, properties: [.granted: .bool(true), .isReplay: .bool(false)])),
            .track(.init(
                id: .onboardingCompleted,
                properties: [
                    .isReplay: .bool(false),
                    .healthKitGranted: .bool(true),
                ]
            )),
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
    func requestAuthorization() async throws -> Bool {
        if let authorizationError { throw authorizationError }
        switch result {
        case .success(let granted): return granted
        case .failure(let error):   throw error
        }
    }
    func requestStatusForAuthorization() async -> HealthAuthorizationRequestStatus { requestStatus }
    func cumulativeSteps(since startDate: Date) async throws -> Int { cumulativeStepsValue }
    func dailySteps(from: Date, to: Date) async throws -> [DayCount] { [] }
    func monthlyAverageSteps(from: Date, to: Date) async throws -> [MonthAverage] { [] }
    func stepUpdates(since startDate: Date) -> AsyncStream<Int> { AsyncStream { _ in } }
}

