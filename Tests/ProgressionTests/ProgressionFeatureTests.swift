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
            $0.lastCreatureStage = .stage2
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("start when water bar already at 5/5: marks tankCompleted as fired, no delegate")
    func startCompletedTankNoDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.tank1(waterLogCount: 15)
        let store = TestStore(
            initialState: Self.makeState(tank: tank)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start) {
            $0.lastWaterSegment = 5
            $0.lastCreatureStage = .stage5
            $0.hasFiredTankCompleted = true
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

    @Test("waterLogged crosses first segment: fires creatureAdvanced(.stage2)")
    func waterLoggedCrossesFirstSegment() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.tank1(waterLogCount: 2)
        let store = TestStore(
            initialState: Self.makeState(tank: tank)
        ) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry3)) {
            $0.$tank.withLock { $0?.waterLogs.append(Self.entry3) }
            $0.lastCreatureStage = .stage2
            $0.lastWaterSegment = 1
        }
        await store.receive(\.delegate.creatureAdvanced, .stage2)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .progressionCreatureAdvanced,
                properties: [
                    .creatureStage: .string("stage2"),
                    .tankOrdinal:   .int(1),
                ]
            )),
        ])
    }

    @Test("waterLogged 15th log: tank already at stage5, only tankCompleted fires")
    func waterLoggedCompletesTank() async {
        let recorder = RecordingAnalyticsProvider()
        // Pre-populate state to mid-completion: 14 logs, segment 4, stage5
        let tank = Self.tank1(waterLogCount: 14)
        var state = Self.makeState(tank: tank)
        state.lastWaterSegment = 4
        state.lastCreatureStage = .stage5

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry15)) {
            $0.$tank.withLock { $0?.waterLogs.append(Self.entry15) }
            $0.hasFiredTankCompleted = true
            $0.lastWaterSegment = 5
        }
        await store.receive(\.delegate.tankCompleted)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .progressionTankCompleted,
                properties: [
                    .tankOrdinal:   .int(1),
                    .waterLogCount: .int(15),
                ]
            )),
        ])
    }

    @Test("waterLogged 12th log: stage4 → stage5, tank not yet complete")
    func waterLoggedReachesStage5BeforeCompletion() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.tank1(waterLogCount: 11)
        var state = Self.makeState(tank: tank)
        state.lastWaterSegment = 3
        state.lastCreatureStage = .stage4

        let store = TestStore(initialState: state) {
            ProgressionFeature()
        } withDependencies: {
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(Self.entry12)) {
            $0.$tank.withLock { $0?.waterLogs.append(Self.entry12) }
            $0.lastCreatureStage = .stage5
            $0.lastWaterSegment = 4
        }
        await store.receive(\.delegate.creatureAdvanced, .stage5)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .progressionCreatureAdvanced,
                properties: [
                    .creatureStage: .string("stage5"),
                    .tankOrdinal:   .int(1),
                ]
            )),
        ])
    }

    @Test("waterLogged past 5/5: state unchanged, surplus discarded")
    func waterLoggedSurplusDiscarded() async {
        let recorder = RecordingAnalyticsProvider()
        let tank = Self.tank1(waterLogCount: 15)
        var state = Self.makeState(tank: tank)
        state.lastWaterSegment = 5
        state.lastCreatureStage = .stage5
        state.hasFiredTankCompleted = true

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

    // MARK: - .stepsChanged

    @Test("stepsChanged below 5/5: no delegate")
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

    @Test("stepsChanged crosses 5/5: fires stepsBarFilled")
    func stepsChangedCrossesFive() async {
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
        state.lastWaterSegment = 5
        state.lastCreatureStage = .stage5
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
            $0.lastCreatureStage = .stage1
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

    fileprivate static let goldfish = Species(
        id: "goldfish",
        theme: .freshwater,
        scientificName: "Carassius auratus",
        conservationStatus: .leastConcern,
        stageNames: [
            .stage1: "hatchling",
            .stage2: "fry",
            .stage3: "juvenile",
            .stage4: "sub-adult",
            .stage5: "mature",
        ],
        symbolPlaceholder: "fish"
    )

    fileprivate static func tank1(waterLogCount: Int) -> Tank {
        Tank(
            id: tankId1,
            startedAt: fixedNow,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: goldfish,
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
        lastCreatureStage: CreatureStage = .stage1,
        hasFiredTankCompleted: Bool = false,
        hasFiredStepsBarFilled: Bool = false
    ) -> ProgressionFeature.State {
        ProgressionFeature.State(
            tank: Shared(value: tank),
            lifetimeSteps: Shared(value: lifetimeSteps),
            lastWaterSegment: lastWaterSegment,
            lastCreatureStage: lastCreatureStage,
            hasFiredTankCompleted: hasFiredTankCompleted,
            hasFiredStepsBarFilled: hasFiredStepsBarFilled
        )
    }
}
