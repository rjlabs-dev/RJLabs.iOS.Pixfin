import AppDependencies
import Foundation
import Models
import Testing
import UIKit

@testable import SharedUI

/// Asset naming and resolution for colour morphs.
///
/// These stay green both before and after the morph art ships: they assert the
/// *mechanism* (how a name is composed, what happens when an imageset is
/// absent) rather than which morphs currently have sprites on disk. Asserting
/// the latter would be a hand-kept list of what is in the catalog, which is the
/// thing this project explicitly does not do.
struct CreatureVariantAssetTests {

    private static let goldfish = BundledSpeciesRepository().species(id: "goldfish")!
    private static var mature: GrowthStage { goldfish.growthStages.last! }

    // MARK: - Naming

    @Test("a variant becomes an infix between the species and the stage")
    func variantAssetNames() {
        #expect(Self.goldfish.assetName(.stage(Self.mature), variant: "shubunkin")
                == "goldfish-shubunkin-mature")
        #expect(Self.goldfish.assetName(.hero, variant: "shubunkin")
                == "goldfish-shubunkin-hero")
    }

    /// The canonical names must not move. Around twenty call sites resolve art
    /// without a variant, and every one of those imagesets is already on disk
    /// under its current name.
    @Test("no variant leaves every canonical name exactly as it was")
    func canonicalAssetNamesAreUnchanged() {
        #expect(Self.goldfish.assetName(.stage(Self.mature)) == "goldfish-mature")
        #expect(Self.goldfish.assetName(.hero) == "goldfish-hero")
        #expect(Self.goldfish.assetName(.photo) == "goldfish-photo")
    }

    // MARK: - Resolution

    /// A missing variant imageset falls back to the **canonical sprite**, not to
    /// nil and so not to the SF Symbol. A half-delivered morph should look like
    /// the species rather than like missing art.
    @Test("an absent variant imageset resolves the canonical sprite")
    func absentVariantFallsBackToCanonical() {
        let canonical = Self.goldfish.uiImage(.stage(Self.mature))
        let withNonsenseVariant = Self.goldfish.uiImage(
            .stage(Self.mature),
            variant: "not-a-real-morph"
        )
        #expect(canonical != nil, "the goldfish's shipped art should resolve")
        #expect(withNonsenseVariant != nil, "an absent variant falls back, never to nil")
        // Compared by rendered bytes rather than by `===`. `UIImage(named:in:with:)`
        // promises nothing about vending the same instance twice, and in practice
        // it does not - two lookups of the identical name from the identical
        // bundle come back as different objects wrapping the same asset. An
        // identity check therefore asserts a caching detail rather than the
        // fallback, and fails on a build where the cache happens to miss. Same
        // pixels is what "resolves the canonical sprite" actually means.
        #expect(withNonsenseVariant?.pngData() == canonical?.pngData())
    }

    /// The gate the offer is conditioned on. It must probe the variant name
    /// directly rather than going through `uiImage`, which falls back and would
    /// therefore report every variant as complete.
    @Test("resolvesEveryStage is false for a variant with no art")
    func gateRejectsAbsentArt() {
        #expect(!Self.goldfish.resolvesEveryStage(variant: "not-a-real-morph"))
    }

    // MARK: - Sprite key

    /// The widget and the watch both dedupe their sprite writes on this string,
    /// so a key that ignored the morph would produce no write at all for a user
    /// whose previous tank was the same species at the same stage - and the
    /// home screen and the wrist would keep drawing the un-morphed creature.
    @Test("the sprite key carries the variant, and a morph key differs from the canonical one")
    func spriteKeyIncludesVariant() {
        let canonical = CreatureSpriteKey.make(speciesID: "goldfish", stageID: "mature")
        let morph = CreatureSpriteKey.make(
            speciesID: "goldfish",
            stageID: "mature",
            variantID: "shubunkin"
        )
        #expect(morph == "goldfish-shubunkin-mature")
        #expect(morph != canonical)
    }

    /// These exact strings are the App Group cache keys already on shipped
    /// devices. A canonical creature's sprite must not be invalidated by this
    /// key gaining a third component.
    @Test("a nil variant produces exactly the key it always did")
    func canonicalSpriteKeyIsUnchanged() {
        #expect(CreatureSpriteKey.make(speciesID: "goldfish", stageID: "fry") == "goldfish-fry")
        #expect(CreatureSpriteKey.make(speciesID: "gulper-eel", stageID: "sub-adult")
                == "gulper-eel-sub-adult")
    }

    /// The key is deliberately the same string `assetName(.stage(_:variant:))`
    /// builds, so the key a phone stamps on a transfer is the asset name the
    /// art was resolved from.
    @Test("the sprite key and the asset name agree, with and without a variant")
    func spriteKeyMatchesAssetName() {
        #expect(
            CreatureSpriteKey.make(species: Self.goldfish, stage: Self.mature)
                == Self.goldfish.assetName(.stage(Self.mature))
        )
        #expect(
            CreatureSpriteKey.make(species: Self.goldfish, stage: Self.mature, variantID: "shubunkin")
                == Self.goldfish.assetName(.stage(Self.mature), variant: "shubunkin")
        )
    }
}
