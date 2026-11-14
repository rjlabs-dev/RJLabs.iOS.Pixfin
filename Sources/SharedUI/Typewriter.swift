import SwiftUI

// MARK: - The timing

/// Words typing themselves in, a letter at a time, each letter whole the moment it appears and,
/// by default, with a heavy tap: Brainrot's second page, measured off its recording. The one
/// typewriter the app has, which the onboarding tour plays. The paywall's showcase typed its
/// sentences on it too until it moved to words arriving at a speaking pace over its playing
/// picture (2026-11-14).
///
/// **Measured, not guessed.** The reference drew a title letter about every 60 ms and a letter
/// of the line under it every 50, started that line between half and nine tenths of a second
/// after the title's last letter, and began typing a little over a third of a second after the
/// page before had gone. No letter faded in: each was whole in the first frame it was in, and no
/// line moved as it filled, since the words were laid out where they would finish
/// (`TypedTextRenderer`).
///
/// **A space types in its beat and taps nothing**: a tap is a letter arriving, and a space is not
/// one. Nor is the non-breaking space French sets before a question mark.
///
/// **What it does not decide** is when to type at all: a screen that types its words leaves them
/// simply there under Reduce Motion, which asks for things to be there rather than to arrive, and
/// under VoiceOver, which reads them out whole, since the text is laid out whole from the start
/// and only its drawing waits.
public enum Typewriter {

    /// A title's pace: a letter every 60 ms.
    public static let titleInterval: Duration = .milliseconds(60)

    /// The line under a title's pace: a letter every 50 ms, a little quicker than the title's.
    public static let subtitleInterval: Duration = .milliseconds(50)

    /// The beat between a title's last letter and the first of the line under it.
    public static let pause: Duration = .milliseconds(600)

    /// The tap a letter plays as it appears: a heavy impact at full strength, by product call. It
    /// was the lightest at 0.7; up to twenty a second of these is a firm buzz under the words.
    public static let keystroke: SensoryFeedback = .impact(weight: .heavy)

    /// One line of words to type, at its own pace, after its own beat.
    public struct Line: Equatable, Sendable {
        public let characters: [Character]
        /// The time between one of its letters and the next.
        public let interval: Duration
        /// The beat between the line before's last letter and this one's first. Nothing for the
        /// first line typed, which starts on the lead-in.
        public let pause: Duration

        public init(_ characters: [Character], interval: Duration = Typewriter.titleInterval, pause: Duration = Typewriter.pause) {
            self.characters = characters
            self.interval = interval
            self.pause = pause
        }
    }

    /// One character typing in: when, counted from typing's start, which line it is in and how
    /// many of that line's characters have typed once it has (every line before it whole), and
    /// whether it taps.
    public struct Beat: Equatable, Sendable {
        public let offset: Duration
        public let line: Int
        public let typed: Int
        public let taps: Bool

        public init(offset: Duration, line: Int, typed: Int, taps: Bool) {
            self.offset = offset
            self.line = line
            self.typed = typed
            self.taps = taps
        }

        /// How many characters of line `index` have typed once this beat has landed: all of a
        /// line before it, this beat's count of its own, none of one after it. `Int.max` for
        /// "all", since a line before need not say how long it was.
        public func count(ofLine index: Int) -> Int {
            index < line ? .max : index == line ? typed : 0
        }
    }

    /// The beats that type `lines` in, a character each, in order, the first `leadIn` after
    /// typing starts.
    public static func beats(_ lines: [Line], leadIn: Duration = .zero) -> [Beat] {
        var beats: [Beat] = []
        var offset = leadIn
        for (lineIndex, line) in lines.enumerated() {
            for (index, character) in line.characters.enumerated() {
                if !beats.isEmpty {
                    offset += index == 0 ? line.pause : line.interval
                }
                beats.append(Beat(
                    offset: offset,
                    line: lineIndex,
                    typed: index + 1,
                    taps: !character.isWhitespace
                ))
            }
        }
        return beats
    }

    /// The last of `beats` from `next` on that has come due `elapsed` after typing started, and
    /// never one before `next`. Every beat that has come due lands at once, so typing that fell
    /// behind - the app back from the background, or a busy frame - catches up in one step with
    /// one tap rather than in a burst of them.
    public static func lastDue(in beats: [Beat], from next: Int, after elapsed: Duration) -> Int {
        var last = next
        while last + 1 < beats.count, beats[last + 1].offset <= elapsed { last += 1 }
        return last
    }

    /// Plays `beats` against the clock from the moment it is called rather than from each other,
    /// so a late beat does not put every one after it late, and whatever has come due by the time
    /// one lands lands with it (`lastDue`): `land` is told each beat that lands, `tap` once for a
    /// landing that brought a letter. Says whether it typed every beat; cancelling the task stops
    /// it where it is.
    @MainActor
    public static func play(
        _ beats: [Beat],
        land: (Beat) -> Void,
        tap: () -> Void = {}
    ) async -> Bool {
        let clock = ContinuousClock()
        let start = clock.now
        var next = beats.startIndex
        while next < beats.endIndex {
            do {
                try await clock.sleep(until: start.advanced(by: beats[next].offset))
            } catch {
                return false
            }
            let last = lastDue(in: beats, from: next, after: start.duration(to: clock.now))
            land(beats[last])
            if beats[next...last].contains(where: \.taps) { tap() }
            next = last + 1
        }
        return !Task.isCancelled
    }
}

// MARK: - The drawing

/// Draws a text's first `typed` characters and lays the rest out without drawing it, so the words
/// type in where they will finish: nothing re-centres or re-wraps as they appear. A letter drawn is
/// drawn whole, the reference's pop rather than a fade, in its run's own style.
///
/// **A layout hands over glyphs, and they are matched to the characters by share**, which is one
/// for one in a line of letters, since each character is a glyph. A ligature, or a character drawn
/// as two glyphs, would only shift where one lands by a beat, and the last beat still draws the
/// whole text.
public struct TypedTextRenderer: TextRenderer, Equatable {

    /// The characters typed, which may run past `count`: the whole text.
    public let typed: Int
    /// The characters the text has.
    public let count: Int

    public init(typed: Int, count: Int) {
        self.typed = typed
        self.count = count
    }

    public func draw(layout: Text.Layout, in context: inout GraphicsContext) {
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
    public static func glyphsDrawn(typed: Int, of count: Int, glyphs: Int) -> Int {
        guard typed > 0, count > 0 else { return 0 }
        guard typed < count else { return glyphs }
        return min(glyphs, Int((Double(typed) * Double(glyphs) / Double(count)).rounded()))
    }
}

extension View {

    /// The text in this view drawn as far as `renderer` has typed it, or drawn whole with none.
    @ViewBuilder
    public func typed(_ renderer: TypedTextRenderer?) -> some View {
        if let renderer {
            textRenderer(renderer)
        } else {
            self
        }
    }
}
