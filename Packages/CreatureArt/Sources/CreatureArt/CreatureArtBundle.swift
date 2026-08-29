import Foundation

/// Accessor for the creature-art resource bundle.
///
/// `CreatureArt` is a resource-only target: it holds the 32 species folders
/// (185 growth-stage sprites and hero cards, ~115 MB) and nothing else. It was
/// carved out of `SharedUI` because every product that links a target gets its
/// own copy of that target's resource bundle, and `SharedUI` is linked by
/// everything - so the catalog shipped four times in one archive: the iOS app,
/// the iOS widget extension, the watch app, and the watch complication. The
/// watch variant came to 213 MB against App Store Connect's 75 MB ceiling, and
/// 186 MB of that was this catalog carried twice.
///
/// Two rules keep it split, and both are load-bearing:
///
///  1. **Only two things link this target, and neither is `SharedUI`.** `Root`
///     ships it in the iOS app; `AppTesting` ships it into test bundles. Nothing
///     reaches it transitively, which is the entire point: `SharedUI` is linked
///     by every product, so while *it* depended on this the catalog was copied
///     into all four. `SharedUI.Species.uiImage` now locates this bundle by name
///     at runtime and needs no link, so linking is a statement about which
///     product ships the art. The watch app, its complication and the iOS widget
///     extension link none of it and render their single sprite from
///     `CreatureSpriteCache` in `AppDependencies` instead - which for the watch
///     is not an optimisation but the only option, one copy being 93 MB against
///     a 75 MB ceiling.
///  2. **A dynamic product does not deduplicate anything - it was tried and
///     measured.** Xcode copies an SPM resource bundle into every product that
///     links the target regardless of linkage, so the shared
///     `CreatureArt.framework` came to 380 KB while the 93 MB bundle was
///     duplicated exactly as before. It also broke `Bundle.module` everywhere
///     `Bundle.main` is not the product carrying the resources: with the code in
///     a framework, `Bundle(for: BundleFinder.self)` resolves to the framework,
///     which holds none, so every test bundle trapped with "unable to find
///     bundle named CreatureArt_CreatureArt". **A framework shares code, not
///     resources** - when the resources are what is big, linkage is the wrong
///     lever and the only fix is fewer products linking the target, which is
///     rule 1.
///
/// Resolve images through `Species.uiImage(_:)` / `Species.image(_:)` in
/// `SharedUI` rather than reaching for this bundle directly - those are the one
/// place that knows the naming convention, and they already return `nil` on
/// watchOS so every call site keeps its `symbolPlaceholder` fallback.
public enum CreatureArtBundle {

    /// The bundle holding `Assets.xcassets` - the per-species growth-stage
    /// sprites and hero cards.
    public static let bundle: Bundle = .module
}
