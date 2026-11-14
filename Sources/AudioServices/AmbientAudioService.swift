import AVFoundation
import Dependencies
import Foundation

/// Plays a journey's ambient soundscape — one seamless, gapless loop, with any
/// layers it has merged and balanced at authoring time, so the app plays a
/// single track — and, on top of it, the weather layer while the tank's
/// sky shows rain or a thunderstorm. Kept as a `@Dependency` so the Tank reducer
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
///
/// Every command carries a `sequence` - which decision it came from, counted up
/// by the caller in decision order - and an implementation MUST ignore any
/// command older than the newest it has applied.
///
/// That is a real requirement, not defensive tidiness. Each command is carried
/// by its own unstructured task handing work to this service, and Swift
/// guarantees no ordering between two such tasks: the one issued second can
/// arrive first. Without the stamp the loop that wins is whichever happened to
/// land last, and the caller cannot tell - its own bookkeeping already reads the
/// newer loop, so it never re-issues and nothing corrects it. That is precisely
/// what put the journey bed under the celebration screen when a tank completed
/// while its journey loop was still starting: it stayed there until relaunch,
/// where an already-archived tank issues one command and has nothing to race.
public protocol AmbientAudioService: Sendable {

    /// Start (or switch to) the given journey's ambient loop. Stops any
    /// currently-playing journey first; a no-op when that journey is already
    /// playing, ships no bundled audio, or `sequence` is older than the newest
    /// command already applied.
    func play(journeyID: String, sequence: Int) async

    /// Stop playback. A no-op when `sequence` is older than the newest command
    /// already applied.
    func stop(sequence: Int) async

    /// Start, switch or stop (`nil`) the weather layer, a quieter loop played on
    /// top of whatever journey loop is sounding (or on its own): one of the
    /// `AmbientAudioID` weather loops. Independent of `play`/`stop`, so it
    /// carries its own `sequence`, counted by the caller separately from the
    /// journey loop's: a no-op when that is older than the newest weather
    /// command already applied, or when that loop is already sounding.
    func setWeather(_ loop: String?, sequence: Int) async
}

/// Bundled ambient-loop ids that are NOT journeys. The service plays any
/// `<id>.m4a` in `Resources/Audio/` by id — journeys pass their `Journey.id`;
/// these constants name the non-journey loops.
public enum AmbientAudioID {
    /// Celebration loop for the finished-tank scene (`tank-complete.m4a`),
    /// played in place of the journey ambience while the completed scene is
    /// shown. Not a journey id.
    public static let tankComplete = "tank-complete"

    /// The paywall showcase's music bed (`paywall-showcase.m4a`): a 33 s nu-disco instrumental
    /// (bass guitar, Rhodes, funky guitar, strings, four-on-the-floor) in D minor, the
    /// celebration's relative minor, at 120 BPM - a bar to each of the reel's two-second cuts.
    /// Mastered to -24 LUFS, about 7 dB under the stage-up at its loudest, so it has punch and
    /// the effects still read over it. Played once from the video's start by the page's own
    /// player, and faded out under `tankComplete` as the creature lands on the plan. Not a
    /// journey id.
    public static let paywallShowcase = "paywall-showcase"

    /// Rain on water, with no thunder or music (`weather-rain.m4a`): the layer
    /// `setWeather` plays while the tank's sky shows rain. Not a journey id.
    public static let weatherRain = "weather-rain"

    /// A storm's rain bed, with no thunder in it (`thunderstorm.m4a`; the
    /// thunder is the strike-synced one-shots): the layer `setWeather` plays
    /// while the tank's sky shows a thunderstorm. Not a journey id.
    public static let thunderstorm = "thunderstorm"
}

public actor AmbientAudioServiceImpl: AmbientAudioService {

    /// Playback level for the ambient bed. The loops are mastered to −3 dBFS
    /// peak (a full, clean master), but ambient background should sit well
    /// under that — at max device volume −3 dBFS reads as too loud. Play it
    /// ~6 dB down. Tune here, once, so every journey stays consistent instead
    /// of baking a different level into each file.
    private static let ambientVolume: Float = 0.5

    /// The weather layer's level. Its loop is mastered to the same loudness as the
    /// journey loops, so at `ambientVolume` it would sit level with the music
    /// rather than under it; this puts it about 7 dB below.
    private static let rainVolume: Float = 0.22

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let weatherNode = AVAudioPlayerNode()
    private var currentJourneyID: String?
    private var currentWeatherLoop: String?
    private var sessionConfigured = false

    /// The newest command applied, so an older one arriving later can be
    /// dropped. `Int.min` until the first command lands, which is why the
    /// comparison is strictly-greater rather than a count: the caller's
    /// sequence only has to increase, never start anywhere in particular.
    private var lastAppliedSequence = Int.min

    /// The same guard for the weather layer, on its own count.
    private var lastAppliedWeatherSequence = Int.min

    public init() {
        engine.attach(node)
        engine.attach(weatherNode)
    }

    public func play(journeyID: String, sequence: Int) async {
        guard claim(sequence) else { return }
        guard journeyID != currentJourneyID else { return }
        teardown()
        guard let buffer = Self.loop(journeyID: journeyID) else {
            // Journey ships no bundled audio → silence. `currentJourneyID`
            // stays nil so a later play of a journey that *does* ship audio
            // still starts.
            return
        }

        configureSession()
        if startLooping(buffer, on: node, volume: Self.ambientVolume) {
            currentJourneyID = journeyID
        }
    }

    public func setWeather(_ loop: String?, sequence: Int) async {
        guard sequence > lastAppliedWeatherSequence else { return }
        lastAppliedWeatherSequence = sequence
        guard loop != currentWeatherLoop else { return }
        stopWeather()
        guard let loop, let buffer = Self.loop(journeyID: loop) else { return }
        configureSession()
        if startLooping(buffer, on: weatherNode, volume: Self.rainVolume) {
            currentWeatherLoop = loop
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
    private func startLooping(_ buffer: AVAudioPCMBuffer, on player: AVAudioPlayerNode, volume: Float) -> Bool {
        engine.connect(player, to: engine.mainMixerNode, format: buffer.format)
        player.volume = volume
        player.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        do {
            if !engine.isRunning { try engine.start() }
            player.play()
            return true
        } catch {
            // Audio is non-essential ambience — fail soft, never surface.
            player.stop()
            stopEngineIfIdle()
            return false
        }
    }

    public func stop(sequence: Int) async {
        guard claim(sequence) else { return }
        teardown()
    }

    /// Whether `sequence` is the newest command seen, claiming it if so.
    ///
    /// Claimed BEFORE the work rather than after it, and before the
    /// already-playing early return in `play`, so a superseded command is
    /// refused on the strength of its age alone - whether or not the newer one
    /// went on to change anything.
    private func claim(_ sequence: Int) -> Bool {
        guard sequence > lastAppliedSequence else { return false }
        lastAppliedSequence = sequence
        return true
    }

    /// Stops the journey player and clears its marker, and stops the engine
    /// unless the weather layer is still sounding. The node stays attached for
    /// reuse on the next `play`.
    private func teardown() {
        node.stop()
        currentJourneyID = nil
        stopEngineIfIdle()
    }

    private func stopWeather() {
        weatherNode.stop()
        currentWeatherLoop = nil
        stopEngineIfIdle()
    }

    /// The engine runs while either layer is sounding, and only then.
    private func stopEngineIfIdle() {
        guard currentJourneyID == nil, currentWeatherLoop == nil else { return }
        engine.stop()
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
        // The shallows share Flooded Forest's quiet Amazon music bed, and River
        // Storm plays the rain bed a thunderstorm sky uses, the file it shipped with.
        // The two storms never meet: River Storm keeps the weather sky off.
        let resourceID = switch journeyID {
        case "golden-shallows": "flooded-forest"
        case "river-storm": "thunderstorm"
        default: journeyID
        }
        guard
            let url = Bundle.module.url(forResource: resourceID, withExtension: "m4a"),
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
    func play(journeyID: String, sequence: Int) async {}
    func stop(sequence: Int) async {}
    func setWeather(_ loop: String?, sequence: Int) async {}
}
