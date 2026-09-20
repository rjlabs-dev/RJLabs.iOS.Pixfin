import Foundation
import Models
import Testing

@testable import AppDependencies

/// Unit tests for `elementDelta` — the pure diff that drives per-element CloudKit
/// mirroring (which records to upsert / delete on each save). Kept separate from
/// the swift-sharing machinery so the merge logic is verified directly.
struct CloudKitElementDeltaTests {

    /// A minimal `CloudSyncableElement` - the diff is generic over the protocol, so the
    /// tests want the smallest thing that conforms rather than a production model whose
    /// construction cost says nothing about the logic under test.
    private struct Element: CloudSyncableElement, Hashable {
        let id: UUID
        let stamp: Date
        var cloudRecordID: String { id.uuidString }
    }

    private let id1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    private let id2 = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    private let t1 = Date(timeIntervalSince1970: 1_000)
    private let t2 = Date(timeIntervalSince1970: 2_000)

    private func index(_ entries: [Element]) -> [String: Element] {
        Dictionary(uniqueKeysWithValues: entries.map { ($0.cloudRecordID, $0) })
    }

    @Test("nil previous (first save / unreadable file) -> upsert everything, delete nothing")
    func nilPreviousUpsertsAll() {
        let e1 = Element(id: id1, stamp: t1)
        let e2 = Element(id: id2, stamp: t2)

        let delta = elementDelta(previous: nil, current: [e1, e2])

        #expect(Set(delta.upserts) == [e1, e2])
        #expect(delta.deletes.isEmpty)
    }

    @Test("a new element -> upsert only the new one")
    func addUpsertsOnlyNew() {
        let e1 = Element(id: id1, stamp: t1)
        let e2 = Element(id: id2, stamp: t2)

        let delta = elementDelta(previous: index([e1]), current: [e1, e2])

        #expect(delta.upserts == [e2])
        #expect(delta.deletes.isEmpty)
    }

    @Test("a removed element -> delete its record, no upserts")
    func removeDeletesRecord() {
        let e1 = Element(id: id1, stamp: t1)
        let e2 = Element(id: id2, stamp: t2)

        let delta = elementDelta(previous: index([e1, e2]), current: [e1])

        #expect(delta.upserts.isEmpty)
        #expect(delta.deletes == [e2.cloudRecordID])
    }

    @Test("unchanged collection -> no upserts, no deletes")
    func unchangedYieldsNothing() {
        let e1 = Element(id: id1, stamp: t1)

        let delta = elementDelta(previous: index([e1]), current: [e1])

        #expect(delta.upserts.isEmpty)
        #expect(delta.deletes.isEmpty)
    }

    @Test("same id, changed content -> upsert the changed element")
    func changedContentReUpserts() {
        let e1 = Element(id: id1, stamp: t1)
        let e1Changed = Element(id: id1, stamp: t2)

        let delta = elementDelta(previous: index([e1]), current: [e1Changed])

        #expect(delta.upserts == [e1Changed])
        #expect(delta.deletes.isEmpty)
    }
}
