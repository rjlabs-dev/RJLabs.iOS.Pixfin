import AppDependencies
import Foundation

// MARK: - Recording sound-effect service
//
// Captures every `play(_:)` call, in arrival order, so a reducer test asserts
// exactly which one-shot effects a feature issued — without spinning up an
// AVAudioEngine or making a sound:
//
//     let sfx = RecordingSoundEffectService()
//     let store = TestStore(...) { Feature() } withDependencies: {
//         $0.soundEffectService = sfx
//     }
//     await store.send(.simulation(.creatureDoubleTapped))
//     await store.finish()
//     #expect(await sfx.calls == [.play(name: "reaction-fart")])
//
// `await store.finish()` flushes the fire-and-forget `.run` effect before the
// assertion reads `calls`.

public actor RecordingSoundEffectService: SoundEffectService {

    public enum Call: Equatable, Sendable {
        case play(name: String)
    }

    public private(set) var calls: [Call] = []

    public init() {}

    public func play(_ name: String) async {
        calls.append(.play(name: name))
    }
}
