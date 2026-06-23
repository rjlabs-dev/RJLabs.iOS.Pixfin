import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
import Models
import Sharing
import Testing

@testable import HealthSync

@MainActor
struct HealthSyncFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    // MARK: - Authorization

    @Test("start: steps readable -> canReadSteps true, observation begins, delegate fires")
    func startGrantedBeginsObservation() async {
        let recorder = RecordingAnalyticsProvider()
        let stream = AsyncStream<Int>.makeStream()
        let store = TestStore(initialState: HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: Self.tank))) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(
                authorize: .success(true),
                cumulativeSteps: 5_000,
                waterAuthorized: true,
                stepUpdates: stream.stream
            )
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start)
        await store.receive(\.authorizationResult) {
            $0.canReadSteps = true
            $0.canWriteWater = true
            $0.isObserving = true
        }
        await store.receive(\.delegate.healthAccessChanged, true)
        await store.receive(\.stepObservationStarted)

        stream.continuation.finish()
        await store.receive(\.observationFinished) {
            $0.isObserving = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .healthSyncAuthorizationChanged,
                properties: [.granted: .bool(true)]
            )),
            .track(.init(id: .healthSyncObservationStarted)),
        ])
    }

    @Test("reanchor: when authorized, restarts the step observer (re-anchored at the new tank)")
    func reanchorRestartsObservation() async {
        let recorder = RecordingAnalyticsProvider()
        let stream = AsyncStream<Int>.makeStream()
        var initial = HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: Self.tank))
        initial.canReadSteps = true
        let store = TestStore(initialState: initial) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(
                authorize: .success(true),
                stepUpdates: stream.stream
            )
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.reanchor) {
            $0.isObserving = true
        }
        await store.receive(\.stepObservationStarted)

        stream.continuation.finish()
        await store.receive(\.observationFinished) {
            $0.isObserving = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [.track(.init(id: .healthSyncObservationStarted))])
    }

    @Test("reanchor: without HealthKit access, no-op")
    func reanchorWithoutAccessNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: nil))) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.reanchor)   // canReadSteps == false → guarded no-op

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("reanchor: access granted but no active tank -> no-op (never observe tankless)")
    func reanchorWithAccessButNoTankNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        var initial = HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: nil))
        initial.canReadSteps = true
        let store = TestStore(initialState: initial) {
            HealthSyncFeature()
        } withDependencies: {
            // Unimplemented fails the test if `stepUpdates` is ever called —
            // proving a tankless reanchor never arms the observer (which would
            // anchor at `.distantPast` and read the device-lifetime step total).
            $0.healthKitService = UnimplementedHealthKitService()
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.reanchor)   // access true but currentTank == nil → guarded no-op

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("start: granted but no active tank -> access set + delegate, but no observation")
    func startGrantedButNoTankDoesNotObserve() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: nil))) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(
                authorize: .success(true),
                cumulativeSteps: 5_000,
                waterAuthorized: true
            )
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start)
        await store.receive(\.authorizationResult) {
            $0.canReadSteps = true
            $0.canWriteWater = true
            // No `isObserving = true` — tankless, the observer stays unarmed.
        }
        await store.receive(\.delegate.healthAccessChanged, true)
        // No `.stepObservationStarted`: the exhaustive store would fail if the
        // observer armed. On a fresh install the tank lands later (user-created
        // or CloudKit restore), which drives `.reanchor` to arm it correctly.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(
                id: .healthSyncAuthorizationChanged,
                properties: [.granted: .bool(true)]
            )),
        ])
    }

    @Test("start: steps not readable + water denied -> flags stay false, no observation")
    func startDeniedNoObservation() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: nil))) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(
                authorize: .success(false),
                cumulativeSteps: 0,
                waterAuthorized: false
            )
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start)
        await store.receive(\.authorizationResult)
        // No delegate emit because state didn't change (default is false)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("start: requestAuthorization throws -> swallowed; probes (denied) decide, no crash")
    func startThrowingTreatedAsDenied() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: nil))) {
            HealthSyncFeature()
        } withDependencies: {
            // requestAuthorization() throws, but its result is ignored — the
            // independent hasReadableSteps()/isWaterWriteAuthorized() probes
            // (both denied here) determine access.
            $0.healthKitService = StubHealthKitService(
                authorize: .failure(.boom),
                cumulativeSteps: 0,
                waterAuthorized: false
            )
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start)
        await store.receive(\.authorizationResult)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("start when already authorized: only emits delegate if access changed")
    func startWhenAlreadyAuthorizedNoDuplicateDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let stream = AsyncStream<Int>.makeStream()
        var initialState = HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: Self.tank))
        initialState.canReadSteps = true
        initialState.canWriteWater = true
        let store = TestStore(initialState: initialState) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(
                authorize: .success(true),
                cumulativeSteps: 5_000,
                waterAuthorized: true,
                stepUpdates: stream.stream
            )
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start)
        await store.receive(\.authorizationResult) {
            $0.isObserving = true
        }
        // No `.delegate.healthAccessChanged` — steps-read access did not change.
        await store.receive(\.stepObservationStarted)

        stream.continuation.finish()
        await store.receive(\.observationFinished) {
            $0.isObserving = false
        }

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .healthSyncObservationStarted)),
        ])
    }

    // MARK: - Step updates

    @Test("stepCountReceived: writes to shared lifetimeSteps, emits delegate")
    func stepCountReceivedUpdatesShared() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: nil))) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepCountReceived(1234)) {
            $0.$lifetimeSteps.withLock { $0 = 1234 }
        }
        await store.receive(\.delegate.stepsUpdated, 1234)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("stepCountReceived with same value: state writes but no duplicate delegate")
    func stepCountReceivedDeduplicatesDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let initialState = HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: nil))
        initialState.$lifetimeSteps.withLock { $0 = 500 }
        let store = TestStore(initialState: initialState) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.stepCountReceived(500))
        // No delegate — value unchanged.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    // MARK: - Water mirroring

    @Test("waterLogged when access granted: writes to HealthKit, no failure delegate")
    func waterLoggedWritesToHealthKit() async {
        let recorder = RecordingAnalyticsProvider()
        let entry = HydrationEntry(id: Self.id1, loggedAt: Self.morning)
        var initialState = HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: nil))
        initialState.canWriteWater = true
        let store = TestStore(initialState: initialState) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(writeWater: .success)
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(entry))

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("waterLogged when access denied: no-op, no HealthKit call")
    func waterLoggedWithoutAccessNoOp() async {
        let recorder = RecordingAnalyticsProvider()
        let entry = HydrationEntry(id: Self.id1, loggedAt: Self.morning)
        let store = TestStore(initialState: HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: nil))) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = UnimplementedHealthKitService()
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(entry))
        // No effect emitted; UnimplementedHealthKitService would have failed
        // the test if `writeWater` had been called.

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [])
    }

    @Test("waterLogged failure: emits waterWriteFailed, swallowed silently")
    func waterLoggedFailureSwallowed() async {
        let recorder = RecordingAnalyticsProvider()
        let entry = HydrationEntry(id: Self.id1, loggedAt: Self.morning)
        var initialState = HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: nil))
        initialState.canWriteWater = true
        let store = TestStore(initialState: initialState) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(writeWater: .failure(.boom))
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.waterLogged(entry))
        await store.receive(\.waterWriteFailed)

        await store.finish()
        let recorded = await recorder.commands
        #expect(recorded == [
            .track(.init(id: .healthSyncWaterWriteFailed)),
        ])
    }
}

// MARK: - Fixtures

extension HealthSyncFeatureTests {

    fileprivate static let id1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    fileprivate static let fixedNow: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 4; c.day = 29
        c.hour = 9;    c.minute = 0
        return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
    }()

    fileprivate static let morning: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 4; c.day = 29
        c.hour = 8;    c.minute = 30
        return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSinceReferenceDate: 0)
    }()

    /// Minimal active tank. HealthSync only reads `currentTank?.startedAt` (the
    /// observer anchor) and whether a tank exists, so the species/stages are
    /// immaterial — a single-stage species keeps the fixture trivial.
    fileprivate static let tank = Tank(
        startedAt: morning,
        tankStartStepsSnapshot: 0,
        tankOrdinal: 1,
        companionSpecies: Species(
            id: "goldfish",
            theme: .freshwater,
            scientificName: "Carassius auratus",
            conservationStatus: .leastConcern,
            growthStages: [GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling")],
            symbolPlaceholder: "fish"
        )
    )
}

// MARK: - Stub service

private struct StubHealthKitService: HealthKitService {

    enum WriteOutcome: Sendable {
        case success
        case failure(StubError)
    }

    let authorize: Result<Bool, StubError>
    let cumulativeStepsValue: Int
    let waterAuthorized: Bool
    let writeWater: WriteOutcome
    let stepUpdates: AsyncStream<Int>

    init(
        authorize: Result<Bool, StubError> = .success(false),
        cumulativeSteps: Int = 0,
        waterAuthorized: Bool = false,
        writeWater: WriteOutcome = .success,
        stepUpdates: AsyncStream<Int> = AsyncStream { _ in }
    ) {
        self.authorize = authorize
        self.cumulativeStepsValue = cumulativeSteps
        self.waterAuthorized = waterAuthorized
        self.writeWater = writeWater
        self.stepUpdates = stepUpdates
    }

    func requestAuthorization() async throws -> Bool {
        switch authorize {
        case .success(let granted): return granted
        case .failure(let error):   throw error
        }
    }

    func isWaterWriteAuthorized() async -> Bool { waterAuthorized }

    // `hasReadableSteps()` (protocol extension) reads this — a positive value
    // means steps are readable, the steps-read signal the feature now gates on.
    func cumulativeSteps(since startDate: Date) async throws -> Int { cumulativeStepsValue }

    func writeWater(on date: Date) async throws {
        switch writeWater {
        case .success: return
        case .failure(let error): throw error
        }
    }

    func dailySteps(from: Date, to: Date) async throws -> [DayCount] { [] }

    func monthlyAverageSteps(from: Date, to: Date) async throws -> [MonthAverage] { [] }

    func stepUpdates(since startDate: Date) -> AsyncStream<Int> {
        stepUpdates
    }
}
