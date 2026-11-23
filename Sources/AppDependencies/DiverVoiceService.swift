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
/// Speech goes through the app's own `.ambient` + mix-with-others session, like the journey
/// loops and the reaction blips, so the ring/silent switch mutes it and it plays over the
/// reader's own music.
public protocol DiverVoiceService: Sendable {

    /// Says `text` in `locale`'s language, replacing whatever is being said, and returns once
    /// it has been said (or cut off). Cancelling the calling task stops it.
    func speak(_ text: String, locale: Locale) async
}

#if os(iOS)
public struct DiverVoiceServiceImpl: DiverVoiceService {

    public init() {}

    public func speak(_ text: String, locale: Locale) async {
        await DiverVoicePlayer.shared.speak(text, locale: locale)
    }
}

/// Owns the one synthesizer, on the main actor where AVSpeechSynthesizer lives.
@MainActor
final class DiverVoicePlayer {

    static let shared = DiverVoicePlayer()

    private let synthesizer = AVSpeechSynthesizer()
    private let delegate = Delegate()

    /// Counts `speak` calls, so a line whose session setup finishes after a newer line asked to
    /// be said is dropped.
    private var generation = 0
    /// The line being said and the caller waiting for it to end.
    private var current: (utterance: AVSpeechUtterance, done: CheckedContinuation<Void, Never>)?

    private init() {
        synthesizer.usesApplicationAudioSession = true
        synthesizer.delegate = delegate
        delegate.onEnd = { [weak self] utterance in self?.finish(utterance) }
    }

    func speak(_ text: String, locale: Locale) async {
        guard !UIAccessibility.isVoiceOverRunning else { return }
        generation += 1
        let mine = generation
        stop()
        // Off the main thread: setting the category or activating the session can block while
        // the audio server is busy, and the main thread must never wait on it.
        await Task.detached(priority: .userInitiated) {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.ambient, options: .mixWithOthers)
            try? session.setActive(true)
        }.value
        guard mine == generation, !Task.isCancelled else { return }

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.voice(for: locale)
        // A touch brighter than the default, for a small cheerful buddy.
        utterance.pitchMultiplier = 1.2
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        await withTaskCancellationHandler {
            await withCheckedContinuation { done in
                current = (utterance, done)
                synthesizer.speak(utterance)
            }
        } onCancel: {
            Task { @MainActor in
                // Only the line this task started: a newer one has already replaced it.
                guard mine == self.generation else { return }
                self.stop()
            }
        }
    }

    /// Cuts off the line being said, and lets its caller go.
    private func stop() {
        guard let current else { return }
        self.current = nil
        synthesizer.stopSpeaking(at: .immediate)
        current.done.resume()
    }

    private func finish(_ utterance: ObjectIdentifier) {
        guard let current, ObjectIdentifier(current.utterance) == utterance else { return }
        self.current = nil
        current.done.resume()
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
    func speak(_ text: String, locale: Locale) async {}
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
