import Models
import SwiftUI

public extension Species {

    /// Asset-catalog name of this species' row tint - the colour its row is
    /// painted on the "Pick a creature" step.
    ///
    /// Derived from the id like every other per-species asset, so a new species
    /// needs a colorset and nothing else. A missed named-color lookup renders a
    /// *blank* `Color` rather than failing, so `SpeciesRowTintTests` is the only
    /// guard that these resolve.
    var rowTintColorID: String { "Species.\(id).Row" }

    /// The colour this species' picker row is painted.
    ///
    /// **Authored, not sampled from the art, and that is a measured decision
    /// rather than a shortcut.** Sampling each hero's dominant hue was tried
    /// first and does not work: the catalog is warm-toned cartoon animals, so
    /// within a theme the hues collapse onto each other - goldfish 28°, guppy
    /// 27°, betta 8°, which is the free tier's entire roster on one colour.
    /// Every theme had a pair under 1.5° apart. The complement collapses too,
    /// because complementing a cluster gives you a cluster.
    ///
    /// So the tint is a **tag colour**: it identifies the row, it does not
    /// describe the animal. Three rules produce it, and each is doing work:
    ///
    /// 1. **An even hue ring per theme**, so no two rows on one screen can be
    ///    close - the tightest pair in the app is 45° apart (Amazon, which has
    ///    eight species to fit).
    /// 2. **The ring is rotated so each creature lands away from its own
    ///    colour.** Without this the goldfish drew an orange row and vanished
    ///    into it; every species now sits at least 44° from its own dominant
    ///    hue, and most far further.
    /// 3. **Equal luminance at a low fixed saturation.** All 32 solve to the
    ///    same relative luminance, landing in a 0.52 to 0.60 band, so the list
    ///    reads as one set rather than a ladder. Saturation is deliberately low:
    ///    these are pale tints seen *through* a wash, so the hue does the
    ///    identifying and the chroma only has to be enough to tell 45° apart.
    ///
    /// **The Light and Dark variants are deliberately identical.** A tag colour
    /// that inverts with the appearance stops being an identity - the goldfish
    /// row should be the same colour whenever you meet it. The row still gets
    /// darker in Dark mode, because the tint is washed over glass and the water
    /// underneath darkens; what stays fixed is the hue, which is the part
    /// carrying the identity.
    var rowTint: Color { Color(rowTintColorID, bundle: .module) }

    /// How strongly `rowTint` is washed over the row's glass.
    ///
    /// A wash, never a fill. The whole new-tank flow is built on water the user
    /// can see moving, and an opaque row is a hole punched in it - so this is
    /// set for how much scene still reads through, not for how saturated the
    /// colour looks.
    ///
    /// **It is not what governs the row's contrast, which is worth stating
    /// because it looks like it should be.** Measured across every real
    /// theme-and-journey pairing in both appearances, the worst case for the
    /// row's label is **2.31:1 with no tint at all** - `moonlit-reef` in Light
    /// mode, whose gradient opens bright while `SceneOverlay` classifies the
    /// journey as dark and so puts white text on it. Adding this wash moves that
    /// by roughly a tenth of a point at any strength between 0.3 and 0.7. The
    /// water sets the floor; the tint is noise against it. That 2.31:1 is a
    /// pre-existing condition on every over-water row in the flow and wants
    /// fixing on `SceneOverlay.brightInLightJourneyIDs`, not here.
    static let rowTintOpacity: Double = 0.5
}
