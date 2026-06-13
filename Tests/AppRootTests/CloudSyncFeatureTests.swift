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

    @Test("start: available + a hydration-log cloud record -> restores the hydration log")
    func restoresHydrationLogWhenAvailable() async {
        let entries = [HydrationEntry(id: Self.id1, loggedAt: Self.morning)]
        let store = Self.makeStore(
            records: ["hydrationLog": try! JSONEncoder().encode(entries)]
        )

        await store.send(.start)
        await store.receive(\.restoredHydrationLog) {
            $0.$hydrationLog.withLock { $0 = entries }
        }
        await store.finish()
    }

    @Test("start: available + a lifetimeTanksStarted cloud record -> restores the tank ordinal")
    func restoresLifetimeTanksStartedWhenAvailable() async {
        let store = Self.makeStore(
            records: ["lifetimeTanksStarted": try! JSONEncoder().encode(3)]
        )

        await store.send(.start)
        await store.receive(\.restoredLifetimeTanksStarted) {
            $0.$lifetimeTanksStarted.withLock { $0 = 3 }
        }
        await store.finish()
    }

    @Test("start: no iCloud account -> short-circuits, restores nothing")
    func skipsRestoreWhenNoAccount() async {
        let store = Self.makeStore(
            account: .noAccount,
            records: ["hydrationLog": try! JSONEncoder().encode(
                [HydrationEntry(id: Self.id1, loggedAt: Self.morning)]
            )]
        )

        await store.send(.start)
        // The account gate stops the effect before any fetch -> no `.restored*`.
        await store.finish()
    }

    @Test("start: available but the private DB has no records -> restores nothing")
    func skipsRestoreWhenNoCloudData() async {
        let store = Self.makeStore(records: [:])

        await store.send(.start)
        await store.finish()
    }
}

// MARK: - Helpers

extension CloudSyncFeatureTests {

    fileprivate static let id1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    fileprivate static let morning = Date(timeIntervalSince1970: 1_000)

    /// All slices injected as `Shared(value:)` (value-backed) so `TestStore` can
    /// snapshot them for exhaustive before/after diffing — a keyed `@Shared` is
    /// a reference to its persisted store and can't be diffed that way.
    fileprivate static func makeStore(
        account: CloudAccountStatus = .available,
        records: [String: Data] = [:]
    ) -> TestStoreOf<CloudSyncFeature> {
        TestStore(
            initialState: CloudSyncFeature.State(
                currentTank: Shared(value: nil),
                hydrationLog: Shared(value: []),
                galleryRecords: Shared(value: []),
                daysActive: Shared(value: []),
                lifetimeTanksStarted: Shared(value: 0)
            )
        ) {
            CloudSyncFeature()
        } withDependencies: {
            $0.cloudSyncService = StubCloudSyncService(account: account, records: records)
        }
    }
}

// MARK: - Stub service

private struct StubCloudSyncService: CloudSyncService {
    let account: CloudAccountStatus
    let records: [String: Data]
    func accountStatus() async -> CloudAccountStatus { account }
    func upsert(recordName: String, data: Data) async {}
    func fetch(recordName: String) async -> Data? { records[recordName] }
}
