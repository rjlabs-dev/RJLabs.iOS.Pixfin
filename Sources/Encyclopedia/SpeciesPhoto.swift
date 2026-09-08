import Models
import SharedUI
import UIKit

extension Species {

    /// The real-world educational photograph shown on the Encyclopedia species
    /// detail screen. The `<id>-photo` imagesets live in THIS target's bundle
    /// (not SharedUI) so the watch / widget / complication — which link SharedUI
    /// for stage sprites but never show photos — don't bundle the ~15MB of
    /// photo imagery. Resolved by the same `<id>-photo` name SharedUI builds via
    /// `assetName(.photo)`, just against Encyclopedia's `Bundle.module`. Returns
    /// `nil` when the photo hasn't shipped, so the caller falls back to the
    /// species' SF Symbol — mirroring `Species.image(_:)` in SharedUI.
    ///
    /// Handed back as a `UIImage` rather than a `SwiftUI.Image` because the
    /// detail screen has to read the photo's pixel width: these are 1448 px
    /// across and the screen draws them full-bleed, so on a wide canvas the
    /// layout needs to know when it is asking for more pixels than exist.
    func encyclopediaPhotoImage() -> UIImage? {
        UIImage(named: assetName(.photo), in: .module, with: nil)
    }
}

extension Species {

    /// The real-world photograph for one of this species' colour morphs -
    /// `goldfish-shubunkin-photo`, built by the same `assetName(.photo,
    /// variant:)` the sprite names come from, resolved against this target's
    /// bundle like the species photo above.
    ///
    /// Deliberately does **not** fall back to the species photo, where
    /// `Species.uiImage(_:variant:)` does fall back for sprites. A sprite falls
    /// back because a half-delivered morph should still look like the animal;
    /// a photograph cannot, because the species photo is a picture of a
    /// *different* variety - an orange common goldfish standing in for a Black
    /// Moor contradicts the page it would be heading.
    ///
    /// `nil` sends the caller to the morph's own terminal-stage sprite, which
    /// is guaranteed to exist (the whole morph is gated on
    /// `resolvesEveryStage`) and is unambiguously this variety. So the morph
    /// photographs can land later as a pure asset commit, exactly as the
    /// sprites did.
    func encyclopediaPhotoImage(variant: String) -> UIImage? {
        UIImage(named: assetName(.photo, variant: variant), in: .module, with: nil)
    }
}
