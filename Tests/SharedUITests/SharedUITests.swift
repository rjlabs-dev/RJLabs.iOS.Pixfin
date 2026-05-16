#if canImport(UIKit)
import Models
import Testing

@testable import SharedUI

/// Regression guard for the `CreatureSpriteAtlas` asset-name contract:
/// `"\(species.imageAssetName)-\(stage.id, underscores stripped)"` must
/// resolve to a real imageset in `SharedUI`'s `Bundle.module` for every
/// growth stage of every species whose sprite folder has shipped.
///
/// This existed because the octopus and gulper-eel **terminal** imagesets
/// were misnamed `*-mature` while those species are semelparous — their
/// terminal `GrowthStage.id` is `adult`, so the resolver looked up
/// `octopus-adult` / `gulper-eel-adult`, found nothing, and the tank scene
/// silently fell back to the SF Symbol placeholder. Per-species×per-stage
/// resolution had zero test coverage, so nothing caught the typo.
@MainActor
struct CreatureSpriteAtlasTests {

    /// Species whose sprite folders have shipped under
    /// `SharedUI/Resources/Assets.xcassets`, paired with the exact
    /// `imageAssetName` prefix and the real `GrowthStage.id` list. Add a
    /// row here when a new species's imagesets land.
    static let shipped: [Species] = [
        Species(
            id: "goldfish",
            theme: .freshwater,
            scientificName: "Carassius auratus",
            conservationStatus: .leastConcern,
            growthStages: [
                GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
                GrowthStage(id: "fry",       nameKey: "GrowthStage.Fry"),
                GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
                GrowthStage(id: "sub_adult", nameKey: "GrowthStage.SubAdult"),
                GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
            ],
            symbolPlaceholder: "fish.fill",
            imageAssetName: "goldfish"
        ),
        // Semelparous — terminal stage is `adult`, NOT `mature`. The
        // imageset must be `octopus-adult`, which is what the rename fixed.
        Species(
            id: "octopus",
            theme: .tropicalReef,
            scientificName: "Octopus vulgaris",
            conservationStatus: .leastConcern,
            growthStages: [
                GrowthStage(id: "paralarva", nameKey: "GrowthStage.Paralarva"),
                GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
                GrowthStage(id: "adult",     nameKey: "GrowthStage.Adult"),
            ],
            symbolPlaceholder: "circle.hexagongrid.fill",
            imageAssetName: "octopus"
        ),
        // Semelparous — terminal stage is `adult`. Folder prefix diverges
        // from a bare id, so `imageAssetName` is explicit (`gulper-eel`).
        Species(
            id: "gulperEel",
            theme: .deepSea,
            scientificName: "Eurypharynx pelecanoides",
            conservationStatus: .leastConcern,
            growthStages: [
                GrowthStage(id: "leptocephalus", nameKey: "GrowthStage.Leptocephalus"),
                GrowthStage(id: "juvenile",      nameKey: "GrowthStage.Juvenile"),
                GrowthStage(id: "adult",         nameKey: "GrowthStage.Adult"),
            ],
            symbolPlaceholder: "fish.fill",
            imageAssetName: "gulper-eel"
        ),
    ]

    @Test("every shipped species resolves a non-nil sprite for every growth stage")
    func shippedSpeciesResolveEveryStage() {
        for species in Self.shipped {
            for stage in species.growthStages {
                let sprite = CreatureSpriteAtlas.spriteImage(for: species, stage: stage)
                #expect(
                    sprite != nil,
                    """
                    Missing sprite for \(species.imageAssetName ?? species.id)-\
                    \(stage.id.replacingOccurrences(of: "_", with: "")) — the \
                    imageset must be named to match the resolver contract \
                    "{imageAssetName}-{stage.id, underscores stripped}".
                    """
                )
            }
        }
    }
}
#endif
