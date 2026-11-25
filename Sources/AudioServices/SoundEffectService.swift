import AVFoundation
import AudioToolbox
import Dependencies
import Foundation
#if os(iOS)
import UIKit
#endif

/// Plays short, fire-and-forget sound effects — the creature's reaction blips —
/// layered over whatever ambient loop is already playing.
///
/// Deliberately separate from `AmbientAudioService`: that one owns a single
/// seamless *loop*; these are *one-shots* that must be able to overlap both the
/// ambient bed and a still-ringing previous effect. So this service runs its own
/// `AVAudioEngine` with a small pool of player voices (round-robin), rather than
/// the ambient service's single looping node.
///
/// Effects bundle by basename — `<name>.m4a` under this target's
/// `Resources/Audio/` (e.g. `"reaction-leap"`). A name with no bundled file is a
/// graceful no-op. The session is `.ambient` + `.mixWithOthers` (matching the
/// ambient bed), so a ring/silent-switched phone stays silent and the OS mixes
/// these over any ambient loop. Gating (sound on, scene visible, foregrounded)
/// is the caller's job — `Tank` already owns that predicate for the ambient bed.
public protocol SoundEffectService: Sendable {

    /// Play the bundled one-shot named `name` (a file basename, no extension).
    /// Fire-and-forget: returns as soon as the sound is scheduled, never waits
    /// for it to finish. A no-op when the file is absent or playback can't start.
    func play(_ name: String) async
}

/// Bundled effect names that aren't per-reaction. Reaction cues resolve
/// their own file from `Reaction.soundEffectName`; these constants name the rest.
public enum SoundEffectID {
    /// Growth-stage transition flourish (`stage-up.m4a`), played when the
    /// creature advances a growth stage — and on the completion bloom, which
    /// reuses the same transition.
    public static let stageUp = "stage-up"
    public static let bubbleStream = "bubble-stream"
    /// A notification arriving: the system's own alert sound (the standard tri-tone), not a
    /// bundled file, played as an alert so the system adds the vibration a real notification
    /// would - on silent the buzz alone. Played by nothing since the paywall's showcase, whose
    /// walk reminder landed with it, was removed (2026-11-20).
    public static let notificationAlert = "notification-alert"
    /// A rush of bubbles swelling to the middle and clearing: the trail the finished creature
    /// leaves as it swims off above the paywall's prices, and the bubble curtain
    /// that hands the onboarding tour over to the companion's tank. Loudest about 0.3 s in.
    public static let bubbleCurtain = "bubble-curtain"
    /// A camera's shutter, two quick mechanical clicks: the flash as the diving buddy's pretend
    /// memory card takes its picture in the creature-tap demo.
    public static let cameraShutter = "camera-shutter"
}

/// Follows a view interaction while keeping audio setup and playback off the main thread.
@MainActor
public final class SustainedSoundEffectPlayer {
    private let playback: Playback
    private var pendingCommand: Task<Void, Never>?

    public init(_ name: String, loops: Bool = false) {
        playback = Playback(name, loops: loops)
    }

    public func start() {
        setPlaying(true)
    }

    public func stop() {
        setPlaying(false)
    }

    /// Fades the sound out over `seconds`, then stops it, so a `start()` after it plays from
    /// the beginning again. A command sent before the fade ends stops it at once and runs.
    public func fadeOut(over seconds: Double) {
        send { playback in await playback.fadeOut(over: seconds) }
    }

    private func setPlaying(_ isPlaying: Bool) {
        send { playback in
            if isPlaying {
                await playback.start()
            } else {
                await playback.stop()
            }
        }
    }

    private func send(_ command: @escaping @Sendable (Playback) async -> Void) {
        let previous = pendingCommand
        previous?.cancel()
        pendingCommand = Task { [playback] in
            // Keep commands in input order so a release cannot stop the next press.
            await previous?.value
            await command(playback)
        }
    }

    private actor Playback {
        private let name: String
        private let loops: Bool
        private var player: AVAudioPlayer?

        init(_ name: String, loops: Bool) {
            self.name = name
            self.loops = loops
        }

        func start() {
            guard !Task.isCancelled, player == nil,
                  let url = bundledSoundURL(named: name),
                  let player = try? AVAudioPlayer(contentsOf: url),
                  !Task.isCancelled
            else { return }
            configureSoundEffectSession()
            guard !Task.isCancelled else { return }
            player.volume = effectVolume
            player.numberOfLoops = loops ? -1 : 0
            if player.play() { self.player = player }
        }

        func stop() {
            player?.stop()
            player = nil
        }

        /// Fades the playing sound to silence over `seconds` and stops it. Cancelled by the
        /// next command, it stops at once rather than leave a silent player in that command's
        /// way: `start()` only plays when nothing is.
        func fadeOut(over seconds: Double) async {
            guard let fading = player else { return }
            fading.setVolume(0, fadeDuration: seconds)
            try? await Task.sleep(for: .seconds(seconds))
            if player === fading { stop() }
        }
    }
}

/// A sound bundled in this target, `<name>.m4a` under `Resources/Audio/`, or `nil`.
func bundledSoundURL(named name: String) -> URL? {
    Bundle.module.url(forResource: name, withExtension: "m4a")
}

/// Effects sit a little under unity so they read clearly over the ambient bed.
private let effectVolume: Float = 0.6

private func configureSoundEffectSession() {
    #if os(iOS)
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.ambient, options: [.mixWithOthers])
    try? session.setActive(true)
    #endif
}

/// Whether the effect engine may render, from the two things that take its audio away:
/// the app leaving the foreground, and an audio-session interruption (a call, Siri).
///
/// Either one suspends the session's I/O while `AVAudioEngine.isRunning` keeps
/// answering `true`, and `AVAudioPlayerNode.play()` on an engine in that state raises
/// an Objective-C exception ("player did not see an IO cycle") that Swift can't catch,
/// which killed the app a few seconds after it was backgrounded. Each condition is
/// tracked apart, so an interruption ending while the app is still in the background
/// doesn't reopen playback.
struct SoundEffectPlaybackGate: Equatable {
    private(set) var isBackgrounded = false
    private(set) var isInterrupted = false

    var allowsPlayback: Bool { !isBackgrounded && !isInterrupted }

    mutating func backgroundChanged(_ backgrounded: Bool) {
        isBackgrounded = backgrounded
    }

    mutating func interruptionChanged(_ interrupted: Bool) {
        isInterrupted = interrupted
    }
}

public actor SoundEffectServiceImpl: SoundEffectService {

    /// A few voices so a new reaction can start while a previous cue's tail is
    /// still ringing. Reactions are gated one-at-a-time in the reducer, so
    /// overlap is rare — a small round-robin pool is plenty.
    private static let voiceCount = 4

    private let engine = AVAudioEngine()
    private let voices: [AVAudioPlayerNode]
    private var connected = false
    private var sessionConfigured = false
    private var observingLifecycle = false
    private var gate = SoundEffectPlaybackGate()
    private var nextVoice = 0
    private var cache: [String: AVAudioPCMBuffer] = [:]

    public init() {
        voices = (0 ..< Self.voiceCount).map { _ in AVAudioPlayerNode() }
        for voice in voices { engine.attach(voice) }
    }

    public func play(_ name: String) async {
        if name == SoundEffectID.notificationAlert {
            playNotificationAlert()
            return
        }
        await observeLifecycleIfNeeded()
        // The caller's foreground check is taken when the cue is queued; a cue that
        // arrives after the app has left (the thunder schedule, a reaction already in
        // flight) is dropped here, where the engine's real state is known.
        guard gate.allowsPlayback else { return }
        guard let buffer = buffer(for: name) else { return }
        configureSession()
        connect(format: buffer.format)
        guard startIfNeeded() else { return }

        scheduleAndPlay(buffer)
    }

    /// Follows the app's background state and the session's interruptions from the
    /// first cue on, stopping the engine as either begins. A stopped engine reports
    /// `isRunning == false`, so the next cue in the foreground starts it again through
    /// `startIfNeeded()` instead of playing on a suspended one.
    private func observeLifecycleIfNeeded() async {
        guard !observingLifecycle else { return }
        observingLifecycle = true
        #if os(iOS)
        let center = NotificationCenter.default
        center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            Task { await self.backgroundChanged(true) }
        }
        center.addObserver(
            forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            Task { await self.backgroundChanged(false) }
        }
        center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: nil
        ) { [weak self] notification in
            guard
                let self,
                let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                let type = AVAudioSession.InterruptionType(rawValue: raw)
            else { return }
            let interrupted = type == .began
            Task { await self.interruptionChanged(interrupted) }
        }
        // The first cue can come from a process HealthKit launched in the background.
        let backgrounded = await MainActor.run {
            UIApplication.shared.applicationState == .background
        }
        gate.backgroundChanged(backgrounded)
        #endif
    }

    private func backgroundChanged(_ backgrounded: Bool) {
        gate.backgroundChanged(backgrounded)
        suspendIfClosed()
    }

    private func interruptionChanged(_ interrupted: Bool) {
        gate.interruptionChanged(interrupted)
        suspendIfClosed()
    }

    private func suspendIfClosed() {
        guard !gate.allowsPlayback else { return }
        for voice in voices { voice.stop() }
        engine.stop()
    }

    /// Schedules `buffer` on the next round-robin voice and starts it.
    ///
    /// Synchronous on purpose. The completion-handler `scheduleBuffer` is the
    /// fire-and-forget overload we want; calling it from an `async` context makes
    /// the compiler suggest the `await` overload instead — but that one suspends
    /// until the one-shot *finishes playing*, which would stall this voice and
    /// break `play(_:)`'s never-wait contract (and here `play()` runs after
    /// scheduling, so awaiting would mean the cue never sounds). A non-async
    /// method keeps the right overload without the suggestion.
    private func scheduleAndPlay(_ buffer: AVAudioPCMBuffer) {
        let voice = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        voice.stop()                       // reset this voice's queue + render clock
        voice.volume = effectVolume
        voice.scheduleBuffer(buffer, at: nil, completionHandler: nil)
        voice.play()
    }

    /// The system's standard notification tone, as an alert: the system plays the vibration
    /// with it as it would for a real notification, and keeps to the silent switch.
    private func playNotificationAlert() {
        #if os(iOS)
        AudioServicesPlayAlertSound(Self.notificationTone)
        #endif
    }

    /// The system's standard notification tone, the tri-tone. There is no public way to play
    /// the sound a reader has chosen for notifications.
    private static let notificationTone: SystemSoundID = 1007

    /// Wires every voice into the mixer once, using the first effect's format.
    /// All reaction cues share one format (48 kHz stereo), so a single
    /// connection serves every one-shot.
    private func connect(format: AVAudioFormat) {
        guard !connected else { return }
        connected = true
        for voice in voices {
            engine.connect(voice, to: engine.mainMixerNode, format: format)
        }
    }

    private func startIfNeeded() -> Bool {
        guard !engine.isRunning else { return true }
        do {
            try engine.start()
            return true
        } catch {
            // Sound effects are non-essential — fail soft, never surface.
            return false
        }
    }

    /// Decodes (and caches) a bundled one-shot into a PCM buffer. Returns `nil`
    /// (→ silence) when the file is absent or unreadable, so an unshipped cue
    /// degrades to no sound rather than a crash.
    private func buffer(for name: String) -> AVAudioPCMBuffer? {
        if let cached = cache[name] { return cached }
        guard
            let url = Bundle.module.url(forResource: name, withExtension: "m4a"),
            let file = try? AVAudioFile(forReading: url),
            let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat,
                frameCapacity: AVAudioFrameCount(file.length)
            ),
            (try? file.read(into: buffer)) != nil
        else { return nil }
        cache[name] = buffer
        return buffer
    }

    private func configureSession() {
        guard !sessionConfigured else { return }
        sessionConfigured = true
        configureSoundEffectSession()
    }
}

extension DependencyValues {

    public var soundEffectService: any SoundEffectService & Sendable {
        get { self[SoundEffectServiceKey.self] }
        set { self[SoundEffectServiceKey.self] = newValue }
    }

    public enum SoundEffectServiceKey: DependencyKey {
        public static let liveValue: any SoundEffectService & Sendable = SoundEffectServiceImpl()
        /// Silent no-op for tests, so a reducer/snapshot test that incidentally
        /// hits the playback path (e.g. a sound-on celebration beat) gets nothing
        /// rather than a real `AVAudioEngine`. Tests that assert *which* effects
        /// fire override with `RecordingSoundEffectService` (AppTesting).
        public static let testValue: any SoundEffectService & Sendable = NoopSoundEffectService()
    }
}

/// Silent default backing `SoundEffectServiceKey.testValue`. Lives here (not
/// AppTesting) so the dependency ships a safe test default without inverting the
/// AppDependencies → AppTesting layering.
private struct NoopSoundEffectService: SoundEffectService {
    func play(_ name: String) async {}
}
