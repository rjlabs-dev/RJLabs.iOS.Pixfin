import AudioServices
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
//     await store.send(.sceneVisibilityChanged(true)) {
//         $0.isSceneVisible = true
//         $0.audioJourneyID = "freshwater-drift"
//         $0.ambientAudioSequence = 1
//     }
//     await store.finish()
//     #expect(await audio.calls == [.play(journeyID: "freshwater-drift")])
//
// `await store.finish()` flushes the fire-and-forget `.run` audio effect
// before the assertion reads `calls`.

public actor RecordingAmbientAudioService: AmbientAudioService {

    public enum Call: Equatable, Sendable {
        case play(journeyID: String)
        case stop
        case weather(String?)
    }

    public private(set) var calls: [Call] = []

    public init() {}

    /// The `sequence` stamp is deliberately NOT recorded. It orders commands at
    /// the receiving end (see `AmbientAudioService`), and this double answers a
    /// different question - which loops the reducer asked for, in issue order,
    /// which `calls` already preserves. Recording it would put a bookkeeping
    /// number in every expectation for no gain. A test about the ORDERING
    /// contract wants a double that models the engine and can be handed the
    /// commands out of order; `TankFeatureTests` has one.
    public func play(journeyID: String, sequence: Int) async {
        calls.append(.play(journeyID: journeyID))
    }

    public func stop(sequence: Int) async {
        calls.append(.stop)
    }

    public func setWeather(_ loop: String?, sequence: Int) async {
        calls.append(.weather(loop))
    }
}
