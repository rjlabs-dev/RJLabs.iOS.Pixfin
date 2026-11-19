import SwiftUI

// MARK: - The words

/// A text cut into the words it is revealed by: which word each of its characters belongs to,
/// how many words there are, and which of them are its hero words - the one thing the line is
/// about, such as the reader's own number, time or companion, picked out in the accent - which
/// land larger and settle into place.
///
/// **Words, not letters**, as a narrated line puts them up at the pace they are spoken. The cut is
/// the system's word boundaries (`enumerateSubstrings(options: .byWords)`), so Japanese and
/// Chinese, which put no spaces between words, are cut by their own dictionaries rather than
/// arriving whole. A character in no word - a space, a full stop, a comma - goes with the word
/// before it, and any before the first word with the first.
public struct RevealedWords: Equatable, Sendable {

    /// The word each character belongs to, in the text's characters' order.
    public let wordOfCharacter: [Int]
    /// How many words the text has; one for a text of characters but no words.
    public let count: Int
    /// The words that hold a highlighted character.
    public let heroes: Set<Int>

    /// The words of `text`, its hero words the ones holding a character in the accent colour
    /// (`Color.accentColor`).
    public init(_ text: AttributedString) {
        var heroCharacters: [Bool] = []
        for (color, range) in text.runs[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] {
            let isHero = color == Color.accentColor
            heroCharacters += Array(repeating: isHero, count: text[range].characters.count)
        }
        self.init(string: String(text.characters), heroCharacters: heroCharacters)
    }

    /// The words of `string`, the characters flagged in `heroCharacters` making their words
    /// heroes.
    public init(string: String, heroCharacters: [Bool] = []) {
        var wordOfCharacter = [Int](repeating: -1, count: string.count)
        var count = 0
        string.enumerateSubstrings(in: string.startIndex..<string.endIndex, options: .byWords) { _, range, _, _ in
            let start = string.distance(from: string.startIndex, to: range.lowerBound)
            let length = string.distance(from: range.lowerBound, to: range.upperBound)
            for index in start..<(start + length) where wordOfCharacter.indices.contains(index) {
                wordOfCharacter[index] = count
            }
            count += 1
        }
        // Spaces and punctuation go with the word before them; any before the first word, with
        // the first.
        var last = 0
        for index in wordOfCharacter.indices {
            if wordOfCharacter[index] < 0 {
                wordOfCharacter[index] = last
            } else {
                last = wordOfCharacter[index]
            }
        }
        self.wordOfCharacter = wordOfCharacter
        self.count = string.isEmpty ? 0 : max(1, count)
        var heroes: Set<Int> = []
        for (index, isHero) in heroCharacters.enumerated() where isHero && wordOfCharacter.indices.contains(index) {
            heroes.insert(wordOfCharacter[index])
        }
        self.heroes = heroes
    }

    /// The word a layout's glyph `index` of `glyphs` belongs to. A layout hands over glyphs, not
    /// characters, and they are matched by share, which is one for one in a line of letters.
    func word(ofGlyph index: Int, glyphs: Int) -> Int {
        guard !wordOfCharacter.isEmpty, glyphs > 0 else { return 0 }
        let share = (Double(index) + 0.5) * Double(wordOfCharacter.count) / Double(glyphs)
        return wordOfCharacter[min(wordOfCharacter.count - 1, max(0, Int(share)))]
    }

    /// The first hero word, which a host can tap on as it lands, or `nil` for a text with none.
    public var firstHero: Int? { heroes.min() }

    /// Where the reveal ends: past the last word by the time a hero word takes to settle, so the
    /// last word, a hero or not, lands whole before the text is drawn whole.
    public var end: Double { Double(count) + WordRevealRenderer.heroSettle }

    /// How long the reveal takes, from the first word starting to arrive to `end`, at a word
    /// every `WordRevealRenderer.wordInterval`.
    public var revealDuration: Double { end * WordRevealRenderer.wordInterval }
}

// MARK: - The drawing

/// Draws a text as far as `revealed` words have come in, each word popping in whole - a fade and
/// a short rise as it lands - and each hero word arriving larger and settling to its size, drawn
/// over the others while it does. The whole text is laid out from the start, so nothing re-wraps
/// or moves as the words arrive.
///
/// `revealed` is animatable: a host animates it linearly from nothing to `words.end` over
/// `words.revealDuration`, a word every `wordInterval`, and the renderer is handed every value
/// between. `whole` draws the text whole, for a host that does not reveal it (snapshots, Reduce
/// Motion, VoiceOver).
public struct WordRevealRenderer: TextRenderer {

    /// How many words have come in, fractionally: word `n` starts arriving at `n` and has landed
    /// at `n + 1` (a hero word at `n + heroSettle`).
    public var revealed: Double
    public let words: RevealedWords

    public init(revealed: Double, words: RevealedWords) {
        self.revealed = revealed
        self.words = words
    }

    // MARK: Timing

    /// The time between one word coming in and the next: a narrator's pace, about four and a
    /// half words a second.
    public static let wordInterval = 0.22
    /// How long a hero word takes to settle, in words.
    public static let heroSettle = 1.6
    /// How long a text stays up past its last word, so it is read before whatever follows it.
    public static let readTail = 1.1
    /// How much longer the read tail holds under Reduce Motion, where nothing moves to watch.
    public static let reduceMotionHold = 1.4

    /// How long a text of `words` words needs from its reveal starting: to come in a word at a
    /// time where it `reveals`, and to be read; longer under Reduce Motion. Nothing for a text
    /// with no words.
    public static func readingTime(words: Int, reveals: Bool, reduceMotion: Bool) -> Double {
        guard words > 0 else { return 0 }
        let slow = reduceMotion ? reduceMotionHold : 1
        let coming = reveals ? (Double(words) + heroSettle) * wordInterval : 0
        return coming + readTail * slow
    }

    // MARK: Drawing

    /// What a hero word arrives at, as a share of its size.
    public static let heroArrivalScale = 1.7
    /// A value past every text's end, for a text drawn whole.
    public static let whole = 10_000.0

    public var animatableData: Double {
        get { revealed }
        set { revealed = newValue }
    }

    // No `displayPadding`: a renderer that asks for room past the text's bounds has its whole
    // drawing moved over by its leading inset, which ran the text off its container's trailing
    // edge (2026-11-14). A hero word drawn larger than its place is not clipped without it.

    public func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        guard revealed < words.end else {
            for line in layout { context.draw(line) }
            return
        }
        let glyphs: [Text.Layout.RunSlice] = layout.flatMap { line in line.flatMap { run in run } }
        let wordOfGlyph = glyphs.indices.map { words.word(ofGlyph: $0, glyphs: glyphs.count) }
        var bounds: [Int: CGRect] = [:]
        for (glyph, word) in zip(glyphs, wordOfGlyph) {
            let rect = glyph.typographicBounds.rect
            bounds[word] = bounds[word].map { $0.union(rect) } ?? rect
        }
        // The plain words first, the hero words over them, so one arriving larger is never
        // under its neighbours.
        for heroPass in [false, true] {
            for (glyph, word) in zip(glyphs, wordOfGlyph) where words.heroes.contains(word) == heroPass {
                let progress = Self.progress(revealed: revealed, word: word, isHero: heroPass)
                guard progress > 0 else { continue }
                var copy = context
                Self.pop(&copy, progress: progress, isHero: heroPass, wordBounds: bounds[word] ?? glyph.typographicBounds.rect)
                copy.draw(glyph)
            }
        }
    }

    /// How far word `word` has come in, from 0 (not yet) to 1 (landed).
    static func progress(revealed: Double, word: Int, isHero: Bool) -> Double {
        let start = Double(word)
        let length = isHero ? heroSettle : 1
        // Check the endpoint directly so floating-point rounding cannot leave the word unfinished.
        if revealed >= start + length { return 1 }
        return min(1, max(0, (revealed - start) / length))
    }

    /// Sets `context` up to draw a word `progress` of the way in: fading in fast, a plain word
    /// rising a little, a hero word shrinking from `heroArrivalScale` about its own
    /// middle.
    static func pop(_ context: inout GraphicsContext, progress: Double, isHero: Bool, wordBounds: CGRect) {
        let eased = 1 - pow(1 - progress, 3)
        context.opacity = min(1, progress * 3)
        if isHero {
            let scale = 1 + (heroArrivalScale - 1) * (1 - eased)
            context.translateBy(x: wordBounds.midX, y: wordBounds.midY)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -wordBounds.midX, y: -wordBounds.midY)
        } else {
            context.translateBy(x: 0, y: (1 - eased) * wordBounds.height * 0.4)
        }
        // No blur: a filter on a glyph's context is an offscreen pass for every glyph drawn, every
        // frame, which a busy screen behind the words could not spare.
    }
}
