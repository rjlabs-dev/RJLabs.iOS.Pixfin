import Models
import SharedUI
import SwiftUI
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
    func encyclopediaPhoto() -> Image? {
        UIImage(named: assetName(.photo), in: .module, with: nil)
            .map(Image.init(uiImage:))
    }
}
