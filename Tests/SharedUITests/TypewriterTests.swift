import Foundation
import Testing

@testable import SharedUI

/// The app's one typewriter (`Typewriter`, `TypedTextRenderer`), which the onboarding tour's
/// companion page and the paywall's showcase both play: lines typed a character a beat at their
/// own pace, a beat between them, a tap for every letter but a space, late typing catching up in
/// one step, and only as many glyphs drawn as characters typed. When each screen types, and what
/// it counts, are that screen's own tests.
struct TypewriterTests {

    @Test("each line types at its own pace, the first from the lead-in and the next a beat after the last letter")
    func linesKeepTheirPace() {
        let beats = Typewriter.beats(
            [
                Typewriter.Line(Array("Hi"), interval: .milliseconds(60)),
                Typewriter.Line(Array("Go"), interval: .milliseconds(50), pause: .milliseconds(600)),
            ],
            leadIn: .milliseconds(500)
        )
        #expect(beats.map(\.offset) == [
            .milliseconds(500), .milliseconds(560), .milliseconds(1_160), .milliseconds(1_210),
        ])
        #expect(beats.map(\.line) == [0, 0, 1, 1])
        #expect(beats.map(\.typed) == [1, 2, 1, 2])
    }

    @Test("an empty first line leaves the next to start on the lead-in, with no beat before it")
    func emptyFirstLineStartsTheNextOnTheLeadIn() {
        let beats = Typewriter.beats(
            [Typewriter.Line([]), Typewriter.Line(Array("Go"))],
            leadIn: .milliseconds(300)
        )
        #expect(beats.first?.offset == .milliseconds(300))
        #expect(beats.first?.line == 1)
    }

    @Test("every letter taps, and a space, a non-breaking one included, types in its beat without one")
    func spacesTapNothing() {
        let beats = Typewriter.beats([Typewriter.Line(Array("a b\u{A0}?"))])
        #expect(beats.map(\.taps) == [true, false, true, false, true])
        #expect(beats[2].offset == .milliseconds(120))
    }

    @Test("a beat says each line's count: those before it whole, its own as typed, those after it none")
    func beatCountsEachLine() {
        let beat = Typewriter.Beat(offset: .zero, line: 1, typed: 3, taps: true)
        #expect(beat.count(ofLine: 0) == .max)
        #expect(beat.count(ofLine: 1) == 3)
        #expect(beat.count(ofLine: 2) == 0)
    }

    @Test("typing that fell behind lands every beat that has come due at once, and never goes back")
    func lateTypingCatchesUpInOneStep() {
        let beats = Typewriter.beats([Typewriter.Line(Array("Hello"))], leadIn: .milliseconds(500))
        let leadIn: Duration = .milliseconds(500)
        #expect(Typewriter.lastDue(in: beats, from: 0, after: leadIn) == 0)
        #expect(Typewriter.lastDue(in: beats, from: 1, after: leadIn + .milliseconds(61)) == 1)
        #expect(Typewriter.lastDue(in: beats, from: 1, after: leadIn + .milliseconds(185)) == 3)
        #expect(Typewriter.lastDue(in: beats, from: 2, after: .seconds(600)) == beats.count - 1)
        #expect(Typewriter.lastDue(in: beats, from: 4, after: .zero) == 4)
    }

    @Test("a glyph is drawn for each character typed, none before the first and every one after the last")
    func glyphsFollowTheCharactersTyped() {
        #expect(TypedTextRenderer.glyphsDrawn(typed: 0, of: 23, glyphs: 23) == 0)
        #expect(TypedTextRenderer.glyphsDrawn(typed: 1, of: 23, glyphs: 23) == 1)
        #expect(TypedTextRenderer.glyphsDrawn(typed: 22, of: 23, glyphs: 23) == 22)
        #expect(TypedTextRenderer.glyphsDrawn(typed: 23, of: 23, glyphs: 23) == 23)
        #expect(TypedTextRenderer.glyphsDrawn(typed: .max, of: 23, glyphs: 23) == 23)
    }

    @Test("where glyphs and characters part, the glyphs drawn follow the share typed, and the last character draws them all")
    func glyphsFollowTheShareWhereTheyPart() {
        #expect(TypedTextRenderer.glyphsDrawn(typed: 10, of: 20, glyphs: 19) == 10)
        #expect(TypedTextRenderer.glyphsDrawn(typed: 19, of: 20, glyphs: 19) == 18)
        #expect(TypedTextRenderer.glyphsDrawn(typed: 20, of: 20, glyphs: 19) == 19)
        #expect(TypedTextRenderer.glyphsDrawn(typed: 10, of: 20, glyphs: 24) == 12)
        #expect(TypedTextRenderer.glyphsDrawn(typed: 3, of: 0, glyphs: 5) == 0)
    }
}
