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
        let tank = Self.tank1(waterLogCount: 4)
        let store = TestStore(
            initialState: Self.makeState(
                tank: tank,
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

    @Test("start when both bars already at terminal segment: marks tankCompleted + stepsBarFilled as fired, no delegate")
    func startBothBarsCompletedNoDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.tank1(waterLogCount: 15)
        let store = TestStore(
            initialState: Self.makeState(tank: tank, lifetimeSteps: 50_000)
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

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("start when only water bar at terminal segment: tankCompleted NOT marked as fired (waiting on steps)")
    func startWaterOnlyAtFullDoesNotMarkTankCompleted() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.tank1(waterLogCount: 15)
        // Steps default to 0 — only water bar is full.
        let store = TestStore(
            initialState: Self.makeState(tank: tank)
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

    @Test("waterLogged below first threshold: appends entry, no delegates")
    func waterLoggedBelowThreshold() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.tank1(waterLogCount: 0)
        let store = TestStore(
            initialState: Self.makeState(tank: tank)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry1)) {
            $0.$tank.withLock { $0?.waterLogs.append(Self.entry1) }
        }
        await store.send(.waterLogged(Self.entry2)) {
            $0.$tank.withLock { $0?.waterLogs.append(Self.entry2) }
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("waterLogged crosses first segment (4th log): fires creatureAdvanced(fry, index: 1)")
    func waterLoggedCrossesFirstSegment() async {
        let recorder = RecordingAnalyticsProvider()
        // 4-segment goldfish bar, 15-log tank-1 budget → first threshold at
        // the 4th log: 3 pre-existing logs + this one = 4 → segment 1.
        let tank = Self.tank1(waterLogCount: 3)
        let store = TestStore(
            initialState: Self.makeState(tank: tank)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry3)) {
            $0.$tank.withLock { $0?.waterLogs.append(Self.entry3) }
            $0.lastStageIndex = 1
            $0.lastWaterSegment = 1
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
        // goldfish's 4-segment water bar (creature at sub_adult), steps
        // already at their terminal segment. The 15th log crosses into the
        // terminal segment — the final stage transition matures the creature
        // AND, since steps are already full, completes the tank. The two
        // delegates fire together because the bar now fills exactly when the
        // creature matures (no dead final segment).
        let tank = Self.tank1(waterLogCount: 14)
        var state = Self.makeState(tank: tank, lifetimeSteps: 50_000)
        state.lastWaterSegment = 3
        state.lastStageIndex = 3
        state.hasFiredStepsBarFilled = true

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry15)) {
            $0.$tank.withLock { $0?.waterLogs.append(Self.entry15) }
            $0.lastStageIndex = 4
            $0.hasFiredTankCompleted = true
            $0.lastWaterSegment = 4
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
                    .creatureStage:      .string("mature"),
                    .creatureStageIndex: .int(4),
                    .tankOrdinal:        .int(1),
                ]
            )),
            .track(.init(
                id: .progressionTankCompleted,
                properties: [
                    .tankOrdinal:   .int(1),
                    .waterLogCount: .int(15),
                ]
            )),
        ])
    }

    @Test("waterLogged 15th log when steps NOT yet at terminal segment: matures the creature, tank waits on walking")
    func waterLoggedAtMaturityWaitsOnSteps() async {
        let recorder = RecordingAnalyticsProvider()
        // 14 logs (segment 3, sub_adult) + 0 steps. The 15th log crosses
        // into the terminal segment and matures the creature, but the tank
        // must not archive yet because the steps bar is still empty.
        let tank = Self.tank1(waterLogCount: 14)
        var state = Self.makeState(tank: tank, lifetimeSteps: 0)
        state.lastWaterSegment = 3
        state.lastStageIndex = 3

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry15)) {
            $0.$tank.withLock { $0?.waterLogs.append(Self.entry15) }
            $0.lastStageIndex = 4
            $0.lastWaterSegment = 4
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
                    .creatureStage:      .string("mature"),
                    .creatureStageIndex: .int(4),
                    .tankOrdinal:        .int(1),
                ]
            )),
        ])
    }

    @Test("waterLogged 12th log: crosses into sub_adult (index 3), tank not yet complete")
    func waterLoggedReachesSubAdultBeforeCompletion() async {
        let recorder = RecordingAnalyticsProvider()
        // 11 logs = segment 2 (juvenile); the 12th crosses into segment 3
        // (sub_adult). Not the terminal segment, so no tankCompleted.
        let tank = Self.tank1(waterLogCount: 11)
        var state = Self.makeState(tank: tank)
        state.lastWaterSegment = 2
        state.lastStageIndex = 2

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry12)) {
            $0.$tank.withLock { $0?.waterLogs.append(Self.entry12) }
            $0.lastStageIndex = 3
            $0.lastWaterSegment = 3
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
                    .creatureStage:      .string("sub_adult"),
                    .creatureStageIndex: .int(3),
                    .tankOrdinal:        .int(1),
                ]
            )),
        ])
    }

    @Test("waterLogged past terminal segment: state unchanged, surplus discarded")
    func waterLoggedSurplusDiscarded() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.tank1(waterLogCount: 15)
        // Both bars at their terminal segment — tank already AND-gate-completed.
        var state = Self.makeState(tank: tank, lifetimeSteps: 50_000)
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

    // MARK: - .waterLogRemoved

    @Test("waterLogRemoved drops the entry and re-derives segment/stage downward, no delegate")
    func waterLogRemovedReDerivesDownward() async {
        let recorder = RecordingAnalyticsProvider()
        // 4 logs → water segment 1, creature at stage 1 (fry).
        let tank = Self.tank1(waterLogCount: 4)
        let removeID = tank.waterLogs[0].id
        let store = TestStore(
            initialState: Self.makeState(
                tank: tank,
                lastWaterSegment: 1,
                lastStageIndex: 1
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // Removing one log → 3 logs → back below the first threshold
        // (4 logs): segment 1 → 0, stage 1 → 0. Growth events are
        // forward-only, so
        // no `creatureAdvanced` (or regress) delegate fires; the bar/stage
        // just re-derive via `syncFromCurrent()`.
        await store.send(.waterLogRemoved(removeID)) {
            $0.$tank.withLock { $0?.waterLogs.removeAll { $0.id == removeID } }
            $0.lastWaterSegment = 0
            $0.lastStageIndex = 0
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
        let tank = Self.tank1(waterLogCount: 15)
        let removeID = tank.waterLogs[0].id
        var state = Self.makeState(tank: tank, lifetimeSteps: 50_000)
        state.lastWaterSegment = 4
        state.lastStageIndex = 4
        state.hasFiredTankCompleted = true
        state.hasFiredStepsBarFilled = true

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogRemoved(removeID))
        // `!hasFiredTankCompleted` guard fails → returns before touching
        // logs/segments. A late delete can't un-complete an archived tank
        // (FEATURES.md §3.7.1 terminal/one-shot rule).

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("waterLogRemoved of an unknown id: logs unchanged, re-baseline is a no-op")
    func waterLogRemovedUnknownIdNoChange() async {
        let recorder = RecordingAnalyticsProvider()
        // 5 logs → segment 1, stage 1. Seed crossing memory consistently so
        // `syncFromCurrent()` recomputes identical values (no diff).
        let tank = Self.tank1(waterLogCount: 5)
        let store = TestStore(
            initialState: Self.makeState(
                tank: tank,
                lastWaterSegment: 1,
                lastStageIndex: 1
            )
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        // `entry16.id` is not among tank1's log ids → removeAll matches
        // nothing; the re-derive yields the same segment/stage → no diff.
        await store.send(.waterLogRemoved(Self.entry16.id))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - .stepsChanged

    @Test("stepsChanged below terminal segment: no delegate")
    func stepsChangedBelowFive() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.tank1(waterLogCount: 0)
        let store = TestStore(
            initialState: Self.makeState(tank: tank, lifetimeSteps: 49_000)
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
        let tank = Self.tank1(waterLogCount: 0)
        let store = TestStore(
            initialState: Self.makeState(tank: tank, lifetimeSteps: 50_000)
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
                    .tankOrdinal: .int(1),
                    .stepDelta:   .int(50_000),
                ]
            )),
        ])
    }

    @Test("stepsChanged crosses terminal segment when water already at terminal: fires stepsBarFilled AND tankCompleted")
    func stepsChangedCompletesTankWhenWaterAlreadyFull() async {
        let recorder = RecordingAnalyticsProvider()
        // Tank with water already at its terminal segment, creature already
        // mature, steps now landing.
        let tank = Self.tank1(waterLogCount: 15)
        var state = Self.makeState(tank: tank, lifetimeSteps: 50_000)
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
                    .tankOrdinal: .int(1),
                    .stepDelta:   .int(50_000),
                ]
            )),
            .track(.init(
                id: .progressionTankCompleted,
                properties: [
                    .tankOrdinal:   .int(1),
                    .waterLogCount: .int(15),
                ]
            )),
        ])
    }

    @Test("stepsChanged when already fired: no duplicate delegate")
    func stepsChangedAlreadyFired() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.tank1(waterLogCount: 0)
        var state = Self.makeState(tank: tank, lifetimeSteps: 60_000)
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
            initialState: Self.makeState(lifetimeSteps: 50_000)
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
        let oldTank = Self.tank1(waterLogCount: 15)
        var state = Self.makeState(tank: oldTank)
        state.lastWaterSegment = 4
        state.lastStageIndex = 4
        state.hasFiredTankCompleted = true
        state.hasFiredStepsBarFilled = true

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        let newTank = Self.tank2(waterLogCount: 0)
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
        GrowthStage(id: "sub_adult", nameKey: "GrowthStage.SubAdult"),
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

    fileprivate static func tank1(waterLogCount: Int) -> Tank {
        Tank(
            id: tankId1,
            startedAt: fixedNow,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
            // n stages → n-1 water segments (one per stage transition):
            // 5-stage goldfish → 4 segments. Mirrors what TankFeature.
            // beginNewTank snapshots in production.
            waterSegmentsPerBar: goldfish.stageCount - 1,
            waterLogs: (0..<waterLogCount).map { i in
                HydrationEntry(
                    id: UUID(uuidString: "10000000-0000-0000-0000-\(String(format: "%012d", i))")!,
                    loggedAt: fixedNow.addingTimeInterval(TimeInterval(i * 3600))
                )
            }
        )
    }

    fileprivate static func tank2(waterLogCount: Int) -> Tank {
        Tank(
            id: tankId2,
            startedAt: fixedNow,
            tankStartStepsSnapshot: 50_000,
            tankOrdinal: 2,
            companionSpecies: goldfish,
            // n stages → n-1 water segments: 5-stage goldfish → 4 segments.
            waterSegmentsPerBar: goldfish.stageCount - 1,
            waterLogs: (0..<waterLogCount).map { i in
                HydrationEntry(
                    id: UUID(uuidString: "20000000-0000-0000-0000-\(String(format: "%012d", i))")!,
                    loggedAt: fixedNow.addingTimeInterval(TimeInterval(i * 3600))
                )
            }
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
        lifetimeSteps: Int = 0,
        lastWaterSegment: Int = 0,
        lastStageIndex: Int = 0,
        hasFiredTankCompleted: Bool = false,
        hasFiredStepsBarFilled: Bool = false
    ) -> ProgressionFeature.State {
        ProgressionFeature.State(
            tank: Shared(value: tank),
            lifetimeSteps: Shared(value: lifetimeSteps),
            lastWaterSegment: lastWaterSegment,
            lastStageIndex: lastStageIndex,
            hasFiredTankCompleted: hasFiredTankCompleted,
            hasFiredStepsBarFilled: hasFiredStepsBarFilled
        )
    }
}
