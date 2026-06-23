import AVFoundation
import Dependencies
import Foundation

/// Plays a journey's ambient soundscape — one seamless, gapless loop that
/// already blends the environmental SFX bed with a quiet musical pad mixed
/// beneath it (the two layers are merged and balanced at authoring time, so the
/// app plays a single track). Kept as a `@Dependency` so the Tank reducer
/// starts/stops it through an effect (never inline) and tests can suppress it
/// (Inert), assert it must not fire (Unimplemented), or record the calls
/// (Recording — both in AppTesting).
///
/// Loops bundle per-journey by id — `<journeyID>.m4a` under this target's
/// `Resources/Audio/`. A journey that ships no file plays nothing (graceful
/// no-op). All eight v1 journeys ship a loop, plus a non-journey
/// `tank-complete` celebration loop played on the finished-tank scene (see
/// `AmbientAudioID`).
///
/// Playback uses `AVAudioPlayerNode` + a pre-decoded PCM buffer scheduled with
/// `.loops`, which is sample-accurate gapless — it preserves the crossfade seam
/// the loop was authored with (an `AVAudioPlayer.numberOfLoops` loop can drop a
/// frame at the wrap and reintroduce the click we engineered out). The session
/// is `.ambient` + `.mixWithOthers`: it layers over other apps' audio and obeys
/// the hardware ring/silent switch, so a muted phone hears nothing even before
/// an in-app mute toggle exists.
public protocol AmbientAudioService: Sendable {

    /// Start (or switch to) the given journey's ambient loop. Stops any
    /// currently-playing journey first; a no-op when that journey is already
    /// playing or ships no bundled audio.
    func play(journeyID: String) async

    /// Stop playback.
    func stop() async
}

/// Bundled ambient-loop ids that are NOT journeys. The service plays any
/// `<id>.m4a` in `Resources/Audio/` by id — journeys pass their `Journey.id`;
/// these constants name the non-journey loops.
public enum AmbientAudioID {
    /// Celebration loop for the finished-tank scene (`tank-complete.m4a`),
    /// played in place of the journey ambience while the completed scene is
    /// shown. Not a journey id.
    public static let tankComplete = "tank-complete"
}

public actor AmbientAudioServiceImpl: AmbientAudioService {

    /// Playback level for the ambient bed. The loops are mastered to −3 dBFS
    /// peak (a full, clean master), but ambient background should sit well
    /// under that — at max device volume −3 dBFS reads as too loud. Play it
    /// ~6 dB down. Tune here, once, so every journey stays consistent instead
    /// of baking a different level into each file.
    private static let ambientVolume: Float = 0.5

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var currentJourneyID: String?
    private var sessionConfigured = false

    public init() {
        engine.attach(node)
    }

    public func play(journeyID: String) async {
        guard journeyID != currentJourneyID else { return }
        teardown()
        guard let buffer = Self.loop(journeyID: journeyID) else {
            // Journey ships no bundled audio → silence. `currentJourneyID`
            // stays nil so a later play of a journey that *does* ship audio
            // still starts.
            return
        }

        configureSession()
        if startLooping(buffer) {
            currentJourneyID = journeyID
        }
    }

    /// Connects the node, schedules the looping buffer, and starts the engine.
    /// Returns whether playback actually started.
    ///
    /// Deliberately **not** `async`: keeping the `scheduleBuffer` call out of an
    /// async context avoids the "use the async alternative" diagnostic — and we
    /// can't use that alternative, because the async `scheduleBuffer` suspends
    /// until the buffer finishes, which for a `.loops` buffer is never.
    /// `completionHandler: nil` also pins it to the synchronous overload.
    private func startLooping(_ buffer: AVAudioPCMBuffer) -> Bool {
        engine.connect(node, to: engine.mainMixerNode, format: buffer.format)
        node.volume = Self.ambientVolume
        node.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        do {
            try engine.start()
            node.play()
            return true
        } catch {
            // Audio is non-essential ambience — fail soft, never surface.
            teardown()
            return false
        }
    }

    public func stop() async {
        teardown()
    }

    /// Stops the player node and the engine and clears the journey marker. The
    /// node stays attached for reuse on the next `play`.
    private func teardown() {
        node.stop()
        engine.stop()
        currentJourneyID = nil
    }

    private func configureSession() {
        guard !sessionConfigured else { return }
        sessionConfigured = true
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, options: [.mixWithOthers])
        try? session.setActive(true)
        #endif
    }

    /// Decodes a bundled loop into a PCM buffer for gapless `.loops` scheduling.
    /// Returns `nil` (→ silence) when the file is absent or unreadable, so an
    /// unshipped journey degrades to no audio rather than a crash.
    private static func loop(journeyID: String) -> AVAudioPCMBuffer? {
        guard
            let url = Bundle.module.url(forResource: journeyID, withExtension: "m4a"),
            let file = try? AVAudioFile(forReading: url),
            let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat,
                frameCapacity: AVAudioFrameCount(file.length)
            ),
            (try? file.read(into: buffer)) != nil
        else { return nil }
        return buffer
    }
}

extension DependencyValues {

    public var ambientAudioService: any AmbientAudioService & Sendable {
        get { self[AmbientAudioServiceKey.self] }
        set { self[AmbientAudioServiceKey.self] = newValue }
    }

    public enum AmbientAudioServiceKey: DependencyKey {
        public static let liveValue: any AmbientAudioService & Sendable = AmbientAudioServiceImpl()
        /// Silent no-op for tests, so a snapshot or reducer test that
        /// incidentally hits the playback path (e.g. a view's `onAppear`) gets
        /// nothing rather than a real `AVAudioEngine`. Tests that assert *which*
        /// commands fire override with `RecordingAmbientAudioService` (AppTesting).
        public static let testValue: any AmbientAudioService & Sendable = NoopAmbientAudioService()
    }
}

/// Silent default backing `AmbientAudioServiceKey.testValue`. Lives here (not
/// AppTesting) so the dependency ships a safe test default without inverting
/// the AppDependencies → AppTesting layering.
private struct NoopAmbientAudioService: AmbientAudioService {
    func play(journeyID: String) async {}
    func stop() async {}
}
