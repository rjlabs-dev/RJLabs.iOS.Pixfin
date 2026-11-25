import Foundation
import SharedUI
import SwiftUI
import Testing

@testable import Diver

/// The buddy's key words under white ink: yellow on blue water and the blue accent on warm water,
/// since the blue accent blurred into the legibility shadow, while the hero words the reveal
/// reads stay the same.
@MainActor
struct DiverLineKeyWordColourTests {

    private static let line = DiverLine.dayAndStage(day: 3, name: "Pip", stage: "Juvenile")
        .text(locale: Locale(identifier: "en"))

    private static func colours(_ text: AttributedString) -> [Color?] {
        text.runs[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self].map(\.0)
    }

    @Test("every accent run takes the key-word colour, and nothing else changes")
    func accentRunsTakeTheKeyWordColour() {
        let recoloured = DiverLineView.keyWords(of: Self.line, in: Color.yellow)

        #expect(String(recoloured.characters) == String(Self.line.characters))
        #expect(Self.colours(Self.line).contains(Color.accentColor))
        #expect(!Self.colours(recoloured).contains(Color.accentColor))
        #expect(Self.colours(recoloured).filter { $0 == Color.yellow }.count
                == Self.colours(Self.line).filter { $0 == Color.accentColor }.count)
    }

    /// Yellow is Pixfin's suit and stands out on blue water; on sand, gold and green it would
    /// vanish, so warm water keeps the blue accent.
    @Test("blue water takes yellow, warm water keeps the blue accent")
    func keyWordColourFollowsTheWater() {
        #expect(DiverLineView.keyWordColour(onWarmWater: false) == Color.yellow)
        #expect(DiverLineView.keyWordColour(onWarmWater: true) == Color.accentColor)
    }

    @Test("the warm journeys are the sand, gold, autumn and green ones")
    func warmJourneys() {
        for id in ["golden-shallows", "maple-fall", "snow-viewing", "dragon-gate",
                   "sunset-reef", "flooded-forest", "river-storm"] {
            #expect(SceneOverlay.isWarmWater(journeyID: id), "\(id)")
        }
        for id in ["still-water", "freshwater-drift", "tropical-reef-swim", "deep-sea-descent",
                   "petal-raft", "night-lilies", "firefly-dusk"] {
            #expect(!SceneOverlay.isWarmWater(journeyID: id), "\(id)")
        }
    }

    /// The two layers the warm-water line is drawn in: the shadowed one without its key words,
    /// and the key words alone above it, unshadowed. Together they draw every glyph once.
    @Test("the key-word layer shows only the key words, the shadow layer everything else")
    func layersSplitTheKeyWords() {
        let key = Color.accentColor
        let shadowed = DiverLineView.keyWords(of: Self.line, in: .clear, matching: key)
        let keyOnly = DiverLineView.onlyKeyWords(of: Self.line, in: key)

        #expect(String(shadowed.characters) == String(Self.line.characters))
        #expect(String(keyOnly.characters) == String(Self.line.characters))
        #expect(!Self.colours(shadowed).contains(key))
        #expect(Self.colours(keyOnly).allSatisfy { $0 == key || $0 == Color.clear })
        #expect(Self.colours(keyOnly).contains(key))
    }

    /// The hero words are read off the line before it is recoloured, so the reveal still lands
    /// the name and the stage as heroes.
    @Test("the hero words come from the accent line")
    func heroWordsComeFromTheAccentLine() {
        #expect(!RevealedWords(Self.line).heroes.isEmpty)
    }
}
