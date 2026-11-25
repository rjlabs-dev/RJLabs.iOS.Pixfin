import CloudKit
import Foundation

/// One of a memory photo's two files, as iCloud keeps them.
public enum MemoryPhotoAsset: String, Sendable, CaseIterable {
    /// The full-size picture, about 1500 px on its long side.
    case photo
    /// The thumbnail, about 600 px.
    case thumbnail
}

/// The copy of the memories' photos in the user's private iCloud database: one record per
/// photo (`MemoryPhoto`, named `memoryPhoto-<photoID>`) holding both files as assets.
///
/// `MemoryPhotoRepositoryImpl` is its only caller. It uploads a photo as soon as it is saved
/// and again at every launch until the upload lands, drops the full-size file from the device
/// once it has (the thumbnail stays), and reads it back when someone opens the photo. Every
/// call is best-effort and never surfaces an error to the UI.
public protocol MemoryPhotoCloud: Sendable {
    /// Whether iCloud can take or give a photo right now (an account is signed in).
    func isAvailable() async -> Bool
    /// Uploads both files under `id`, replacing any copy already there. `true` once iCloud
    /// has them.
    func upload(id: UUID, photo: URL, thumbnail: URL) async -> Bool
    /// Deletes the photo's record, and with it both files. `true` once it is gone, including
    /// when there was nothing to delete.
    func delete(id: UUID) async -> Bool
    /// One of the photo's files, `nil` when iCloud has no such photo (or no account to look
    /// in), and a thrown error when iCloud could not be reached.
    func download(_ asset: MemoryPhotoAsset, id: UUID) async throws -> Data?
}

// MARK: - Live (CloudKit private database)

public final class CloudKitMemoryPhotoCloud: MemoryPhotoCloud, @unchecked Sendable {

    /// Needs to exist in the container's schema before a Production build can save one: the
    /// record type with two Asset fields, `photo` and `thumbnail`. Records are only ever
    /// fetched by name, so it needs no index.
    static let recordType = "MemoryPhoto"

    private let container: CKContainer
    private let database: CKDatabase

    public init() {
        let container = CKContainer(identifier: CloudKitSyncService.containerID)
        self.container = container
        self.database = container.privateCloudDatabase
    }

    static func recordID(_ id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: "memoryPhoto-\(id.uuidString)")
    }

    public func isAvailable() async -> Bool {
        (try? await container.accountStatus()) == .available
    }

    public func upload(id: UUID, photo: URL, thumbnail: URL) async -> Bool {
        let recordID = Self.recordID(id)
        let record = CKRecord(recordType: Self.recordType, recordID: recordID)
        // CloudKit reads the files when the operation runs; they stay where they are.
        record[MemoryPhotoAsset.photo.rawValue] = CKAsset(fileURL: photo)
        record[MemoryPhotoAsset.thumbnail.rawValue] = CKAsset(fileURL: thumbnail)
        do {
            // `.changedKeys` creates the record or overwrites one an earlier, interrupted
            // upload left, without needing its change tag.
            let (saveResults, _) = try await database.modifyRecords(
                saving: [record], deleting: [], savePolicy: .changedKeys, atomically: false
            )
            guard case .success? = saveResults[recordID] else { return false }
            return true
        } catch {
            return false
        }
    }

    public func delete(id: UUID) async -> Bool {
        let recordID = Self.recordID(id)
        do {
            let (_, deleteResults) = try await database.modifyRecords(
                saving: [], deleting: [recordID], savePolicy: .changedKeys, atomically: false
            )
            switch deleteResults[recordID] {
            case .success?:
                return true
            case .failure(let error as CKError)? where error.code == .unknownItem:
                // Never uploaded, or deleted already: nothing left to take back.
                return true
            default:
                return false
            }
        } catch let error as CKError where error.code == .unknownItem {
            return true
        } catch {
            return false
        }
    }

    public func download(_ asset: MemoryPhotoAsset, id: UUID) async throws -> Data? {
        let recordID = Self.recordID(id)
        do {
            // Only the file asked for: the thumbnail of a restored memory never pulls its
            // full-size picture down with it.
            let results = try await database.records(for: [recordID], desiredKeys: [asset.rawValue])
            switch results[recordID] {
            case let .success(record)?:
                guard let file = (record[asset.rawValue] as? CKAsset)?.fileURL else { return nil }
                // The asset's file sits in CloudKit's own cache, which it may empty at any
                // time: read it now, and the repository keeps the bytes where it wants them.
                return try Data(contentsOf: file)
            case let .failure(error)?:
                throw error
            case nil:
                return nil
            }
        } catch let error as CKError
            where [CKError.Code.unknownItem, .notAuthenticated, .permissionFailure].contains(error.code) {
            // No such photo, or no iCloud account to look in: no connection would bring it.
            return nil
        }
    }
}

// MARK: - Noop (DEBUG and tests)

/// No iCloud at all: nothing is uploaded, so every photo stays whole on the device, and
/// nothing is ever found there. DEBUG builds never touch the network, and the repository's
/// tests get the same unless they pass a double.
public struct NoopMemoryPhotoCloud: MemoryPhotoCloud {
    public init() {}
    public func isAvailable() async -> Bool { false }
    public func upload(id: UUID, photo: URL, thumbnail: URL) async -> Bool { false }
    public func delete(id: UUID) async -> Bool { false }
    public func download(_ asset: MemoryPhotoAsset, id: UUID) async throws -> Data? { nil }
}
