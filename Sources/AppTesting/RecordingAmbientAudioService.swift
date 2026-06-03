import AppDependencies
import Foundation

// MARK: - Recording ambient-audio service
//
// Captures every `play(journeyID:)` / `stop()` call, in arrival order, so a
// reducer test asserts exactly which ambient-audio commands a feature issued —
// without spinning up an AVAudioEngine or making a sound:
//
//     let audio = RecordingAmbientAudioService()
//     let store = TestStore(...) { Feature() } withDependencies: {
//         $0.ambientAudioService = audio
//     }
//     await store.send(.sceneVisibilityChanged(true)) { $0.isSceneVisible = true; $0.audioJourneyID = "freshwater-drift" }
//     await store.finish()
//     #expect(await audio.calls == [.play(journeyID: "freshwater-drift")])
//
// `await store.finish()` flushes the fire-and-forget `.run` audio effect
// before the assertion reads `calls`.

public actor RecordingAmbientAudioService: AmbientAudioService {

    public enum Call: Equatable, Sendable {
        case play(journeyID: String)
        case stop
    }

    public private(set) var calls: [Call] = []

    public init() {}

    public func play(journeyID: String) async {
        calls.append(.play(journeyID: journeyID))
    }

    public func stop() async {
        calls.append(.stop)
    }
}
