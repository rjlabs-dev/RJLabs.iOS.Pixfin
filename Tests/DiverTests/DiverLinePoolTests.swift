import Foundation
import Models
import SharedUI
import SwiftUI
import Testing

@testable import Diver

/// Holds the diver's line pool to its rules: every line is catalogued and reads in English,
/// short enough for a glance, without an em dash, and with its one hero in the accent.
struct DiverLinePoolTests {

    private static let english = Locale(identifier: "en")

    /// A context with every value a line can name, and the weather and part of the day the
    /// entry reacts to, so every line can be drawn.
    private static func context(for entry: DiverLineEntry) -> DiverLineContext {
        var context = DiverLineContext(
            name: "Pip",
            stageName: "Juvenile",
            stageUpIsClose: true,
            stepsToday: 12_345,
            daysTogether: 14,
            speciesName: "Goldfish"
        )
        switch entry.pool {
        case let .weather(weather): context.weather = weather
        case let .timeOfDay(timeOfDay): context.timeOfDay = timeOfDay
        case let .habitat(habitat): context.habitat = habitat
        case let .progress(progress): context.barProgress = progress
        case let .fact(species): context.speciesID = species
        default: break
        }
        return context
    }

    private static func text(of entry: DiverLineEntry) throws -> AttributedString {
        let line = try #require(entry.line(in: context(for: entry)), "\(entry.key) cannot be drawn")
        return line.text(locale: english)
    }

    // MARK: The pool

    @Test("every key is used once")
    func keysAreUnique() {
        let keys = DiverLineEntry.all.map(\.key)
        #expect(Set(keys).count == keys.count)
    }

    @Test("the pools hold the lines they were written with")
    func poolSizes() {
        func count(_ pool: DiverLineEntry.Pool) -> Int { DiverLineEntry.all.filter { $0.pool == pool }.count }
        #expect(DiverLineEntry.story.count == 14)
        #expect(count(.greeting) == 10)
        #expect(count(.goalMet) == 20)
        #expect(count(.stageUp) == 18)
        #expect(count(.completed) == 6)
        #expect(count(.joke) == 30)
        #expect(count(.tease) == 6)
        #expect(count(.outOfLines) == 3)
        #expect(count(.species) == 4)
        for habitat in SpeciesTheme.allCases {
            #expect(count(.habitat(habitat)) == 2, "\(habitat)")
        }
        for progress in DiverLineContext.BarProgress.allCases {
            #expect(count(.progress(progress)) == 3, "\(progress)")
        }
        #expect(DiverLineEntry.factSpecies.count == 32)
        for species in DiverLineEntry.factSpecies {
            #expect(count(.fact(species)) == 3, "\(species)")
        }
        for weather in DiverLineContext.Weather.allCases {
            #expect(count(.weather(weather)) > 0, "\(weather)")
        }
        for timeOfDay in DiverLineContext.TimeOfDay.allCases {
            #expect(count(.timeOfDay(timeOfDay)) > 0, "\(timeOfDay)")
        }
    }

    @Test("the story is told in key order")
    func storyOrder() {
        #expect(DiverLineEntry.story.map(\.key) == (1...14).map { String(format: "Diver.Line.Story.%02d", $0) })
    }

    // MARK: The English

    @Test("every line resolves to its English words", arguments: DiverLineEntry.all)
    func resolves(entry: DiverLineEntry) throws {
        let string = String(try Self.text(of: entry).characters)
        #expect(!string.isEmpty)
        #expect(!string.hasPrefix("Diver.Line"), "\(entry.key) is missing from the Diver catalog")
        #expect(!string.contains("%@"), "\(entry.key)")
    }

    /// Counted with the shared word reveal's own cutting, so it is the count the reader sees.
    @Test("every line is at most 12 words", arguments: DiverLineEntry.all)
    func atMostTwelveWords(entry: DiverLineEntry) throws {
        let words = RevealedWords(try Self.text(of: entry))
        #expect(words.count <= 12, "\(entry.key): \(words.count) words")
    }

    @Test("no line holds an em or en dash", arguments: DiverLineEntry.all)
    func noDashes(entry: DiverLineEntry) throws {
        let string = String(try Self.text(of: entry).characters)
        #expect(!string.contains("\u{2014}") && !string.contains("\u{2013}"), "\(entry.key)")
    }

    /// The hero is in the accent, and so is Pixfin's own name wherever a line says it; the
    /// reveal lands those and nothing else.
    @Test("each line's hero, and Pixfin's name, and only they, are in the accent", arguments: DiverLineEntry.all)
    func heroIsAccented(entry: DiverLineEntry) throws {
        let text = try Self.text(of: entry)
        var accented: [String] = []
        for (color, range) in text.runs[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self]
        where color == Color.accentColor {
            accented.append(String(text[range].characters))
        }
        let hero: String? = switch entry.hero {
        case .none: nil
        case .name: "Pip"
        case .stage: "Juvenile"
        case .steps: 12_345.formatted(.number.locale(Self.english))
        case .days: "14"
        case .species: "Goldfish"
        }
        let saysPixfin = String(text.characters).contains("Pixfin")
        let expected = ([hero].compactMap { $0 } + (saysPixfin ? ["Pixfin"] : [])).sorted()
        #expect(accented.sorted() == expected, "\(entry.key)")
        #expect(RevealedWords(text).heroes.count == expected.count, "\(entry.key)")
    }

    // MARK: The catalog

    /// The repository, three levels above this file, which sits in `Tests/DiverTests/`.
    private static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private static func catalogStrings() throws -> [String: Any] {
        let url = repositoryRoot.appending(path: "Sources/Diver/Resources/Localizable.xcstrings")
        let catalog = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return try #require(catalog?["strings"] as? [String: Any])
    }

    private static func catalogKey(_ entry: DiverLineEntry) -> String {
        entry.hero == .none ? entry.key : entry.key + " %@"
    }

    /// No line in the catalog that the pool cannot draw, and none in the pool it lacks.
    @Test("the catalog's lines are exactly the pool's")
    func catalogMatchesPool() throws {
        let catalogued = Set(try Self.catalogStrings().keys.filter { $0.hasPrefix("Diver.Line.") })
        #expect(catalogued == Set(DiverLineEntry.all.map(Self.catalogKey)))
    }

    /// The facts are retold from the Encyclopedia's, so every species it has facts for has its
    /// own, and none it lacks.
    @Test("every species with Encyclopedia facts has facts of its own, and no other")
    func factsMatchTheEncyclopedia() throws {
        let url = Self.repositoryRoot.appending(path: "Sources/Encyclopedia/Resources/Localizable.xcstrings")
        let catalog = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let keys = try #require(catalog?["strings"] as? [String: Any]).keys
        let prefix = "Encyclopedia.Species."
        let species = Set(keys.compactMap { key -> String? in
            guard key.hasPrefix(prefix), key.hasSuffix(".Fact1") else { return nil }
            return String(key.dropFirst(prefix.count).dropLast(".Fact1".count))
        })
        #expect(!species.isEmpty)
        #expect(DiverLineEntry.factSpecies == species)
    }

    /// The lines are looked up by key, and a language without one shows the key itself, so
    /// every language Pixfin ships needs every line, with its hero placeholder kept.
    @Test("every line is in every language Pixfin ships, its hero kept")
    func everyLanguage() throws {
        let strings = try Self.catalogStrings()
        let languages = ["de", "es", "fr", "fr-CA", "it", "pt", "ja", "zh-Hans", "zh-Hant"]
        for entry in DiverLineEntry.all {
            let localizations = (strings[Self.catalogKey(entry)] as? [String: Any])?["localizations"] as? [String: Any]
            for language in languages {
                let value = ((localizations?[language] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
                #expect(value?.isEmpty == false, "\(entry.key) has no \(language)")
                let placeholders = (value ?? "").components(separatedBy: "%@").count - 1
                #expect(placeholders == (entry.hero == .none ? 0 : 1), "\(entry.key) in \(language)")
                #expect(value?.contains("\u{2014}") == false && value?.contains("\u{2013}") == false, "\(entry.key) in \(language)")
            }
        }
    }

    /// iOS does not fall back from a regional English to English one key at a time, so a
    /// missing copy would show the raw key in that region.
    @Test("every line has its regional English copies, the same as English")
    func regionalEnglish() throws {
        let strings = try Self.catalogStrings()
        for entry in DiverLineEntry.all {
            let localizations = (strings[Self.catalogKey(entry)] as? [String: Any])?["localizations"] as? [String: Any]
            func value(_ localization: String) -> String? {
                ((localizations?[localization] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
            }
            let english = value("en")
            #expect(english?.isEmpty == false, "\(entry.key)")
            for localization in ["en-AU", "en-CA", "en-GB", "en-NZ"] {
                #expect(value(localization) == english, "\(entry.key) in \(localization)")
            }
        }
    }
}
