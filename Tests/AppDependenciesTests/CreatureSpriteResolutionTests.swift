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
    /// This is **all fourteen marine species plus the freshwater crab,
    /// Japanese pond turtle, Genji firefly, giant salamander, and silver
    /// arowana** — every stage plus the hero card. The list previously named
    /// only three, which left the other eleven marine species' imageset names
    /// unguarded long after they shipped; each one here was checked to resolve
    /// every stage before being added.
    ///
    /// **Satoyama's three remaining and Amazon's five art-less species are
    /// deliberately absent**: their art is still outstanding, so they render
    /// through `symbolPlaceholder` and would fail this guard by design rather
    /// than by regression. Add each one here as its folder lands — that is
    /// exactly when this test starts protecting the `<id>-<stage.id>` naming
    /// contract for it, and the contract is easy to get wrong on ids like
    /// `gilled-larva`, `mussel-embryo` and `head-gland-larva`.
    ///
    /// The angelfish is listed under Amazon now rather than Tropical Reef. Only
    /// its `theme` moved; the id, the ladder and every shipped imageset are
    /// untouched, which is the whole reason that correction was safe to make.
    static let shippedSpeciesIDs: Set<String> = [
        // Freshwater
        "goldfish", "betta", "guppy",
        // Satoyama
        "freshwater-crab", "japanese-pond-turtle", "genji-firefly",
        "giant-salamander",
        // Tropical Reef
        "clownfish", "blue-tang", "seahorse", "octopus", "snowflake-moray",
        // Deep Sea
        "anglerfish", "viperfish", "gulper-eel", "jellyfish", "giant-squid",
        "blobfish",
        // Amazon
        "angelfish", "river-dolphin", "silver-arowana",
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

    /// The same fact — which species have sprites — is written down twice: as
    /// this positive list, and as `MockGalleryRepository.unillustratedSpeciesIDs`
    /// in the source target, which `illustratedSeed` filters on. Neither can
    /// simply ask the resolver: the seed lives in `AppDependencies`, and
    /// `Species.image(_:)` lives in its *sibling* `SharedUI`, so a hand-kept
    /// list is what is available there.
    ///
    /// Two lists of one fact drift. This is the thing that stops them: they must
    /// be disjoint and must together account for the whole catalog, so shipping
    /// art without updating both fails here rather than quietly leaving a grey
    /// glyph on a marketing card.
    @Test("the shipped and unillustrated species lists partition the catalog")
    func spriteListsPartitionTheCatalog() {
        let all = Set(BundledSpeciesRepository().allSpecies().map(\.id))
        let unillustrated = MockGalleryRepository.unillustratedSpeciesIDs

        #expect(Self.shippedSpeciesIDs.isDisjoint(with: unillustrated),
                "a species cannot be both shipped and unillustrated")
        #expect(Self.shippedSpeciesIDs.union(unillustrated) == all,
                "unaccounted species: \(all.symmetricDifference(Self.shippedSpeciesIDs.union(unillustrated)))")
    }
}
#endif
