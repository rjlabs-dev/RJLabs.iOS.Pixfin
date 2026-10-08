import Foundation
import Testing

@testable import SharedUI

/// The `en` catalog is American English, and `en-GB`, `en-NZ`, `en-AU` and
/// `en-CA` are complete copies of it with the strings whose spelling differs
/// changed (`RegionalCatalogFallbackTests` has why they cannot be partial).
/// New Zealand is the British spelling outright;
/// Australian is the British spelling but "program";
/// Canadian takes the British -our, -re and -ll but keeps the American -ize
/// and "program".
///
/// The colour-morph copy was first written with British spellings straight
/// into `en` (colour, grey, bicolour, programme), so a US reader saw both
/// spellings of one word a sheet apart. These two checks keep each catalog
/// to its own spelling.
struct EnglishSpellingTests {

    /// British forms that must never appear in `en`.
    private static let british = [
        "colour", "colours", "coloured", "colouring", "colourless", "colourful",
        "bicolour", "grey", "programme", "behaviour", "favourite", "armour",
        "vapour", "centre", "metre", "metres", "catalogue", "defence",
    ]

    /// American forms that `en-GB` has to override wherever `en` uses them.
    private static let american = [
        "color", "colors", "colored", "coloring", "colorless", "colorful",
        "bicolor", "gray", "program", "behavior", "favorite", "armor",
        "vapor", "center", "meter", "meters", "catalog", "defense",
    ]

    private static func strings(_ localization: String) throws -> [String: String] {
        let path = try #require(
            Bundle.module.path(forResource: localization, ofType: "lproj"),
            "\(localization).lproj is not in the SharedUI bundle"
        )
        let url = URL(fileURLWithPath: path).appending(path: "Localizable.strings")
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }

    private static func words(in value: String) -> Set<String> {
        Set(value.lowercased().split { !$0.isLetter && $0 != "-" }.map(String.init)
            .flatMap { [$0] + $0.split(separator: "-").map(String.init) })
    }

    @Test("en uses American spelling")
    func americanCatalogHasNoBritishSpelling() throws {
        for (key, value) in try Self.strings("en") {
            let found = Self.words(in: value).intersection(Self.british)
            #expect(found.isEmpty, "\(key) uses British spelling in en: \(found.sorted())")
        }
    }

    @Test("en-GB overrides every en string with an American spelling")
    func britishCatalogOverridesAmericanSpelling() throws {
        let british = try Self.strings("en-GB")
        for (key, value) in try Self.strings("en")
        where !Self.words(in: value).isDisjoint(with: Self.american) {
            let override = try #require(british[key], "\(key) has no en-GB override")
            let found = Self.words(in: override).intersection(Self.american)
            #expect(found.isEmpty, "\(key) keeps American spelling in en-GB: \(found.sorted())")
        }
    }

    /// British -ise forms that Canadian spelling writes with -ize.
    private static let britishIse = [
        "customise", "recognise", "recognising", "recognisable", "specialise",
        "fertilised", "localised", "polarised", "polarisation", "popularised",
        "hybridisation", "recolonise", "synchronising",
    ]

    @Test("en-CA overrides every en string with an American -our/-re/-ll spelling")
    func canadianCatalogOverridesAmericanSpelling() throws {
        let canadian = try Self.strings("en-CA")
        let americanOnly = Set(Self.american).subtracting(["program"])
        for (key, value) in try Self.strings("en")
        where !Self.words(in: value).isDisjoint(with: americanOnly) {
            let override = try #require(canadian[key], "\(key) has no en-CA override")
            let found = Self.words(in: override).intersection(americanOnly)
            #expect(found.isEmpty, "\(key) keeps American spelling in en-CA: \(found.sorted())")
        }
    }

    @Test("en-CA keeps -ize and program")
    func canadianCatalogHasNoBritishIse() throws {
        let forbidden = Set(Self.britishIse + ["programme"])
        for (key, value) in try Self.strings("en-CA") {
            let found = Self.words(in: value).intersection(forbidden)
            #expect(found.isEmpty, "\(key) uses British -ise in en-CA: \(found.sorted())")
        }
    }

    @Test("en-AU overrides every en string with an American spelling other than program")
    func australianCatalogOverridesAmericanSpelling() throws {
        let australian = try Self.strings("en-AU")
        let americanOnly = Set(Self.american).subtracting(["program"])
        for (key, value) in try Self.strings("en")
        where !Self.words(in: value).isDisjoint(with: americanOnly) {
            let override = try #require(australian[key], "\(key) has no en-AU override")
            let found = Self.words(in: override).intersection(americanOnly)
            #expect(found.isEmpty, "\(key) keeps American spelling in en-AU: \(found.sorted())")
        }
    }

    @Test("en-AU writes program, not programme")
    func australianCatalogHasNoProgramme() throws {
        for (key, value) in try Self.strings("en-AU") {
            let found = Self.words(in: value).intersection(["programme", "programmes"])
            #expect(found.isEmpty, "\(key) uses programme in en-AU: \(found.sorted())")
        }
    }

    @Test("en-NZ overrides every en string with an American spelling")
    func newZealandCatalogOverridesAmericanSpelling() throws {
        let newZealand = try Self.strings("en-NZ")
        for (key, value) in try Self.strings("en")
        where !Self.words(in: value).isDisjoint(with: Self.american) {
            let override = try #require(newZealand[key], "\(key) has no en-NZ override")
            let found = Self.words(in: override).intersection(Self.american)
            #expect(found.isEmpty, "\(key) keeps American spelling in en-NZ: \(found.sorted())")
        }
    }
}
