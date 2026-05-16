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
    /// Naming contract — STACK.md §5.3.1:
    /// `"\(species.imageAssetName)-\(stage.id, underscores stripped)"`,
    /// resolved against `SharedUI`'s `Bundle.module`. `imageAssetName` is
    /// the per-species asset prefix and may differ from `species.id`
    /// (e.g. species `betta` → `siamese-fighting-fish`). Underscores are
    /// stripped from the stage id (`sub_adult` → `subadult`).
    ///
    /// Returns `nil` when the species declares no `imageAssetName`, or the
    /// imageset hasn't shipped yet — the caller falls back to the species'
    /// `symbolPlaceholder` SF Symbol so the scene still renders.
    public static func spriteImage(for species: Species, stage: GrowthStage) -> UIImage? {
        // `imageAssetName` is the canonical prefix, but a `Tank` persisted
        // before that field shipped decodes it as `nil` (a `Species` value
        // is snapshotted by-value into the Tank, and the synthesized
        // `Codable` treats the absent optional key as `nil`). Fall back to
        // the stable `species.id`, which equals the asset-folder prefix for
        // every species whose folder name doesn't diverge from its id
        // (goldfish, guppy, octopus, …). Species with a divergent folder
        // (betta → "siamese-fighting-fish", gulperEel → "gulper-eel") carry
        // a non-nil `imageAssetName` in fresh snapshots, so the explicit
        // value still wins there once a tank is recreated post-field.
        let prefix = species.imageAssetName ?? species.id
        let token = stage.id.replacingOccurrences(of: "_", with: "")
        return UIImage(named: "\(prefix)-\(token)", in: .module, compatibleWith: nil)
    }
}
