import AppDependencies
import Foundation
import Models
import Testing

@testable import SharedUI

/// Every bundled colour morph must have `Morph.<id>.Name` and
/// `Morph.<id>.Blurb` in SharedUI's catalog.
///
/// Same hazard as `Species.<id>.Name`, which is why this mirrors that test:
/// a missing key has **no fallback**, so `Text(LocalizedStringKey(...))` draws
/// the raw key and the morph sheet shows "Morph.shubunkin.Name" where the
/// morph's name belongs. And unlike a sprite, nothing else degrades first -
/// a morph whose art has not shipped is simply not offered, but a morph whose
/// *name* is missing is offered and reads as broken.
///
/// It iterates the bundled catalog rather than a written-down list, so it
/// cannot go stale against the roster the way a hand-kept array would.
struct MorphDisplayNameTests {

    /// Two different sentinel defaults rather than a comparison against any
    /// fallback: `localizedString(forKey:value:table:)` hands back `value` when
    /// the key is missing, so two lookups agree only when a real string
    /// answered both.
    private func hasLocalizedString(forKey key: String) -> Bool {
        let a = Bundle.module.localizedString(forKey: key, value: "\u{1}sentinel-a", table: nil)
        let b = Bundle.module.localizedString(forKey: key, value: "\u{1}sentinel-b", table: nil)
        return a == b
    }

    @Test("every bundled morph resolves a display name")
    func everyMorphHasADisplayName() {
        let all = BundledVariantRepository().allVariants()
        #expect(!all.isEmpty)

        for variant in all {
            #expect(
                hasLocalizedString(forKey: variant.displayNameKey),
                """
                \(variant.id): no "\(variant.displayNameKey)" in \
                SharedUI/Resources/Localizable.xcstrings. Without it the offer \
                sheet and the roster row draw the raw key.
                """
            )
        }
    }

    @Test("every bundled morph resolves a blurb")
    func everyMorphHasABlurb() {
        for variant in BundledVariantRepository().allVariants() {
            #expect(
                hasLocalizedString(forKey: variant.blurbKey),
                "\(variant.id): no \"\(variant.blurbKey)\" in SharedUI's catalog."
            )
        }
    }

    /// The provenance line is how the sheet conveys rarity without a tier, and
    /// the three facts are what make the morph worth reading about rather than
    /// just looking at. Both draw the raw key when absent, exactly as the name
    /// does.
    @Test("every bundled morph resolves a provenance line")
    func everyMorphHasAnOrigin() {
        for variant in BundledVariantRepository().allVariants() {
            #expect(
                hasLocalizedString(forKey: variant.originKey),
                "\(variant.id): no \"\(variant.originKey)\" in SharedUI's catalog."
            )
        }
    }

    @Test("every bundled morph resolves all three facts")
    func everyMorphHasThreeFacts() {
        for variant in BundledVariantRepository().allVariants() {
            for index in 1...CreatureVariant.factCount {
                #expect(
                    hasLocalizedString(forKey: variant.factKey(index)),
                    "\(variant.id): no \"\(variant.factKey(index))\" in SharedUI's catalog."
                )
            }
        }
    }

    @Test("the sentinel probe reports a genuinely absent key as missing")
    func probeDetectsAMissingKey() {
        #expect(!hasLocalizedString(forKey: "Morph.not-a-morph.Name"))
    }

    /// A variant naming a species that is not in the catalog would silently
    /// never be offered - `variants(forSpeciesID:)` would simply never match -
    /// so it would look like art that had not shipped rather than like a typo.
    @Test("every bundled morph belongs to a real species")
    func everyMorphMapsToASpecies() {
        let speciesIDs = Set(BundledSpeciesRepository().allSpecies().map(\.id))
        for variant in BundledVariantRepository().allVariants() {
            #expect(
                speciesIDs.contains(variant.speciesID),
                "\(variant.id) names species \"\(variant.speciesID)\", which is not in the catalog."
            )
        }
    }

    /// v1 carries morphs only for the three Freshwater species - the ones that
    /// were the free tier's - and that is a cost decision as much as a product
    /// one: a morph is roughly 620KB per growth stage, so the whole 32-species
    /// catalog would be another `CreatureArt` and an on-demand-resources project
    /// rather than a bundle feature.
    @Test("the v1 morph roster stays on the Freshwater species")
    func rosterIsFreshwaterOnly() {
        let species = BundledSpeciesRepository()
        for variant in BundledVariantRepository().allVariants() {
            guard let owner = species.species(id: variant.speciesID) else { continue }
            #expect(
                owner.theme == .freshwater,
                "\(variant.id) is on \(owner.id), outside Freshwater; the v1 roster is Freshwater only."
            )
        }
    }

    /// Morph ids are **globally** unique, not unique per species, because
    /// `Morph.<id>.Name` carries no species segment. Two species reusing one id
    /// would share a name and a blurb, and the collision would look like a
    /// translation mistake rather than a catalog one.
    @Test("morph ids are unique across the whole catalog")
    func morphIDsAreGloballyUnique() {
        let ids = BundledVariantRepository().allVariants().map(\.id)
        #expect(ids.count == Set(ids).count)
    }

    /// The sheet opens on the first entry and shows a selector only when there
    /// is a second, so a species offering exactly one morph is a real shape -
    /// but an *offered* species with none would be a row that opens an empty
    /// sheet. Every species named by the roster has to come back through the
    /// lookup the offer actually uses.
    @Test("every morph is reachable through its species' lookup")
    func everyMorphIsReachableBySpecies() {
        let repository = BundledVariantRepository()
        for variant in repository.allVariants() {
            let offered = repository.variants(forSpeciesID: variant.speciesID)
            #expect(
                offered.contains(variant),
                "\(variant.id) is in the catalog but not returned for species \(variant.speciesID)."
            )
        }
    }

    // MARK: - Translations

    /// The nine shipped localizations, mirroring `EncyclopediaContentTests`.
    private static let localizations = [
        "en", "de", "es", "fr", "it", "ja", "pt", "zh-Hans", "zh-Hant",
    ]

    /// Every key a morph can be asked for. The morph sheet renders all six; the
    /// Encyclopedia's varieties list renders the first three.
    private static func keys(for variant: CreatureVariant) -> [String] {
        [variant.displayNameKey, variant.blurbKey, variant.originKey]
            + (1...CreatureVariant.factCount).map(variant.factKey)
    }

    /// `Morph.<id>.Description` is the one optional key: where it is absent the
    /// species page falls back to the morph's blurb, so a morph without one is
    /// a shape the app handles rather than a defect. A morph with one in
    /// English and not in German is not - that renders the raw key on a screen
    /// the English reader saw prose on. So this asserts all-or-nothing per
    /// morph, where the test below asserts presence.
    @Test("a morph that has encyclopedia prose has it in every localization")
    func morphProseIsAllOrNothing() throws {
        let sentinel = "\u{1}pixfin.missing"
        for variant in BundledVariantRepository().allVariants() {
            var localizationsWithProse: [String] = []
            for localization in Self.localizations {
                let path = try #require(Bundle.module.path(forResource: localization, ofType: "lproj"))
                let localized = try #require(Bundle(path: path))
                let value = localized.localizedString(
                    forKey: variant.descriptionKey,
                    value: sentinel,
                    table: nil
                )
                if value != sentinel, value != variant.descriptionKey, !value.isEmpty {
                    localizationsWithProse.append(localization)
                }
            }
            #expect(
                localizationsWithProse.isEmpty
                    || localizationsWithProse.count == Self.localizations.count,
                """
                \(variant.id): \(variant.descriptionKey) resolves in \
                \(localizationsWithProse) but not the rest. Write it everywhere \
                or nowhere - a partial one draws the raw key.
                """
            )
        }
    }

    /// The tests above prove a key exists. They cannot prove it was
    /// *translated*, because they resolve through the default bundle and so
    /// only ever ask English - and an untranslated key has the same no-fallback
    /// hazard as a missing one, drawing itself on screen rather than degrading.
    ///
    /// That got sharper when the Encyclopedia grew a varieties list: a morph's
    /// name, provenance and description are no longer only on a sheet somebody
    /// opens deliberately, they are on the species page, which is the app's
    /// educational surface and the one place raw keys would be least excusable.
    ///
    /// Iterates the catalog rather than naming morphs, so a tenth is covered
    /// the moment it exists.
    @Test("every morph's copy is translated into all nine localizations")
    func everyMorphIsTranslatedEverywhere() throws {
        // Not a plausible string: `localizedString(forKey:value:)` hands this
        // straight back when the key is absent, which is the only signal it
        // gives - it neither throws nor returns nil.
        let sentinel = "\u{1}pixfin.missing"
        let variants = BundledVariantRepository().allVariants()
        #expect(!variants.isEmpty)

        for localization in Self.localizations {
            let path = try #require(
                Bundle.module.path(forResource: localization, ofType: "lproj"),
                "\(localization).lproj is not in the SharedUI bundle: the localization did not ship"
            )
            let localized = try #require(Bundle(path: path))
            for variant in variants {
                for key in Self.keys(for: variant) {
                    let value = localized.localizedString(forKey: key, value: sentinel, table: nil)
                    // Key-echo and empty both count as absent: each renders as
                    // the raw key or as nothing, which is the defect either way.
                    #expect(
                        value != sentinel && value != key && !value.isEmpty,
                        "\(key) is missing from \(localization)"
                    )
                }
            }
        }
    }
}
