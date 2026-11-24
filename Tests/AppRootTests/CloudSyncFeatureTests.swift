import AppDependencies
import ComposableArchitecture
import Foundation
import Models
import Sharing
import Testing

@testable import AppRoot

@MainActor
struct CloudSyncFeatureTests {

    init() { uncheckedUseMainSerialExecutor = true }

    @Test("start: available + a lifetimeTanksStarted cloud record -> restores the tank ordinal")
    func restoresLifetimeTanksStartedWhenAvailable() async {
        let store = Self.makeStore(
            records: ["lifetimeTanksStarted": try! JSONEncoder().encode(3)]
        )

        await store.send(.start)
        await store.receive(\.restoredLifetimeTanksStarted) {
            $0.$lifetimeTanksStarted.withLock { $0 = 3 }
        }
        await store.receive(\.delegate.launchRestoreFinished)
        await store.finish()
    }

    /// A count that comes back says a tank was started on an earlier install, so the Keychain
    /// records it too: the next reinstall then knows without waiting on this restore, or on
    /// iCloud at all.
    @Test("a restored tank count records a started tank in the Keychain")
    func restoredTankCountRecordsTheFirstTank() async {
        @Shared(.firstTankStarted) var firstTankStarted: Bool
        $firstTankStarted.withLock { $0 = false }
        let store = Self.makeStore(
            records: ["lifetimeTanksStarted": try! JSONEncoder().encode(3)]
        )

        await store.send(.start)
        await store.receive(\.restoredLifetimeTanksStarted) {
            $0.$lifetimeTanksStarted.withLock { $0 = 3 }
        }
        await store.receive(\.delegate.launchRestoreFinished)
        await store.finish()

        #expect(firstTankStarted)
    }

    @Test("start: an empty plan start and a cloud record -> restores the day the plan started")
    func restoresPlanStartedOnWhenEmpty() async {
        let started = DayKey(year: 2026, month: 9, day: 12)
        let store = Self.makeStore(
            records: ["planStartedOn": try! JSONEncoder().encode(started)]
        )

        await store.send(.start)
        await store.receive(\.restoredPlanStartedOn) {
            $0.$planStartedOn.withLock { $0 = started }
        }
        await store.receive(\.delegate.launchRestoreFinished)
        await store.finish()
    }

    /// A start already on the device is the one the plan has been measured from, so the cloud's
    /// is never fetched over it - the app seats a start once and nothing moves it after.
    @Test("start: a plan start already on the device is left alone")
    func leavesAPlanStartOnTheDeviceAlone() async {
        let local = DayKey(year: 2026, month: 9, day: 20)
        let store = Self.makeStore(
            records: ["planStartedOn": try! JSONEncoder().encode(DayKey(year: 2026, month: 9, day: 12))],
            local: { $0.planStartedOn = Shared(value: local) }
        )

        await store.send(.start)
        // No restore: the slice was not empty, so the cloud's day was never asked for.
        await store.receive(\.delegate.launchRestoreFinished)
        await store.finish()
        #expect(store.state.planStartedOn == local)
    }

    /// A start seated between the restore's snapshot and its answer - nothing does that today,
    /// but the guard is what keeps a restore from ever landing over a day already in place.
    @Test("restoredPlanStartedOn over a start already seated changes nothing")
    func restoredPlanStartedOnNeverOverwrites() async {
        let local = DayKey(year: 2026, month: 9, day: 20)
        let store = Self.makeStore(local: { $0.planStartedOn = Shared(value: local) })

        await store.send(.restoredPlanStartedOn(DayKey(year: 2026, month: 9, day: 12)))
        await store.finish()
        #expect(store.state.planStartedOn == local)
    }

    @Test("start: no iCloud account -> short-circuits, restores nothing, and says it has answered")
    func skipsRestoreWhenNoAccount() async {
        let store = Self.makeStore(
            account: .noAccount,
            elements: ["galleryRecords": [Self.element(Self.record(id: Self.id1, completedAt: Self.morning))]]
        )

        await store.send(.start)
        // The account gate stops the effect before any fetch -> no restore/reconcile. Nothing
        // is coming back, which is an answer: a tank waiting on the restore need not wait.
        await store.receive(\.delegate.launchRestoreFinished)
        await store.finish()
    }

    @Test("start: available but the private DB has no records -> restores nothing")
    func skipsRestoreWhenNoCloudData() async {
        let store = Self.makeStore(records: [:])

        await store.send(.start)
        await store.receive(\.delegate.launchRestoreFinished)
        await store.finish()
    }

    /// The answer is what a tank waiting to start at launch keys off - the tour's hand-off for
    /// a reader who already pays - so it has to come after every slice a new tank writes has
    /// been seated, or that tank would stop them coming back. And before the gallery, which is
    /// reconciled by union: nothing written first can cost it anything, and its query is the
    /// slowest part of the restore.
    @Test("start: says it has answered after every single-value restore, and before the gallery")
    func reportsTheAnswerAfterTheSingleValueSlicesAndBeforeTheGallery() async {
        let days: Set<DayKey> = [DayKey(Self.morning)]
        let started = DayKey(year: 2026, month: 9, day: 12)
        let cloud = Self.record(id: Self.id2, completedAt: Self.evening)
        let store = Self.makeStore(
            records: [
                "currentTank": try! JSONEncoder().encode(Self.tank()),
                "daysActive": try! JSONEncoder().encode(days),
                "lifetimeTanksStarted": try! JSONEncoder().encode(3),
                "planStartedOn": try! JSONEncoder().encode(started),
            ],
            elements: ["galleryRecords": [Self.element(cloud)]]
        )

        await store.send(.start)
        // The store reads the shared slices by reference, so every write the restore's one
        // effect makes is already visible when its first action is asserted. The writes are
        // asserted there, and the order is the order of the receives below.
        await store.receive(\.restoredCurrentTank) {
            $0.$currentTank.withLock { $0 = Self.tank() }
            $0.$daysActive.withLock { $0 = days }
            $0.$lifetimeTanksStarted.withLock { $0 = 3 }
            $0.$planStartedOn.withLock { $0 = started }
            $0.$galleryRecords.withLock { $0 = [cloud] }
        }
        await store.receive(\.restoredDaysActive)
        await store.receive(\.restoredLifetimeTanksStarted)
        // The plan's start is a slice the app seats on this answer, so it has to be in
        // before it too.
        await store.receive(\.restoredPlanStartedOn)
        await store.receive(\.delegate.launchRestoreFinished)
        await store.receive(\.reconciledGalleryRecords)
        await store.finish()
    }

    // MARK: Per-element union reconcile

    @Test("start: cloud gallery records union into the local roster")
    func reconcilesGalleryRecordsUnion() async {
        let local = Self.record(id: Self.id1, completedAt: Self.morning)
        let cloud = Self.record(id: Self.id2, completedAt: Self.evening)
        let store = Self.makeStore(
            local: { $0.galleryRecords = Shared(value: [local]) },
            elements: ["galleryRecords": [Self.element(cloud)]]
        )

        await store.send(.start)
        // The union is written by `reconciledGalleryRecords`, which the same effect sends after
        // this answer; read by reference, the write is already visible here.
        await store.receive(\.delegate.launchRestoreFinished) {
            $0.$galleryRecords.withLock { $0 = [local, cloud] }
        }
        await store.receive(\.reconciledGalleryRecords)
        await store.finish()
    }

    @Test("start: cloud set already a subset of local -> reconcile is a no-op write")
    func reconcileIsNoopWhenNothingNew() async {
        let local = Self.record(id: Self.id1, completedAt: Self.morning)
        let store = Self.makeStore(
            local: { $0.galleryRecords = Shared(value: [local]) },
            // Cloud carries the same record the device already has.
            elements: ["galleryRecords": [Self.element(local)]]
        )

        await store.send(.start)
        await store.receive(\.delegate.launchRestoreFinished)
        // Action still arrives, but the union adds nothing, so state is unchanged:
        // the reducer guards the write on a count change.
        await store.receive(\.reconciledGalleryRecords)
        await store.finish()
    }

    // MARK: Restore leaves the tank alone

    /// A restored tank is seated exactly as the cloud held it. Nothing derives its creature's
    /// stage at restore time - the stage comes from the step count, which HealthKit re-reads
    /// on its own once the observer re-anchors.
    @Test("start: a restored tank is seated exactly as it came")
    func restoredTankIsSeatedUnchanged() async {
        let store = Self.makeStore(
            records: ["currentTank": try! JSONEncoder().encode(Self.tank())]
        )

        await store.send(.start)
        await store.receive(\.restoredCurrentTank) {
            $0.$currentTank.withLock { $0 = Self.tank() }
        }
        await store.receive(\.delegate.launchRestoreFinished)
        await store.finish()
    }
}

// MARK: - Helpers

extension CloudSyncFeatureTests {

    fileprivate static let id1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    fileprivate static let id2 = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    fileprivate static let morning = Date(timeIntervalSince1970: 1_000)
    fileprivate static let evening = Date(timeIntervalSince1970: 2_000)

    fileprivate static func record(id: UUID, completedAt: Date) -> GalleryRecord {
        let species = BundledSpeciesRepository().species(id: "betta")!
        return GalleryRecord(
            id: id,
            tankID: UUID(),
            tankOrdinal: 1,
            creatureName: "Goldie",
            species: species,
            theme: .freshwater,
            journeyID: "freshwater-drift",
            growthSegmentsPerBar: 4,
            stepsSegmentsPerBar: 5,
            startedAt: Date(timeIntervalSince1970: 0),
            completedAt: completedAt,
            daysToComplete: 5,
            totalSteps: 50_000,
            seed: 1
        )
    }

    fileprivate static let tankStart = Date(timeIntervalSince1970: 10_000)
    fileprivate static let tankID = UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!

    /// A goldfish on its owner's first tank: five stages, so four growth segments.
    fileprivate static func tank() -> Tank {
        Tank(
            id: tankID,
            startedAt: tankStart,
            tankStartStepsSnapshot: 0,
            tankOrdinal: 1,
            companionSpecies: BundledSpeciesRepository().species(id: "goldfish")!,
            journeyID: "freshwater-drift",
            growthSegmentsPerBar: 4,
            stepsSegmentsPerBar: 5,
            companionName: "Goldie"
        )
    }

    fileprivate static func element<E: CloudSyncableElement>(_ value: E) -> CloudElement {
        CloudElement(recordName: value.cloudRecordID, data: try! JSONEncoder().encode(value))
    }

    /// All slices injected as `Shared(value:)` (value-backed) so `TestStore` can
    /// snapshot them for exhaustive before/after diffing — a keyed `@Shared` is
    /// a reference to its persisted store and can't be diffed that way.
    fileprivate static func makeStore(
        account: CloudAccountStatus = .available,
        records: [String: Data] = [:],
        local: (inout SharedSlices) -> Void = { _ in },
        elements: [String: [CloudElement]] = [:]
    ) -> TestStoreOf<CloudSyncFeature> {
        var slices = SharedSlices()
        local(&slices)
        return TestStore(
            initialState: CloudSyncFeature.State(
                currentTank: slices.currentTank,
                galleryRecords: slices.galleryRecords,
                daysActive: slices.daysActive,
                lifetimeTanksStarted: slices.lifetimeTanksStarted,
                planStartedOn: slices.planStartedOn
            )
        ) {
            CloudSyncFeature()
        } withDependencies: {
            $0.cloudSyncService = StubCloudSyncService(
                account: account, records: records, elements: elements
            )
        }
    }

    /// Value-backed shared slices the test can selectively override before
    /// building the store.
    fileprivate struct SharedSlices {
        var currentTank = Shared<Tank?>(value: nil)
        var galleryRecords = Shared<[GalleryRecord]>(value: [])
        var daysActive = Shared<Set<DayKey>>(value: [])
        var lifetimeTanksStarted = Shared<Int>(value: 0)
        var planStartedOn = Shared<DayKey?>(value: nil)
    }
}

// MARK: - Stub service

private struct StubCloudSyncService: CloudSyncService {
    let account: CloudAccountStatus
    let records: [String: Data]
    let elements: [String: [CloudElement]]
    func accountStatus() async -> CloudAccountStatus { account }
    func upsert(recordName: String, data: Data) async {}
    func fetch(recordName: String) async -> Data? { records[recordName] }
    func upsertElements(collection: String, elements: [CloudElement]) async -> Bool { true }
    func deleteElements(recordNames: [String]) async -> Bool { true }
    func fetchElements(collection: String) async -> [CloudElement]? { elements[collection] }
}
