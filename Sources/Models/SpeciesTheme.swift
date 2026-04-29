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
}
