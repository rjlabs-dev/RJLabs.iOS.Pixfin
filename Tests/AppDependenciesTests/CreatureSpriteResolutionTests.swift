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
    /// shipped under `SharedUI`. Extend as new species sprites land
    /// (betta / guppy / jellyfish / … are still on the SF-Symbol stub).
    static let shippedSpeciesIDs: Set<String> = ["goldfish", "octopus", "gulper-eel"]

    @Test("every shipped bundled species resolves a sprite for every growth stage")
    func shippedBundledSpeciesResolveEveryStage() {
        let shipped = BundledSpeciesRepository.shared.allSpecies()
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
