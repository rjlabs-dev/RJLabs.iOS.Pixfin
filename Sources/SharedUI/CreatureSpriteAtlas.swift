import Models
import UIKit

/// Resolves a `Species` (optionally at a specific `GrowthStage`) to its
/// rendered sprite, sourced from `CreatureArt`'s `Assets.xcassets`.
public enum CreatureSpriteAtlas {

    /// Real per-species, per-stage sprite from `CreatureArt`'s asset catalog,
    /// for the SpriteKit tank scene (which needs a `UIImage`/`SKTexture`,
    /// not a SwiftUI `Image`).
    ///
    /// The asset name follows the creature image-naming convention
    /// (`Species.assetName(_:variant:)`): `"<id>-<stage.id>"` — e.g. `gulper-eel` +
    /// `sub-adult` → `gulper-eel-sub-adult` — resolved against `CreatureArt`'s
    /// bundle. The name is a pure function of the stable `species.id` +
    /// `stage.id`, so a `Species` snapshotted by-value into a persisted `Tank`
    /// always resolves identically.
    ///
    /// Returns `nil` when the imageset hasn't shipped yet, and always on
    /// watchOS, which does not link `CreatureArt` - the caller falls back to
    /// the species' `symbolPlaceholder` SF Symbol so the scene still renders.
    /// `variantID` selects a purchased colour morph, falling back to the
    /// canonical sprite when that morph's imageset has not shipped.
    public static func spriteImage(
        for species: Species,
        stage: GrowthStage,
        variantID: String? = nil
    ) -> UIImage? {
        species.uiImage(.stage(stage), variant: variantID)
    }
}
