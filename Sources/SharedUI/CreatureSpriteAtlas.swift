import Models
import SwiftUI
import UIKit

/// Resolves a `Species` (optionally at a specific `GrowthStage`) to its
/// rendered sprite, sourced from `SharedUI`'s `Assets.xcassets`.
public enum CreatureSpriteAtlas {

    /// Cell-level SwiftUI image for the gallery. **Unchanged on purpose:**
    /// still returns the species' `symbolPlaceholder` SF Symbol so Gallery
    /// snapshot tests stay stable. Switching the gallery to real sprites is
    /// a separate pass that must refresh reference snapshots — out of scope
    /// for the live tank-scene wiring.
    public static func image(for species: Species) -> Image {
        Image(systemName: species.symbolPlaceholder)
    }

    /// Real per-species, per-stage sprite from `SharedUI`'s asset catalog,
    /// for the SpriteKit tank scene (which needs a `UIImage`/`SKTexture`,
    /// not a SwiftUI `Image`).
    ///
    /// The asset name follows the creature image-naming convention
    /// (`Species.assetName(_:)`): `"<id>-<stage.id>"` — e.g. `gulper-eel` +
    /// `sub-adult` → `gulper-eel-sub-adult` — resolved against `SharedUI`'s
    /// `Bundle.module`. The name is a pure function of the stable
    /// `species.id` + `stage.id`, so a `Species` snapshotted by-value into a
    /// persisted `Tank` always resolves identically.
    ///
    /// Returns `nil` when the imageset hasn't shipped yet — the caller
    /// falls back to the species' `symbolPlaceholder` SF Symbol so the
    /// scene still renders.
    public static func spriteImage(for species: Species, stage: GrowthStage) -> UIImage? {
        species.uiImage(.stage(stage))
    }
}
