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

    @Test("start: iCloud available + a locally-empty slice has a cloud record -> restores it")
    func restoresEmptySliceWhenAvailable() async {
        let entries = [HydrationEntry(id: Self.id1, loggedAt: Self.morning)]
        let store = TestStore(initialState: CloudSyncFeature.State()) {
            CloudSyncFeature()
        } withDependencies: {
            $0.cloudSyncService = StubCloudSyncService(
                account: .available,
                records: ["hydrationLog": try! JSONEncoder().encode(entries)]
            )
        }

        await store.send(.start)
        // currentTank / galleryRecords / daysActive have no cloud record -> no
        // restore; only the hydration log is seated.
        await store.receive(\.restoredHydrationLog) {
            $0.$hydrationLog.withLock { $0 = entries }
        }
        await store.finish()
    }

    @Test("start: no iCloud account -> short-circuits, restores nothing")
    func skipsRestoreWhenNoAccount() async {
        let store = TestStore(initialState: CloudSyncFeature.State()) {
            CloudSyncFeature()
        } withDependencies: {
            $0.cloudSyncService = StubCloudSyncService(
                account: .noAccount,
                records: ["hydrationLog": try! JSONEncoder().encode(
                    [HydrationEntry(id: Self.id1, loggedAt: Self.morning)]
                )]
            )
        }

        await store.send(.start)
        // The account gate stops the effect before any fetch -> no `.restored*`.
        await store.finish()
    }

    @Test("start: available but the private DB has no records -> restores nothing")
    func skipsRestoreWhenNoCloudData() async {
        let store = TestStore(initialState: CloudSyncFeature.State()) {
            CloudSyncFeature()
        } withDependencies: {
            $0.cloudSyncService = StubCloudSyncService(account: .available, records: [:])
        }

        await store.send(.start)
        await store.finish()
    }
}

// MARK: - Fixtures

extension CloudSyncFeatureTests {
    fileprivate static let id1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    fileprivate static let morning = Date(timeIntervalSince1970: 1_000)
}

// MARK: - Stub service

private struct StubCloudSyncService: CloudSyncService {
    let account: CloudAccountStatus
    let records: [String: Data]
    func accountStatus() async -> CloudAccountStatus { account }
    func upsert(recordName: String, data: Data) async {}
    func fetch(recordName: String) async -> Data? { records[recordName] }
}
