import Foundation
import SharedUI
import Testing

@testable import Onboarding

/// The companion page's words typing in (`OnboardingTypewriter`, on the shared `Typewriter`): the
/// title a letter every 60 ms once the page has landed, a beat, then the line under it at 50 ms a
/// letter, a tap for every letter but a space. Only on the way forward, and never under Reduce
/// Motion or VoiceOver. The typewriter's own rules - catching up, drawing glyphs by share - are
/// `TypewriterTests`'.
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
        #expect(beats.map { OnboardingTypewriter.typed(after: $0, titleCount: 6) } == [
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
        #expect(beats.last.map { OnboardingTypewriter.typed(after: $0, titleCount: 3) } == OnboardingTypewriter.Typed(title: 3, subtitle: 0))
        #expect(beats.last?.offset == OnboardingTypewriter.leadIn + .milliseconds(120))
    }

    @Test("the last beat leaves every character of both lines typed")
    func lastBeatTypesEverything() throws {
        let title = Array("Who will you walk with?")
        let subtitle = Array("Tap one to make it yours.")
        let beats = OnboardingTypewriter.beats(title: title, subtitle: subtitle)
        #expect(beats.count == title.count + subtitle.count)
        let last = try #require(beats.last)
        #expect(OnboardingTypewriter.typed(after: last, titleCount: title.count) == .init(title: title.count, subtitle: subtitle.count))
        // Never a beat that goes back.
        for (earlier, later) in zip(beats, beats.dropFirst()) {
            let before = OnboardingTypewriter.typed(after: earlier, titleCount: title.count)
            let after = OnboardingTypewriter.typed(after: later, titleCount: title.count)
            #expect(later.offset > earlier.offset)
            #expect(after.title >= before.title && after.subtitle >= before.subtitle)
        }
    }

    // MARK: When the words type

    @Test("the words type in only on the way forward, with Reduce Motion and VoiceOver off")
    func typesOnlyOnAForwardArrival() {
        #expect(OnboardingTypewriter.typesOnArrival(direction: .forward, reduceMotion: false, voiceOverEnabled: false))
        #expect(!OnboardingTypewriter.typesOnArrival(direction: .back, reduceMotion: false, voiceOverEnabled: false))
        #expect(!OnboardingTypewriter.typesOnArrival(direction: .forward, reduceMotion: true, voiceOverEnabled: false))
        #expect(!OnboardingTypewriter.typesOnArrival(direction: .forward, reduceMotion: false, voiceOverEnabled: true))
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
