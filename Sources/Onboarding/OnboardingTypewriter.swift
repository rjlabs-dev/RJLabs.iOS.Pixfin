import Foundation
import SwiftUI

// MARK: - The timing

/// The companion page's words typing themselves in, Brainrot's second page measured off its
/// recording: once the page has landed the title appears a letter every 60 ms, then after a beat
/// the line under it at 50 ms a letter, each letter with a heavy tap.
///
/// **Measured, not guessed.** Across its first two pages the reference drew a title letter about
/// every 60 ms and a letter of the line under it every 50, started that line between half and nine
/// tenths of a second after the title's last letter, and began typing a little over a third of a
/// second after the page before had gone. No letter faded in: each was whole in the first frame it
/// was in, and no line moved as it filled, since the words were laid out where they would finish.
///
/// **A space types in its beat and taps nothing**, as it did there: a tap is a letter arriving, and
/// a space is not one. Nor is the non-breaking space French sets before a question mark.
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

    /// The title's pace: a letter every 60 ms.
    static let titleInterval: Duration = .milliseconds(60)

    /// The beat between the title's last letter and the first of the line under it.
    static let pause: Duration = .milliseconds(600)

    /// The line under the title's pace: a letter every 50 ms, a little quicker than the title's.
    static let subtitleInterval: Duration = .milliseconds(50)

    /// The tap a letter plays as it appears: a heavy impact at full strength, by product call. It
    /// was the lightest at 0.7; up to twenty a second of these is a firm buzz under the words.
    static let keystroke: SensoryFeedback = .impact(weight: .heavy)

    /// How many characters of each line have typed in.
    struct Typed: Equatable, Sendable {
        var title: Int
        var subtitle: Int

        /// Nothing yet: where an arrival that types the words starts.
        static let start = Typed(title: 0, subtitle: 0)
        /// Every character of both lines, however many they hold: the words simply there.
        static let whole = Typed(title: .max, subtitle: .max)
    }

    /// One character typing in: when, counted from the page's arrival, how much has typed once it
    /// has, and whether it taps.
    struct Beat: Equatable, Sendable {
        let offset: Duration
        let typed: Typed
        let taps: Bool
    }

    /// The beats that type `title` in and then `subtitle`, a character each, in order.
    static func beats(title: [Character], subtitle: [Character]) -> [Beat] {
        var beats: [Beat] = []
        var offset = leadIn
        for (index, character) in title.enumerated() {
            if index > 0 { offset += titleInterval }
            beats.append(Beat(
                offset: offset,
                typed: Typed(title: index + 1, subtitle: 0),
                taps: !character.isWhitespace
            ))
        }
        if !beats.isEmpty, !subtitle.isEmpty { offset += pause }
        for (index, character) in subtitle.enumerated() {
            if index > 0 { offset += subtitleInterval }
            beats.append(Beat(
                offset: offset,
                typed: Typed(title: title.count, subtitle: index + 1),
                taps: !character.isWhitespace
            ))
        }
        return beats
    }

    /// The last of `beats` from `next` on that has come due `elapsed` after typing started, and
    /// never one before `next`. Every beat that has come due lands at once, so typing that fell
    /// behind - the app back from the background, or a busy frame - catches up in one step with one
    /// tap rather than in a burst of them.
    static func lastDue(in beats: [Beat], from next: Int, after elapsed: Duration) -> Int {
        var last = next
        while last + 1 < beats.count, beats[last + 1].offset <= elapsed { last += 1 }
        return last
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

// MARK: - The drawing

/// Draws a text's first `typed` characters and lays the rest out without drawing it, so the words
/// type in where they will finish: nothing re-centres or re-wraps as they appear. A letter drawn is
/// drawn whole, the reference's pop rather than a fade.
///
/// **A layout hands over glyphs, and they are matched to the characters by share**, which is one
/// for one in every line the tour types, since each of its characters is a glyph. A ligature, or a
/// character drawn as two glyphs, would only shift where one lands by a beat, and the last beat
/// still draws the whole text.
struct OnboardingTypedTextRenderer: TextRenderer, Equatable {

    /// The characters typed, which may run past `count`: the whole text.
    let typed: Int
    /// The characters the text has.
    let count: Int

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        guard typed < count else {
            for line in layout { context.draw(line) }
            return
        }
        let glyphs: [Text.Layout.RunSlice] = layout.flatMap { line in line.flatMap { run in run } }
        for glyph in glyphs.prefix(Self.glyphsDrawn(typed: typed, of: count, glyphs: glyphs.count)) {
            context.draw(glyph)
        }
    }

    /// How many of a text's `glyphs` to draw once `typed` of its `count` characters have typed in.
    static func glyphsDrawn(typed: Int, of count: Int, glyphs: Int) -> Int {
        guard typed > 0, count > 0 else { return 0 }
        guard typed < count else { return glyphs }
        return min(glyphs, Int((Double(typed) * Double(glyphs) / Double(count)).rounded()))
    }
}

extension View {

    /// The text in this view drawn as far as `renderer` has typed it, or drawn whole with none:
    /// every page header but a typing one's.
    @ViewBuilder
    func onboardingTyped(_ renderer: OnboardingTypedTextRenderer?) -> some View {
        if let renderer {
            textRenderer(renderer)
        } else {
            self
        }
    }
}

// MARK: - The header

/// `OnboardingPageHeader` with its title and the line under it typing themselves in as the page
/// arrives (`OnboardingTypewriter`), a letter at a time with a tap for each. Laid out exactly as
/// the plain header from its first frame - the words are there, only not drawn yet - so nothing on
/// the page moves as they fill.
///
/// **Keys rather than texts**, since the beats count the characters the page draws: the header
/// resolves each key in the locale it is drawn in (`OnboardingTypewriter.characters`) as well as
/// drawing it.
///
/// **The typing is this view's**, as the rating page's cheer is that page's: its task, which ends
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
        .sensoryFeedback(OnboardingTypewriter.keystroke, trigger: keystrokes)
        .task(id: types) {
            // Once per arrival: a page that finished at once when VoiceOver came on does not start
            // over when it goes off again.
            guard types, typed == .start else { return }
            await typeIn(OnboardingTypewriter.beats(title: title, subtitle: subtitle))
        }
        .onChange(of: types) { _, types in
            guard !types else { return }
            typed = .whole
            onTyped()
        }
    }

    /// Plays `beats` against the clock from the moment typing starts rather than from each other,
    /// so a late beat does not put every one after it late, and whatever has come due by the time
    /// one lands lands with it (`OnboardingTypewriter.lastDue`), then tells the page. Leaving the
    /// page stops it where it is.
    private func typeIn(_ beats: [OnboardingTypewriter.Beat]) async {
        let clock = ContinuousClock()
        let start = clock.now
        var next = beats.startIndex
        while next < beats.endIndex {
            do {
                try await clock.sleep(until: start.advanced(by: beats[next].offset))
            } catch {
                return
            }
            let last = OnboardingTypewriter.lastDue(in: beats, from: next, after: start.duration(to: clock.now))
            typed = beats[last].typed
            if beats[next...last].contains(where: \.taps) { keystrokes += 1 }
            next = last + 1
        }
        onTyped()
    }
}
