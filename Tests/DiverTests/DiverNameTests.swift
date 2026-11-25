import Foundation
import Testing

@testable import Diver

/// Holds the diving buddy to its name, Pixfin, the app's own: introduced as "Pixfin, your diving
/// buddy" where the app introduces it, written "Pixfin" in every language (never translated), never
/// given an article in Portuguese, and speaking as itself, so that no line calls it "the diver".
///
/// The catalogs are read as files, the way the line pool's tests read the Diver catalog, so every
/// language is checked rather than only the one the test runs in.
struct DiverNameTests {

    // MARK: The catalogs

    /// The repository, three levels above this file, which sits in `Tests/DiverTests/`.
    private static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    /// The strings of the catalog of `target`, `Sources/<target>/Resources/Localizable.xcstrings`.
    private static func strings(of target: String) throws -> [String: Any] {
        let url = repositoryRoot.appending(path: "Sources/\(target)/Resources/Localizable.xcstrings")
        let catalog = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return try #require(catalog?["strings"] as? [String: Any])
    }

    /// Every localization of `key` in `strings`, by language.
    private static func values(of key: String, in strings: [String: Any]) -> [String: String] {
        let localizations = (strings[key] as? [String: Any])?["localizations"] as? [String: Any] ?? [:]
        return localizations.compactMapValues {
            (($0 as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
        }
    }

    /// Every language Pixfin ships, the regional English copies included.
    private static let languages = [
        "en", "en-AU", "en-CA", "en-GB", "en-NZ",
        "de", "es", "fr", "fr-CA", "it", "pt", "ja", "zh-Hans", "zh-Hant",
    ]

    /// The strings where the app names the buddy: the target, the key and its English.
    private static let namingStrings: [(target: String, key: String, english: String)] = [
        ("Onboarding", "Onboarding.Diver.Title", "Meet Pixfin"),
        ("Onboarding", "Onboarding.Diver.Accessibility.Diver", "Pixfin, your diving buddy, waving"),
        ("Onboarding", "Onboarding.Diver.Sentence %@",
         "Pixfin drops in to celebrate with %1$@ - a goal met, a new stage, the day %1$@ is all grown up."),
        ("Onboarding", "Onboarding.Diver.Sentence.NoName",
         "Pixfin drops in to celebrate with your companion - a goal met, a new stage, the day it's all grown up."),
        ("Onboarding", "Onboarding.Building.Diver.Says %@", "Pixfin says: %@"),
        ("Tank", "Tank.Diver.Label", "Pixfin, your diving buddy"),
        ("Diver", "Pixfin says: %@", "Pixfin says: %@"),
        ("Diver", "Hi! I’m **Pixfin**, your diving buddy.", "Hi! I’m **Pixfin**, your diving buddy."),
    ]

    // MARK: Naming the buddy

    @Test("the buddy is named Pixfin wherever the app names it, in English")
    func englishNamesPixfin() throws {
        for string in Self.namingStrings {
            let values = Self.values(of: string.key, in: try Self.strings(of: string.target))
            #expect(values["en"] == string.english, "\(string.key)")
        }
    }

    /// Pixfin is the app's name in every language, Japanese and Chinese included, so it is the
    /// buddy's name in every language too; regional English is a whole copy of English.
    @Test("every language says Pixfin, untranslated, wherever the app names the buddy")
    func everyLanguageSaysPixfin() throws {
        for string in Self.namingStrings {
            let values = Self.values(of: string.key, in: try Self.strings(of: string.target))
            for language in Self.languages {
                let value = values[language]
                #expect(value?.contains("Pixfin") == true, "\(string.key) in \(language)")
            }
            for language in ["en-AU", "en-CA", "en-GB", "en-NZ"] {
                #expect(values[language] == values["en"], "\(string.key) in \(language)")
            }
        }
    }

    /// The line pool's lines that say the name say it in every language.
    @Test("a diver line that says Pixfin in English says it in every language")
    func linesKeepTheName() throws {
        let strings = try Self.strings(of: "Diver")
        var named = 0
        for key in strings.keys {
            let values = Self.values(of: key, in: strings)
            guard values["en"]?.contains("Pixfin") == true else { continue }
            named += 1
            for language in Self.languages {
                #expect(values[language]?.contains("Pixfin") == true, "\(key) in \(language)")
            }
        }
        // The greeting, the VoiceOver line label and the pool's lines that use the name.
        #expect(named >= 10)
    }

    /// An article before the name would give it a gender, which the suit does not: Portuguese
    /// writes the app as "o Pixfin", the buddy as plain "Pixfin".
    @Test("Portuguese never puts an article before the buddy's name")
    func noPortugueseArticle() throws {
        var checked: [(target: String, key: String)] = Self.namingStrings.map { (target: $0.target, key: $0.key) }
        let diver = try Self.strings(of: "Diver")
        checked += diver.keys.filter { $0.hasPrefix("Diver.Line.") }.map { (target: "Diver", key: $0) }
        for (target, key) in checked {
            let value = Self.values(of: key, in: try Self.strings(of: target))["pt"] ?? ""
            let article = value.range(of: #"\b(o|do|ao|no|pelo)\s+Pixfin\b"#, options: [.regularExpression, .caseInsensitive])
            #expect(article == nil, "\(key): \(value)")
        }
    }

    // MARK: Speaking as itself

    /// How each language would say "the diver" of the buddy itself: the definite forms only, so
    /// a joke about divers in general ("a diver's worst fear", "the other divers") still passes.
    /// Japanese and Chinese have no article, so they are held to the demonstrative forms
    /// ("this diver"), which is as close as a phrase list can get without reading meaning.
    private static let selfReferences: [String: [String]] = [
        "en": [#"\bthe diver\b(?!s)"#],
        "de": [#"\b(der|den|dem|des) Taucher\b"#, #"\b(die|der) Taucherin\b"#],
        "es": [#"\bel (buzo|buceador)\b"#, #"\bla buceadora\b"#],
        "fr": [#"\b(le|la) plongeu(r|se)\b"#],
        "it": [#"\b(il|la) (sub|subacqueo|subacquea|palombaro)\b"#],
        "pt": [#"\b(o|a) mergulhador(a)?\b"#],
        "ja": ["このダイバー", "そのダイバー"],
        "zh-Hans": ["这个潜水员", "这位潜水员"],
        "zh-Hant": ["這個潛水員", "這位潛水員"],
    ]

    /// Every line the diver says: the pool's and the seventeen it says outside it.
    private static func diverLineKeys(in strings: [String: Any]) -> [String] {
        strings.keys.filter { $0.hasPrefix("Diver.Line.") } + [
            "Hi! I’m **Pixfin**, your diving buddy.",
            "Let’s grow %@ together. I’ll be here for every milestone.",
            "Hi! Your steps aren’t reaching %@ yet. The note below shows how to fix that.",
            "Ready to walk with %@? Hold the button and watch!",
            "Keep holding! %@ is warming up.",
            "Look at %@ go! Don’t let go.",
            "Almost there! Hold on tight!",
            "Hold again! %@ was just getting started.",
            "%@ loves walking with you! Your first walk starts today.",
            "You wanted %@ outside the app too. Want me to show you how?",
            "No problem! The **how-to** is in **Settings** whenever you want it.",
            "Look how far we came! %@ grew all the way up.",
            "Your **Gallery** keeps growing! Species found: %@ of %@.",
            "Next up: %@! Let’s keep walking together.",
            "Wait! I have a **special offer** just for you. Open your **gift**!",
            "My best deal ever: %@ off! Let’s keep the journey going with %@.",
            "My best deal ever: %@ off! Let’s keep the journey going together.",
        ]
    }

    @Test("no diver line calls the diver 'the diver', in any language")
    func noLineCallsItselfTheDiver() throws {
        let strings = try Self.strings(of: "Diver")
        for key in Self.diverLineKeys(in: strings) {
            let values = Self.values(of: key, in: strings)
            #expect(!values.isEmpty, "\(key) is missing from the Diver catalog")
            for (language, value) in values {
                let base = language.hasPrefix("en") ? "en" : language == "fr-CA" ? "fr" : language
                for pattern in Self.selfReferences[base] ?? [] {
                    let found = value.range(of: pattern, options: [.regularExpression, .caseInsensitive])
                    #expect(found == nil, "\(key) in \(language): \(value)")
                }
            }
        }
    }

    /// The patterns themselves catch what they are for, so the test above cannot pass by
    /// matching nothing.
    @Test("the self-reference patterns catch 'the diver' and let 'the other divers' through")
    func selfReferencePatterns() {
        func caught(_ text: String, _ language: String) -> Bool {
            (Self.selfReferences[language] ?? []).contains {
                text.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil
            }
        }
        #expect(caught("The diver says hi!", "en"))
        #expect(!caught("I told the other divers about Pip.", "en"))
        #expect(caught("Der Taucher winkt.", "de"))
        #expect(!caught("Ich habe den anderen Tauchern erzählt.", "de"))
        #expect(caught("El buzo saluda.", "es"))
        #expect(caught("Le plongeur arrive !", "fr"))
        #expect(caught("Il sub saluta.", "it"))
        #expect(!caught("Qual è il colmo per un sub?", "it"))
        #expect(caught("O mergulhador chegou.", "pt"))
        #expect(caught("このダイバーが来たよ。", "ja"))
        #expect(caught("这个潜水员来了。", "zh-Hans"))
    }

    // MARK: Drawn

    @Test("the onboarding greeting introduces Pixfin to the reader")
    func greetingSaysPixfin() {
        let english = Locale(identifier: "en")
        #expect(String(DiverLine.greeting.text(locale: english).characters)
            == "Hi! I’m Pixfin, your diving buddy.")
    }
}
