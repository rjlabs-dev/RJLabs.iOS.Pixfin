import AppDependencies
import Foundation
import Models
import Testing

@testable import Encyclopedia

/// Content guards for the Encyclopedia's own string catalog.
///
/// `EncyclopediaFeatureTests` covers the reducer and the snapshot suite covers
/// the layout. Neither notices the failure mode that actually ships: the
/// catalog is pure data keyed by *runtime-assembled* strings
/// (`"Encyclopedia.Species.\(species.id).Fact2"`), so a species added without
/// its entry does not fail to compile, does not crash, and does not fail a
/// test. It renders the raw key on screen, in the middle of the app's
/// educational layer, and the only way to catch it is to look.
///
/// So these resolve every key the detail screen can ask for, through the real
/// bundle, in all nine shipped localizations. They scale with the catalog
/// rather than restating it: a new species, theme or conservation status is
/// covered the moment it exists, with no list here to keep in step.
struct EncyclopediaContentTests {

    private let species = BundledSpeciesRepository()

    /// The nine shipped localizations. A tenth is a four-step job elsewhere,
    /// and step 2 of it - translate *every* catalog - is what this axis exists
    /// to enforce.
    private static let localizations = [
        "en", "de", "es", "fr", "it", "ja", "pt", "zh-Hans", "zh-Hant",
    ]

    private static let translations = localizations.filter { $0 != "en" }

    /// The eleven per-species fields the detail screen asks for, mirroring
    /// `SpeciesDetailView`: three quick facts, three info sections, the name,
    /// the description and three did-you-know bullets. Adding a field to that
    /// screen means adding it here, which is the point - the new field is then
    /// required of all thirty species in all nine catalogs before it can ship.
    private static let speciesFields = [
        "Name", "Description",
        "Habitat", "Diet", "Behavior",
        "Size", "Lifespan", "Range",
        "Fact1", "Fact2", "Fact3",
    ]

    /// Deliberately not a plausible string. `localizedString(forKey:value:)`
    /// hands this back verbatim when the key is absent, which is the only
    /// signal the API gives - it does not throw and it does not return nil.
    private static let sentinel = "\u{1}pixfin.missing"

    // MARK: - Resolution

    private func bundle(for localization: String) throws -> Bundle {
        let path = try #require(
            Bundle.module.path(forResource: localization, ofType: "lproj"),
            "\(localization).lproj is not in the Encyclopedia bundle: the localization did not ship"
        )
        return try #require(Bundle(path: path), "\(localization).lproj is not a loadable bundle")
    }

    /// Returns the resolved value, or `nil` when the key is absent from that
    /// localization. Empty and key-echo both count as absent: each renders as
    /// nothing or as the raw key, which is the defect either way.
    private func resolve(_ key: String, in bundle: Bundle) -> String? {
        let value = bundle.localizedString(forKey: key, value: Self.sentinel, table: nil)
        guard value != Self.sentinel, value != key, !value.isEmpty else { return nil }
        return value
    }

    /// Asserts every key resolves in every one of the given localizations. The
    /// bundle is looked up once per localization rather than once per key,
    /// because the per-species pass alone makes roughly three thousand of these.
    private func expectResolves(
        _ keys: [String],
        in localizations: [String]
    ) throws {
        for localization in localizations {
            let localized = try bundle(for: localization)
            for key in keys {
                #expect(resolve(key, in: localized) != nil,
                        "\(key) is missing from \(localization)")
            }
        }
    }

    private var speciesKeys: [String] {
        species.allSpecies().flatMap { creature in
            Self.speciesFields.map { "Encyclopedia.Species.\(creature.id).\($0)" }
        }
    }

    // MARK: - Per-species entries

    /// A species with no encyclopedia entry is the failure this file exists for.
    /// English first and on its own, because it separates the two mistakes: this
    /// one says the entry was never written, the next says it was written and
    /// not translated.
    @Test("every species in the catalog has a complete English encyclopedia entry")
    func everySpeciesIsDocumentedInEnglish() throws {
        try expectResolves(speciesKeys, in: ["en"])
    }

    /// The bulk edit that adds a species touches nine catalogs, and eight of
    /// them are the easy ones to half-finish. A missing translation falls back
    /// to the development language, so a German reader gets an English
    /// paragraph rather than an error - invisible from an English desk.
    @Test("every species entry is translated into all eight other localizations")
    func everySpeciesIsDocumentedInEveryTranslation() throws {
        try expectResolves(speciesKeys, in: Self.translations)
    }

    /// A translated entry can still be an untranslated one: a bulk edit that
    /// copies the English paragraph into a locale it did not translate resolves
    /// fine and reads as English to everyone who cannot check.
    ///
    /// Scoped to the long-prose fields on purpose. A short field legitimately
    /// repeats across localizations - a species name can be a proper noun, and
    /// `zh-Hans` and `zh-Hant` genuinely share strings whose characters do not
    /// differ between scripts. A whole paragraph matching English does not
    /// happen by accident.
    @Test("no localization silently ships the English prose verbatim")
    func translationsAreNotEnglishCopies() throws {
        let prose = ["Description", "Fact1", "Fact2", "Fact3"]
        let keys = species.allSpecies().flatMap { creature in
            prose.map { "Encyclopedia.Species.\(creature.id).\($0)" }
        }
        let english = try bundle(for: "en")

        for localization in Self.translations {
            let translated = try bundle(for: localization)
            for key in keys {
                guard let source = resolve(key, in: english) else { continue }
                #expect(resolve(key, in: translated) != source,
                        "\(key) in \(localization) is the English text verbatim")
            }
        }
    }

    // MARK: - Per-theme and per-status labels

    /// Section titles scale with `SpeciesTheme`, so a sixth theme silently
    /// renders a raw key as its section header until someone scrolls to it.
    ///
    /// The key is derived rather than listed, which also pins the naming
    /// convention the view's switch follows (`Encyclopedia.Section.` plus the
    /// case name, capitalized). A theme that deviates fails here, which is the
    /// right place to argue about it.
    @Test("every theme has a localized section title in every localization")
    func everyThemeHasASectionTitle() throws {
        let keys = SpeciesTheme.allCases.map {
            "Encyclopedia.Section.\(Self.pascal($0.rawValue))"
        }
        try expectResolves(keys, in: Self.localizations)
    }

    /// The locked cell is what a free user sees in place of a premium theme's
    /// roster, so it is the paywall's first surface inside the educational
    /// layer. A premium theme without one renders two raw keys to exactly the
    /// audience being asked to subscribe.
    @Test("every premium theme has a localized locked cell in every localization")
    func everyPremiumThemeHasALockedCell() throws {
        let premium = SpeciesTheme.allCases.filter(\.isPremium)
        #expect(!premium.isEmpty, "no premium themes: this guard would pass vacuously")

        let keys = premium.flatMap { theme in
            ["Title", "Subtitle"].map {
                "Encyclopedia.Locked.\(Self.pascal(theme.rawValue)).\($0)"
            }
        }
        try expectResolves(keys, in: Self.localizations)
    }

    /// Conservation status is a real IUCN assessment rather than decoration, and
    /// it scales with the enum rather than with the catalog. Every case needs a
    /// label whether or not a species currently carries it, because the case
    /// that no species uses today is the one that ships unnoticed tomorrow.
    @Test("every conservation status has a localized label in every localization")
    func everyConservationStatusHasALabel() throws {
        let keys = ConservationStatus.allCases.map {
            "Encyclopedia.Conservation.\(Self.pascal($0.rawValue))"
        }
        try expectResolves(keys, in: Self.localizations)
    }

    // MARK: - Bundle

    /// The cheapest failure to misread: if a localization did not make it into
    /// the bundle at all, every other test here fails at once with a confusing
    /// per-key message. This one says what actually went wrong.
    @Test("all nine localizations ship in the Encyclopedia bundle")
    func allLocalizationsShip() throws {
        for localization in Self.localizations {
            _ = try bundle(for: localization)
        }
    }

    private static func pascal(_ rawValue: String) -> String {
        guard let first = rawValue.first else { return rawValue }
        return first.uppercased() + rawValue.dropFirst()
    }
}
