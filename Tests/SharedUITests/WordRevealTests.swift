import SwiftUI
import Testing

@testable import SharedUI

/// The shared word reveal's rules, the ones that are not drawing: how a text is cut into the
/// words it comes in by, which of them are its heroes, when each word has landed, and how long a
/// text needs to come in and be read. The paywall's showcase and farewell and the diver's line
/// all reveal their words through it.
struct WordRevealTests {

    /// A text comes in a word at a time: spaces and punctuation go with the word before them, a
    /// grouped number is one word, and a text with no spaces is still cut by its language's own
    /// words rather than arriving whole.
    @Test("a text is cut into its words, punctuation riding the word before")
    func textsAreCutIntoWords() {
        let goal = RevealedWords(string: "Your daily goal: 3,500 steps")
        #expect(goal.count == 5)
        // "Your " is word 0, "goal: " word 2, "3,500 " word 3.
        #expect(Array(goal.wordOfCharacter.prefix(5)) == [0, 0, 0, 0, 0])
        #expect(goal.wordOfCharacter[15] == 2, "the colon rides 'goal'")
        #expect(goal.wordOfCharacter[17] == 3 && goal.wordOfCharacter[21] == 3, "3,500 is one word")
        #expect(goal.wordOfCharacter.last == 4)

        let japanese = RevealedWords(string: "一歩ごとにPipが育ちます。")
        #expect(japanese.count > 1, "Japanese is cut into words without spaces")

        #expect(RevealedWords(string: "").count == 0)
        #expect(RevealedWords(string: "!").count == 1, "a text of no words still draws as one")
    }

    /// The hero words are the ones holding the accent: the reader's own number, time or name.
    @Test("the hero words are the ones in the accent, the first of them the one a host taps on")
    func heroWordsAreTheAccentedOnes() {
        var number = AttributedString("8,000")
        number.swiftUI.foregroundColor = .accentColor
        var day = AttributedString("21 Nov")
        day.swiftUI.foregroundColor = .accentColor
        let sentence = AttributedString("Then up to ") + number + AttributedString(" steps a day by ") + day
        let words = RevealedWords(sentence)
        // Then up to 8,000 steps a day by 21 Nov
        #expect(words.count == 10)
        #expect(words.heroes == [3, 8, 9])
        #expect(words.firstHero == 3)
        #expect(RevealedWords(AttributedString("Plain words only.")).firstHero == nil)
        #expect(words.end == Double(words.count) + WordRevealRenderer.heroSettle)
        #expect(abs(words.revealDuration - words.end * WordRevealRenderer.wordInterval) < 0.000_001)
    }

    /// Each word lands over one word's time, a hero word over longer, so it can settle from its
    /// larger size; nothing of a word is drawn before its turn, and by the text's end every word,
    /// a last hero word included, has landed.
    @Test("each word comes in over its turn, a hero word over longer, and all have landed by the end")
    func wordsLandInTurn() {
        typealias Renderer = WordRevealRenderer
        let none: Double = 0
        let half: Double = 0.5
        let whole: Double = 1
        #expect(Renderer.progress(revealed: 2, word: 3, isHero: false) == none)
        #expect(Renderer.progress(revealed: 3.5, word: 3, isHero: false) == half)
        #expect(Renderer.progress(revealed: 4, word: 3, isHero: false) == whole)
        #expect(Renderer.progress(revealed: 4, word: 3, isHero: true) < whole)
        #expect(Renderer.progress(revealed: 3 + Renderer.heroSettle, word: 3, isHero: true) == whole)
        let words = RevealedWords(string: "Pip grows")
        #expect(Renderer.progress(revealed: words.end, word: words.count - 1, isHero: true) == whole)
        #expect(Renderer.heroArrivalScale > 1)
        #expect(Renderer.whole > words.end, "drawn whole is past every text's end")
    }

    /// A text needs its words' time to come in and the read tail to be read; the tail is longer
    /// under Reduce Motion, a text drawn whole needs only the tail, and a text of no words needs
    /// nothing.
    @Test("a text's reading time is its words coming in plus the read tail")
    func readingTime() {
        typealias Renderer = WordRevealRenderer
        let words = 7
        let revealed = Renderer.readingTime(words: words, reveals: true, reduceMotion: false)
        let expected = (Double(words) + Renderer.heroSettle) * Renderer.wordInterval + Renderer.readTail
        #expect(abs(revealed - expected) < 0.000_001)
        let still = Renderer.readingTime(words: words, reveals: false, reduceMotion: true)
        #expect(abs(still - Renderer.readTail * Renderer.reduceMotionHold) < 0.000_001)
        let nothing: Double = 0
        #expect(Renderer.readingTime(words: 0, reveals: true, reduceMotion: false) == nothing)
    }
}
