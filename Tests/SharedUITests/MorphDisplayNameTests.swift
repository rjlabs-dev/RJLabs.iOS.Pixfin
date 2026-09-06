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
/// the raw key and the offer sheet shows "Morph.shubunkin.Name" where the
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

    /// v1 sells morphs only for the free species, and that is a cost decision
    /// as much as a product one: a morph is roughly 620KB per growth stage, so
    /// the whole 32-species catalog would be another `CreatureArt` and an
    /// on-demand-resources project rather than a bundle feature.
    @Test("the v1 morph roster stays on the free species")
    func rosterIsFreeSpeciesOnly() {
        let species = BundledSpeciesRepository()
        for variant in BundledVariantRepository().allVariants() {
            guard let owner = species.species(id: variant.speciesID) else { continue }
            #expect(
                !owner.theme.isPremium,
                "\(variant.id) is on premium species \(owner.id); the v1 roster is free-species only."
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
}
