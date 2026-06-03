import Foundation

public enum SpeciesTheme: String, Hashable, Codable, Sendable, CaseIterable {
    case freshwater
    case tropicalReef
    case deepSea

    public var isPremium: Bool {
        switch self {
        case .freshwater:
            return false
        case .tropicalReef, .deepSea:
            return true
        }
    }

    /// Stable kebab-case identifier used as the `theme` parameter on analytics
    /// events (matches the `Journey.id` / `Species.id` kebab convention). Kept
    /// stable across releases so funnel queries comparing themes stay valid
    /// over time.
    public var analyticsName: String {
        switch self {
        case .freshwater:   "freshwater"
        case .tropicalReef: "tropical-reef"
        case .deepSea:      "deep-sea"
        }
    }
}
