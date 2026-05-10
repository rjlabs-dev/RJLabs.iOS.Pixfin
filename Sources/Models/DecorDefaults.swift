import Foundation

/// Starter decor placements seeded into a fresh tank at creation time.
///
/// A new tank shouldn't look empty on day 1, so each theme ships with 2–3
/// default decor items pre-placed. The `decorItemID` strings forward-reference
/// catalog entries that the real DecorStore feature will define; the v1 stub
/// renders nothing yet, so the placements just round-trip through persistence
/// without visual effect until the catalog ships.
///
/// Placement coordinates are normalized 0…1 (top-left origin) so they stay
/// correct across iPhone / iPad / widget canvas sizes without recomputation.
public enum DecorDefaults {

    public static func starterPlacements(for theme: SpeciesTheme) -> [DecorPlacement] {
        switch theme {
        case .freshwater:
            return [
                DecorPlacement(decorItemID: "basic-gravel-light", x: 0.5, y: 0.95, scale: 1.2),
                DecorPlacement(decorItemID: "basic-plant-tall",   x: 0.25, y: 0.78),
                DecorPlacement(decorItemID: "basic-rock-small",   x: 0.72, y: 0.88),
            ]
        case .tropicalReef:
            return [
                DecorPlacement(decorItemID: "basic-sand-white",   x: 0.5, y: 0.95, scale: 1.2),
                DecorPlacement(decorItemID: "reef-coral-small",   x: 0.3, y: 0.82),
                DecorPlacement(decorItemID: "reef-anemone",       x: 0.7, y: 0.85),
            ]
        case .deepSea:
            return [
                DecorPlacement(decorItemID: "deep-sand-black",    x: 0.5, y: 0.95, scale: 1.2),
                DecorPlacement(decorItemID: "deep-rock-volcanic", x: 0.28, y: 0.84),
                DecorPlacement(decorItemID: "deep-bioluminescent-algae", x: 0.7, y: 0.78),
            ]
        }
    }
}
