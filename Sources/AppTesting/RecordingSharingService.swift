import Foundation
import SharedUI

// MARK: - Recording sharing service
//
// Captures every `ShareContent` passed to `share(_:)`, in arrival order, so a
// reducer test asserts exactly what a feature requested to share — without
// rendering anything or presenting a share sheet:
//
//     let sharer = RecordingSharingService()
//     let store = TestStore(...) { Feature() } withDependencies: {
//         $0.sharingService = sharer
//     }
//     await store.send(.shareTapped(record))
//     await store.finish()
//     #expect(await sharer.shared == [.creaturePortrait(record, stageIndex: 0, scene: nil)])
//
// `await store.finish()` flushes the fire-and-forget `.run` share effect
// before the assertion reads `shared`.

public actor RecordingSharingService: SharingService {

    public private(set) var shared: [ShareContent] = []

    public init() {}

    public func share(_ content: ShareContent) async {
        shared.append(content)
    }
}
