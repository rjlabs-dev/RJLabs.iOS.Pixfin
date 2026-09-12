import Analytics
import AppDependencies
import AppTesting
import ComposableArchitecture
import Foundation
// For `HKError`: the locked-store cases throw the real error a read on a locked device fails
// with, so they exercise the service's own classification rather than a stubbed answer.
import HealthKit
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
                cumulativeSteps: 5_000,
                waterAuthorized: true,
                stepUpdates: stream.stream
            )
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start)
        await store.receive(\.authorizationResult) {
            $0.hasResolvedAccess = true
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
                cumulativeSteps: 5_000,
                waterAuthorized: true
            )
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start)
        await store.receive(\.authorizationResult) {
            $0.hasResolvedAccess = true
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

    @Test("start: steps not readable -> emits healthAccessChanged(false) on the first resolve, no observation")
    func startDeniedNoObservation() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: nil))) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(
                cumulativeSteps: 0,
                waterAuthorized: false
            )
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start)
        await store.receive(\.authorizationResult) {
            $0.hasResolvedAccess = true
        }
        // The delegate DOES fire, even though `canReadSteps` stayed false. This
        // is the case the whole first-resolve rule exists for: a user with no
        // step access resolves false-to-false on every launch, so a change-only
        // emit would leave the tank's connect prompt silent for exactly the
        // people whose tank can never complete.
        await store.receive(\.delegate.healthAccessChanged, false)

        await store.finish()
        let recorded = await recorder.commands
        // The delegate carries its own analytics, so emitting it on a
        // false-to-false resolve necessarily reports the denial too. That is
        // wanted rather than incidental: it is the only event that says how many
        // users are running with no step access at all.
        #expect(recorded == [
            .track(.init(
                id: .healthSyncAuthorizationChanged,
                properties: [.granted: .bool(false)]
            )),
        ])
    }

    @Test("start when already authorized: only emits delegate if access changed")
    func startWhenAlreadyAuthorizedNoDuplicateDelegate() async {
        let recorder = RecordingAnalyticsProvider()
        let stream = AsyncStream<Int>.makeStream()
        var initialState = HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: Self.tank))
        initialState.canReadSteps = true
        initialState.canWriteWater = true
        // Represents a process that has already probed once - otherwise this is
        // a first resolve and the delegate fires by design, not as a duplicate.
        initialState.hasResolvedAccess = true
        let store = TestStore(initialState: initialState) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(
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

    // MARK: - Foreground re-probe

    /// The reported bug: a user taps the tank's connect prompt, turns Steps on in the
    /// Health app and comes back - and nothing changes, because `.start` is a launch
    /// action and no launch happened. `.refreshAccess` is the same probe at the moment
    /// they return, and this pins the whole recovery: the delegate flips the prompt,
    /// and the observer arms so the steps bar starts moving.
    @Test("refreshAccess after a denied launch: Steps granted in Health -> access flips, delegate fires, observation begins")
    func refreshAccessPicksUpAGrantMadeInHealth() async {
        let recorder = RecordingAnalyticsProvider()
        let stream = AsyncStream<Int>.makeStream()
        var initialState = HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: Self.tank))
        // What the launch probe left behind: resolved, and denied.
        initialState.hasResolvedAccess = true
        initialState.canReadSteps = false
        let store = TestStore(initialState: initialState) {
            HealthSyncFeature()
        } withDependencies: {
            // The Health app now answers with steps.
            $0.healthKitService = StubHealthKitService(
                cumulativeSteps: 5_000,
                waterAuthorized: true,
                stepUpdates: stream.stream
            )
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshAccess)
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

    // MARK: - Locked device

    /// The defect. A message from the watch can relaunch the app on a locked phone, where
    /// Health's store cannot be opened and a steps read fails with `errorDatabaseInaccessible`.
    /// That failure read as a denial: `healthAccessChanged(false)` and its
    /// `granted: false` event for users whose access was fine, and no step observer for the
    /// rest of the process. A read that answered nothing now does nothing.
    @Test("start on a locked device: nothing resolves, nothing is reported, nothing arms")
    func startWithHealthLockedResolvesNothing() async {
        let recorder = RecordingAnalyticsProvider()
        let unlocks = AsyncStream<Void>.makeStream()
        let store = TestStore(initialState: HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: Self.tank))) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(
                cumulativeSteps: 5_000,
                waterAuthorized: true,
                healthLocked: LockIsolated(true)
            )
            $0.protectedDataService = StubProtectedDataService(unlocks: unlocks.stream)
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start)
        await store.receive(\.authorizationResult) {
            // Water-write is a status read, so it is known even now; nothing else moves.
            // `hasResolvedAccess` stays unset, `canReadSteps` keeps its default, and
            // no `isObserving` - the exhaustive store would fail on any of them.
            $0.canWriteWater = true
        }
        // No `.delegate.healthAccessChanged`: the exhaustive store would fail if one fired.

        // The process ends without the device ever being unlocked.
        unlocks.continuation.finish()

        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The recovery: the device is unlocked, the wait the locked probe started asks again, and
    /// this time the answer is real - so it is reported as the first resolve it is, and the
    /// observer arms for the delivery that would otherwise have been lost.
    @Test("unlocking re-probes: the real answer is reported as a first resolve and arms the observer")
    func unlockReprobesAndArms() async {
        let recorder = RecordingAnalyticsProvider()
        let unlocks = AsyncStream<Void>.makeStream()
        let steps = AsyncStream<Int>.makeStream()
        let locked = LockIsolated(true)
        let store = TestStore(initialState: HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: Self.tank))) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(
                cumulativeSteps: 5_000,
                waterAuthorized: true,
                stepUpdates: steps.stream,
                healthLocked: locked
            )
            $0.protectedDataService = StubProtectedDataService(unlocks: unlocks.stream)
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start)
        await store.receive(\.authorizationResult) {
            $0.canWriteWater = true
        }

        locked.setValue(false)
        unlocks.continuation.yield()
        await store.receive(\.protectedDataBecameAvailable)
        await store.receive(\.authorizationResult) {
            $0.hasResolvedAccess = true
            $0.canReadSteps = true
            $0.isObserving = true
        }
        await store.receive(\.delegate.healthAccessChanged, true)
        await store.receive(\.stepObservationStarted)

        steps.continuation.finish()
        await store.receive(\.observationFinished) {
            $0.isObserving = false
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .healthSyncAuthorizationChanged,
                properties: [.granted: .bool(true)]
            )),
            .track(.init(id: .healthSyncObservationStarted)),
        ])
    }

    /// The other route back: the app is opened, and the first activation's re-probe (sent by
    /// `AppFeature`) gets the answer before any unlock notification does. A real answer closes
    /// the question, so the wait for the unlock ends with it rather than asking a second time.
    @Test("a foreground re-probe that can read steps ends the wait for the unlock")
    func refreshAccessAnswerEndsTheUnlockWait() async {
        let recorder = RecordingAnalyticsProvider()
        let steps = AsyncStream<Int>.makeStream()
        let locked = LockIsolated(true)
        let store = TestStore(initialState: HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: Self.tank))) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(
                cumulativeSteps: 5_000,
                waterAuthorized: true,
                stepUpdates: steps.stream,
                healthLocked: locked
            )
            // Never yields and never finishes, so the wait can only end by being cancelled -
            // which is what `store.finish()` below proves.
            $0.protectedDataService = InertProtectedDataService()
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.start)
        await store.receive(\.authorizationResult) {
            $0.canWriteWater = true
        }

        locked.setValue(false)
        await store.send(.refreshAccess)
        await store.receive(\.authorizationResult) {
            $0.hasResolvedAccess = true
            $0.canReadSteps = true
            $0.isObserving = true
        }
        await store.receive(\.delegate.healthAccessChanged, true)
        await store.receive(\.stepObservationStarted)

        steps.continuation.finish()
        await store.receive(\.observationFinished) {
            $0.isObserving = false
        }

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .healthSyncAuthorizationChanged,
                properties: [.granted: .bool(true)]
            )),
            .track(.init(id: .healthSyncObservationStarted)),
        ])
    }

    /// "Keeps the last known answer", pinned from the side that matters for a user whose access
    /// is fine: a locked read after a real `true` must not take the observer down or tell the
    /// tank and Settings that access is off.
    @Test("a locked re-probe after a known answer keeps it: no delegate, observer untouched")
    func lockedReprobeKeepsTheKnownAnswer() async {
        let recorder = RecordingAnalyticsProvider()
        let unlocks = AsyncStream<Void>.makeStream()
        var initialState = HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: Self.tank))
        initialState.hasResolvedAccess = true
        initialState.canReadSteps = true
        initialState.canWriteWater = true
        initialState.isObserving = true
        let store = TestStore(initialState: initialState) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(
                cumulativeSteps: 5_000,
                waterAuthorized: true,
                healthLocked: LockIsolated(true)
            )
            $0.protectedDataService = StubProtectedDataService(unlocks: unlocks.stream)
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshAccess)
        await store.receive(\.authorizationResult)

        unlocks.continuation.finish()
        await store.finish()
        #expect(await recorder.commands == [])
    }

    /// The narrowness of the fix, from this reducer's side: a read that returns no steps is still
    /// a denial, reported on the first resolve exactly as before.
    @Test("refreshAccess with a readable store and no steps still reports the denial")
    func unlockedEmptyReadIsStillADenial() async {
        let recorder = RecordingAnalyticsProvider()
        let store = TestStore(initialState: HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: Self.tank))) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(cumulativeSteps: 0, waterAuthorized: true)
            // A real answer never waits for an unlock, so this must never be asked.
            $0.protectedDataService = UnimplementedProtectedDataService()
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshAccess)
        await store.receive(\.authorizationResult) {
            $0.hasResolvedAccess = true
            $0.canWriteWater = true
        }
        await store.receive(\.delegate.healthAccessChanged, false)

        await store.finish()
        #expect(await recorder.commands == [
            .track(.init(
                id: .healthSyncAuthorizationChanged,
                properties: [.granted: .bool(false)]
            )),
        ])
    }

    /// The property that makes it safe to send on every activation: an unchanged
    /// answer moves nothing, re-arms nothing, and reports nothing.
    @Test("refreshAccess with nothing changed: no delegate, no second observer, no analytics")
    func refreshAccessUnchangedIsSilent() async {
        let recorder = RecordingAnalyticsProvider()
        var initialState = HealthSyncFeature.State(lifetimeSteps: Shared(value: 0), currentTank: Shared<Tank?>(value: Self.tank))
        initialState.hasResolvedAccess = true
        initialState.canReadSteps = true
        initialState.canWriteWater = true
        initialState.isObserving = true
        let store = TestStore(initialState: initialState) {
            HealthSyncFeature()
        } withDependencies: {
            $0.healthKitService = StubHealthKitService(cumulativeSteps: 5_000, waterAuthorized: true)
            $0.date.now = Self.fixedNow
            $0.analyticsService = AnalyticsServiceImpl(providers: [recorder])
        }

        await store.send(.refreshAccess)
        await store.receive(\.authorizationResult)

        await store.finish()
        #expect(await recorder.commands == [])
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

    let cumulativeStepsValue: Int
    let waterAuthorized: Bool
    let writeWater: WriteOutcome
    let stepUpdates: AsyncStream<Int>
    /// While set, every steps read fails the way it does on a locked device. Shared rather
    /// than copied, so a case can unlock the device part-way through.
    let healthLocked: LockIsolated<Bool>

    init(
        cumulativeSteps: Int = 0,
        waterAuthorized: Bool = false,
        writeWater: WriteOutcome = .success,
        stepUpdates: AsyncStream<Int> = AsyncStream { _ in },
        healthLocked: LockIsolated<Bool> = LockIsolated(false)
    ) {
        self.cumulativeStepsValue = cumulativeSteps
        self.waterAuthorized = waterAuthorized
        self.writeWater = writeWater
        self.stepUpdates = stepUpdates
        self.healthLocked = healthLocked
    }

    func requestAuthorization() async throws -> Bool {
        // HealthSync no longer requests HealthKit authorization — onboarding owns
        // the permission request. A call from any HealthSync path is a regression.
        Issue.record("HealthSyncFeature must not call requestAuthorization()")
        return false
    }

    func isWaterWriteAuthorized() async -> Bool { waterAuthorized }

    // `stepsReadAccess()` (the protocol's default) reads this - a positive value
    // means steps are readable, the steps-read signal the feature gates on, and
    // the locked-device error means the store could not be opened at all.
    func cumulativeSteps(since startDate: Date) async throws -> Int {
        if healthLocked.value { throw HKError(.errorDatabaseInaccessible) }
        return cumulativeStepsValue
    }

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

/// The device's unlocks, driven by the case: yield to unlock it, finish to end the process
/// without one.
private struct StubProtectedDataService: ProtectedDataService {

    let unlocks: AsyncStream<Void>

    func becameAvailable() -> AsyncStream<Void> { unlocks }
}
