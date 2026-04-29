import Foundation

public struct Species: Hashable, Codable, Sendable, Identifiable {

    public let id: String
    public let theme: SpeciesTheme
    public let scientificName: String
    public let conservationStatus: ConservationStatus
    public let stageNames: [CreatureStage: String]
    public let symbolPlaceholder: String
    public let imageAssetName: String?

    public init(
        id: String,
        theme: SpeciesTheme,
        scientificName: String,
        conservationStatus: ConservationStatus,
        stageNames: [CreatureStage: String],
        symbolPlaceholder: String,
        imageAssetName: String? = nil
    ) {
        self.id = id
        self.theme = theme
        self.scientificName = scientificName
        self.conservationStatus = conservationStatus
        self.stageNames = stageNames
        self.symbolPlaceholder = symbolPlaceholder
        self.imageAssetName = imageAssetName
    }
}

public enum ConservationStatus: String, Hashable, Codable, Sendable, CaseIterable {
    case leastConcern
    case nearThreatened
    case vulnerable
    case endangered
    case criticallyEndangered
    case dataDeficient
}

public enum CreatureStage: String, Hashable, Codable, Sendable, CaseIterable {
    case stage1
    case stage2
    case stage3
    case stage4
    case stage5
}
