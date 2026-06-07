import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import CreatureSimulation
import Foundation
import Models
import SharedUI
import Sharing
import Testing

@testable import Tank

@MainActor
struct TankFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - Empty state

    @Test("createFirstTankTapped emits .delegate(.openNewTankFlow) for the parent NavigationStack to push")
    func createFirstTankRequestsPush() async {
        let store = Self.makeStore(
            currentTank: nil,
            lifetimeTanksStarted: 0
        )

        await store.send(.createFirstTankTapped)
        await store.receive(\.delegate.openNewTankFlow)
    }

    // MARK: - New-tank confirm

    @Test("newTankConfirmed builds a fresh tank, increments ordinal, dispatches progression.tankStarted")
    func newTankConfirmedBuildsTank() async {
        let creationDate = Self.fixedNow
        let newTankID = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001")!

        let store = Self.makeStore(
            currentTank: nil,
            lifetimeTanksStarted: 0,
            now: creationDate,
            uuid: UUIDGenerator { newTankID }
        )
        // pushSimulationInputs runs after every action and mutates
        // `state.simulation` from defaults to populated once a tank exists.
        // That diff is exhaustively tested in CreatureSimulationFeatureTests;
        // here we focus on the tank-construction contract and skip the
        // composed-child diff. Same concession as `quickAddDispatchesEverywhere`.
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Journey is now explicit (post Journey-Picker step). The picker
        // seeds its selection with `JourneyRepository.defaultJourney(for:)`,
        // so the test passes the same default in here to lock the
        // tank → journey wiring contract for the canonical flow.
        let freshwaterDrift = BundledJourneyRepository.shared.defaultJourney(for: .freshwater)

        await store.send(.newTankConfirmed(
            theme: .freshwater,
            journey: freshwaterDrift,
            species: Self.goldfish,
            name: "Goldie"
        )) {
            $0.$lifetimeTanksStarted.withLock { $0 = 1 }
            $0.$currentTank.withLock { $0 = Tank(
                id: newTankID,
                startedAt: creationDate,
                tankStartStepsSnapshot: 0,
                tankOrdinal: 1,
                companionSpecies: Self.goldfish,
                journeyID: BundledJourneyRepository.JourneyID.freshwaterDrift,
                // Snapshotted from the species's stage count − 1 (5 goldfish
                // stages → 4 water segments, one per stage transition) and
                // the journey's segment count (5 for the v1 default
                // freshwater drift). Locks the per-tank bar density even if
                // the bundled catalog rebalances either count later.
                waterSegmentsPerBar: 4,
                stepsSegmentsPerBar: 5,
                companionName: "Goldie",
                waterLogs: [],
                decorPlacements: [],
                completedAt: nil
            ) }
            $0.$daysActive.withLock { _ = $0.insert(DayKey(creationDate)) }
        }

        await store.receive(\.progression.tankStarted)
    }

    #if DEBUG
    // MARK: - DEBUG step shortcut

    @Test("debugAddStepsTapped bumps lifetime steps by 5,000 and forwards progression.stepsChanged")
    func debugAddStepsBumpsAndForwards() async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(waterLogCount: 0),
            lifetimeSteps: 0
        )
        // pushSimulationInputs mutates `state.simulation` after every action;
        // that diff is covered in CreatureSimulationFeatureTests. Same
        // concession as the other Tank tests.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.debugAddStepsTapped) {
            $0.$lifetimeSteps.withLock { $0 = 5_000 }
        }
        await store.receive(\.progression.stepsChanged)
    }

    @Test("debugRemoveStepsTapped decrements lifetime steps by 5,000 and forwards progression.stepsChanged")
    func debugRemoveStepsDecrementsAndForwards() async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(waterLogCount: 0),
            lifetimeSteps: 12_000
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.debugRemoveStepsTapped) {
            $0.$lifetimeSteps.withLock { $0 = 7_000 }
        }
        await store.receive(\.progression.stepsChanged)
    }

    @Test("debugRemoveStepsTapped clamps lifetime steps at 0 (never negative)")
    func debugRemoveStepsClampsAtZero() async {
        let store = Self.makeStore(
            currentTank: Self.activeTank(waterLogCount: 0),
            lifetimeSteps: 3_000
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.debugRemoveStepsTapped) {
            $0.$lifetimeSteps.withLock { $0 = 0 }
        }
        await store.receive(\.progression.stepsChanged)
    }
    #endif

    // MARK: - Quick add water

    @Test("quickAddWaterTapped on completed tank is a no-op")
    func quickAddOnCompletedTankNoOp() async {
        let completed = Self.activeTank(waterLogCount: 15, completedAt: Self.fixedNow)
        let store = Self.makeStore(currentTank: completed)
        // pushSimulationInputs mutates `state.simulation` from defaults to
        // populated on the first action — covered in CreatureSimulationFeatureTests.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.phone))
        // No effect (no .receive), no Tank-owned state mutation expected.
    }

    @Test("quickAddWaterTapped logs via repository, dispatches progression (which appends to waterLogs), and emits delegate")
    func quickAddDispatchesEverywhere() async {
        let active = Self.activeTank(waterLogCount: 0)
        let entry = HydrationEntry(
            id: UUID(uuidString: "BB000000-0000-0000-0000-000000000001")!,
            loggedAt: Self.fixedNow
        )

        let store = Self.makeStore(
            currentTank: active,
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry))
        )
        // The action travels through Tank → Progression's `Scope`, and the
        // inner reducer mutates Progression-scoped fields (lastWaterSegment,
        // lastCreatureStage) plus the shared tank backing in addition to the
        // top-level mutations Tank itself applies. Asserting every nested
        // mutation in TestStore's exhaustive diff is brittle for composed
        // reducers — same pragmatic concession the Gallery / Settings test
        // suites make. The action *order* and the dispatched delegates are
        // still verified below, which is the contract that matters.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.phone))
        await store.receive(\.waterLogResult.success)
        await store.receive(\.progression.waterLogged)
        await store.receive(\.delegate.waterLogged)
    }

    @Test(
        "quickAddWaterTapped attributes tankQuickAddWaterTapped to its source",
        arguments: [WaterLogSource.phone, .watch]
    )
    func quickAddTracksSource(_ source: WaterLogSource) async {
        let entry = HydrationEntry(
            id: UUID(uuidString: "BB000000-0000-0000-0000-000000000002")!,
            loggedAt: Self.fixedNow
        )
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: Self.activeTank(waterLogCount: 0),
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry)),
            recorder: recorder
        )
        // One log on a fresh tank #1 stays below the first water-segment
        // threshold, so the quick-add is the only tracked event — no stage /
        // completion analytics to crowd the assertion.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(source))
        await store.finish()

        #expect(await recorder.commands == [
            .track(.init(
                id: .tankQuickAddWaterTapped,
                properties: [.source: .string(source.rawValue)]
            )),
        ])
    }

    // MARK: - Sheet presentations

    @Test("viewWaterLogsTapped presents the WaterLog sheet")
    func viewLogsPresentsSheet() async {
        let active = Self.activeTank(waterLogCount: 0)
        let store = Self.makeStore(currentTank: active)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.viewWaterLogsTapped) {
            $0.waterLog = .init(entryDate: Self.fixedNow)
        }
    }

    @Test("waterLog deletedEntry delegate forwards to progression.waterLogRemoved")
    func waterLogDeleteForwardsToProgression() async {
        let active = Self.activeTank(waterLogCount: 3)
        let removeID = active.waterLogs[0].id
        let store = Self.makeStore(currentTank: active, now: Self.fixedNow)
        // Composed Tank → Progression scope mutates nested + shared fields;
        // the exhaustive diff is brittle here (same concession as the
        // quickAdd test). The behavior under test: the WaterLog sheet's
        // `.deletedEntry` delegate is forwarded to
        // `progression.waterLogRemoved` so the water bar / creature stage
        // re-derive after a swipe-delete.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.viewWaterLogsTapped) {
            $0.waterLog = .init(entryDate: Self.fixedNow)
        }
        await store.send(.waterLog(.presented(.delegate(.deletedEntry(removeID)))))
        await store.receive(\.progression.waterLogRemoved)
    }

    @Test("crossing a water segment forwards progression.creatureAdvanced into simulation.stageAdvanced; flag survives pushSimulationInputs and clears after the timer")
    func creatureAdvancedForwardsToSimulationStageTransition() async {
        // activeTank uses the Tank.init default 5-segment water bar; on
        // tank #1's 15-log budget the first segment threshold is the 3rd
        // log, so 2 pre-existing logs + this quick-add (= 3) crosses one
        // segment and ProgressionFeature emits `creatureAdvanced`.
        let active = Self.activeTank(waterLogCount: 2)
        let entry = HydrationEntry(
            id: UUID(uuidString: "CC000000-0000-0000-0000-000000000001")!,
            loggedAt: Self.fixedNow
        )
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: active,
            now: Self.fixedNow,
            hydrationRepository: StubHydrationRepository(addOutcome: .success(entry)),
            continuousClock: clock
        )
        // Composed Tank → Progression → Simulation scopes mutate many
        // nested fields; assert the forwarding contract + the flag, not the
        // exhaustive diff (same concession as quickAddDispatchesEverywhere).
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.quickAddWaterTapped(.phone))
        await store.receive(\.waterLogResult.success)
        await store.receive(\.progression.waterLogged)
        await store.receive(\.progression.delegate.creatureAdvanced)
        await store.receive(\.simulation.stageAdvanced)

        // The forward set the transition flag, and the pushSimulationInputs
        // that runs after every action only recomputes render targets — it
        // did NOT clobber it.
        #expect(store.state.simulation.activeStageTransition != nil)

        // Lifecycle is reducer-canonical through the composed Scope too:
        // advancing the injected clock clears the flag.
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)
        #expect(store.state.simulation.activeStageTransition == nil)
    }

    // MARK: - Pill taps

    @Test("galleryPillTapped emits delegate.openGallery")
    func galleryPillEmitsDelegate() async {
        let store = Self.makeStore(currentTank: Self.activeTank(waterLogCount: 0))
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.galleryPillTapped)
        await store.receive(\.delegate.openGallery)
    }

    @Test("daysPillTapped is a no-op (TODO: expanded stats)")
    func daysPillNoOp() async {
        let store = Self.makeStore(currentTank: Self.activeTank(waterLogCount: 0))
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.daysPillTapped)
    }

    // MARK: - Completed-tank "Start a new tank"

    @Test("startNewTankTapped emits .delegate(.openNewTankFlow); tracks tankStartNewTapped")
    func startNewTankEmitsDelegate() async {
        let completed = Self.activeTank(waterLogCount: 15, completedAt: Self.fixedNow)
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: completed,
            recorder: recorder
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.startNewTankTapped)
        await store.receive(\.delegate.openNewTankFlow)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .tankStartNewTapped))])
    }

    @Test("completedRecord resolves the archived record by tankID once the tank is completed")
    func completedRecordResolvesByTankID() {
        let completed = Self.activeTank(waterLogCount: 15, completedAt: Self.fixedNow)
        let record = Self.galleryRecord(for: completed)
        let other = Self.galleryRecord(
            for: Self.activeTank(waterLogCount: 1, completedAt: Self.fixedNow),
            id: UUID(uuidString: "DD000000-0000-0000-0000-0000000000FF")!,
            tankID: UUID(uuidString: "BB000000-0000-0000-0000-0000000000FF")!
        )
        let state = TankFeature.State(
            currentTank: Shared(value: completed),
            lifetimeSteps: Shared(value: 0),
            lifetimeTanksStarted: Shared(value: 1),
            galleryRecords: Shared(value: [other, record]),
            daysActive: Shared(value: [])
        )
        #expect(state.completedRecord == record)

        let activeState = TankFeature.State(
            currentTank: Shared(value: Self.activeTank(waterLogCount: 0)),
            lifetimeSteps: Shared(value: 0),
            lifetimeTanksStarted: Shared(value: 1),
            galleryRecords: Shared(value: [record]),
            daysActive: Shared(value: [])
        )
        #expect(activeState.completedRecord == nil)
    }

    @Test("shareCompletionTapped on a completed tank → shares the matured creature portrait; tracks tankCompletionShareTapped")
    func shareCompletionSharesMaturePortrait() async {
        let completed = Self.activeTank(waterLogCount: 15, completedAt: Self.fixedNow)
        let record = Self.galleryRecord(for: completed)
        let sharer = RecordingSharingService()
        let recorder = RecordingAnalyticsProvider()
        let store = Self.makeStore(
            currentTank: completed,
            lifetimeTanksStarted: 1,
            galleryRecords: [record],
            sharingService: sharer,
            recorder: recorder
        )
        // pushSimulationInputs mutates `state.simulation` after every action;
        // this test asserts the share request + analytics, not render inputs.
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.shareCompletionTapped)

        await store.finish()
        let matureIndex = max(0, record.species.growthStages.count - 1)
        #expect(await sharer.shared == [.creaturePortrait(record, stageIndex: matureIndex)])
        #expect(await recorder.commands == [
            .track(.init(
                id: .tankCompletionShareTapped,
                properties: [
                    .speciesId:   .string(record.species.id),
                    .theme:       .string(record.theme.analyticsName),
                    .tankOrdinal: .int(record.tankOrdinal),
                ]
            )),
        ])
    }

    @Test("completedSceneAppeared on a completed tank replays the bloom and starts the cancellable celebration beat")
    func completedSceneAppearedReplaysBloom() async {
        let completed = Self.activeTank(waterLogCount: 15, completedAt: Self.fixedNow)
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: completed,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.completedSceneAppeared)
        await store.receive(\.simulation.completionBloom)
        #expect(store.state.simulation.activeStageTransition != nil)

        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)
        #expect(store.state.simulation.activeStageTransition == nil)

        // `.completionBloom` on a completed tank also started the periodic
        // celebration-beat loop. Turn Reduce Motion on, then let the next
        // beat tick fire — the beat handler self-cancels the loop under RM,
        // so the test can finish with no effect left in flight.
        await store.send(.reduceMotionChanged(true))
        await clock.advance(
            by: .seconds(CreatureSimulationFeature.celebrationBeatInterval)
        )
        await store.receive(\.simulation.celebrationBeat)
        await store.finish()
        #expect(store.state.simulation.activeReaction == nil)
    }

    @Test("completedSceneAppeared on an in-progress tank is a no-op (no bloom)")
    func completedSceneAppearedNoOpWhenActive() async {
        let store = Self.makeStore(currentTank: Self.activeTank(waterLogCount: 0))
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.completedSceneAppeared)
        // Tank not completed → guarded `.none`, no simulation effect.
        #expect(store.state.simulation.activeStageTransition == nil)
    }

    @Test("progression.tankCompleted archives the tank and fires the celebratory haptic + in-scene bloom")
    func tankCompletedFiresHapticAndBloom() async {
        let spy = SpyHapticsService()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: Self.activeTank(waterLogCount: 15),
            lifetimeTanksStarted: 2,  // not the first tank → no review-prompt effect
            notificationsService: PassthroughNotificationsService(),
            hapticsService: spy,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.progression(.delegate(.tankCompleted)))

        // Auto-archived at the completion instant.
        #expect(store.state.galleryRecords.count == 1)
        #expect(store.state.currentTank?.completedAt != nil)

        await store.receive(\.simulation.completionBloom)
        await store.receive(\.delegate.tankCompleted)

        // Bloom stage-transition timer clears.
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)

        // The completed tank also started the periodic celebration-beat
        // loop; turn Reduce Motion on and let the next tick self-cancel it
        // so the store finishes with nothing in flight.
        await store.send(.reduceMotionChanged(true))
        await clock.advance(
            by: .seconds(CreatureSimulationFeature.celebrationBeatInterval)
        )
        await store.receive(\.simulation.celebrationBeat)
        await store.finish()

        // The payoff buzz fired exactly once, at the completion moment.
        #expect(await spy.celebrateCount == 1)
    }

    @Test("completing a tank with sound on switches the ambient loop to the celebration cue")
    func tankCompletedSwitchesAudioToCelebration() async {
        let active = Self.activeTank(waterLogCount: 15)
        let audio = RecordingAmbientAudioService()
        let clock = TestClock()
        let store = Self.makeStore(
            currentTank: active,
            lifetimeTanksStarted: 2,  // not the first tank → no review-prompt effect
            soundEnabled: true,
            notificationsService: PassthroughNotificationsService(),
            hapticsService: SpyHapticsService(),
            ambientAudioService: audio,
            continuousClock: clock
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Becoming visible starts the active journey's loop.
        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
            $0.audioJourneyID = active.journeyID
        }

        // Completion flips the loop to the celebration cue — the journey id is
        // unchanged at completion, so the reducer-level switch in the
        // tankCompleted handler is the only thing that does it.
        await store.send(.progression(.delegate(.tankCompleted))) {
            $0.audioJourneyID = AmbientAudioID.tankComplete
        }

        // Settle the completion bloom + celebration-beat loop (their own
        // behavior is asserted in tankCompletedFiresHapticAndBloom; here we
        // only care about the audio switch).
        await store.receive(\.simulation.completionBloom)
        await store.receive(\.delegate.tankCompleted)
        await clock.advance(by: StageTransition.duration)
        await store.receive(\.simulation.stageTransitionFinished)
        await store.send(.reduceMotionChanged(true))
        await clock.advance(by: .seconds(CreatureSimulationFeature.celebrationBeatInterval))
        await store.receive(\.simulation.celebrationBeat)
        await store.finish()

        #expect(await audio.calls == [
            .play(journeyID: active.journeyID),
            .play(journeyID: AmbientAudioID.tankComplete),
        ])
    }

    // MARK: - Reaction sound effects

    @Test("a creature reaction plays its one-shot effect when the scene is audible")
    func reactionPlaysSoundEffectWhenAudible() async {
        let active = Self.activeTank(waterLogCount: 3)
        let sfx = RecordingSoundEffectService()
        let store = Self.makeStore(
            currentTank: active,
            soundEnabled: true,
            // Recording (not the default Inert) so the ambient `play` that
            // becoming-visible kicks off completes instead of suspending forever.
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Sound on + visible + foregrounded (default) = the scene is audible.
        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
            $0.audioJourneyID = active.journeyID
        }
        // Double-tap is the one deterministic reaction (.fart) — no RNG needed;
        // it flips `simulation.activeReaction`, which the Tank `onChange` hook
        // turns into a one-shot play.
        await store.send(.simulation(.creatureDoubleTapped))
        await store.finish()

        #expect(await sfx.calls == [.play(name: "reaction-fart")])
    }

    @Test("a creature reaction is silent when sound is off")
    func reactionSilentWhenSoundOff() async {
        let active = Self.activeTank(waterLogCount: 3)
        let sfx = RecordingSoundEffectService()
        let store = Self.makeStore(
            currentTank: active,
            soundEnabled: false,
            soundEffectService: sfx
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Visible + foregrounded, but sound is off → the gate suppresses it (and
        // sound-off means no ambient `play` fires, so the default Inert ambient
        // service is never touched).
        await store.send(.sceneVisibilityChanged(true)) { $0.isSceneVisible = true }
        await store.send(.simulation(.creatureDoubleTapped))
        await store.finish()

        #expect(await sfx.calls == [])
    }

    // MARK: - Stage-transition sound effect

    @Test("a growth-stage transition with sound on plays the stage-up cue")
    func stageTransitionPlaysStageUp() async {
        let active = Self.activeTank(waterLogCount: 3)
        let sfx = RecordingSoundEffectService()
        let store = Self.makeStore(
            currentTank: active,
            soundEnabled: true,
            // Recording so the ambient `play` from becoming visible completes.
            ambientAudioService: RecordingAmbientAudioService(),
            soundEffectService: sfx
        )
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
            $0.audioJourneyID = active.journeyID
        }
        // A growth-stage advance flips `activeStageTransition` non-nil, which the
        // Tank hook turns into the one-shot stage-up flourish. (The default
        // ImmediateClock fires the transition timer right away and clears it, but
        // the nil->non-nil edge already played the cue.)
        await store.send(.simulation(.stageAdvanced(stage: Self.goldfish.growthStages[1], index: 1)))
        await store.finish()

        #expect(await sfx.calls == [.play(name: "stage-up")])
    }

    // MARK: - Ambient audio lifecycle

    @Test("becoming visible while foregrounded with a tank plays that journey's loops")
    func ambientPlaysWhenVisibleAndForeground() async {
        let active = Self.activeTank(waterLogCount: 3)
        let audio = RecordingAmbientAudioService()
        let store = Self.makeStore(currentTank: active, soundEnabled: true, ambientAudioService: audio)
        // First action with a tank populates state.simulation via the
        // pushSimulationInputs wrapper; that diff is covered in
        // CreatureSimulationFeatureTests, so we assert only the audio contract.
        store.exhaustivity = .off(showSkippedAssertions: false)

        // isForeground defaults true, so becoming the visible tab is enough.
        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
            $0.audioJourneyID = active.journeyID
        }
        await store.finish()
        #expect(await audio.calls == [.play(journeyID: active.journeyID)])
    }

    @Test("enabling sound from outside the scene starts the loop on reevaluate")
    func ambientStartsWhenSoundEnabledExternally() async {
        let active = Self.activeTank(waterLogCount: 3)
        let audio = RecordingAmbientAudioService()
        let store = Self.makeStore(currentTank: active, soundEnabled: false, ambientAudioService: audio)
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Visible + foregrounded, but sound is off → nothing plays yet.
        await store.send(.sceneVisibilityChanged(true))
        #expect(store.state.audioJourneyID == nil)

        // Sound enabled from OUTSIDE the tank (the Settings toggle writes the same
        // shared key without routing through `.soundToggled`). The view's
        // onChange(soundEnabled) bridges that to a reevaluate — which must start
        // the loop. Regression: there was previously no such reevaluate, so the
        // loop stayed silent until the in-scene speaker was toggled off then on.
        store.state.$soundEnabled.withLock { $0 = true }
        await store.send(.ambientAudioReevaluate)
        await store.finish()

        #expect(await audio.calls == [.play(journeyID: active.journeyID)])
    }

    @Test("backgrounding the app stops the ambient loops")
    func ambientStopsOnBackground() async {
        let active = Self.activeTank(waterLogCount: 3)
        let audio = RecordingAmbientAudioService()
        let store = Self.makeStore(currentTank: active, soundEnabled: true, ambientAudioService: audio)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
            $0.audioJourneyID = active.journeyID
        }
        await store.send(.foregroundChanged(false)) {
            $0.isForeground = false
            $0.audioJourneyID = nil
        }
        await store.finish()
        #expect(await audio.calls == [.play(journeyID: active.journeyID), .stop])
    }

    @Test("leaving the Home tab stops the ambient loops")
    func ambientStopsOnDisappear() async {
        let active = Self.activeTank(waterLogCount: 3)
        let audio = RecordingAmbientAudioService()
        let store = Self.makeStore(currentTank: active, soundEnabled: true, ambientAudioService: audio)
        store.exhaustivity = .off(showSkippedAssertions: false)

        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
            $0.audioJourneyID = active.journeyID
        }
        await store.send(.sceneVisibilityChanged(false)) {
            $0.isSceneVisible = false
            $0.audioJourneyID = nil
        }
        await store.finish()
        #expect(await audio.calls == [.play(journeyID: active.journeyID), .stop])
    }

    @Test("becoming visible with no tank issues no audio command")
    func ambientSilentWithoutTank() async {
        let audio = RecordingAmbientAudioService()
        let store = Self.makeStore(currentTank: nil, soundEnabled: true, ambientAudioService: audio)

        // No tank → desired journey is nil and audioJourneyID was already nil,
        // so the reducer issues nothing. No tank also means no simulation diff,
        // so this stays exhaustive.
        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
        }
        await store.finish()
        #expect(await audio.calls == [])
    }

    @Test("with sound off, becoming visible plays nothing")
    func ambientGatedOffWhenSoundDisabled() async {
        let active = Self.activeTank(waterLogCount: 3)
        let audio = RecordingAmbientAudioService()
        let store = Self.makeStore(currentTank: active, soundEnabled: false, ambientAudioService: audio)
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Visible + foregrounded + a tank, but sound is off → no playback.
        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
        }
        await store.finish()
        #expect(await audio.calls == [])
    }

    @Test("the speaker toggle starts then stops the soundscape")
    func soundToggleStartsThenStops() async {
        let active = Self.activeTank(waterLogCount: 3)
        let audio = RecordingAmbientAudioService()
        let store = Self.makeStore(currentTank: active, soundEnabled: false, ambientAudioService: audio)
        store.exhaustivity = .off(showSkippedAssertions: false)

        // Visible + foregrounded, sound still off → silent.
        await store.send(.sceneVisibilityChanged(true)) {
            $0.isSceneVisible = true
        }
        // Tap the speaker on → the journey loop starts.
        await store.send(.soundToggled) {
            $0.audioJourneyID = active.journeyID
        }
        // Tap it off → stops.
        await store.send(.soundToggled) {
            $0.audioJourneyID = nil
        }
        await store.finish()
        #expect(await audio.calls == [.play(journeyID: active.journeyID), .stop])
    }
}

// MARK: - Fixtures

extension TankFeatureTests {

    fileprivate static let fixedNow: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 5; c.day = 10
        c.hour = 9;    c.minute = 0
        return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
    }()

    fileprivate static let goldfish = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: [
            GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
            GrowthStage(id: "fry",       nameKey: "GrowthStage.Fry"),
            GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
            GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
            GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
        ],
        symbolPlaceholder: "fish.fill"
    )

    fileprivate static let tankID = UUID(uuidString: "11111111-0000-0000-0000-000000000001")!

    fileprivate static func activeTank(
        waterLogCount: Int,
        completedAt: Date? = nil
    ) -> Tank {
        Tank(
            id: tankID,
            startedAt: fixedNow.addingTimeInterval(-86400),
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            companionName: "Goldie",
            waterLogs: (0..<waterLogCount).map { i in
                HydrationEntry(
                    id: UUID(uuidString: "AA000000-0000-0000-0000-\(String(format: "%012d", i))")!,
                    loggedAt: fixedNow.addingTimeInterval(TimeInterval(i * 3600))
                )
            },
            decorPlacements: [],
            completedAt: completedAt
        )
    }

    /// Builds the archived record the completion handler would have written
    /// for `tank` (matched back to it by `tankID`). `id` / `tankID` are
    /// overridable so a test can seed a non-matching sibling record.
    fileprivate static func galleryRecord(
        for tank: Tank,
        id: UUID = UUID(uuidString: "DD000000-0000-0000-0000-000000000009")!,
        tankID: UUID? = nil,
        daysToComplete: Int = 1
    ) -> GalleryRecord {
        GalleryRecord(
            id: id,
            tankID: tankID ?? tank.id,
            tankOrdinal: tank.tankOrdinal,
            creatureName: tank.companionName,
            species: tank.companionSpecies,
            theme: tank.companionSpecies.theme,
            journeyID: tank.journeyID,
            waterSegmentsPerBar: tank.waterSegmentsPerBar,
            stepsSegmentsPerBar: tank.stepsSegmentsPerBar,
            startedAt: tank.startedAt,
            completedAt: tank.completedAt ?? fixedNow,
            daysToComplete: daysToComplete,
            totalSteps: 50_000,
            totalWaterLogs: tank.waterLogs.count,
            seed: 1
        )
    }

    fileprivate static func makeStore(
        currentTank: Tank? = nil,
        lifetimeSteps: Int = 0,
        lifetimeTanksStarted: Int = 0,
        galleryRecords: [GalleryRecord] = [],
        daysActive: Set<DayKey> = [],
        soundEnabled: Bool = false,
        now: Date = fixedNow,
        uuid: UUIDGenerator = .incrementing,
        hydrationRepository: any HydrationRepository = UnimplementedHydrationRepository(),
        notificationsService: any NotificationsService = InertNotificationsService(),
        hapticsService: any HapticsService = InertHapticsService(),
        sharingService: any SharingService & Sendable = InertSharingService(),
        ambientAudioService: any AmbientAudioService & Sendable = InertAmbientAudioService(),
        // Completing default (not Inert): the reaction + stage-transition SFX
        // hooks fire incidentally in sound-on tests (a celebration beat, the
        // completion bloom), and a suspend-forever stub would hang store.finish().
        // Tests that assert which effects fire pass their own recorder.
        soundEffectService: any SoundEffectService & Sendable = RecordingSoundEffectService(),
        continuousClock: any Clock<Duration> = ImmediateClock(),
        recorder: RecordingAnalyticsProvider? = nil
    ) -> TestStoreOf<TankFeature> {
        let initialState = TankFeature.State(
            currentTank: Shared(value: currentTank),
            lifetimeSteps: Shared(value: lifetimeSteps),
            lifetimeTanksStarted: Shared(value: lifetimeTanksStarted),
            galleryRecords: Shared(value: galleryRecords),
            daysActive: Shared(value: daysActive),
            soundEnabled: Shared(value: soundEnabled)
        )
        return TestStore(initialState: initialState) {
            TankFeature()
        } withDependencies: {
            $0.date.now = now
            $0.uuid = uuid
            $0.subscriptionService  = InertSubscriptionService()
            $0.hydrationRepository  = hydrationRepository
            $0.notificationsService = notificationsService
            $0.reviewPromptService  = InertReviewPromptService()
            $0.hapticsService       = hapticsService
            $0.sharingService       = sharingService
            $0.ambientAudioService  = ambientAudioService
            $0.soundEffectService   = soundEffectService
            $0.speciesRepository    = UnimplementedSpeciesRepository()
            // Journey is passed in explicitly via `.newTankConfirmed` now
            // (post Journey-Picker step). The reducer no longer calls
            // `journeyRepository.defaultJourney(for:)` — but tests still
            // wire the bundled live impl because the test itself looks up
            // the canonical default to construct the payload.
            $0.journeyRepository    = BundledJourneyRepository.shared
            // Empty-provider impl so the `.analytics` modifier's `.run`
            // completes immediately. `InertAnalyticsService` suspends
            // forever, which leaves every tracked action in-flight and
            // fails TestStore's exhaustive-effects check. Tests that assert
            // emitted events pass a `RecordingAnalyticsProvider`.
            $0.analyticsService     = AnalyticsServiceImpl(
                providers: [recorder].compactMap { $0 }
            )
            // Default ImmediateClock is inert for the existing suite (no
            // TankFeature test triggers a clock effect); the stage-transition
            // forwarding test injects a TestClock to control the
            // CreatureSimulation timer deterministically.
            $0.continuousClock      = continuousClock
        }
    }
}

// MARK: - Hydration repository stub

private struct StubHydrationRepository: HydrationRepository {

    enum Outcome {
        case success(HydrationEntry)
        case failure(StubError)
    }

    let addOutcome: Outcome

    func entries(on date: Date) async throws -> [HydrationEntry] { [] }

    func add(on date: Date) async throws -> HydrationEntry {
        switch addOutcome {
        case .success(let entry): return entry
        case .failure(let error): throw error
        }
    }

    func delete(id: UUID) async throws {}

    func dailyCounts(from: Date, to: Date) async throws -> [DayCount] { [] }
}

// MARK: - Completion-handler stubs

/// Passthrough so `pushEffect`'s `scheduleMilestone` completes immediately
/// (the makeStore default `InertNotificationsService` suspends forever,
/// which would hang `store.finish()` on the completion path). Only
/// `scheduleMilestone` is exercised by the completion handler; the rest are
/// inert no-ops.
private struct PassthroughNotificationsService: NotificationsService {
    func requestAuthorization() async throws -> Bool { true }
    func isAuthorized() async -> Bool { true }
    func scheduleReminders(
        _ reminders: [HydrationReminder],
        title: String,
        body: String
    ) async throws {}
    func cancelAllReminders() async {}
    func scheduleMilestone(
        title: String,
        body: String,
        after delay: TimeInterval
    ) async throws {}
}

/// Records how many times the celebratory buzz fired, so the completion
/// test can assert it happens exactly once at the completion moment.
private actor SpyHapticsService: HapticsService {
    private(set) var celebrateCount = 0
    private(set) var stageAdvancedCount = 0
    func celebrate() async { celebrateCount += 1 }
    func stageAdvanced() async { stageAdvancedCount += 1 }
}
