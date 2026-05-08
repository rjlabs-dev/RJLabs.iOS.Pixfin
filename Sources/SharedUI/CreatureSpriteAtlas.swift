import Models
import SwiftUI

/// Resolves a `Species` to a renderable `Image` for cell-level use.
///
/// v1.0 returns the species' `symbolPlaceholder` SF Symbol unconditionally —
/// real pixel-art atlases ship in a later pass once species sprites are
/// duplicated/moved into `SharedUI/Resources/Assets.xcassets`. The
/// `species.imageAssetName` branch is intentionally not consulted here:
/// today the only species imagesets live in Encyclopedia's bundle, which
/// `Bundle.module` of SharedUI can't reach. SF Symbols dodge the bundle
/// resolution problem entirely and keep snapshot tests stable without
/// shipping placeholder PNGs.
public enum CreatureSpriteAtlas {

    public static func image(for species: Species) -> Image {
        Image(systemName: species.symbolPlaceholder)
    }
}
