import Models
import SwiftUI
import UIKit

/// The image-asset naming convention for creatures — the single place that
/// maps a `Species` to its asset-catalog names.
///
/// `Species.id` is the only source of truth and is itself kebab-case
/// (`gulper-eel`), so the id *is* the asset prefix — no transform. Every
/// name is derived from it; there is no per-species override. One folder
/// per creature lives in `SharedUI/Resources/Assets.xcassets/<id>/`:
///
///   - `<id>-hero`      stylized card image (Encyclopedia, picker, share)
///   - `<id>-<stage>`   growth-stage sprite for the tank scene
///   - `<id>-photo`     real-world photograph (Encyclopedia)
///
/// `<stage>` is `GrowthStage.id` verbatim — stage ids are kebab-case too
/// (`sub-adult`), so they map directly with no transform. `hero` and
/// `photo` are reserved tokens — no growth-stage id uses them, so names
/// never collide.
public enum CreatureImageKind: Hashable, Sendable {
    case hero
    case photo
    case stage(GrowthStage)
}

extension Species {

    /// The species' display name — the single canonical common name shown to
    /// the user (e.g. "Giant Squid", "Moon Jellyfish", "Siamese Fighting
    /// Fish"), localized in SharedUI's catalog under `Species.<id>.Name`. Every
    /// surface that labels a species (gallery, encyclopedia, stats records, …)
    /// resolves it here so the name stays consistent and never leaks the raw
    /// kebab `id`. Falls back to the title-cased id (`giant-squid` → "Giant
    /// Squid") if a name hasn't been added yet, so a new species still reads
    /// sensibly rather than surfacing its id.
    public var displayName: String {
        let fallback = id.split(separator: "-")
            .map { String($0).capitalized }
            .joined(separator: " ")
        return Bundle.module.localizedString(forKey: "Species.\(id).Name", value: fallback, table: nil)
    }

    /// The asset-catalog name for one of this creature's images, per the
    /// project image-naming convention. Pure function of `id` (plus the
    /// stage id for `.stage`).
    public func assetName(_ kind: CreatureImageKind) -> String {
        switch kind {
        case .hero:
            return "\(id)-hero"
        case .photo:
            return "\(id)-photo"
        case .stage(let stage):
            return "\(id)-\(stage.id)"
        }
    }

    /// `UIImage` for SpriteKit / `SKTexture` use. `nil` when the imageset
    /// hasn't shipped yet — callers fall back to `symbolPlaceholder`.
    ///
    /// Uses the `with:` (`UIImage.Configuration?`) initializer rather than
    /// `compatibleWith:` (`UITraitCollection?`): the latter is iOS/tvOS-only,
    /// while `with:` is available on watchOS too, and these sprites are
    /// universal + mode-invariant so a nil configuration resolves the same
    /// image on every platform.
    public func uiImage(_ kind: CreatureImageKind) -> UIImage? {
        UIImage(named: assetName(kind), in: .module, with: nil)
    }

    /// SwiftUI `Image` for the asset, or `nil` when the imageset hasn't
    /// shipped — callers fall back to `symbolPlaceholder`.
    public func image(_ kind: CreatureImageKind) -> Image? {
        uiImage(kind).map(Image.init(uiImage:))
    }
}
