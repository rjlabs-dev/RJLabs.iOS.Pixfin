import Foundation
import SharedUI
import SwiftUI

// MARK: - The timing

/// The companion page's words typing themselves in, on the app's one typewriter (`Typewriter`, in
/// SharedUI, which the paywall's showcase plays too): once the page has landed the title appears a
/// letter every 60 ms, then after a beat the line under it at 50 ms a letter, each letter with a
/// heavy tap. What is the tour's own is when it types and what it counts.
///
/// **Only on the way forward, and never under Reduce Motion or VoiceOver** (`typesOnArrival`). A
/// reader back from the naming page has read the words already, Reduce Motion asks for things to
/// be there rather than to arrive, and VoiceOver reads the title out as the page lands, which a tap
/// a letter would talk over. In all three the words are simply there. VoiceOver reads them whole in
/// every case, since the text is laid out whole from the start and only its drawing waits.
enum OnboardingTypewriter {

    /// How long after the page arrives its first letter appears: the push onto the page and a
    /// beat, so the words type on a page that has landed rather than on one still sliding in.
    static let leadIn: Duration = .seconds(OnboardingScreenContent.moveDuration) + .milliseconds(100)

    /// How many characters of each line have typed in.
    struct Typed: Equatable, Sendable {
        var title: Int
        var subtitle: Int

        /// Nothing yet: where an arrival that types the words starts.
        static let start = Typed(title: 0, subtitle: 0)
        /// Every character of both lines, however many they hold: the words simply there.
        static let whole = Typed(title: .max, subtitle: .max)
    }

    /// The beats that type `title` in and then `subtitle`, a character each, in order: the title
    /// at the typewriter's title pace from the lead-in, the line under it at its own pace a beat
    /// after.
    static func beats(title: [Character], subtitle: [Character]) -> [Typewriter.Beat] {
        Typewriter.beats(
            [
                Typewriter.Line(title, interval: Typewriter.titleInterval),
                Typewriter.Line(subtitle, interval: Typewriter.subtitleInterval, pause: Typewriter.pause),
            ],
            leadIn: leadIn
        )
    }

    /// How much of a title of `titleCount` characters and the line under it has typed once
    /// `beat` has landed.
    static func typed(after beat: Typewriter.Beat, titleCount: Int) -> Typed {
        Typed(
            title: beat.line == 0 ? beat.typed : titleCount,
            subtitle: beat.count(ofLine: 1)
        )
    }

    /// Whether the words type in on this arrival at the page, or are simply there.
    static func typesOnArrival(
        direction: OnboardingFeature.Direction,
        reduceMotion: Bool,
        voiceOverEnabled: Bool
    ) -> Bool {
        direction == .forward && !reduceMotion && !voiceOverEnabled
    }

    /// `key`'s characters as the page draws them in `locale`: what the beats count. Resolved in the
    /// locale SwiftUI draws the page in rather than the process's, the lookup `Text` makes, so the
    /// count is of the words on screen wherever the two part.
    static func characters(of key: String, locale: Locale) -> [Character] {
        var resource = LocalizedStringResource(
            String.LocalizationValue(key),
            bundle: .atURL(Bundle.module.bundleURL)
        )
        resource.locale = locale
        return Array(String(localized: resource))
    }
}

// MARK: - The header

/// `OnboardingPageHeader` with its title and the line under it typing themselves in as the page
/// arrives (`OnboardingTypewriter`, on the shared `Typewriter`), a letter at a time with a tap
/// for each. Laid out exactly as the plain header from its first frame - the words are there,
/// only not drawn yet - so nothing on the page moves as they fill.
///
/// **Keys rather than texts**, since the beats count the characters the page draws: the header
/// resolves each key in the locale it is drawn in (`OnboardingTypewriter.characters`) as well as
/// drawing it.
///
/// **The typing is this view's**, as the meet page's growth is that page's: its task, which ends
/// with the page whichever way the reader leaves it, and state that starts afresh on every arrival,
/// since the shell builds a page anew each time it shows it.
struct OnboardingTypedPageHeader: View {

    let titleKey: String
    let subtitleKey: String?
    let step: OnboardingFeature.Step
    var focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding
    let hidesSubtitleFromVoiceOver: Bool
    /// The line under the title's text style (`OnboardingPageHeader.subtitleFont`).
    let subtitleFont: Font
    /// Whether the words type in or are simply there (`OnboardingTypewriter.typesOnArrival`). An
    /// arrival without it never types, and a page that loses it on the way, VoiceOver or Reduce
    /// Motion coming on, finishes at once.
    let types: Bool
    /// Told when the words are all there after typing in: as the last letter lands, or at once when
    /// the typing stops partway. Not on an arrival that draws them whole from the start, which the
    /// page knows as well as the header does.
    let onTyped: @MainActor () -> Void

    @Environment(\.locale) private var locale

    /// How far the words have typed in on this visit: nothing on an arrival that types them, all of
    /// them on one that does not.
    @State private var typed: OnboardingTypewriter.Typed

    /// Counts the letters that have tapped: each one plays the next tap.
    @State private var keystrokes = 0

    /// Spelled out because the private state and environment above would otherwise make the
    /// memberwise initializer private, out of reach of the page that builds the header.
    init(
        titleKey: String,
        subtitleKey: String?,
        step: OnboardingFeature.Step,
        focusedStep: AccessibilityFocusState<OnboardingFeature.Step?>.Binding,
        hidesSubtitleFromVoiceOver: Bool = false,
        subtitleFont: Font = .body,
        types: Bool,
        onTyped: @escaping @MainActor () -> Void = {}
    ) {
        self.titleKey = titleKey
        self.subtitleKey = subtitleKey
        self.step = step
        self.focusedStep = focusedStep
        self.hidesSubtitleFromVoiceOver = hidesSubtitleFromVoiceOver
        self.subtitleFont = subtitleFont
        self.types = types
        self.onTyped = onTyped
        self._typed = State(initialValue: types ? .start : .whole)
    }

    var body: some View {
        let title = OnboardingTypewriter.characters(of: titleKey, locale: locale)
        let subtitle = subtitleKey.map { OnboardingTypewriter.characters(of: $0, locale: locale) } ?? []
        OnboardingPageHeader(
            title: Text(LocalizedStringKey(titleKey), bundle: .module),
            subtitle: subtitleKey.map { Text(LocalizedStringKey($0), bundle: .module) },
            step: step,
            focusedStep: focusedStep,
            hidesSubtitleFromVoiceOver: hidesSubtitleFromVoiceOver,
            subtitleFont: subtitleFont,
            typing: types
                ? OnboardingPageHeader.Typing(typed: typed, titleCount: title.count, subtitleCount: subtitle.count)
                : nil
        )
        .sensoryFeedback(Typewriter.keystroke, trigger: keystrokes)
        .task(id: types) {
            // Once per arrival: a page that finished at once when VoiceOver came on does not start
            // over when it goes off again.
            guard types, typed == .start else { return }
            await typeIn(OnboardingTypewriter.beats(title: title, subtitle: subtitle), titleCount: title.count)
        }
        .onChange(of: types) { _, types in
            guard !types else { return }
            typed = .whole
            onTyped()
        }
    }

    /// Plays `beats` on the typewriter (`Typewriter.play`), a tap for each landing that brings a
    /// letter, then tells the page. Leaving the page stops it where it is.
    private func typeIn(_ beats: [Typewriter.Beat], titleCount: Int) async {
        let finished = await Typewriter.play(
            beats,
            land: { typed = OnboardingTypewriter.typed(after: $0, titleCount: titleCount) },
            tap: { keystrokes += 1 }
        )
        if finished { onTyped() }
    }
}
