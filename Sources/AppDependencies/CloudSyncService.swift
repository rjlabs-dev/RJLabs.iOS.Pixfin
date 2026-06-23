import CloudKit
import Dependencies
import Foundation

/// iCloud account state for the app's CloudKit container, mapped off
/// `CKAccountStatus` into a small `Sendable` enum so the rest of the app can
/// match on it without importing CloudKit.
public enum CloudAccountStatus: Sendable, Equatable {
    case available
    case noAccount
    case restricted
    case couldNotDetermine
    case temporarilyUnavailable
}

/// Wraps the user's **private** CloudKit database for mirroring `@Shared`
/// slices across devices. RELEASE only — DEBUG persists locally and never
/// touches the network (see `SharedKeys`), so in dev this service is registered
/// but never exercised.
///
/// Each synced slice is one record in a single `MirroredValue` record type,
/// keyed by the slice name (`currentTank`, `hydrationLog`, …) with one `data`
/// field holding the slice's JSON blob. That keeps the schema trivial — no
/// per-model field mapping — and matches the metadata-only storage rule: every
/// record is ~1 KB, far under CloudKit's 1 MB record limit.
///
/// The contract is intentionally tiny: `upsert` mirrors a write (last-write-
/// wins, best-effort — a dropped push is retried on the next write or the next
/// launch restore), `fetch` reads a slice back for first-launch restore, and
/// `accountStatus` lets callers skip sync when iCloud is unavailable. Reducers
/// never call it directly: `CloudKitMirroredFileStorageKey` triggers `upsert`
/// on save, and the launch restore drives `fetch`.
public protocol CloudSyncService: Sendable {
    /// The iCloud account status for the container. Callers gate sync on
    /// `.available`.
    func accountStatus() async -> CloudAccountStatus
    /// Upsert the slice's blob under `recordName` in the private DB
    /// (last-write-wins). Best-effort: errors are swallowed, never surfaced.
    /// Used by the single-value slices (`currentTank`, `daysActive`,
    /// `lifetimeTanksStarted`).
    func upsert(recordName: String, data: Data) async
    /// Fetch the slice's blob, or `nil` when there's no record yet (or iCloud
    /// is unavailable). Used by first-launch restore of the single-value slices.
    func fetch(recordName: String) async -> Data?
    /// Upsert a batch of element records in a `collection` (one CloudKit record
    /// per element, record type `MirroredElement`). Returns `true` on success;
    /// the caller advances its last-known snapshot only on `true`, so a failed
    /// push is retried on the next save. Used by collection slices (`hydrationLog`,
    /// `galleryRecords`) so concurrent appends union instead of clobbering.
    func upsertElements(collection: String, elements: [CloudElement]) async -> Bool
    /// Delete element records by full record name. Returns `true` on success.
    func deleteElements(recordNames: [String]) async -> Bool
    /// Fetch every element record in a `collection` (paginated internally), or
    /// `nil` when the query fails (e.g. iCloud unavailable / index not ready).
    /// Used by the launch union-reconcile.
    func fetchElements(collection: String) async -> [CloudElement]?
}

/// One mirrored element record: its full CloudKit record name and its JSON blob.
public struct CloudElement: Sendable, Equatable {
    public let recordName: String
    public let data: Data
    public init(recordName: String, data: Data) {
        self.recordName = recordName
        self.data = data
    }
}

// MARK: - Live (CloudKit private database)

public final class CloudKitSyncService: CloudSyncService, @unchecked Sendable {

    /// Must match `com.apple.developer.icloud-container-identifiers` in the
    /// app's `.entitlements`.
    public static let containerID = "iCloud.app.rjlabs.pixfin"
    private static let recordType = "MirroredValue"
    /// Per-element record type for collection slices. Needs a Queryable index on
    /// `collectionField` in the CloudKit dashboard so `fetchElements` can query
    /// it (define in Development, deploy to Production before shipping).
    private static let elementRecordType = "MirroredElement"
    private static let collectionField = "collection"
    private static let dataField = "data"

    private let container: CKContainer
    private let database: CKDatabase

    public init() {
        let container = CKContainer(identifier: Self.containerID)
        self.container = container
        self.database = container.privateCloudDatabase
    }

    public func accountStatus() async -> CloudAccountStatus {
        do { return Self.map(try await container.accountStatus()) }
        catch { return .couldNotDetermine }
    }

    public func upsert(recordName: String, data: Data) async {
        let recordID = CKRecord.ID(recordName: recordName)
        do {
            // Fetch the existing record (to carry its change tag so the save
            // isn't rejected); create a fresh one if there isn't one yet.
            let record = (try? await database.record(for: recordID))
                ?? CKRecord(recordType: Self.recordType, recordID: recordID)
            record[Self.dataField] = data as NSData
            _ = try await database.save(record)
        } catch let error as CKError where error.code == .serverRecordChanged {
            // Another device saved between our fetch and save. Last-write-wins:
            // overwrite the server record with our blob and save once more.
            guard let server = error.serverRecord else { return }
            server[Self.dataField] = data as NSData
            _ = try? await database.save(server)
        } catch {
            // Best-effort: a dropped push is retried on the next write or the
            // next launch restore. Never surfaced to the UI.
        }
    }

    public func fetch(recordName: String) async -> Data? {
        let record = try? await database.record(for: CKRecord.ID(recordName: recordName))
        return record?[Self.dataField] as? Data
    }

    public func upsertElements(collection: String, elements: [CloudElement]) async -> Bool {
        guard !elements.isEmpty else { return true }
        let records = elements.map { element -> CKRecord in
            let recordID = CKRecord.ID(recordName: element.recordName)
            let record = CKRecord(recordType: Self.elementRecordType, recordID: recordID)
            record[Self.collectionField] = collection as NSString
            record[Self.dataField] = element.data as NSData
            return record
        }
        do {
            // `.changedKeys` writes our fields without requiring a matching change
            // tag, so a create-or-overwrite of an element record never fails on
            // `serverRecordChanged`. Elements are effectively immutable, so this
            // is conflict-free in practice. Non-atomic: a partial batch still
            // commits what it can.
            _ = try await database.modifyRecords(
                saving: records, deleting: [], savePolicy: .changedKeys, atomically: false
            )
            return true
        } catch {
            return false
        }
    }

    public func deleteElements(recordNames: [String]) async -> Bool {
        guard !recordNames.isEmpty else { return true }
        let ids = recordNames.map { CKRecord.ID(recordName: $0) }
        do {
            _ = try await database.modifyRecords(
                saving: [], deleting: ids, savePolicy: .changedKeys, atomically: false
            )
            return true
        } catch {
            return false
        }
    }

    public func fetchElements(collection: String) async -> [CloudElement]? {
        let query = CKQuery(
            recordType: Self.elementRecordType,
            predicate: NSPredicate(format: "%K == %@", Self.collectionField, collection)
        )
        var collected: [CloudElement] = []
        do {
            var response = try await database.records(matching: query)
            collected.append(contentsOf: Self.elements(from: response.matchResults))
            while let cursor = response.queryCursor {
                response = try await database.records(continuingMatchFrom: cursor)
                collected.append(contentsOf: Self.elements(from: response.matchResults))
            }
            return collected
        } catch {
            // Query failure (iCloud unavailable, index not yet deployed, …) →
            // skip the reconcile this launch rather than surfacing an error.
            return nil
        }
    }

    private static func elements(
        from matchResults: [(CKRecord.ID, Result<CKRecord, any Error>)]
    ) -> [CloudElement] {
        matchResults.compactMap { _, result in
            guard case let .success(record) = result,
                  let data = record[dataField] as? Data
            else { return nil }
            return CloudElement(recordName: record.recordID.recordName, data: data)
        }
    }

    private static func map(_ status: CKAccountStatus) -> CloudAccountStatus {
        switch status {
        case .available: return .available
        case .noAccount: return .noAccount
        case .restricted: return .restricted
        case .couldNotDetermine: return .couldNotDetermine
        case .temporarilyUnavailable: return .temporarilyUnavailable
        @unknown default: return .couldNotDetermine
        }
    }
}

// MARK: - Noop (test default + the not-yet-wired default)

/// The dependency `testValue` and the default whenever sync isn't driven:
/// silent, no network. `accountStatus` reads `.noAccount` so gated callers skip
/// sync. Richer doubles live in `AppTesting`.
struct NoopCloudSyncService: CloudSyncService {
    func accountStatus() async -> CloudAccountStatus { .noAccount }
    func upsert(recordName: String, data: Data) async {}
    func fetch(recordName: String) async -> Data? { nil }
    func upsertElements(collection: String, elements: [CloudElement]) async -> Bool { true }
    func deleteElements(recordNames: [String]) async -> Bool { true }
    func fetchElements(collection: String) async -> [CloudElement]? { nil }
}

extension DependencyValues {

    public var cloudSyncService: any CloudSyncService & Sendable {
        get { self[CloudSyncServiceKey.self] }
        set { self[CloudSyncServiceKey.self] = newValue }
    }

    public enum CloudSyncServiceKey: DependencyKey {
        #if DEBUG
        // DEBUG never touches the network — the gameplay keys persist locally
        // (no `.cloudKitMirroredFileStorage`), so the service is a no-op. That
        // keeps the offline guarantee at the dependency boundary even though
        // `CloudSyncFeature` is mounted in dev: its `.start` short-circuits at
        // the `.noAccount` check below.
        public static let liveValue: any CloudSyncService & Sendable = NoopCloudSyncService()
        #else
        public static let liveValue: any CloudSyncService & Sendable = CloudKitSyncService()
        #endif
        public static let testValue: any CloudSyncService & Sendable = NoopCloudSyncService()
    }
}
