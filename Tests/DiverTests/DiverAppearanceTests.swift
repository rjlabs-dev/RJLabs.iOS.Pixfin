import Foundation
import Models
import SharedUI
import SwiftUI
import Testing

@testable import Diver

/// What the diver is dressed in and says, the rules that are not drawing: the suit colours'
/// ramps, the persisted appearance's frozen values, and each line's hero.
struct DiverAppearanceTests {

    // MARK: The palettes

    /// The white suit is the sprite's own greys and is never recoloured; every other suit is.
    @Test("every suit but white has a ramp", arguments: DiverAppearance.Suit.allCases)
    func everySuitButWhiteHasARamp(suit: DiverAppearance.Suit) {
        if suit == .white {
            #expect(DiverPalette.ramp(for: suit) == nil)
        } else {
            #expect(DiverPalette.ramp(for: suit) != nil)
        }
    }

    /// The shell's brightness is mapped through the ramp darkest first, so each stop must be
    /// brighter than the one before or the suit's shading would come out inverted.
    @Test("every ramp runs from dark to light", arguments: DiverAppearance.Suit.allCases)
    func rampsRunDarkToLight(suit: DiverAppearance.Suit) throws {
        guard let ramp = DiverPalette.ramp(for: suit) else { return }
        #expect(Self.luminance(ramp.dark) < Self.luminance(ramp.base))
        #expect(Self.luminance(ramp.base) < Self.luminance(ramp.light))
    }

    /// The first brass ramp read as flat khaki. Polished brass is warmer and more saturated at
    /// every stop: each one sits further toward orange and further from grey.
    @Test("brass is warmer and more saturated than its first ramp at every stop")
    func brassIsWarmerThanItsFirstRamp() throws {
        let brass = try #require(DiverPalette.ramp(for: .brass))
        let khaki = DiverSuitRamp(
            dark: DiverPaint(hex: 0x5E4524),
            base: DiverPaint(hex: 0xC8A165),
            light: DiverPaint(hex: 0xF6E6C6)
        )
        for (now, before) in [(brass.dark, khaki.dark), (brass.base, khaki.base), (brass.light, khaki.light)] {
            let new = Self.hueAndSaturation(now)
            let old = Self.hueAndSaturation(before)
            #expect(new.hue < old.hue, "a warmer hue, nearer orange: \(new.hue) against \(old.hue)")
            #expect(new.saturation > old.saturation, "more saturated: \(new.saturation) against \(old.saturation)")
        }
    }

    /// Brass and yellow are two different paints: brass's base sits nearer orange and darker.
    @Test("brass never reads as the yellow suit")
    func brassIsNotYellow() throws {
        let brass = try #require(DiverPalette.ramp(for: .brass))
        let yellow = try #require(DiverPalette.ramp(for: .yellow))
        #expect(Self.hueAndSaturation(brass.base).hue < Self.hueAndSaturation(yellow.base).hue)
        #expect(Self.luminance(brass.base) < Self.luminance(yellow.base))
    }

    // MARK: The appearance

    /// The raw values are what a stored appearance is decoded by: renaming one would lose every
    /// diver dressed in it.
    @Test("the suit and lamp raw values are frozen")
    func rawValuesAreFrozen() {
        #expect(DiverAppearance.Suit.allCases.map(\.rawValue) == ["yellow", "teal", "red", "navy", "white", "brass"])
        #expect(DiverAppearance.Lamp.allCases.map(\.rawValue) == ["warm-white", "ice-blue", "sea-green", "coral-pink"])
    }

    @Test("the diver starts in a yellow suit with warm white lamps")
    func defaultAppearance() {
        #expect(DiverAppearance.default == DiverAppearance(suit: .yellow, lamp: .warmWhite))
        #expect(DiverAppearance() == .default)
    }

    @Test("an appearance round-trips through Codable", arguments: DiverAppearance.Suit.allCases, DiverAppearance.Lamp.allCases)
    func roundTrips(suit: DiverAppearance.Suit, lamp: DiverAppearance.Lamp) throws {
        let appearance = DiverAppearance(suit: suit, lamp: lamp)
        let data = try JSONEncoder().encode(appearance)
        #expect(try JSONDecoder().decode(DiverAppearance.self, from: data) == appearance)
    }

    /// A stored appearance as it is written today decodes to the same diver.
    @Test("a stored appearance decodes by its frozen raw values")
    func decodesStoredValues() throws {
        let stored = Data(#"{"suit":"brass","lamp":"sea-green"}"#.utf8)
        #expect(try JSONDecoder().decode(DiverAppearance.self, from: stored) == DiverAppearance(suit: .brass, lamp: .seaGreen))
    }

    // MARK: The lines

    /// Each line that names the companion makes its name the hero, in the accent, and the reveal
    /// lands that word and no other as a hero.
    @Test("each line picks out the companion's name as its hero", arguments: [
        DiverLine.growTogether(name: "Pip"),
        DiverLine.stepsAccessNeeded(name: "Pip"),
        DiverLine.commitReady(name: "Pip"),
        DiverLine.commitHolding(name: "Pip"),
        DiverLine.commitHalfway(name: "Pip"),
        DiverLine.commitLetGo(name: "Pip"),
        DiverLine.commitDone(name: "Pip"),
        DiverLine.widgetSuggestion(name: "Pip"),
        DiverLine.paywallGrewUp(name: "Pip"),
        DiverLine.paywallNextUp(name: "Pip"),
        DiverLine.paywallComeOn(name: "Pip"),
    ])
    func linesPickOutTheName(line: DiverLine) throws {
        let text = line.text(locale: Locale(identifier: "en"))
        var accented = ""
        for (color, range) in text.runs[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self]
        where color == Color.accentColor {
            accented += String(text[range].characters)
        }
        #expect(accented == "Pip")

        let string = String(text.characters)
        let name = try #require(string.range(of: "Pip"))
        let words = RevealedWords(text)
        let nameWord = words.wordOfCharacter[string.distance(from: string.startIndex, to: name.lowerBound)]
        #expect(words.heroes == [nameWord])
    }

    /// The greeting is to the reader and names no companion; its one key word is Pixfin's own
    /// name, which every line it says picks out.
    @Test("the greeting names no companion, and picks out Pixfin")
    func greetingPicksOutPixfin() {
        let text = DiverLine.greeting.text(locale: Locale(identifier: "en"))
        var accented = ""
        for (color, range) in text.runs[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self]
        where color == Color.accentColor {
            accented += String(text[range].characters)
        }
        #expect(accented == "Pixfin")
        #expect(RevealedWords(text).heroes.count == 1)
    }

    @Test("the lines read as written in English")
    func englishLines() {
        let english = Locale(identifier: "en")
        #expect(String(DiverLine.greeting.text(locale: english).characters)
            == "Hi! I’m Pixfin, your diving buddy.")
        #expect(String(DiverLine.growTogether(name: "Pip").text(locale: english).characters)
            == "Let’s grow Pip together. I’ll be here for every milestone.")
        #expect(String(DiverLine.stepsAccessNeeded(name: "Pip").text(locale: english).characters)
            == "Hi! Your steps aren’t reaching Pip yet. The note below shows how to fix that.")
        #expect(String(DiverLine.commitReady(name: "Pip").text(locale: english).characters)
            == "Ready to walk with Pip? Hold the button and watch!")
        #expect(String(DiverLine.commitHolding(name: "Pip").text(locale: english).characters)
            == "Keep holding! Pip is warming up.")
        #expect(String(DiverLine.commitHalfway(name: "Pip").text(locale: english).characters)
            == "Look at Pip go! Don’t let go.")
        #expect(String(DiverLine.commitAlmost.text(locale: english).characters)
            == "Almost there! Hold on tight!")
        #expect(String(DiverLine.commitLetGo(name: "Pip").text(locale: english).characters)
            == "Hold again! Pip was just getting started.")
        #expect(String(DiverLine.commitDone(name: "Pip").text(locale: english).characters)
            == "Pip loves walking with you! Your first walk starts today.")
        #expect(String(DiverLine.widgetSuggestion(name: "Pip").text(locale: english).characters)
            == "You wanted Pip outside the app too. Want me to show you how?")
        #expect(String(DiverLine.widgetSuggestionDeclined.text(locale: english).characters)
            == "No problem! The how-to is in Settings whenever you want it.")
        #expect(String(DiverLine.tapTip.text(locale: english).characters)
            == "Psst! Tap me any time and I’ll tell you more.")
        #expect(String(DiverLine.voiceOffer.text(locale: english).characters)
            == "Want to hear my voice? I can read my lines aloud.")
        #expect(String(DiverLine.voiceTurnedOn.text(locale: english).characters)
            == "Voice on! You can switch it off any time in Settings.")
        #expect(String(DiverLine.voiceDeclined.text(locale: english).characters)
            == "No problem! You can turn my voice on any time in Settings.")
        #expect(String(DiverLine.soundOffer.text(locale: english).characters)
            == "Want to hear the water? I can turn the sound on.")
        #expect(String(DiverLine.soundTurnedOn.text(locale: english).characters)
            == "Sound on! You can switch it off any time in Settings.")
        #expect(String(DiverLine.soundDeclined.text(locale: english).characters)
            == "No problem! You can turn the sound on any time in Settings.")
        #expect(String(DiverLine.creatureTapDemo(name: "Pip").text(locale: english).characters)
            == "One more trick! Tap Pip once to open the details. Watch!")
        #expect(String(DiverLine.doubleTapDemo(name: "Pip").text(locale: english).characters)
            == "Want to see a trick? Tap Pip twice. Watch!")
        #expect(String(DiverLine.longPressDemo(name: "Pip").text(locale: english).characters)
            == "Psst! Hold your finger on Pip for bubbles. Watch!")
        #expect(String(DiverLine.longPressInkDemo(name: "Pip").text(locale: english).characters)
            == "Psst! Hold your finger on Pip for ink. Watch!")
        #expect(String(DiverLine.memoryDemo.text(locale: english).characters)
            == "One more trick! Tap the camera to keep a memory of today. Watch!")
        #expect(String(DiverLine.memoryGalleryTip.text(locale: english).characters)
            == "You’ll find all your memories in the Gallery.")
        #expect(String(DiverLine.weatherOffer.text(locale: english).characters)
            == "Want the real weather in the sky? I can switch it on.")
        #expect(String(DiverLine.weatherTurnedOn.text(locale: english).characters)
            == "Weather on! You can switch it off any time in Settings.")
        #expect(String(DiverLine.weatherDeclined.text(locale: english).characters)
            == "No problem! You can switch the weather on any time in Settings.")
        #expect(String(DiverLine.weatherNeedsLocation.text(locale: english).characters)
            == "I need your location for that. You can allow it in Settings.")
        #expect(String(DiverLine.remindersTip.text(locale: english).characters)
            == "Want a nudge to go for a walk? You can set walk reminders in Settings.")
        #expect(String(DiverLine.dayAndStage(day: 3, name: "Pip", stage: "Fry").text(locale: english).characters)
            == "Day 3 with Pip! Stage: Fry.")
        #expect(String(DiverLine.paywallGrewUp(name: "Pip").text(locale: english).characters)
            == "Look how far we came! Pip grew all the way up.")
        #expect(String(DiverLine.paywallNextUp(name: "Pip").text(locale: english).characters)
            == "Next up: Pip! Let’s keep walking together.")
        #expect(String(DiverLine.giftOffer.text(locale: english).characters)
            == "Wait! I have a special offer just for you. Open your gift!")
        #expect(String(DiverLine.specialOfferDeal(discount: 0.8, name: "Pip").text(locale: english).characters)
            == "My best deal ever: 80% off! Let’s keep the journey going with Pip.")
        #expect(String(DiverLine.specialOfferDeal(discount: 0.8, name: nil).text(locale: english).characters)
            == "My best deal ever: 80% off! Let’s keep the journey going together.")
    }

    /// The special offer's line: the saving and the name are its heroes, the saving formatted
    /// as the line's language writes a percentage.
    @Test("the special offer's line picks out the saving and the name")
    func specialOfferDealPicksOutTheSavingAndTheName() {
        let text = DiverLine.specialOfferDeal(discount: 0.8, name: "Pip").text(locale: Locale(identifier: "en_US"))
        var accented: [String] = []
        for (color, range) in text.runs[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self]
        where color == Color.accentColor {
            accented.append(String(text[range].characters))
        }
        #expect(accented == ["80%", "Pip"])
        // German writes the percentage with a non-breaking space, which Foundation chooses.
        let german = Locale(identifier: "de_DE")
        let percent = Decimal(0.8).formatted(.percent.precision(.fractionLength(0)).locale(german))
        #expect(percent.hasPrefix("80"))
        #expect(String(DiverLine.specialOfferDeal(discount: 0.8, name: "Pip").text(locale: german).characters)
            == "Mein bestes Angebot aller Zeiten: \(percent) Rabatt! Lass uns die Reise mit Pip fortsetzen.")
    }

    /// The paywall's Gallery line: the Gallery and both counts are its key words, the counts
    /// formatted in the line's language and kept in their places where a language reorders them.
    @Test("the paywall's Gallery line picks out the Gallery and both counts")
    func paywallGalleryPicksOutTheCounts() {
        let line = DiverLine.paywallGallery(found: 3, total: 32)
        let text = line.text(locale: Locale(identifier: "en_US"))
        #expect(String(text.characters) == "Your Gallery keeps growing! Species found: 3 of 32.")
        var accented: [String] = []
        for (color, range) in text.runs[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self]
        where color == Color.accentColor {
            accented.append(String(text[range].characters))
        }
        #expect(accented == ["Gallery", "3", "32"])
        #expect(String(line.text(locale: Locale(identifier: "de_DE")).characters)
            == "Deine Galerie wächst! Entdeckte Arten: 3 von 32.")
    }

    /// The beckon is the one pose that leans: peeking in from the right edge, its top toward the
    /// screen's left. Its left arm scoops, "come over here": stretched out straight, then the
    /// elbow lifting and folding the hand in to the helmet. The other arm rests past the edge.
    @Test("only a beckon leans, in toward an arm that scoops from straight out to folded in")
    func onlyBeckonLeans() {
        for pose in DiverPose.allCases where pose != .beckon {
            #expect(pose.lean == 0, "\(pose) should stand upright")
            #expect(pose.leftBendSwing == 0, "\(pose) should not scoop")
            if pose != .greet {
                #expect(pose.leftSwing == 0, "\(pose) should not swing its left arm")
            }
            #expect(pose.bodySway == 0 && pose.leanSwing == 0, "\(pose) should not sway")
        }
        let beckon = DiverPose.beckon
        #expect(beckon.lean < 0)
        // Out: the arm lowered toward the side and the elbow straight.
        let outAngle = beckon.leftAngle - beckon.leftSwing
        let outBend = beckon.leftBend - beckon.leftBendSwing
        #expect(outAngle < -60 && outAngle > DiverPose.rest.leftAngle)
        #expect(abs(outBend) < 1)
        // In: the upper arm lifted and the forearm folded in past upright, toward the helmet.
        let inAngle = beckon.leftAngle + beckon.leftSwing
        let inBend = beckon.leftBend + beckon.leftBendSwing
        #expect(inAngle > outAngle)
        #expect(inAngle - inBend > 90)
        #expect(beckon.rightAngle == DiverPose.rest.rightAngle)
        #expect(beckon.rightBend == 0 && beckon.rightSwing == 0)
        // The body scoops with the arm: it pulls back right and stands straighter as the hand
        // folds in (the swings' positive side), never leaning out of the page.
        #expect(beckon.bodySway > 0)
        #expect(beckon.leanSwing > 0 && beckon.leanSwing < -beckon.lean)
    }

    /// The launch screen's hello is the wave on the other hand: the diver's own right (the left
    /// arm on screen) up and swinging as a wave's does, the other at rest.
    @Test("a greet is a wave mirrored onto the left arm")
    func greetMirrorsTheWave() {
        let greet = DiverPose.greet
        let wave = DiverPose.wave
        #expect(greet.leftAngle == -wave.rightAngle)
        #expect(greet.leftSwing == wave.rightSwing)
        #expect(greet.rightAngle == DiverPose.rest.rightAngle)
        #expect(greet.rightSwing == 0.0)
        #expect(greet.leftBend == 0.0 && greet.rightBend == 0.0)
    }

    /// The paywall's memories line: the count and the Gallery are its key words, the count
    /// formatted in the line's language.
    @Test("the paywall's memories line picks out the count and the Gallery")
    func paywallMemoriesPicksOutTheCount() {
        let line = DiverLine.paywallMemories(count: 1_204)
        let text = line.text(locale: Locale(identifier: "en_US"))
        #expect(String(text.characters) == "Memories we kept: 1,204, safe in your Gallery.")
        var accented: [String] = []
        for (color, range) in text.runs[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self]
        where color == Color.accentColor {
            accented.append(String(text[range].characters))
        }
        #expect(accented == ["1,204", "Gallery"])
        #expect(String(DiverLine.paywallMemories(count: 3).text(locale: Locale(identifier: "de_DE")).characters)
            == "Gesammelte Erinnerungen: 3, sicher in deiner Galerie.")
    }

    /// The paywall's walking line: both averages, the creature's name and the gain are its key
    /// words, each formatted in the line's language and kept in its place.
    @Test("the paywall's walking line picks out before, the name, during and the gain")
    func paywallWalkingChangePicksOutTheNumbers() {
        let line = DiverLine.paywallWalkingChange(before: 3_200, during: 5_400, name: "Bubbles", gain: Decimal(string: "0.68")!)
        let text = line.text(locale: Locale(identifier: "en_US"))
        #expect(String(text.characters) == "Before we met: 3,200 steps a day. With Bubbles: 5,400. That’s 68% more walking!")
        var accented: [String] = []
        for (color, range) in text.runs[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self]
        where color == Color.accentColor {
            accented.append(String(text[range].characters))
        }
        #expect(accented == ["3,200", "Bubbles", "5,400", "68%"])
        #expect(String(line.text(locale: Locale(identifier: "de_DE")).characters)
            == "Bevor wir uns kannten: 3.200 Schritte am Tag. Mit Bubbles: 5.400. Das sind 68\u{00A0}% mehr Schritte!")
    }

    /// The day's announcement makes the companion's name and its stage the heroes, in the
    /// accent, and leaves the day plain; the arguments keep their places in a language that
    /// reorders them.
    @Test("the day's announcement picks out the name and the stage")
    func dayAndStagePicksOutNameAndStage() {
        let line = DiverLine.dayAndStage(day: 12, name: "Pip", stage: "Fry")
        let text = line.text(locale: Locale(identifier: "en"))
        var accented: [String] = []
        for (color, range) in text.runs[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self]
        where color == Color.accentColor {
            accented.append(String(text[range].characters))
        }
        #expect(accented == ["Pip", "Fry"])
        #expect(RevealedWords(text).heroes.count == 2)

        #expect(String(line.text(locale: Locale(identifier: "ja")).characters) == "Pipといっしょに12日目！ステージ：Fry。")
    }

    /// The completed tank's numbers, said by the buddy since the card that showed them went: the
    /// days and the steps are its heroes, each formatted in the line's language.
    @Test("the completion's numbers are said with both counts in the accent, formatted per language")
    func completionStatsPicksOutBothCounts() {
        let line = DiverLine.completionStats(days: 12, steps: 40_000)
        let text = line.text(locale: Locale(identifier: "en_US"))
        #expect(String(text.characters) == "Days together: 12. Steps walked: 40,000.")
        var accented: [String] = []
        for (color, range) in text.runs[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self]
        where color == Color.accentColor {
            accented.append(String(text[range].characters))
        }
        #expect(accented == ["12", "40,000"])
        #expect(String(line.text(locale: Locale(identifier: "de_DE")).characters)
            == "Tage zusammen: 12. Schritte gegangen: 40.000.")
    }

    /// After the hello, what keeping up today's walk buys the companion: its next stage, or its
    /// last one, today, tomorrow or by a weekday the line's language names. Only the name is in
    /// the accent.
    @Test("the walk projection names the stage and the day, the name in the accent")
    func walkProjectionNamesTheStageAndTheDay() throws {
        let english = Locale(identifier: "en")
        // Noon, so the weekday is Thursday in every time zone a test machine is in.
        let thursday = try #require(
            DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 11, day: 26, hour: 12).date
        )
        func words(_ line: DiverLine, _ locale: Locale = english) -> String {
            String(line.text(locale: locale).characters)
        }
        #expect(words(.walkProjection(name: "Pip", growsUp: false, day: .today))
            == "Keep it up and Pip reaches the next stage today.")
        #expect(words(.walkProjection(name: "Pip", growsUp: false, day: .tomorrow))
            == "Keep it up and Pip reaches the next stage tomorrow.")
        #expect(words(.walkProjection(name: "Pip", growsUp: false, day: .by(thursday)))
            == "Keep it up and Pip reaches the next stage by Thursday.")
        #expect(words(.walkProjection(name: "Pip", growsUp: true, day: .by(thursday)))
            == "Keep it up and Pip finishes growing by Thursday.")
        #expect(words(.walkProjection(name: "Pip", growsUp: false, day: .by(thursday)), Locale(identifier: "fr"))
            == "Continue comme ça et Pip atteindra le stade suivant d’ici jeudi.")
        #expect(Self.accented(DiverLine.walkProjection(name: "Pip", growsUp: false, day: .tomorrow).text(locale: english))
            == ["Pip"])
    }

    /// The tour's and the tips' lines pick out their key words in the accent, what the line is
    /// about and where to find it, besides the companion's name.
    @Test("an instructional line's key words are in the accent")
    func instructionalLinesPickOutTheirKeyWords() {
        let english = Locale(identifier: "en")
        #expect(Self.accented(DiverLine.weatherOffer.text(locale: english)) == ["weather"])
        #expect(Self.accented(DiverLine.weatherDeclined.text(locale: english)) == ["weather", "Settings"])
        #expect(Self.accented(DiverLine.weatherNeedsLocation.text(locale: english)) == ["location", "Settings"])
        #expect(Self.accented(DiverLine.remindersTip.text(locale: english)) == ["walk reminders", "Settings"])
        #expect(Self.accented(DiverLine.soundDeclined.text(locale: english)) == ["sound", "Settings"])
        #expect(Self.accented(DiverLine.doubleTapDemo(name: "Pip").text(locale: english)) == ["trick", "Pip", "twice"])
        #expect(Self.accented(DiverLine.tapTip.text(locale: english)) == ["Tap me"])
        #expect(RevealedWords(DiverLine.weatherDeclined.text(locale: english)).heroes.count == 2)
        #expect(Self.accented(DiverLine.weatherDeclined.text(locale: Locale(identifier: "de"))) == ["Wetter", "Einstellungen"])
        #expect(Self.accented(DiverLine.weatherDeclined.text(locale: Locale(identifier: "ja"))) == ["天気", "設定"])
    }

    /// Every language's copy of a marked line has its key words picked out, and no marker is
    /// left in the text: a translation that broke its markers would show the asterisks.
    @Test("every language picks out the key words, with no marker left", arguments: [
        "en", "en-AU", "en-CA", "en-GB", "en-NZ", "de", "es", "fr", "fr-CA", "it", "ja", "pt", "zh-Hans", "zh-Hant",
    ])
    func keyWordsInEveryLanguage(_ language: String) {
        let locale = Locale(identifier: language)
        let lines: [DiverLine] = [
            .widgetSuggestionDeclined, .tapTip, .voiceOffer, .voiceTurnedOn, .voiceDeclined,
            .soundOffer, .soundTurnedOn, .soundDeclined,
            .creatureTapDemo(name: "Pip"), .doubleTapDemo(name: "Pip"), .longPressDemo(name: "Pip"),
            .longPressInkDemo(name: "Pip"), .memoryDemo, .memoryGalleryTip, .weatherOffer, .weatherTurnedOn, .weatherDeclined,
            .weatherNeedsLocation, .remindersTip,
        ]
        for line in lines {
            let text = line.text(locale: locale)
            #expect(!String(text.characters).contains("*"), "\(line) in \(language)")
            #expect(Self.accented(text).filter { $0 != "Pip" }.isEmpty == false, "\(line) in \(language)")
        }
    }

    /// The runs of `text` drawn in the accent, in order.
    private static func accented(_ text: AttributedString) -> [String] {
        var accented: [String] = []
        for (color, range) in text.runs[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self]
        where color == Color.accentColor {
            accented.append(String(text[range].characters))
        }
        return accented
    }

    // MARK: Helpers

    /// Rec. 601 luminance, 0 to 1.
    private static func luminance(_ paint: DiverPaint) -> Double {
        0.299 * paint.red + 0.587 * paint.green + 0.114 * paint.blue
    }

    /// The paint's hue in degrees (0 red, 60 yellow) and its HSV saturation, 0 to 1.
    private static func hueAndSaturation(_ paint: DiverPaint) -> (hue: Double, saturation: Double) {
        let high = max(paint.red, paint.green, paint.blue)
        let low = min(paint.red, paint.green, paint.blue)
        let range = high - low
        guard range > 0 else { return (0, 0) }
        let hue: Double
        switch high {
        case paint.red: hue = 60 * ((paint.green - paint.blue) / range).truncatingRemainder(dividingBy: 6)
        case paint.green: hue = 60 * ((paint.blue - paint.red) / range + 2)
        default: hue = 60 * ((paint.red - paint.green) / range + 4)
        }
        return (hue < 0 ? hue + 360 : hue, range / high)
    }
}
