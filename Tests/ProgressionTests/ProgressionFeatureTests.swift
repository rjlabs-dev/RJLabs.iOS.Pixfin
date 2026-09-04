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

    @Test("start mid-tank: syncs lastObserved* from current shared state, no delegates")
    func startMidTankSyncsFromCurrentState() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.tank1()
        let store = TestStore(
            initialState: Self.makeState(
                tank: tank,
                waterLogCount: 4,
                lifetimeSteps: 22_000
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start) {
            $0.lastWaterSegment = 1
            $0.lastStageIndex = 1
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("start when both bars at terminal but tank not archived: reconciles via tankCompletedOnLaunch")
    func startBothBarsCompletedReconciles() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.tank1()
        let store = TestStore(
            initialState: Self.makeState(tank: tank, waterLogCount: 15, lifetimeSteps: 40_000)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start) {
            $0.lastWaterSegment = 4
            $0.lastStageIndex = 4
            $0.hasFiredTankCompleted = true
            $0.hasFiredStepsBarFilled = true
        }
        // Both bars already terminal and the tank was never archived → launch
        // reconcile so the parent archives it and shows the completed scene.
        await store.receive(\.delegate.tankCompletedOnLaunch)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .progressionTankCompleted,
                properties: [
                    .tankId:        .string(Self.tankId1.uuidString),
                    .speciesId:     .string("goldfish"),
                    .tankOrdinal:   .int(1),
                    .waterLogCount: .int(15),
                ]
            )),
        ])
    }

    @Test("start when both bars terminal but tank already archived: no reconcile delegate")
    func startBothBarsCompletedAlreadyArchivedNoDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        var tank = Self.tank1()
        tank.completedAt = Self.fixedNow   // already archived in a prior session
        let store = TestStore(
            initialState: Self.makeState(tank: tank, waterLogCount: 15, lifetimeSteps: 40_000)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start) {
            $0.lastWaterSegment = 4
            $0.lastStageIndex = 4
            $0.hasFiredTankCompleted = true
            $0.hasFiredStepsBarFilled = true
        }
        // No delegate — an already-archived tank must not re-fire on relaunch.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("start when only water bar at terminal segment: tankCompleted NOT marked as fired (waiting on steps)")
    func startWaterOnlyAtFullDoesNotMarkTankCompleted() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.tank1()
        // Steps default to 0 — only water bar is full.
        let store = TestStore(
            initialState: Self.makeState(tank: tank, waterLogCount: 15)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start) {
            $0.lastWaterSegment = 4
            $0.lastStageIndex = 4
            // Crucially: hasFiredTankCompleted stays false. The AND gate
            // hasn't completed; when steps eventually hit their terminal
            // segment, the `.stepsChanged` handler will fire the delegate.
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - .waterLogged

    @Test("waterLogged below first threshold: no crossing, no delegates")
    func waterLoggedBelowThreshold() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(tank: Self.tank1(), waterLogCount: 2)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Count sits at 2 — below the first segment threshold (the 4th log) — so
        // processing a water-log event crosses nothing and mutates no state.
        await store.send(.waterLogged(Self.entry1))
        await store.send(.waterLogged(Self.entry2))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("waterLogged crosses first segment (4th log): fires creatureAdvanced(fry, index: 1)")
    func waterLoggedCrossesFirstSegment() async {
        let recorder = RecordingAnalyticsProvider()
        // 4-segment goldfish bar, 15-log tank-1 budget → first threshold at
        // the 4th log: 3 pre-existing logs + this one = 4 → segment 1.
        let store = TestStore(
            initialState: Self.makeState(tank: Self.tank1(), waterLogCount: 4)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // 4 logs in the lifetime log (the repo already appended the 4th) crosses
        // the first segment threshold; crossing memory was still at 0.
        await store.send(.waterLogged(Self.entry3)) {
            $0.lastStageIndex = 1
            $0.lastWaterSegment = 1
            // Reaching a stage records it on the tank, so a later deletion cannot draw the
            // creature back below it. Persisted, hence the shared write rather than a plain
            // crossing-memory field.
            $0.$tank.withLock { $0?.highestStageIndexReached = 1 }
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

    @Test("waterLogged 15th log when steps already at terminal segment: matures the creature AND completes the tank")
    func waterLoggedCompletesTankWhenStepsAlreadyFull() async {
        let recorder = RecordingAnalyticsProvider()
        // Pre-populate to mid-completion: 14 logs = segment 3 of the
        // goldfish's 4-segment water bar (creature at sub-adult), steps
        // already at their terminal segment. The 15th log crosses into the
        // terminal segment — the final stage transition matures the creature
        // AND, since steps are already full, completes the tank. The two
        // delegates fire together because the bar now fills exactly when the
        // creature matures (no dead final segment).
        var state = Self.makeState(tank: Self.tank1(), waterLogCount: 15, lifetimeSteps: 40_000)
        state.lastWaterSegment = 3
        state.lastStageIndex = 3
        state.hasFiredStepsBarFilled = true

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry15)) {
            $0.lastStageIndex = 4
            $0.hasFiredTankCompleted = true
            $0.lastWaterSegment = 4
            $0.$tank.withLock { $0?.highestStageIndexReached = 4 }
        }
        await store.receive(
            \.delegate.creatureAdvanced,
            ProgressionFeature.CreatureStageAdvance(stage: Self.goldfishStages[4], index: 4)
        )
        await store.receive(\.delegate.tankCompleted)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .progressionCreatureAdvanced,
                properties: [
                    .tankId:             .string(Self.tankId1.uuidString),
                    .speciesId:          .string("goldfish"),
                    .creatureStage:      .string("mature"),
                    .creatureStageIndex: .int(4),
                    .tankOrdinal:        .int(1),
                ]
            )),
            .track(.init(
                id: .progressionTankCompleted,
                properties: [
                    .tankId:        .string(Self.tankId1.uuidString),
                    .speciesId:     .string("goldfish"),
                    .tankOrdinal:   .int(1),
                    .waterLogCount: .int(15),
                ]
            )),
        ])
    }

    @Test("waterLogged 15th log when steps NOT yet at terminal segment: matures the creature, tank waits on walking")
    func waterLoggedAtMaturityWaitsOnSteps() async {
        let recorder = RecordingAnalyticsProvider()
        // 14 logs (segment 3, sub-adult) + 0 steps. The 15th log crosses
        // into the terminal segment and matures the creature, but the tank
        // must not archive yet because the steps bar is still empty.
        var state = Self.makeState(tank: Self.tank1(), waterLogCount: 15, lifetimeSteps: 0)
        state.lastWaterSegment = 3
        state.lastStageIndex = 3

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry15)) {
            $0.lastStageIndex = 4
            $0.lastWaterSegment = 4
            $0.$tank.withLock { $0?.highestStageIndexReached = 4 }
            // hasFiredTankCompleted stays false — steps aren't at their
            // terminal segment yet.
        }
        await store.receive(
            \.delegate.creatureAdvanced,
            ProgressionFeature.CreatureStageAdvance(stage: Self.goldfishStages[4], index: 4)
        )
        // No `.tankCompleted` delegate — the AND gate still waits on steps.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .progressionCreatureAdvanced,
                properties: [
                    .tankId:             .string(Self.tankId1.uuidString),
                    .speciesId:          .string("goldfish"),
                    .creatureStage:      .string("mature"),
                    .creatureStageIndex: .int(4),
                    .tankOrdinal:        .int(1),
                ]
            )),
        ])
    }

    @Test("waterLogged 12th log: crosses into sub-adult (index 3), tank not yet complete")
    func waterLoggedReachesSubAdultBeforeCompletion() async {
        let recorder = RecordingAnalyticsProvider()
        // 11 logs = segment 2 (juvenile); the 12th crosses into segment 3
        // (sub-adult). Not the terminal segment, so no tankCompleted.
        var state = Self.makeState(tank: Self.tank1(), waterLogCount: 12)
        state.lastWaterSegment = 2
        state.lastStageIndex = 2

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry12)) {
            $0.lastStageIndex = 3
            $0.lastWaterSegment = 3
            $0.$tank.withLock { $0?.highestStageIndexReached = 3 }
        }
        await store.receive(
            \.delegate.creatureAdvanced,
            ProgressionFeature.CreatureStageAdvance(stage: Self.goldfishStages[3], index: 3)
        )

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .progressionCreatureAdvanced,
                properties: [
                    .tankId:             .string(Self.tankId1.uuidString),
                    .speciesId:          .string("goldfish"),
                    .creatureStage:      .string("sub-adult"),
                    .creatureStageIndex: .int(3),
                    .tankOrdinal:        .int(1),
                ]
            )),
        ])
    }

    @Test("waterLogged past terminal segment: state unchanged, surplus discarded")
    func waterLoggedSurplusDiscarded() async {
        let recorder = RecordingAnalyticsProvider()
        // Both bars at their terminal segment — tank already AND-gate-completed.
        var state = Self.makeState(tank: Self.tank1(), waterLogCount: 15, lifetimeSteps: 40_000)
        state.lastWaterSegment = 4
        state.lastStageIndex = 4
        state.hasFiredTankCompleted = true
        state.hasFiredStepsBarFilled = true

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry16))
        // No state mutation, no delegate.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("waterLogged with nil tank: no-op")
    func waterLoggedNilTankNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.makeState()) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry1))
        // No state mutation, no delegate.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Daily water cap

    /// The cap's happy path: a day's fourth log still advances the creature, so
    /// the allowance sits comfortably above the ramp's implied three-a-day pace.
    @Test("waterLogged: the day's fourth log still crosses a segment on a capped tank")
    func cappedFourthLogStillAdvances() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(dailyWaterLogCap: 4),
                waterLogsPerDay: [4]
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // 4 credited of a 15-log budget on a 4-segment bar → segment 1.
        await store.send(.waterLogged(Self.entry3)) {
            $0.lastStageIndex = 1
            $0.lastWaterSegment = 1
            // Reaching a stage records it on the tank, so a later deletion cannot draw the
            // creature back below it. Persisted, hence the shared write rather than a plain
            // crossing-memory field.
            $0.$tank.withLock { $0?.highestStageIndexReached = 1 }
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

    /// The fifth log of a day persists like any other - the repository has
    /// already appended it before this action is dispatched - but it moves
    /// neither the bar nor the creature, so the reducer has nothing to say.
    @Test("waterLogged: the day's fifth log advances nothing on a capped tank")
    func cappedFifthLogAdvancesNothing() async {
        let recorder = RecordingAnalyticsProvider()
        // The fourth log already fired its advance - and recorded the stage it reached, so
        // the floor is seeded with it. Without that this log would still write one, and the
        // test would be asserting a gap in its own seed rather than the fifth log's no-op.
        var tank = Self.tank1(dailyWaterLogCap: 4)
        tank.raiseStageFloor(to: 1)
        var state = Self.makeState(
            tank: tank,
            waterLogsPerDay: [5]
        )
        state.lastWaterSegment = 1
        state.lastStageIndex = 1

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry15))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// The steps half of the raw/credited split. The bar reads the credited
    /// delta so it can't print past its denominator; the analytics beat reads
    /// the raw one so it can still say how far the user actually walked.
    @Test("stepDelta stays raw while creditedStepDelta is bounded by the budget")
    func stepDeltaSplit() {
        // A pure state derivation - no action is sent, so it needs no store.
        let state = Self.makeState(tank: Self.tank1(), lifetimeSteps: 48_000)

        #expect(state.stepDelta == 48_000)
        #expect(state.creditedStepDelta == 40_000)
        // And the clamp moves nothing: the segment is terminal either way.
        #expect(state.computedStepsSegment == Self.tank1().stepsSegmentsPerBar)
    }

    /// `step_delta` reports behaviour, so a user who walked half again what the
    /// tank asked for is reported as having done exactly that - the same rule
    /// that keeps `water_log_count` raw.
    @Test("progression_steps_bar_filled reports the RAW delta, not the bounded one")
    func stepsBarFilledReportsRawDelta() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(tank: Self.tank1(), lifetimeSteps: 61_000)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged) {
            $0.hasFiredStepsBarFilled = true
        }
        await store.receive(\.delegate.stepsBarFilled)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .progressionStepsBarFilled,
                properties: [
                    .tankId:      .string(Self.tankId1.uuidString),
                    .speciesId:   .string("goldfish"),
                    .journeyId:   .string("freshwater-drift"),
                    .tankOrdinal: .int(1),
                    // No step count, and this is the case that shows why: the
                    // delta here is 61,000 against a 40,000 budget, so the only
                    // thing it ever added was the overshoot - and for a user who
                    // filled the bar by importing HealthKit history, that
                    // overshoot IS their lifetime step total.
                ]
            )),
        ])
    }

    /// The behaviour the cap was written for. 22 logs in one sitting used to
    /// spend a creature's entire growth arc in a single session and complete the
    /// tank outright; credited at four a day it reaches segment 1 and stops.
    @Test("waterLogged: a whole tank's water in one day can't complete a capped tank")
    func cappedDayCannotCompleteTank() async {
        let recorder = RecordingAnalyticsProvider()
        // The creature is already at stage 1, so in production its floor is recorded too.
        // Seeding it keeps this test about the cap rather than about a gap in its own seed.
        var tank = Self.tank1(dailyWaterLogCap: 4)
        tank.raiseStageFloor(to: 1)
        var state = Self.makeState(
            tank: tank,
            waterLogsPerDay: [22],
            lifetimeSteps: 40_000
        )
        // Steps are already at their terminal segment, so water is the only
        // thing standing between this tank and archival.
        state.lastWaterSegment = 1
        state.lastStageIndex = 1
        state.hasFiredStepsBarFilled = true

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry16))

        #expect(store.state.computedCreditedWaterLogCount == 4)
        // The raw count still reports what the user did - it is only the
        // credited one that the cap touches.
        #expect(store.state.computedWaterLogCount == 22)
        #expect(store.state.hasFiredTankCompleted == false)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// The guard against retroactive capping. An identical 22-log day on a tank
    /// persisted before the cap shipped matures the creature and completes the
    /// tank exactly as it always did - progress never goes backwards on update.
    @Test("waterLogged: an uncapped tank is untouched by the cap")
    func uncappedTankUnaffected() async {
        let recorder = RecordingAnalyticsProvider()
        var state = Self.makeState(
            tank: Self.tank1(),              // dailyWaterLogCap == nil
            waterLogsPerDay: [22],
            lifetimeSteps: 40_000
        )
        state.lastWaterSegment = 3
        state.lastStageIndex = 3
        state.hasFiredStepsBarFilled = true

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry16)) {
            $0.lastStageIndex = 4
            $0.lastWaterSegment = 4
            $0.hasFiredTankCompleted = true
            $0.$tank.withLock { $0?.highestStageIndexReached = 4 }
        }
        await store.receive(
            \.delegate.creatureAdvanced,
            ProgressionFeature.CreatureStageAdvance(stage: Self.goldfishStages[4], index: 4)
        )
        await store.receive(\.delegate.tankCompleted)

        // 15, not 22: the daily cap doesn't touch this tank, but the budget
        // bound does - the bar cannot print a numerator past its own
        // denominator. The delegates above are unaffected, because a count at
        // or above the budget resolves to the terminal segment either way.
        #expect(store.state.computedCreditedWaterLogCount == 15)
        #expect(store.state.computedWaterLogCount == 22)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .progressionCreatureAdvanced,
                properties: [
                    .tankId:             .string(Self.tankId1.uuidString),
                    .speciesId:          .string("goldfish"),
                    .creatureStage:      .string("mature"),
                    .creatureStageIndex: .int(4),
                    .tankOrdinal:        .int(1),
                ]
            )),
            .track(.init(
                id: .progressionTankCompleted,
                properties: [
                    .tankId:        .string(Self.tankId1.uuidString),
                    .speciesId:     .string("goldfish"),
                    .tankOrdinal:   .int(1),
                    // Raw: the completion beat reports the habit, not the bar.
                    .waterLogCount: .int(22),
                ]
            )),
        ])
    }

    /// A relaunch re-derives crossing memory from the shared state, so the cap
    /// has to reach that path too - otherwise a capped tank would sync to the
    /// uncapped segment and skip every stage between.
    @Test("start: crossing memory syncs from the credited count, not the raw one")
    func startSyncsFromCreditedCount() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(
                tank: Self.tank1(dailyWaterLogCap: 4),
                waterLogsPerDay: [22]
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // 4 credited → segment 1, not the raw count's terminal segment 4.
        await store.send(.start) {
            $0.lastWaterSegment = 1
            $0.lastStageIndex = 1
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// Days accumulate independently, so a capped tank still finishes - it just
    /// takes the days the ramp was tuned for. Four, four, four and a third day's
    /// three reach the 15-log budget's terminal segment.
    @Test("waterLogged: a capped tank still matures once the days add up")
    func cappedTankStillCompletesAcrossDays() async {
        let recorder = RecordingAnalyticsProvider()
        var state = Self.makeState(
            tank: Self.tank1(dailyWaterLogCap: 4),
            waterLogsPerDay: [4, 4, 4, 3],
            lifetimeSteps: 40_000
        )
        state.lastWaterSegment = 3
        state.lastStageIndex = 3
        state.hasFiredStepsBarFilled = true

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // 15 credited of a 15-log budget → the bar's terminal segment.
        await store.send(.waterLogged(Self.entry16)) {
            $0.lastStageIndex = 4
            $0.lastWaterSegment = 4
            $0.hasFiredTankCompleted = true
            $0.$tank.withLock { $0?.highestStageIndexReached = 4 }
        }
        await store.receive(
            \.delegate.creatureAdvanced,
            ProgressionFeature.CreatureStageAdvance(stage: Self.goldfishStages[4], index: 4)
        )
        await store.receive(\.delegate.tankCompleted)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded.count == 2)
    }

    // MARK: - .waterLogRemoved

    /// The bar follows a deletion down and the creature does not, which is the whole point of
    /// the split: water is derived from the lifetime log, so a correction has to move the bar
    /// the user just edited, while taking a creature's growth back over a fixed typo is the
    /// punishment this app is defined against.
    ///
    /// `lastStageIndex` staying at 1 is the half that stops the double-count. Baselined off
    /// the raw segment it dropped to 0, so re-logging fired `creatureAdvanced` for a
    /// transition the creature had already made - one device session emitted three advances to
    /// `sub-adult` on a tank whose ladder allows four in total.
    @Test("waterLogRemoved drops the bar but not the creature, and re-arms no advance")
    func waterLogRemovedDropsTheBarNotTheCreature() async {
        let recorder = RecordingAnalyticsProvider()
        // 4 logs → water segment 1, creature at stage 1 (fry). The repo already removed one →
        // 3 remain, back below the first threshold. The floor was recorded when the creature
        // reached stage 1.
        var tank = Self.tank1()
        tank.raiseStageFloor(to: 1)
        let store = TestStore(
            initialState: Self.makeState(
                tank: tank,
                waterLogCount: 3,
                lastWaterSegment: 1,
                lastStageIndex: 1
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogRemoved(Self.entry1.id)) {
            $0.lastWaterSegment = 0
        }

        // Asserted after the send rather than in its closure, because the point is what did
        // NOT move: an unchanged property cannot be declared there.
        #expect(store.state.lastStageIndex == 1)
        #expect(store.state.computedWaterSegment == 0)
        #expect(store.state.computedStageIndex == 1)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    /// The other half, and the one the floor exists for: re-logging past a threshold a
    /// deletion uncrossed advances nothing, because the creature never left.
    @Test("re-logging after a deletion fires no second advance for the same transition")
    func reLoggingAfterDeletionDoesNotReAdvance() async {
        let recorder = RecordingAnalyticsProvider()
        var tank = Self.tank1()
        tank.raiseStageFloor(to: 1)
        let store = TestStore(
            initialState: Self.makeState(
                tank: tank,
                waterLogCount: 4,
                lastWaterSegment: 0,
                lastStageIndex: 1
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry1)) {
            $0.lastWaterSegment = 1
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("waterLogRemoved with nil tank: no-op")
    func waterLogRemovedNilTankNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: Self.makeState()) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogRemoved(Self.entry1.id))
        // No tank → guard returns early. No state mutation, no delegate.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("waterLogRemoved on a completed tank: no-op (completion is terminal/one-shot)")
    func waterLogRemovedOnCompletedTankNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        // Both bars at their terminal segment → tank AND-gate-completed.
        var state = Self.makeState(tank: Self.tank1(), waterLogCount: 15, lifetimeSteps: 40_000)
        state.lastWaterSegment = 4
        state.lastStageIndex = 4
        state.hasFiredTankCompleted = true
        state.hasFiredStepsBarFilled = true

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogRemoved(Self.entry1.id))
        // `!hasFiredTankCompleted` guard fails → returns before touching
        // logs/segments. A late delete can't un-complete an archived tank
        // (tank completion is terminal and one-shot).

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("waterLogRemoved of an unknown id: logs unchanged, re-baseline is a no-op")
    func waterLogRemovedUnknownIdNoChange() async {
        let recorder = RecordingAnalyticsProvider()
        // 5 logs → segment 1, stage 1. Seed crossing memory consistently so
        // `syncFromCurrent()` recomputes identical values (no diff) - and the floor with it,
        // since a creature at stage 1 has necessarily recorded reaching it. Left unseeded,
        // the deletion's own floor write would be the only thing this test caught.
        var tank = Self.tank1()
        tank.raiseStageFloor(to: 1)
        let store = TestStore(
            initialState: Self.makeState(
                tank: tank,
                waterLogCount: 5,
                lastWaterSegment: 1,
                lastStageIndex: 1
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // The reducer no longer keys off the id (the repo owns log removal); with
        // the count unchanged at 5, `syncFromCurrent()` re-derives the same
        // segment/stage → no diff, no delegate.
        await store.send(.waterLogRemoved(Self.entry16.id))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - .stepsChanged

    @Test("stepsChanged below terminal segment: no delegate")
    func stepsChangedBelowFive() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(tank: Self.tank1(), lifetimeSteps: 39_000)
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

    @Test("stepsChanged crosses terminal segment with water not yet full: only stepsBarFilled (tank waits on water)")
    func stepsChangedCrossesFiveWaterIncomplete() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(
            initialState: Self.makeState(tank: Self.tank1(), lifetimeSteps: 40_000)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged) {
            $0.hasFiredStepsBarFilled = true
        }
        await store.receive(\.delegate.stepsBarFilled)
        // No `.tankCompleted` — water is at 0, AND gate not satisfied.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .progressionStepsBarFilled,
                properties: [
                    .tankId:      .string(Self.tankId1.uuidString),
                    .speciesId:   .string("goldfish"),
                    // The one progression beat carrying the journey: the steps
                    // bar's segment count comes from it, and the scene shifting
                    // as you walk is what filling this bar looks like.
                    .journeyId:   .string("freshwater-drift"),
                    .tankOrdinal: .int(1),
                ]
            )),
        ])
    }

    @Test("stepsChanged crosses terminal segment when water already at terminal: fires stepsBarFilled AND tankCompleted")
    func stepsChangedCompletesTankWhenWaterAlreadyFull() async {
        let recorder = RecordingAnalyticsProvider()
        // Tank with water already at its terminal segment, creature already
        // mature, steps now landing.
        var state = Self.makeState(tank: Self.tank1(), waterLogCount: 15, lifetimeSteps: 40_000)
        state.lastWaterSegment = 4
        state.lastStageIndex = 4

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepsChanged) {
            $0.hasFiredStepsBarFilled = true
            $0.hasFiredTankCompleted = true
        }
        await store.receive(\.delegate.stepsBarFilled)
        await store.receive(\.delegate.tankCompleted)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .progressionStepsBarFilled,
                properties: [
                    .tankId:      .string(Self.tankId1.uuidString),
                    .speciesId:   .string("goldfish"),
                    .journeyId:   .string("freshwater-drift"),
                    .tankOrdinal: .int(1),
                ]
            )),
            .track(.init(
                id: .progressionTankCompleted,
                properties: [
                    .tankId:        .string(Self.tankId1.uuidString),
                    .speciesId:     .string("goldfish"),
                    .tankOrdinal:   .int(1),
                    .waterLogCount: .int(15),
                ]
            )),
        ])
    }

    @Test("stepsChanged when already fired: no duplicate delegate")
    func stepsChangedAlreadyFired() async {
        let recorder = RecordingAnalyticsProvider()
        var state = Self.makeState(tank: Self.tank1(), lifetimeSteps: 40_000)
        state.hasFiredStepsBarFilled = true

        let store = TestStore(initialState: state) {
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

    // MARK: - .tankStarted

    @Test("tankStarted from completed tank: replaces tank, resets crossing memory")
    func tankStartedResetsAllCrossingMemory() async {
        let recorder = RecordingAnalyticsProvider()
        var state = Self.makeState(tank: Self.tank1(), waterLogCount: 15)
        state.lastWaterSegment = 4
        state.lastStageIndex = 4
        state.hasFiredTankCompleted = true
        state.hasFiredStepsBarFilled = true

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let newTank = Self.tank2()
        await store.send(.tankStarted(newTank)) {
            $0.$tank.withLock { $0 = newTank }
            $0.lastWaterSegment = 0
            $0.lastStageIndex = 0
            $0.hasFiredTankCompleted = false
            $0.hasFiredStepsBarFilled = false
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

    /// `dailyWaterLogCap` defaults to `nil` - uncapped - so every existing
    /// fixture behaves exactly as it did before the daily cap shipped, which is
    /// also how a tank persisted by an older build behaves.
    fileprivate static func tank1(dailyWaterLogCap: Int? = nil) -> Tank {
        Tank(
            id: tankId1,
            startedAt: fixedNow,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            // A real catalog journey rather than the model's `""` default, so
            // the steps-bar event's journey assertion isn't vacuous. The two
            // fixtures carry different scenes because a journey is per-tank.
            journeyID: "freshwater-drift",
            // n stages → n-1 water segments (one per stage transition):
            // 5-stage goldfish → 4 segments. Mirrors what TankFeature.
            // beginNewTank snapshots in production.
            waterSegmentsPerBar: goldfish.stageCount - 1,
            dailyWaterLogCap: dailyWaterLogCap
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
            // n stages → n-1 water segments: 5-stage goldfish → 4 segments.
            waterSegmentsPerBar: goldfish.stageCount - 1
        )
    }

    fileprivate static let entry1 = HydrationEntry(
        id: UUID(uuidString: "AA000000-0000-0000-0000-000000000001")!,
        loggedAt: fixedNow
    )
    fileprivate static let entry2 = HydrationEntry(
        id: UUID(uuidString: "AA000000-0000-0000-0000-000000000002")!,
        loggedAt: fixedNow.addingTimeInterval(3600)
    )
    fileprivate static let entry3 = HydrationEntry(
        id: UUID(uuidString: "AA000000-0000-0000-0000-000000000003")!,
        loggedAt: fixedNow.addingTimeInterval(7200)
    )
    fileprivate static let entry12 = HydrationEntry(
        id: UUID(uuidString: "AA000000-0000-0000-0000-000000000012")!,
        loggedAt: fixedNow.addingTimeInterval(43_200)
    )
    fileprivate static let entry15 = HydrationEntry(
        id: UUID(uuidString: "AA000000-0000-0000-0000-000000000015")!,
        loggedAt: fixedNow.addingTimeInterval(54_000)
    )
    fileprivate static let entry16 = HydrationEntry(
        id: UUID(uuidString: "AA000000-0000-0000-0000-000000000016")!,
        loggedAt: fixedNow.addingTimeInterval(57_600)
    )

    /// Builds a fresh State with in-memory `Shared` backings so each test sees
    /// isolated tank + lifetimeSteps state and TCA's expected-state diff
    /// matches the seeded values.
    fileprivate static func makeState(
        tank: Tank? = nil,
        waterLogCount: Int = 0,
        /// Logs per consecutive calendar day from the tank's start, for the
        /// daily-cap tests. Overrides `waterLogCount`, which seeds everything
        /// on one day (an hour apart) and so can't express a cap crossing.
        waterLogsPerDay: [Int]? = nil,
        lifetimeSteps: Int = 0,
        lastWaterSegment: Int = 0,
        lastStageIndex: Int = 0,
        hasFiredTankCompleted: Bool = false,
        hasFiredStepsBarFilled: Bool = false
    ) -> ProgressionFeature.State {
        // Water lives in the lifetime hydration log now, not on the tank. Seed
        // `waterLogCount` entries dated at/after the tank's start so
        // `computedWaterLogCount` (which filters `>= startedAt`) returns exactly
        // `waterLogCount` — the same count the old fixture put on `tank.waterLogs`.
        let start = tank?.startedAt ?? fixedNow
        var logs: [HydrationEntry] = []
        if let waterLogsPerDay {
            // A MINUTE apart, not an hour: the case the cap exists for is a
            // couple of dozen logs in one sitting, and hourly spacing would
            // spill those across midnight and silently make the test's "one
            // day" two.
            for (dayIndex, count) in waterLogsPerDay.enumerated() {
                for i in 0..<count {
                    logs.append(HydrationEntry(
                        id: UUID(uuidString: "20000000-0000-0000-\(String(format: "%04d", dayIndex))-\(String(format: "%012d", i))")!,
                        loggedAt: start.addingTimeInterval(TimeInterval(dayIndex * 86_400 + i * 60))
                    ))
                }
            }
        } else {
            logs = (0..<waterLogCount).map { i in
                HydrationEntry(
                    id: UUID(uuidString: "10000000-0000-0000-0000-\(String(format: "%012d", i))")!,
                    loggedAt: start.addingTimeInterval(TimeInterval(i * 3600))
                )
            }
        }
        return ProgressionFeature.State(
            tank: Shared(value: tank),
            lifetimeSteps: Shared(value: lifetimeSteps),
            hydrationLog: Shared(value: logs),
            lastWaterSegment: lastWaterSegment,
            lastStageIndex: lastStageIndex,
            hasFiredTankCompleted: hasFiredTankCompleted,
            hasFiredStepsBarFilled: hasFiredStepsBarFilled
        )
    }
}
