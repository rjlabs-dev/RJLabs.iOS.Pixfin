import Foundation

public enum SpeciesTheme: String, Hashable, Codable, Sendable, CaseIterable {
    case freshwater
    case tropicalReef
    case deepSea

    /// The managed Japanese countryside — paddy, irrigation channel, farm pond
    /// and mountain stream. The app's first **non-ocean** theme, and its most
    /// taxonomically varied: five animal classes against every other theme's
    /// one or two.
    ///
    /// Added after launch, which is safe for persistence in the direction that
    /// matters: existing `Tank` / `GalleryRecord` values hold only the three
    /// original raw values, so every archived record still decodes. The reverse
    /// is not true — a tank created on this theme cannot be decoded by a build
    /// that predates it — so the raw value is frozen from here on, exactly like
    /// a `Species.id` or a `Journey.id`.
    case satoyama

    public var isPremium: Bool {
        switch self {
        case .freshwater:
            return false
        case .tropicalReef, .deepSea, .satoyama:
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
        case .satoyama:     "satoyama"
        }
    }
}
