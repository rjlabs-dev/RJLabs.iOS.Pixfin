import Dependencies
import Foundation
#if os(iOS)
import AVFoundation
import UIKit
#endif

/// Reads the diving buddy's lines aloud with the system's speech voice, for a reader who has
/// switched Pixfin's voice on (`@Shared(.diverVoiceEnabled)`, Settings' Sound section or the
/// buddy's own offer). The caller checks the switch; this only speaks.
///
/// One line at a time: a new line cuts off the one being said, so a line skipped by a tap never
/// talks over the next. `speak` returns once the line has been said, and cancelling the task
/// that awaits it stops the voice there, so a line taken off the screen stops being read.
/// Silent while VoiceOver runs, which already reads the line.
///
/// The same line asked for again while it is being said joins it rather than starting it over:
/// SwiftUI can hold two copies of the line's view for a moment (one on its way out), and the
/// second copy's request used to cut the first copy's voice off and let that copy report the
/// line said, so the line was moved on mid-sentence. The voice stops only once every caller
/// waiting on the line has gone.
///
/// Speech goes through the app's own `.ambient` + mix-with-others session, like the journey
/// loops and the reaction blips, so the ring/silent switch mutes it and it plays over the
/// reader's own music.
public protocol DiverVoiceService: Sendable {

    /// Says `text` in `locale`'s language, replacing whatever else is being said (joining it if
    /// it is the same line), and returns once it has stopped: `true` when it was said to its
    /// end (or there was nothing to say, under VoiceOver), `false` when it was cut off - by
    /// another line, or by every caller waiting on it being cancelled.
    func speak(_ text: String, locale: Locale) async -> Bool
}

#if os(iOS)
public struct DiverVoiceServiceImpl: DiverVoiceService {

    public init() {}

    public func speak(_ text: String, locale: Locale) async -> Bool {
        await DiverVoicePlayer.shared.speak(text, locale: locale)
    }
}

/// Owns the one synthesizer, on the main actor where AVSpeechSynthesizer lives.
@MainActor
final class DiverVoicePlayer {

    static let shared = DiverVoicePlayer()

    private let synthesizer = AVSpeechSynthesizer()
    private let delegate = Delegate()

    /// A line being set up or said, and every caller waiting for it to end.
    @MainActor
    private final class Line {
        let text: String
        let locale: Locale
        /// Set once the session is ready and the synthesizer has been handed the line.
        var utterance: AVSpeechUtterance?
        var waiters: [UUID: CheckedContinuation<Bool, Never>] = [:]

        init(text: String, locale: Locale) {
            self.text = text
            self.locale = locale
        }

        func end(said: Bool) {
            let waiting = waiters.values
            waiters = [:]
            for waiter in waiting { waiter.resume(returning: said) }
        }
    }

    /// The line being set up or said.
    private var current: Line?

    private init() {
        synthesizer.usesApplicationAudioSession = true
        synthesizer.delegate = delegate
        delegate.onEnd = { [weak self] utterance in self?.finish(utterance) }
    }

    func speak(_ text: String, locale: Locale) async -> Bool {
        guard !UIAccessibility.isVoiceOverRunning else { return true }
        let line: Line
        if let current, current.text == text, current.locale == locale {
            line = current
        } else {
            stop()
            line = Line(text: text, locale: locale)
            current = line
            Task { await self.start(line) }
        }
        return await wait(for: line)
    }

    /// Readies the session and hands `line` to the synthesizer, unless it has been replaced or
    /// everyone waiting on it has gone in the meantime.
    private func start(_ line: Line) async {
        // Off the main thread: setting the category or activating the session can block while
        // the audio server is busy, and the main thread must never wait on it.
        await Task.detached(priority: .userInitiated) {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.ambient, options: .mixWithOthers)
            try? session.setActive(true)
        }.value
        guard current === line, !line.waiters.isEmpty else { return }
        let utterance = AVSpeechUtterance(string: line.text)
        utterance.voice = Self.voice(for: line.locale)
        // A touch brighter than the default, for a small cheerful buddy.
        utterance.pitchMultiplier = 1.2
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        line.utterance = utterance
        synthesizer.speak(utterance)
    }

    /// Waits for `line` to end. A cancelled caller stops waiting at once; the line goes on for
    /// anyone else still waiting on it, and stops when the last of them has gone.
    private func wait(for line: Line) async -> Bool {
        let id = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { waiter in
                // Already ended (replaced, or finished) before this caller got here.
                guard current === line else {
                    waiter.resume(returning: false)
                    return
                }
                line.waiters[id] = waiter
            }
        } onCancel: {
            Task { @MainActor in self.leave(line, waiter: id) }
        }
    }

    /// One caller has stopped waiting on `line`: let it go, and stop the voice if nobody else
    /// is waiting.
    private func leave(_ line: Line, waiter id: UUID) {
        guard let waiter = line.waiters.removeValue(forKey: id) else { return }
        waiter.resume(returning: false)
        guard line.waiters.isEmpty, current === line else { return }
        stop()
    }

    /// Cuts off the line being said, and lets everyone waiting on it go.
    private func stop() {
        guard let line = current else { return }
        current = nil
        if line.utterance != nil { synthesizer.stopSpeaking(at: .immediate) }
        line.end(said: false)
    }

    /// The synthesizer is done with `utterance`: said to its end, or stopped by the system
    /// rather than by this player, which goes on as though said, never holding a line up.
    private func finish(_ utterance: ObjectIdentifier) {
        guard let line = current, let spoken = line.utterance, ObjectIdentifier(spoken) == utterance else { return }
        current = nil
        line.end(said: true)
    }

    /// The best installed male voice for `locale`: its exact region first, then any region of
    /// its language, and any voice where the language has no male one. Enhanced and Premium
    /// voices exist only if downloaded in iOS Settings (Accessibility > Spoken Content > Voices);
    /// otherwise this is a compact one.
    static func voice(for locale: Locale) -> AVSpeechSynthesisVoice? {
        let identifier = locale.identifier(.bcp47)
        let language = locale.language.languageCode?.identifier ?? "en"
        let voices = AVSpeechSynthesisVoice.speechVoices()
            .filter { !$0.voiceTraits.contains(.isNoveltyVoice) }
        func best(_ candidates: [AVSpeechSynthesisVoice]) -> AVSpeechSynthesisVoice? {
            candidates.max { $0.quality.rawValue < $1.quality.rawValue }
        }
        // zh-Hant and zh-Hans share the language code; the identifier tells them apart.
        let exact = voices.filter { $0.language.caseInsensitiveCompare(identifier) == .orderedSame }
        let sameLanguage = voices.filter { $0.language.hasPrefix(language) }
        // A male voice from another region of the language beats a female one from this region.
        let male = { (list: [AVSpeechSynthesisVoice]) in list.filter { $0.gender == .male } }
        return best(male(exact)) ?? best(male(sameLanguage))
            ?? best(exact) ?? best(sameLanguage)
            ?? AVSpeechSynthesisVoice(language: identifier)
    }

    /// The synthesizer's delegate. Its callbacks are not main-actor isolated, so they hop there.
    private final class Delegate: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
        /// Called with the utterance's identity, which is Sendable where the utterance is not.
        var onEnd: @MainActor (ObjectIdentifier) -> Void = { _ in }

        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
            let onEnd = onEnd, id = ObjectIdentifier(utterance)
            Task { @MainActor in onEnd(id) }
        }

        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
            let onEnd = onEnd, id = ObjectIdentifier(utterance)
            Task { @MainActor in onEnd(id) }
        }
    }
}
#endif

/// Says nothing: the watch, which has no buddy.
struct SilentDiverVoiceService: DiverVoiceService {
    func speak(_ text: String, locale: Locale) async -> Bool { true }
}

extension DependencyValues {

    public var diverVoiceService: any DiverVoiceService {
        get { self[DiverVoiceServiceKey.self] }
        set { self[DiverVoiceServiceKey.self] = newValue }
    }

    public enum DiverVoiceServiceKey: DependencyKey {
        #if os(iOS)
        public static let liveValue: any DiverVoiceService = DiverVoiceServiceImpl()
        #else
        public static let liveValue: any DiverVoiceService = SilentDiverVoiceService()
        #endif
        /// Previews draw the buddy's lines without saying them.
        public static let previewValue: any DiverVoiceService = SilentDiverVoiceService()
    }
}
