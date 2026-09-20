import Dependencies
import Foundation
import Models
import Sharing

extension SharedReaderKey {
    /// A `.fileStorage`-backed key for a collection of `CloudSyncableElement`s
    /// that **mirrors each element as its own CloudKit record** (rather than the
    /// whole array as one blob).
    ///
    /// This is the fix for cross-device append loss: with a single-blob mirror,
    /// two devices that each append offline then overwrite the shared record
    /// last-write-wins, silently dropping the loser's entries. Per-element
    /// records make each append an independent insert, so the collections union.
    /// Reads and local persistence stay byte-for-byte identical to `.fileStorage`
    /// (the local file is the source of truth — fast, fully offline). The
    /// element records are pushed fire-and-forget on save (diffed against the
    /// last-known state so only changes go up); the launch coordinator unions the
    /// cloud set back into local via `CloudSyncService.fetchElements`.
    ///
    /// `collection` is the stable namespace for this slice's element records
    /// (e.g. `"galleryRecords"`). Like a `recordName` it must never change once
    /// shipped, or existing devices stop finding their records.
    public static func cloudKitElementMirroredFileStorage<Element: CloudSyncableElement>(
        _ url: URL,
        collection: String
    ) -> Self where Self == CloudKitElementMirroredFileStorageKey<Element> {
        CloudKitElementMirroredFileStorageKey(url: url, collection: collection)
    }
}

/// The strategy behind ``SharedReaderKey/cloudKitElementMirroredFileStorage(_:collection:)``.
///
/// Wraps a `FileStorageKey<[Element]>` for all local behavior and, on each
/// save, diffs the new array against the last-known one to derive per-element
/// upserts + deletes, which it mirrors through `CloudSyncService`. Composing the
/// existing file strategy keeps reads/writes and call sites identical to plain
/// `.fileStorage` — the change is invisible above this key.
public final class CloudKitElementMirroredFileStorageKey<Element: CloudSyncableElement>: SharedKey {

    public typealias Value = [Element]

    private let base: FileStorageKey<[Element]>
    private let url: URL
    private let collection: String
    private let sync: any CloudSyncService

    /// Last-known element set, keyed by `cloudRecordID`. Seeded lazily from the
    /// on-disk file on the first save of a process (so deletes are detected even
    /// before any in-memory load), then advanced after each successful mirror.
    /// `nil` means "not yet seeded" → treat the whole array as upserts.
    /// `LockIsolated` (reference type) so it captures cleanly into the mirror
    /// `Task`.
    private let snapshot = LockIsolated<[String: Element]?>(nil)

    /// Reuse the wrapped file key's identity so `@Shared` dedup/observation is
    /// stable and a per-element key and a plain file key for the same URL are the
    /// same shared reference (they never coexist — the retrofit swaps one for the
    /// other per build config).
    public var id: FileStorageKeyID { base.id }

    init(url: URL, collection: String) {
        @Dependency(\.cloudSyncService) var sync
        self.base = FileStorageKey.fileStorage(url)
        self.url = url
        self.collection = collection
        self.sync = sync
    }

    public func load(context: LoadContext<[Element]>, continuation: LoadContinuation<[Element]>) {
        base.load(context: context, continuation: continuation)
    }

    public func subscribe(
        context: LoadContext<[Element]>, subscriber: SharedSubscriber<[Element]>
    ) -> SharedSubscription {
        base.subscribe(context: context, subscriber: subscriber)
    }

    public func save(_ value: [Element], context: SaveContext, continuation: SaveContinuation) {
        // Read the prior on-disk snapshot BEFORE `base.save` overwrites the file,
        // so the diff sees the previous state. The local write drives the
        // continuation; the cloud mirror is fire-and-forget.
        let prior: [String: Element]? = snapshot.withValue { current in
            if current == nil { current = Self.readSnapshot(url: url) }
            return current
        }
        base.save(value, context: context, continuation: continuation)

        let delta = elementDelta(previous: prior, current: value)
        let newIndex = Self.index(value)
        guard !delta.upserts.isEmpty || !delta.deletes.isEmpty else {
            // No remote change, but adopt the snapshot so future diffs are correct.
            snapshot.withValue { $0 = newIndex }
            return
        }

        let collection = collection
        let sync = sync
        let upserts = delta.upserts
        let deletes = delta.deletes
        Task { [snapshot] in
            let elements: [CloudElement] = upserts.compactMap { element in
                guard let data = try? JSONEncoder().encode(element) else { return nil }
                return CloudElement(
                    recordName: Self.recordName(collection: collection, id: element.cloudRecordID),
                    data: data
                )
            }
            let upsertOK = await sync.upsertElements(collection: collection, elements: elements)
            // Not `deletes.isEmpty || await …` — `||`'s right side is a
            // non-async autoclosure, so the await isn't allowed there.
            var deleteOK = true
            if !deletes.isEmpty {
                deleteOK = await sync.deleteElements(
                    recordNames: deletes.map { Self.recordName(collection: collection, id: $0) }
                )
            }
            // Advance the last-known snapshot only after a fully successful
            // mirror, so a dropped push (e.g. briefly offline) is re-attempted on
            // the next save instead of being silently stranded. Idempotent —
            // re-upserting an unchanged record is a no-op server-side.
            if upsertOK && deleteOK {
                snapshot.withValue { $0 = newIndex }
            }
        }
    }

    private static func recordName(collection: String, id: String) -> String {
        "\(collection)-\(id)"
    }

    private static func index(_ value: [Element]) -> [String: Element] {
        Dictionary(value.map { ($0.cloudRecordID, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Decode the slice's current on-disk array (written by the wrapped
    /// `FileStorageKey` as plain JSON of the value). Returns `nil` if the file is
    /// absent or unreadable — the caller then treats everything as an upsert and
    /// performs no deletes, so a format mismatch never wrongly removes a record.
    private static func readSnapshot(url: URL) -> [String: Element]? {
        guard
            let data = try? Data(contentsOf: url),
            let value = try? JSONDecoder().decode([Element].self, from: data)
        else { return nil }
        return index(value)
    }
}

/// Diff the new collection against the last-known one. `upserts` are elements
/// that are new or whose content changed; `deletes` are `cloudRecordID`s present
/// before but gone now. A `nil` previous (first save / unreadable file) yields
/// "upsert everything, delete nothing".
///
/// Free function (not a method) so it's unit-testable without the swift-sharing
/// machinery.
func elementDelta<Element: CloudSyncableElement>(
    previous: [String: Element]?,
    current: [Element]
) -> (upserts: [Element], deletes: [String]) {
    guard let previous else { return (current, []) }
    let currentByID = Dictionary(
        current.map { ($0.cloudRecordID, $0) }, uniquingKeysWith: { first, _ in first }
    )
    let upserts = current.filter { element in
        guard let existing = previous[element.cloudRecordID] else { return true }
        return existing != element
    }
    let deletes = previous.keys.filter { currentByID[$0] == nil }
    return (upserts, Array(deletes))
}
