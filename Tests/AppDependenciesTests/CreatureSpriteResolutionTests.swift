#if canImport(UIKit)
import Models
import SharedUI
import Testing

@testable import AppDependencies

/// Cross-module regression guard: every species in the bundled catalog must
/// resolve a non-nil image for *every* growth stage, and for its hero card,
/// via `SharedUI`'s resolver.
///
/// The SharedUI-only resolver test uses hand-built `Species` fixtures, so it
/// can't see repository-side gaps. This one drives the real
/// `BundledSpeciesRepository`. Asset names derive purely from `Species.id` and
/// `GrowthStage.id` (both kebab-case, used verbatim), so a renamed bundled
/// stage id or a missing/misnamed imageset (e.g. the earlier octopus /
/// gulper-eel terminal `*-mature` vs `*-adult` misnaming) makes resolution
/// return nil and fails here.
///
/// **This used to run against a hand-kept list of "shipped" ids**, with the
/// complement kept a second time in the source target as
/// `MockGalleryRepository.unillustratedSpeciesIDs` and a third test asserting
/// the two partitioned the catalog. That shape existed only because some
/// species had no art and would have failed by design rather than by
/// regression. All 32 now ship a full stage ladder plus a hero card, so the
/// catalog itself is the list: nothing to keep in sync, nothing to forget on
/// the day a species lands, and a new species is guarded the moment it is
/// added rather than whenever someone remembers to name it here.
///
/// `.photo` is deliberately not covered. Those files live in `Encyclopedia`'s
/// own bundle rather than `SharedUI`'s, so `SharedUI`'s resolver returns nil
/// for them by design; the Encyclopedia species-detail snapshot tests are what
/// exercise that path.
@MainActor
struct CreatureSpriteResolutionTests {

    private let repository = BundledSpeciesRepository()

    @Test("every bundled species resolves a sprite for every growth stage")
    func everyBundledSpeciesResolvesEveryStage() {
        // Non-empty is asserted so a catalog that returned nothing would fail
        // loudly rather than turn the loop into a silent no-op.
        let catalog = repository.allSpecies()
        #expect(!catalog.isEmpty, "bundled catalog is empty")

        for species in catalog {
            #expect(
                !species.growthStages.isEmpty,
                "\(species.id): bundled species has no growth stages"
            )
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

    /// The hero card is the other half of the naming contract `SharedUI` can
    /// resolve, and it is the image the gallery cell, species picker and share
    /// card all reach for - a missing one is a grey glyph on a marketing
    /// surface. It went unguarded while the stage list was hand-kept.
    @Test("every bundled species resolves its hero card")
    func everyBundledSpeciesResolvesItsHeroCard() {
        let catalog = repository.allSpecies()
        #expect(!catalog.isEmpty, "bundled catalog is empty")

        for species in catalog {
            #expect(
                species.uiImage(.hero) != nil,
                """
                \(species.id): missing hero card \(species.assetName(.hero)). \
                The shipped imageset folder must match the creature \
                image-naming convention "<id>-hero".
                """
            )
        }
    }
}
#endif
