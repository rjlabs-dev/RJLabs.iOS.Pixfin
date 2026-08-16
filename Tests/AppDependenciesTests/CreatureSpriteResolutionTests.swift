#if canImport(UIKit)
import Models
import SharedUI
import Testing

@testable import AppDependencies

/// Cross-module regression guard: every **bundled** species whose sprite
/// folder has shipped must resolve a non-nil sprite for *every* growth
/// stage via `CreatureSpriteAtlas`.
///
/// The SharedUI-only resolver test uses hand-built `Species` fixtures, so
/// it can't see repository-side gaps. This one drives the real
/// `BundledSpeciesRepository`. Asset names derive purely from `Species.id`
/// and `GrowthStage.id` (both kebab-case, used verbatim), so a renamed
/// bundled stage id or a missing/misnamed shipped imageset (e.g. the
/// earlier octopus/gulper-eel terminal `*-mature` vs `*-adult` misnaming)
/// makes resolution return nil and fails here.
@MainActor
struct CreatureSpriteResolutionTests {

    /// Bundled-species ids whose `Assets.xcassets` sprite folders have
    /// shipped under `SharedUI`. Extend as new species sprites land.
    ///
    /// This is **all fourteen marine species** — every stage plus the hero
    /// card. The list previously named only three, which left the other
    /// eleven's imageset names unguarded long after they shipped; each one
    /// here was checked to resolve every stage before being added.
    ///
    /// **Satoyama's seven are deliberately absent**: their art is still
    /// outstanding, so they render through `symbolPlaceholder` and would fail
    /// this guard by design rather than by regression. Add each one here as
    /// its folder lands — that is exactly when this test starts protecting the
    /// `<id>-<stage.id>` naming contract for it, and the contract is easy to
    /// get wrong on ids like `gilled-larva` and `mussel-embryo`.
    static let shippedSpeciesIDs: Set<String> = [
        // Freshwater
        "goldfish", "betta", "guppy",
        // Tropical Reef
        "clownfish", "blue-tang", "angelfish", "seahorse", "octopus", "snowflake-moray",
        // Deep Sea
        "anglerfish", "viperfish", "gulper-eel", "jellyfish", "giant-squid",
    ]

    @Test("every shipped bundled species resolves a sprite for every growth stage")
    func shippedBundledSpeciesResolveEveryStage() {
        let shipped = BundledSpeciesRepository().allSpecies()
            .filter { Self.shippedSpeciesIDs.contains($0.id) }

        // Guards against the shipped-id list drifting out of sync with the
        // bundled catalog (a renamed/removed species id would silently
        // shrink the loop to a no-op otherwise).
        #expect(
            shipped.count == Self.shippedSpeciesIDs.count,
            "Shipped-id list is stale vs the bundled catalog: found \(shipped.map(\.id))"
        )

        for species in shipped {
            for stage in species.growthStages {
                let sprite = CreatureSpriteAtlas.spriteImage(for: species, stage: stage)
                #expect(
                    sprite != nil,
                    """
                    \(species.id): missing sprite \
                    \(species.assetName(.stage(stage))). The shipped imageset \
                    folder must match the creature image-naming convention \
                    "<id>-<stage.id>".
                    """
                )
            }
        }
    }
}
#endif
