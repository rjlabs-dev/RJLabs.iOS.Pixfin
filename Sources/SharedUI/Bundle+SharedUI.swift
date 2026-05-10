import Foundation

/// Public accessor to `SharedUI`'s resource bundle.
///
/// Cross-feature consumers (Encyclopedia, Tank, Gallery, Settings, …) need
/// to resolve localization keys that live in `SharedUI/Resources/Localizable.xcstrings`
/// — most prominently growth-stage names (e.g. `GrowthStage.Hatchling`,
/// `GrowthStage.Polyp`) which are used wherever a species's stage list is
/// rendered. Stage keys are flat (one term per stage, regardless of which
/// species uses it) so a fish's "Hatchling" and a jellyfish's "Polyp"
/// share the same lookup contract. Per-feature
/// `Bundle.module` resolves to the *consumer*'s bundle, not SharedUI's, so
/// without this accessor the lookup misses and the literal key shows on
/// screen.
///
/// Use as: `Text(LocalizedStringKey(stage.nameKey), bundle: .sharedUI)`.
extension Bundle {
    public static var sharedUI: Bundle { .module }
}
