import Foundation
import Testing

@testable import Onboarding

/// The companion page's words typing in (`OnboardingTypewriter`): the title a letter every 60 ms
/// once the page has landed, a beat, then the line under it at 50 ms a letter, a tap for every
/// letter but a space, and only as many glyphs drawn as characters typed. Only on the way forward,
/// and never under Reduce Motion or VoiceOver.
///
/// The typing itself runs on the page's view against the clock, and what the page looks like
/// whole is the snapshot suite's, which draws it under Reduce Motion. What neither can say is when
/// each letter lands, which letters tap, or that the count is of the words the page draws in each
/// language. Those are the assertions here.
struct OnboardingTypewriterTests {

    /// The nine shipped localizations.
    static let localizations = ["en", "de", "es", "fr", "it", "ja", "pt", "zh-Hans", "zh-Hant"]

    // MARK: The beats

    @Test("the title types a letter every 60 ms from the lead-in, and the line under it a 0.6 s beat after the title's last letter, at 50 ms a letter")
    func beatsKeepTheReferencesPace() {
        let beats = OnboardingTypewriter.beats(title: Array("Hi you"), subtitle: Array("Go"))
        #expect(beats.map(\.typed) == [
            .init(title: 1, subtitle: 0),
            .init(title: 2, subtitle: 0),
            .init(title: 3, subtitle: 0),
            .init(title: 4, subtitle: 0),
            .init(title: 5, subtitle: 0),
            .init(title: 6, subtitle: 0),
            .init(title: 6, subtitle: 1),
            .init(title: 6, subtitle: 2),
        ])

        let leadIn = OnboardingTypewriter.leadIn
        #expect(beats[0].offset == leadIn)
        #expect(beats[1].offset == leadIn + .milliseconds(60))
        #expect(beats[5].offset == leadIn + .milliseconds(300))
        #expect(beats[6].offset == leadIn + .milliseconds(900))
        #expect(beats[7].offset == leadIn + .milliseconds(950))
    }

    @Test("the first letter waits for the push onto the page to land")
    func firstLetterWaitsForThePush() {
        #expect(OnboardingTypewriter.leadIn > .seconds(OnboardingScreenContent.moveDuration))
    }

    @Test("every letter taps as it appears, and a space, a non-breaking one included, types in its beat without one")
    func spacesTapNothing() {
        let beats = OnboardingTypewriter.beats(title: Array("a b"), subtitle: Array("dit\u{A0}?"))
        #expect(beats.map(\.taps) == [true, false, true, true, true, true, false, true])
        // The spaces still take their beat: the title's last letter lands two beats after its first.
        #expect(beats[2].offset == beats[0].offset + .milliseconds(120))
    }

    @Test("a header with no line under its title ends on the title's last letter")
    func titleAloneEndsOnItsLastLetter() {
        let beats = OnboardingTypewriter.beats(title: Array("Hey"), subtitle: [])
        #expect(beats.count == 3)
        #expect(beats.last?.typed == OnboardingTypewriter.Typed(title: 3, subtitle: 0))
        #expect(beats.last?.offset == OnboardingTypewriter.leadIn + .milliseconds(120))
    }

    @Test("the last beat leaves every character of both lines typed")
    func lastBeatTypesEverything() throws {
        let title = Array("Who will you walk with?")
        let subtitle = Array("Tap one to make it yours.")
        let beats = OnboardingTypewriter.beats(title: title, subtitle: subtitle)
        #expect(beats.count == title.count + subtitle.count)
        let last = try #require(beats.last)
        #expect(last.typed == .init(title: title.count, subtitle: subtitle.count))
        // Never a beat that goes back.
        for (earlier, later) in zip(beats, beats.dropFirst()) {
            #expect(later.offset > earlier.offset)
            #expect(later.typed.title >= earlier.typed.title && later.typed.subtitle >= earlier.typed.subtitle)
        }
    }

    @Test("typing that fell behind lands every beat that has come due at once, and never goes back")
    func lateTypingCatchesUpInOneStep() {
        let beats = OnboardingTypewriter.beats(title: Array("Hello"), subtitle: Array("You"))
        let leadIn = OnboardingTypewriter.leadIn
        // On time, each beat lands by itself.
        #expect(OnboardingTypewriter.lastDue(in: beats, from: 0, after: leadIn) == 0)
        #expect(OnboardingTypewriter.lastDue(in: beats, from: 1, after: leadIn + .milliseconds(61)) == 1)
        // Behind, every beat already due lands with the one being played.
        #expect(OnboardingTypewriter.lastDue(in: beats, from: 1, after: leadIn + .milliseconds(185)) == 3)
        // Back from the background, the rest of the words at once.
        #expect(OnboardingTypewriter.lastDue(in: beats, from: 2, after: .seconds(600)) == beats.count - 1)
        // Never a beat before the one being played, however early the clock reads.
        #expect(OnboardingTypewriter.lastDue(in: beats, from: 4, after: .zero) == 4)
    }

    // MARK: When the words type

    @Test("the words type in only on the way forward, with Reduce Motion and VoiceOver off")
    func typesOnlyOnAForwardArrival() {
        #expect(OnboardingTypewriter.typesOnArrival(direction: .forward, reduceMotion: false, voiceOverEnabled: false))
        #expect(!OnboardingTypewriter.typesOnArrival(direction: .back, reduceMotion: false, voiceOverEnabled: false))
        #expect(!OnboardingTypewriter.typesOnArrival(direction: .forward, reduceMotion: true, voiceOverEnabled: false))
        #expect(!OnboardingTypewriter.typesOnArrival(direction: .forward, reduceMotion: false, voiceOverEnabled: true))
    }

    // MARK: The drawing

    @Test("a glyph is drawn for each character typed, none before the first and every one after the last")
    func glyphsFollowTheCharactersTyped() {
        #expect(OnboardingTypedTextRenderer.glyphsDrawn(typed: 0, of: 23, glyphs: 23) == 0)
        #expect(OnboardingTypedTextRenderer.glyphsDrawn(typed: 1, of: 23, glyphs: 23) == 1)
        #expect(OnboardingTypedTextRenderer.glyphsDrawn(typed: 22, of: 23, glyphs: 23) == 22)
        #expect(OnboardingTypedTextRenderer.glyphsDrawn(typed: 23, of: 23, glyphs: 23) == 23)
        // The words simply there.
        #expect(OnboardingTypedTextRenderer.glyphsDrawn(typed: OnboardingTypewriter.Typed.whole.title, of: 23, glyphs: 23) == 23)
    }

    @Test("where glyphs and characters part, the glyphs drawn follow the share typed, and the last character draws them all")
    func glyphsFollowTheShareWhereTheyPart() {
        #expect(OnboardingTypedTextRenderer.glyphsDrawn(typed: 10, of: 20, glyphs: 19) == 10)
        #expect(OnboardingTypedTextRenderer.glyphsDrawn(typed: 19, of: 20, glyphs: 19) == 18)
        #expect(OnboardingTypedTextRenderer.glyphsDrawn(typed: 20, of: 20, glyphs: 19) == 19)
        #expect(OnboardingTypedTextRenderer.glyphsDrawn(typed: 10, of: 20, glyphs: 24) == 12)
        // Nothing to type draws nothing.
        #expect(OnboardingTypedTextRenderer.glyphsDrawn(typed: 3, of: 0, glyphs: 5) == 0)
    }

    // MARK: The words

    /// The beats count the words the page draws, so they have to be resolved in the language the
    /// page is drawn in: counted in another, a Japanese title would tap twice its letters and a
    /// German one would stop short.
    @Test("the companion page counts the words it draws, in every language the tour ships")
    func countsTheWordsThePageDraws() throws {
        for localization in Self.localizations {
            let path = try #require(
                Bundle.module.path(forResource: localization, ofType: "lproj"),
                "\(localization).lproj is not in the Onboarding bundle: the localization did not ship"
            )
            let bundle = try #require(Bundle(path: path))
            for key in ["Onboarding.Companion.Title", "Onboarding.Companion.Subtitle"] {
                let drawn = bundle.localizedString(forKey: key, value: nil, table: nil)
                #expect(drawn != key, "\(key) is missing from \(localization)")
                let counted = OnboardingTypewriter.characters(of: key, locale: Locale(identifier: localization))
                #expect(String(counted) == drawn, "\(key) in \(localization) counts \(String(counted)), not \(drawn)")
            }
        }
    }
}
