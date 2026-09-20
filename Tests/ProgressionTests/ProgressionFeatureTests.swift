import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Sharing
import Testing

@testable import Progression

@MainActor
struct ProgressionFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - .start

    @Test("start with nil tank: settles to defaults, no delegates")
    func startEmptyTankSilentSync() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.makeState()) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("start mid-tank: syncs crossing memory from the steps already walked, no delegates")
    func startMidTankSyncsFromCurrentState() async {
        let recorder = RecordingAnalyticsProvider()
        // 22,000 of a first tank's 40,000 on the goldfish's 4-segment bar: two
        // segments walked, so the creature is at stage 2 (juvenile).
        let store = TestStore(
            initialState: Self.makeState(tank: Self.tank1(), lifetimeSteps: 22_000)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Arms crossing memory only. Launch must not mutate the persisted tank, and the
        // exhaustive store would fail on the shared write if it did.
        await store.send(.start) {
            $0.lastStageIndex = 2
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("start when the steps bar is full but the tank was never archived: reconciles via tankCompletedOnLaunch")
    func startBarFullReconciles() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(tank: Self.tank1(), lifetimeSteps: 40_000)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start) {
            $0.lastStageIndex = 4
            $0.hasFiredTankCompleted = true
        }
        // The bar filled while the app was closed (or before this build existed), so
        // the live completion check never saw it. Launch reconciles, and the parent
        // archives the tank and shows the completed scene without a push.
        await store.receive(\.delegate.tankCompletedOnLaunch)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .progressionTankCompleted,
                properties: [
                    .tankId:      .string(Self.tankId1.uuidString),
                    .speciesId:   .string("goldfish"),
                    .tankOrdinal: .int(1),
                ]
            )),
        ])
    }

    @Test("start when the bar is full but the tank is already archived: no reconcile delegate")
    func startBarFullAlreadyArchivedNoDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        // Already archived in a prior session.
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(completedAt: Self.fixedNow),
                lifetimeSteps: 40_000
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start) {
            $0.lastStageIndex = 4
            $0.hasFiredTankCompleted = true
        }
        // No delegate - an already-archived tank must not re-fire on relaunch.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// Launch arms crossing memory at the stage the steps have earned, so the first delivery
    /// afterwards advances from there rather than replaying every stage below it.
    ///
    /// The step count is persisted (`currentLifetimeSteps` is appStorage), so a relaunch
    /// arms at the stage the user last saw. This is what replaced the stage floor when
    /// growth became steps-only: nothing on the tank records the stage any more, so the
    /// steps have to be the thing that survives.
    @Test("start arms crossing memory at the stage the steps have earned")
    func startArmsAtTheWalkedStage() async {
        let recorder = RecordingAnalyticsProvider()
        // 30,000 of tank #1's 40,000 over four segments is segment 3.
        let store = TestStore(
            initialState: Self.makeState(tank: Self.tank1(), lifetimeSteps: 30_000)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start) {
            $0.lastStageIndex = 3
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// A tank whose steps have not filled the bar is not reconciled as complete, however far
    /// along its creature is drawn - completion is the bar, and only the bar.
    @Test("start with a part-walked bar: no launch completion")
    func startPartWalkedBarWaitsOnSteps() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(tank: Self.tank1(), lifetimeSteps: 12_000)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start) {
            $0.lastStageIndex = 1
            // hasFiredTankCompleted stays false: one segment of four is walked.
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - .restoredFromCloud

    /// A CloudKit restore arms crossing memory exactly as a launch does, and additionally
    /// marks the next delivery as the restore catching up.
    @Test("restoredFromCloud arms the restore sync and forwards to start")
    func restoredFromCloudArmsTheSync() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(tank: Self.tank1(), lifetimeSteps: 0)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.restoredFromCloud) {
            $0.awaitingRestoreSync = true
        }
        // `.start` on a tank with no steps walked: crossing memory stays at zero.
        await store.receive(\.start)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// The delivery this exists for. A restored tank is seated before HealthKit re-anchors,
    /// so crossing memory armed at stage 0 while the creature is really a juvenile - and
    /// diffing the re-anchored observer's first reading against that would emit a fresh
    /// advance, a flourish and a haptic for each stage the user already watched happen on
    /// their other device. It re-runs `.start` instead, which re-arms silently.
    @Test("the first stepsChanged after a restore re-arms instead of replaying the stages")
    func firstStepsChangedAfterRestoreDoesNotReplay() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(),
                // 20,000 of tank #1's 40,000 over four segments: a juvenile, two stages
                // above the zero crossing memory was armed at.
                lifetimeSteps: 20_000,
                lastStageIndex: 0,
                awaitingRestoreSync: true
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged) {
            $0.awaitingRestoreSync = false
        }
        // No `creatureAdvanced` in front of it: the re-arm, then the announcement that
        // the restore has settled - which is what the parent re-reports `tank_viewed` on.
        await store.receive(\.start) {
            $0.lastStageIndex = 2
        }
        await store.receive(\.delegate.restoreSyncCompleted)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// Only the FIRST delivery is the restore's. The one after it is the user walking, and
    /// must advance normally.
    @Test("the second stepsChanged after a restore advances normally")
    func secondStepsChangedAfterRestoreAdvances() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(),
                lifetimeSteps: 30_000,
                lastStageIndex: 2,
                awaitingRestoreSync: false
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged) {
            $0.lastStageIndex = 3
        }
        await store.receive(
            \.delegate.creatureAdvanced,
            ProgressionFeature.CreatureStageAdvance(stage: Self.goldfishStages[3], index: 3)
        )

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [Self.advanced("sub-adult", 3)])
    }

    /// A tank the user starts themselves supersedes a restore still waiting to sync - its
    /// creature is a hatchling by definition, so there is nothing to catch up to.
    @Test("tankStarted clears a pending restore sync")
    func tankStartedClearsThePendingRestoreSync() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(completedAt: Self.fixedNow),
                lifetimeSteps: 40_000,
                lastStageIndex: 4,
                hasFiredTankCompleted: true,
                awaitingRestoreSync: true
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let next = Self.tank2()
        await store.send(.tankStarted(next)) {
            $0.$tank.withLock { $0 = next }
            $0.lastStageIndex = 0
            $0.hasFiredTankCompleted = false
            $0.awaitingRestoreSync = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - .stepsChanged

    @Test("stepsChanged below the first segment: no crossing, no delegates")
    func stepsChangedBelowFirstSegment() async {
        let recorder = RecordingAnalyticsProvider()
        // A first tank's goldfish advances every 10,000 steps (40,000 over 4 segments).
        let store = TestStore(
            initialState: Self.makeState(tank: Self.tank1(), lifetimeSteps: 9_999)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("stepsChanged crosses the first segment: fires creatureAdvanced(fry, index: 1)")
    func stepsChangedCrossesFirstSegment() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(tank: Self.tank1(), lifetimeSteps: 10_000)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged) {
            $0.lastStageIndex = 1
            // Reaching a stage records it on the tank, so a later delivery that reads
            // fewer steps cannot draw the creature back below it. Persisted, hence the
            // shared write rather than a plain crossing-memory field.
        }
        await store.receive(
            \.delegate.creatureAdvanced,
            ProgressionFeature.CreatureStageAdvance(stage: Self.goldfishStages[1], index: 1)
        )

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .progressionCreatureAdvanced,
                properties: [
                    .tankId:             .string(Self.tankId1.uuidString),
                    .speciesId:          .string("goldfish"),
                    .creatureStage:      .string("fry"),
                    .creatureStageIndex: .int(1),
                    .tankOrdinal:        .int(1),
                ]
            )),
        ])
    }

    /// A long walk between deliveries crosses more than one segment at once. Every stage
    /// passed gets its own delegate, so analytics counts each stage the creature reached.
    @Test("stepsChanged across several segments: one creatureAdvanced per stage passed, in order")
    func stepsChangedCrossesSeveralSegments() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(),
                lifetimeSteps: 30_000,
                lastStageIndex: 1
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged) {
            $0.lastStageIndex = 3
        }
        await store.receive(
            \.delegate.creatureAdvanced,
            ProgressionFeature.CreatureStageAdvance(stage: Self.goldfishStages[2], index: 2)
        )
        await store.receive(
            \.delegate.creatureAdvanced,
            ProgressionFeature.CreatureStageAdvance(stage: Self.goldfishStages[3], index: 3)
        )

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            Self.advanced("juvenile", 2),
            Self.advanced("sub-adult", 3),
        ])
    }

    /// The bar has one segment per stage transition, so its last segment IS the final
    /// transition: the delivery that fills it matures the creature and completes the tank,
    /// advance first so the bloom follows the transformation.
    @Test("stepsChanged fills the bar: matures the creature AND completes the tank")
    func stepsChangedFillsTheBarAndCompletes() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(),
                lifetimeSteps: 40_000,
                lastStageIndex: 3
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged) {
            $0.lastStageIndex = 4
            $0.hasFiredTankCompleted = true
        }
        await store.receive(
            \.delegate.creatureAdvanced,
            ProgressionFeature.CreatureStageAdvance(stage: Self.goldfishStages[4], index: 4)
        )
        await store.receive(\.delegate.tankCompleted)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            Self.advanced("mature", 4),
            Self.completed(),
        ])
    }

    /// A user who grants Health access mid-tank can hand the bar a whole history at once.
    /// Every stage still gets its advance, and the completion beat still carries no step
    /// count - this is the case that shows why: the delta here is 61,000 against a 40,000
    /// budget, and for a user filling the bar by importing history that overshoot IS their
    /// lifetime step total, which is HealthKit-derived data that must not reach a third party.
    @Test("stepsChanged with an imported history: every stage advances, then the tank completes, with no step count")
    func stepsChangedImportedHistoryCompletesFromZero() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(tank: Self.tank1(), lifetimeSteps: 61_000)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged) {
            $0.lastStageIndex = 4
            $0.hasFiredTankCompleted = true
        }
        for index in 1...4 {
            await store.receive(
                \.delegate.creatureAdvanced,
                ProgressionFeature.CreatureStageAdvance(stage: Self.goldfishStages[index], index: index)
            )
        }
        await store.receive(\.delegate.tankCompleted)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            Self.advanced("fry", 1),
            Self.advanced("juvenile", 2),
            Self.advanced("sub-adult", 3),
            Self.advanced("mature", 4),
            .track(.init(
                id: .progressionTankCompleted,
                properties: [
                    .tankId:      .string(Self.tankId1.uuidString),
                    .speciesId:   .string("goldfish"),
                    .tankOrdinal: .int(1),
                ]
            )),
        ])
    }

    /// Bar density is per species: a 3-stage octopus walks a 2-segment bar, so the same
    /// 40,000 steps are two big advances rather than four, and the bar still fills exactly
    /// as the creature reaches its terminal stage.
    @Test("stepsChanged on a 3-stage species: two advances over the whole bar, then completion")
    func stepsChangedShortLadderCompletesOnTwoSegments() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(tank: Self.octopusTank(), lifetimeSteps: 40_000)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged) {
            $0.lastStageIndex = 2
            $0.hasFiredTankCompleted = true
        }
        await store.receive(
            \.delegate.creatureAdvanced,
            ProgressionFeature.CreatureStageAdvance(stage: Self.octopusStages[1], index: 1)
        )
        await store.receive(
            \.delegate.creatureAdvanced,
            ProgressionFeature.CreatureStageAdvance(stage: Self.octopusStages[2], index: 2)
        )
        await store.receive(\.delegate.tankCompleted)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            Self.advanced("juvenile", 1, tankID: Self.tankId3, speciesID: "octopus"),
            Self.advanced("adult", 2, tankID: Self.tankId3, speciesID: "octopus"),
            Self.completed(tankID: Self.tankId3, speciesID: "octopus"),
        ])
    }

    // MARK: - Crossing memory

    /// A delivery below the furthest stage already crossed re-fires nothing.
    ///
    /// There is no floor under the drawn stage any more, so the creature really is redrawn
    /// lower - what crossing memory protects is the *event*, not the sprite: walking back up
    /// the same stages emits no second advance and replays no flourish.
    @Test("stepsChanged below the last stage crossed: redraws lower, re-fires nothing")
    func stepsChangedBelowLastCrossedAdvancesNothing() async {
        let recorder = RecordingAnalyticsProvider()
        // 15,000 steps is one segment walked, so the creature is drawn at stage 1 even
        // though crossing memory has it at 3.
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(),
                lifetimeSteps: 15_000,
                lastStageIndex: 3
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged)

        #expect(store.state.computedGrowthSegment == 1)
        #expect(store.state.computedStageIndex == 1, "drawn at the stage the steps earned")

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("stepsChanged past the last stage crossed: advances from it, never replaying below")
    func stepsChangedPastLastCrossedAdvancesFromIt() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(),
                lifetimeSteps: 30_000,
                lastStageIndex: 2
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged) {
            $0.lastStageIndex = 3
        }
        await store.receive(
            \.delegate.creatureAdvanced,
            ProgressionFeature.CreatureStageAdvance(stage: Self.goldfishStages[3], index: 3)
        )

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [Self.advanced("sub-adult", 3)])
    }

    /// Completion is the steps bar and only the bar: one step short of full is not a
    /// finished tank, whatever crossing memory already holds.
    @Test("stepsChanged one step short of a full bar: no completion")
    func oneStepShortDoesNotCompleteEarly() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(),
                lifetimeSteps: 39_999,
                lastStageIndex: 4
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged)

        #expect(store.state.isStepsBarFull == false)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// The other half: when the walk does finish and the terminal stage was already
    /// crossed, the tank completes with no advance in front of it. That bare completion is
    /// what the in-scene bloom exists for.
    @Test("stepsChanged fills the bar with the terminal stage already crossed: tankCompleted alone")
    func fullBarWithTerminalStageCrossedCompletesAlone() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(),
                lifetimeSteps: 40_000,
                lastStageIndex: 4
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged) {
            $0.hasFiredTankCompleted = true
        }
        await store.receive(\.delegate.tankCompleted)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [Self.completed()])
    }

    // MARK: - .stepsChanged guards

    /// A delivery that lands after archival must not touch the archived tank.
    @Test("stepsChanged on a completed tank: no-op")
    func stepsChangedOnCompletedTankNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(completedAt: Self.fixedNow),
                lifetimeSteps: 40_000
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// Completion fired but the parent has not archived yet: a further delivery must not
    /// fire it a second time.
    @Test("stepsChanged after completion already fired: no duplicate delegate")
    func stepsChangedAlreadyFired() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(),
                lifetimeSteps: 48_000,
                lastStageIndex: 4,
                hasFiredTankCompleted: true
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("stepsChanged with nil tank: no-op")
    func stepsChangedNilTankNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(lifetimeSteps: 40_000)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Derived state

    /// The raw delta and the credited one. The bar reads the credited delta so it can't
    /// print a numerator past its own denominator; the segment math clamps its own output,
    /// so the two resolve to the same segments either way.
    @Test("stepDelta stays raw while creditedStepDelta is bounded by the budget")
    func stepDeltaSplit() {
        // A pure state derivation - no action is sent, so it needs no store.
        let state = Self.makeState(tank: Self.tank1(), lifetimeSteps: 48_000)

        #expect(state.stepDelta == 48_000)
        #expect(state.creditedStepDelta == 40_000)
        // And the clamp moves nothing: both scales are terminal either way.
        #expect(state.computedGrowthSegment == Self.tank1().growthSegmentsPerBar)
        #expect(state.computedStepsSegment == Self.tank1().stepsSegmentsPerBar)
        #expect(state.isStepsBarFull)
    }

    /// The same walk read at two resolutions: the journey's scene advances in its own five
    /// segments while the creature grows in one segment per stage transition. 8,000 steps
    /// moves the scene and grows nothing.
    @Test("the journey's scene pacing and the creature's growth are separate scales")
    func journeyAndGrowthSegmentsAreSeparate() {
        let state = Self.makeState(tank: Self.tank1(), lifetimeSteps: 8_000)

        #expect(state.computedStepsSegment == 1)
        #expect(state.computedGrowthSegment == 0)
        #expect(state.computedStageIndex == 0)
    }

    /// The drawn stage IS the growth segment - there is nothing between them since the
    /// stage floor was dropped. Pinned because the two were deliberately divergent before,
    /// and a reader coming to this from the old behaviour would expect them still to be.
    @Test("the drawn stage tracks the growth segment exactly")
    func stageTracksTheGrowthSegment() {
        let state = Self.makeState(tank: Self.tank1(), lifetimeSteps: 12_000)

        #expect(state.computedGrowthSegment == 1)
        #expect(state.computedStageIndex == 1)
        #expect(state.isStepsBarFull == false)
    }

    @Test("stepDelta subtracts the tank's start snapshot and floors at zero")
    func stepDeltaSubtractsTheStartSnapshot() {
        // A second tank carrying a (legacy) non-zero snapshot of 40,000 on a 50,000 budget.
        let walked = Self.makeState(tank: Self.tank2(), lifetimeSteps: 52_500)
        #expect(walked.stepDelta == 12_500)
        #expect(walked.computedGrowthSegment == 1)

        // A snapshot ahead of the live counter can't go negative.
        let behind = Self.makeState(tank: Self.tank2(), lifetimeSteps: 30_000)
        #expect(behind.stepDelta == 0)
        #expect(behind.computedGrowthSegment == 0)
    }

    @Test("with no tank every derivation is zero")
    func noTankDerivesNothing() {
        let state = Self.makeState(lifetimeSteps: 40_000)

        #expect(state.stepDelta == 0)
        #expect(state.creditedStepDelta == 0)
        #expect(state.computedGrowthSegment == 0)
        #expect(state.computedStepsSegment == 0)
        #expect(state.computedStageIndex == 0)
        #expect(state.isStepsBarFull == false)
    }

    // MARK: - .tankStarted

    @Test("tankStarted from completed tank: replaces tank, resets crossing memory")
    func tankStartedResetsAllCrossingMemory() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(),
                lifetimeSteps: 40_000,
                lastStageIndex: 4,
                hasFiredTankCompleted: true
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let newTank = Self.tank2()
        await store.send(.tankStarted(newTank)) {
            $0.$tank.withLock { $0 = newTank }
            $0.lastStageIndex = 0
            $0.hasFiredTankCompleted = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }
}

// MARK: - Fixtures

extension ProgressionFeatureTests {

    fileprivate static let tankId1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    fileprivate static let tankId2 = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    fileprivate static let tankId3 = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!

    fileprivate static let fixedNow: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 5; c.day = 7
        c.hour = 9;    c.minute = 0
        return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
    }()

    fileprivate static let goldfishStages: [GrowthStage] = [
        GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
        GrowthStage(id: "fry",       nameKey: "GrowthStage.Fry"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub-adult", nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
    ]

    fileprivate static let goldfish = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        growthStages: goldfishStages,
        symbolPlaceholder: "fish"
    )

    fileprivate static let octopusStages: [GrowthStage] = [
        GrowthStage(id: "paralarva", nameKey: "GrowthStage.Paralarva"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "adult",     nameKey: "GrowthStage.Adult"),
    ]

    fileprivate static let octopus = Species(
        id: "octopus",
        theme: .tropicalReef,
        scientificName: "Octopus vulgaris",
        conservationStatus: .leastConcern,
        growthStages: octopusStages,
        symbolPlaceholder: "circle.hexagongrid.fill"
    )

    /// A first tank's goldfish. The creature's stage is not seeded on the tank - it derives
    /// from the step count alone, so `makeState(lifetimeSteps:)` is what puts the creature
    /// at a given stage and `lastStageIndex` is what records having already been there.
    fileprivate static func tank1(completedAt: Date? = nil) -> Tank {
        Tank(
            id: tankId1,
            startedAt: fixedNow,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            // A real catalog journey rather than the model's `""` default; its five
            // segments are the scene's resolution, separate from the growth bar's.
            journeyID: "freshwater-drift",
            // n stages → n-1 growth segments (one per stage transition): 5-stage
            // goldfish → 4 segments. Mirrors what TankFeature snapshots in production.
            growthSegmentsPerBar: goldfish.stageCount - 1,
            completedAt: completedAt
        )
    }

    fileprivate static func tank2() -> Tank {
        Tank(
            id: tankId2,
            startedAt: fixedNow,
            tankStartStepsSnapshot: 40_000,
            tankOrdinal: 2,
            companionSpecies: goldfish,
            journeyID: "quiet-pond",
            // n stages → n-1 growth segments: 5-stage goldfish → 4 segments.
            growthSegmentsPerBar: goldfish.stageCount - 1
        )
    }

    /// A first tank's octopus: 3 stages, so a 2-segment growth bar.
    fileprivate static func octopusTank() -> Tank {
        Tank(
            id: tankId3,
            startedAt: fixedNow,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: octopus,
            journeyID: "tropical-reef-swim",
            growthSegmentsPerBar: octopus.stageCount - 1
        )
    }

    /// The `progression_creature_advanced` a first tank reports on reaching `stage`.
    fileprivate static func advanced(
        _ stage: String,
        _ index: Int,
        tankID: UUID = tankId1,
        speciesID: String = "goldfish"
    ) -> AnalyticsCommand {
        .track(.init(
            id: .progressionCreatureAdvanced,
            properties: [
                .tankId:             .string(tankID.uuidString),
                .speciesId:          .string(speciesID),
                .creatureStage:      .string(stage),
                .creatureStageIndex: .int(index),
                .tankOrdinal:        .int(1),
            ]
        ))
    }

    /// The `progression_tank_completed` a first tank reports, live or reconciled at launch.
    fileprivate static func completed(
        tankID: UUID = tankId1,
        speciesID: String = "goldfish"
    ) -> AnalyticsCommand {
        .track(.init(
            id: .progressionTankCompleted,
            properties: [
                .tankId:      .string(tankID.uuidString),
                .speciesId:   .string(speciesID),
                .tankOrdinal: .int(1),
            ]
        ))
    }

    /// Builds a fresh State with in-memory `Shared` backings so each test sees
    /// isolated tank + lifetimeSteps state and TCA's expected-state diff
    /// matches the seeded values.
    fileprivate static func makeState(
        tank: Tank? = nil,
        lifetimeSteps: Int = 0,
        lastStageIndex: Int = 0,
        hasFiredTankCompleted: Bool = false,
        awaitingRestoreSync: Bool = false
    ) -> ProgressionFeature.State {
        ProgressionFeature.State(
            tank: Shared(value: tank),
            lifetimeSteps: Shared(value: lifetimeSteps),
            lastStageIndex: lastStageIndex,
            hasFiredTankCompleted: hasFiredTankCompleted,
            awaitingRestoreSync: awaitingRestoreSync
        )
    }
}
