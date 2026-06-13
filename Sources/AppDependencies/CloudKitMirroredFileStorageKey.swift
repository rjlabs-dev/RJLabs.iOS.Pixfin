import Dependencies
import Foundation
import Sharing

extension SharedReaderKey {
    /// A `.fileStorage`-backed key that **also mirrors every write to the
    /// user's private CloudKit database** (last-write-wins), so a delete +
    /// reinstall — or a brand-new device — can recover the value.
    ///
    /// Reads and local persistence are byte-for-byte identical to
    /// `.fileStorage` (the local file is the source of truth for reads, which
    /// keeps the app fast and fully offline-capable); the CloudKit mirror is
    /// fire-and-forget on each save. First-launch restore — pulling a slice
    /// down from CloudKit when the local file is empty — is driven separately
    /// by the launch coordinator via `CloudSyncService.fetch`, not here.
    ///
    /// `recordName` is the CloudKit record id for this slice: stable and unique
    /// per key (e.g. `"currentTank"`). Like `Species.id` it must never change
    /// once shipped, or existing devices stop finding their record.
    public static func cloudKitMirroredFileStorage<Value: Codable & Sendable>(
        _ url: URL,
        recordName: String
    ) -> Self where Self == CloudKitMirroredFileStorageKey<Value> {
        CloudKitMirroredFileStorageKey(url: url, recordName: recordName)
    }
}

/// The strategy behind ``SharedReaderKey/cloudKitMirroredFileStorage(_:recordName:)``.
///
/// Wraps a `FileStorageKey` for all local behavior (load / subscribe / write +
/// debounce) and adds a CloudKit mirror on `save`. Composing the existing file
/// strategy — rather than reimplementing file IO — is what makes the RELEASE
/// retrofit a one-line key swap with the same data shapes, so reducers, views,
/// and tests are untouched.
public final class CloudKitMirroredFileStorageKey<Value: Codable & Sendable>: SharedKey {

    private let base: FileStorageKey<Value>
    private let recordName: String
    private let sync: any CloudSyncService

    /// Reuse the wrapped file key's identity: a CloudKit-mirrored key and a
    /// plain file key for the same URL are the same shared reference. They
    /// never coexist (the retrofit swaps one for the other per build config),
    /// so there's no collision — and it keeps `@Shared` dedup behavior stable.
    public var id: FileStorageKeyID { base.id }

    init(url: URL, recordName: String) {
        @Dependency(\.cloudSyncService) var sync
        self.base = FileStorageKey.fileStorage(url)
        self.recordName = recordName
        self.sync = sync
    }

    public func load(context: LoadContext<Value>, continuation: LoadContinuation<Value>) {
        base.load(context: context, continuation: continuation)
    }

    public func subscribe(
        context: LoadContext<Value>, subscriber: SharedSubscriber<Value>
    ) -> SharedSubscription {
        base.subscribe(context: context, subscriber: subscriber)
    }

    public func save(_ value: Value, context: SaveContext, continuation: SaveContinuation) {
        // The local file write drives the continuation, so the UI never blocks
        // on the network. The CloudKit mirror is fire-and-forget (last-write-
        // wins): encode synchronously, then push off the caller's thread.
        base.save(value, context: context, continuation: continuation)
        guard let data = try? JSONEncoder().encode(value) else { return }
        let sync = sync
        let recordName = recordName
        Task { await sync.upsert(recordName: recordName, data: data) }
    }
}
