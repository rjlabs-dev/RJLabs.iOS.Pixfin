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
