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

    /// Each line's hero is the companion's name, in the accent, and the reveal lands that word
    /// and no other as a hero.
    @Test("each line picks out the companion's name as its hero", arguments: [
        DiverLine.greeting(name: "Pip"),
        DiverLine.growTogether(name: "Pip"),
        DiverLine.stepsAccessNeeded(name: "Pip"),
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

    @Test("the lines read as written in English")
    func englishLines() {
        let english = Locale(identifier: "en")
        #expect(String(DiverLine.greeting(name: "Pip").text(locale: english).characters)
            == "Hi Pip! I’m Pixfin, your diving buddy.")
        #expect(String(DiverLine.growTogether(name: "Pip").text(locale: english).characters)
            == "Let’s grow Pip together. I’ll be here for every milestone.")
        #expect(String(DiverLine.stepsAccessNeeded(name: "Pip").text(locale: english).characters)
            == "Hi Pip! Your steps aren’t reaching the tank yet. The note below shows how to fix that.")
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
