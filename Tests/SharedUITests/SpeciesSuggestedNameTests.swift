import AppDependencies
import Foundation
import Models
import Testing

@testable import SharedUI

/// Every bundled species suggests a pet name in all nine localizations, and every one of
/// them is a name.
///
/// The suggestion is what the naming fields show greyed out in their empty field - "Pip"
/// for a guppy - and the name a tank nobody named starts under. A missing one degrades
/// rather than drawing its key (the field falls back to its descriptive placeholder), but
/// a key present in English and missing from one catalog would give that language the
/// species' own name as a creature's default name, which is the thing the suggestions
/// replaced.
///
/// **A pet name has to be a name, not the animal's word for itself**, and that only shows
/// once each language is read on its own: the dev roster first called its arapaima
/// "Pirarucu", which is what the species is called in Portuguese. So each language is
/// checked against its own species names, and against its own other suggestions, so two
/// creatures never suggest the same name.
struct SpeciesSuggestedNameTests {

    /// The nine shipped localizations, mirroring `GrowthStageNameTests`.
    private static let localizations = [
        "en", "de", "es", "fr", "it", "ja", "pt", "zh-Hans", "zh-Hant",
    ]

    /// Not a plausible string: `localizedString(forKey:value:table:)` hands it straight back
    /// when the key is absent, which is the only signal it gives.
    private static let sentinel = "\u{1}pixfin.missing"

    private static func localizedBundle(_ localization: String) throws -> Bundle {
        let path = try #require(
            Bundle.module.path(forResource: localization, ofType: "lproj"),
            "\(localization).lproj is not in the SharedUI bundle: the localization did not ship"
        )
        return try #require(Bundle(path: path))
    }

    /// The value for `key` in `bundle`, or `nil` where it is absent - key-echo and empty
    /// both count, since each renders as the raw key or as nothing.
    private static func value(_ key: String, in bundle: Bundle) -> String? {
        let value = bundle.localizedString(forKey: key, value: sentinel, table: nil)
        return value == sentinel || value == key || value.isEmpty ? nil : value
    }

    /// Compared the way a reader would see two words as the same: case, accents and
    /// character width set aside.
    private static func folded(_ string: String) -> String {
        string.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    private static let species = BundledSpeciesRepository().allSpecies()

    @Test("every bundled species suggests a name in all nine localizations")
    func everySpeciesSuggestsANameEverywhere() throws {
        #expect(!Self.species.isEmpty)
        for localization in Self.localizations {
            let bundle = try Self.localizedBundle(localization)
            for species in Self.species {
                #expect(
                    Self.value(species.suggestedNameKey, in: bundle) != nil,
                    "\(species.suggestedNameKey) is missing from \(localization)"
                )
            }
        }
    }

    @Test("no suggestion is a species' own name, in any localization")
    func noSuggestionIsASpeciesName() throws {
        for localization in Self.localizations {
            let bundle = try Self.localizedBundle(localization)
            let speciesNames = Set(Self.species.compactMap {
                Self.value($0.displayNameKey, in: bundle).map(Self.folded)
            })
            for species in Self.species {
                guard let suggestion = Self.value(species.suggestedNameKey, in: bundle) else { continue }
                #expect(
                    !speciesNames.contains(Self.folded(suggestion)),
                    "\(localization): \(species.id) suggests \"\(suggestion)\", which names a species there"
                )
            }
        }
    }

    @Test("no two species suggest the same name, in any localization")
    func suggestionsAreDistinct() throws {
        for localization in Self.localizations {
            let bundle = try Self.localizedBundle(localization)
            var seen: [String: String] = [:]
            for species in Self.species {
                guard let suggestion = Self.value(species.suggestedNameKey, in: bundle) else { continue }
                let key = Self.folded(suggestion)
                #expect(
                    seen[key] == nil,
                    "\(localization): \(species.id) and \(seen[key] ?? "") both suggest \"\(suggestion)\""
                )
                seen[key] = species.id
            }
        }
    }

    /// The suggestion becomes a tank's name when nobody types one, so it has to be a name
    /// the field would accept as it is.
    @Test("every suggestion is a name the field would keep as it is")
    func suggestionsFitTheNameRules() throws {
        for localization in Self.localizations {
            let bundle = try Self.localizedBundle(localization)
            for species in Self.species {
                guard let suggestion = Self.value(species.suggestedNameKey, in: bundle) else { continue }
                #expect(
                    Tank.sanitizedCompanionName(suggestion) == suggestion,
                    "\(localization): \(species.id)'s \"\(suggestion)\" is past the cap or holds a newline"
                )
                #expect(
                    suggestion.trimmingCharacters(in: .whitespaces) == suggestion,
                    "\(localization): \(species.id)'s \"\(suggestion)\" has spaces at an end"
                )
            }
        }
    }

    @Test("a species resolves its suggestion, and one with none resolves nothing")
    func resolution() throws {
        let guppy = try #require(BundledSpeciesRepository().species(id: "guppy"))
        #expect(guppy.suggestedName == "Pip")
        #expect(guppy.suggestedNameText != nil)

        let unknown = Self.unnamed(id: "not-a-species")
        #expect(unknown.suggestedName == nil)
        #expect(unknown.suggestedNameText == nil, "the field falls back to its own placeholder rather than drawing the key")
    }

    /// The analytics' check whether a name kept is the suggestion: what a reader would call
    /// the same name, not the same bytes.
    @Test("a name typed out as the suggestion counts as the suggestion, whatever its case")
    func typedSuggestionMatches() throws {
        let guppy = try #require(BundledSpeciesRepository().species(id: "guppy"))
        #expect(guppy.isSuggestedName("Pip"))
        #expect(guppy.isSuggestedName("pip"))
        #expect(guppy.isSuggestedName("  PIP  "))
        #expect(!guppy.isSuggestedName("Pipkin"))
        #expect(!guppy.isSuggestedName(""))
        #expect(!Self.unnamed(id: "not-a-species").isSuggestedName("Not A Species"))
    }

    /// The probe has to be able to fail, or the tests above would keep passing after a
    /// refactor broke the lookup.
    @Test("the probe reports a genuinely absent key as missing")
    func probeDetectsAMissingKey() throws {
        let bundle = try Self.localizedBundle("ja")
        #expect(Self.value("Species.not-a-species.SuggestedName", in: bundle) == nil)
        #expect(Self.value("Species.guppy.SuggestedName", in: bundle) != nil)
    }

    private static func unnamed(id: String) -> Species {
        Species(
            id: id,
            theme: .freshwater,
            scientificName: "",
            conservationStatus: .dataDeficient,
            growthStages: [GrowthStage(id: "adult", nameKey: "GrowthStage.Adult")],
            symbolPlaceholder: "fish.fill"
        )
    }
}
