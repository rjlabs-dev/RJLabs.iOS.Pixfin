import AppDependencies
import Foundation
import Models
import Testing

@testable import SharedUI

/// Every bundled species must have a `Species.<id>.Name` string in SharedUI's
/// catalog.
///
/// That key is the canonical display name: the species picker, the gallery
/// caption, the share cards, the watch and the widget all render it through
/// `displayNameText`. Unlike a sprite, a missing one has **no fallback** -
/// `Text(LocalizedStringKey(...))` draws the raw key, so a new species shows up
/// on screen as literally "Species.sea-pig.Name". Both Deep Sea additions
/// shipped that way, because the localized copy went into the Encyclopedia and
/// Tank catalogs and this third one was missed.
///
/// The Encyclopedia and Tank catalogs need no equivalent guard: those keys are
/// per-species prose that is obviously absent when it is absent. This one is a
/// single short string in a third catalog, which is exactly the kind of thing
/// that gets forgotten.
struct SpeciesDisplayNameTests {

    /// Presence is probed with two different sentinel defaults rather than by
    /// comparing against `displayName`'s title-cased fallback.
    ///
    /// `localizedString(forKey:value:table:)` hands back `value` when the key is
    /// missing, so two lookups with different sentinels agree only when a real
    /// string answered both. Comparing against the fallback instead would
    /// silently pass for any species whose English name *is* its title-cased id
    /// - "blobfish" → "Blobfish" - which is one of the two that prompted this
    /// test.
    private func hasLocalizedName(_ species: Species) -> Bool {
        let a = Bundle.module.localizedString(
            forKey: species.displayNameKey, value: "\u{1}sentinel-a", table: nil
        )
        let b = Bundle.module.localizedString(
            forKey: species.displayNameKey, value: "\u{1}sentinel-b", table: nil
        )
        return a == b
    }

    @Test("every bundled species resolves a display name from SharedUI's catalog")
    func everySpeciesHasADisplayName() {
        let all = BundledSpeciesRepository().allSpecies()
        #expect(!all.isEmpty)

        for species in all {
            #expect(
                hasLocalizedName(species),
                """
                \(species.id): no "\(species.displayNameKey)" in \
                SharedUI/Resources/Localizable.xcstrings. Without it every \
                surface that labels a species draws the raw key.
                """
            )
        }
    }

    /// The sentinel probe has to be able to fail, or the test above is a no-op
    /// that would keep passing after a refactor broke the lookup.
    @Test("the sentinel probe reports a genuinely absent key as missing")
    func probeDetectsAMissingKey() {
        let absent = Species(
            id: "not-a-species",
            theme: .freshwater,
            scientificName: "",
            conservationStatus: .dataDeficient,
            growthStages: [GrowthStage(id: "adult", nameKey: "GrowthStage.Adult")],
            symbolPlaceholder: "fish.fill"
        )
        #expect(!hasLocalizedName(absent))
    }
}
