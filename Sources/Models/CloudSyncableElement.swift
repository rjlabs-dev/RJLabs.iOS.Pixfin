import Foundation

/// An element of a collection that is mirrored to CloudKit **one record per
/// element** (rather than the whole array as a single blob).
///
/// Per-element mirroring is what lets two devices append concurrently without
/// clobbering each other: each add is an independent record insert, so the
/// collections union instead of last-write-wins overwriting a shared blob.
/// (A single-blob mirror loses one device's appends whenever both write
/// between syncs.)
///
/// `cloudRecordID` is the element's stable, unique id used as its CloudKit
/// record-name suffix. Like `Species.id` / `Journey.id` it must never change
/// for a given logical element once shipped, or the element's record can't be
/// found (and a delete can't target it). For UUID-backed models it's just the
/// `id`'s string form.
public protocol CloudSyncableElement: Codable, Sendable, Identifiable, Equatable {
    var cloudRecordID: String { get }
}

extension HydrationEntry: CloudSyncableElement {
    public var cloudRecordID: String { id.uuidString }
}

extension GalleryRecord: CloudSyncableElement {
    public var cloudRecordID: String { id.uuidString }
}
