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

    /// Stable snake_case identifier used as the `theme` parameter on analytics
    /// events. Kept stable across releases so funnel queries comparing themes
    /// stay valid over time.
    public var analyticsName: String {
        switch self {
        case .freshwater:   "freshwater"
        case .tropicalReef: "tropical_reef"
        case .deepSea:      "deep_sea"
        }
    }
}
