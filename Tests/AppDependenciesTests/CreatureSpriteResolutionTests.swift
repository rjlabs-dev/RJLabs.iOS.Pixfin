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
/// `BundledSpeciesRepository`, which is where the bug was: `gulperEel`'s
/// `id` is camelCase but its asset folder is kebab-case `gulper-eel`, and
/// the species carried no explicit `imageAssetName` — so the resolver
/// prefix fell back to the id (`gulperEel`), missed every imageset, and
/// the tank scene silently showed the SF Symbol placeholder for all
/// stages. (It would also have caught the earlier octopus/gulper-eel
/// terminal `*-mature` vs `*-adult` imageset misnaming.)
@MainActor
struct CreatureSpriteResolutionTests {

    /// Bundled-species ids whose `Assets.xcassets` sprite folders have
    /// shipped under `SharedUI`. Extend as new species sprites land
    /// (betta / guppy / jellyfish / … are still on the SF-Symbol stub).
    static let shippedSpeciesIDs: Set<String> = ["goldfish", "octopus", "gulperEel"]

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
                    \(species.id): missing sprite for prefix \
                    "\(species.imageAssetName ?? species.id)", stage "\(stage.id)". \
                    The bundled species' imageAssetName/id must match the shipped \
                    imageset folder and the "{prefix}-{stage.id, underscores \
                    stripped}" contract.
                    """
                )
            }
        }
    }
}
#endif
