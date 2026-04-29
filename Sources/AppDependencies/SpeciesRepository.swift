import Dependencies
import Foundation
import Models

public protocol SpeciesRepository: Sendable {
    func allSpecies() -> [Species]
    func species(in theme: SpeciesTheme) -> [Species]
    func species(id: Species.ID) -> Species?
}

public struct BundledSpeciesRepository: SpeciesRepository {

    public static let shared = BundledSpeciesRepository()

    public init() {}

    public func allSpecies() -> [Species] { Self.catalog }

    public func species(in theme: SpeciesTheme) -> [Species] {
        Self.catalog.filter { $0.theme == theme }
    }

    public func species(id: Species.ID) -> Species? {
        Self.catalog.first { $0.id == id }
    }
}

extension BundledSpeciesRepository {

    private static let fishStageNames: [CreatureStage: String] = [
        .stage1: "hatchling",
        .stage2: "fry",
        .stage3: "juvenile",
        .stage4: "sub-adult",
        .stage5: "mature",
    ]

    private static let seaStarStageNames: [CreatureStage: String] = [
        .stage1: "bipinnaria",
        .stage2: "brachiolaria",
        .stage3: "juvenile",
        .stage4: "sub-adult",
        .stage5: "adult",
    ]

    private static let octopusStageNames: [CreatureStage: String] = [
        .stage1: "paralarva",
        .stage2: "juvenile",
        .stage3: "sub-adult",
        .stage4: "adult",
        .stage5: "mature",
    ]

    private static let jellyfishStageNames: [CreatureStage: String] = [
        .stage1: "polyp",
        .stage2: "ephyra",
        .stage3: "young medusa",
        .stage4: "sub-adult medusa",
        .stage5: "medusa",
    ]

    private static let squidStageNames: [CreatureStage: String] = [
        .stage1: "paralarva",
        .stage2: "juvenile",
        .stage3: "sub-adult",
        .stage4: "adult",
        .stage5: "mature",
    ]

    static let catalog: [Species] = [
        // MARK: Freshwater (free)
        Species(
            id: "goldfish",
            theme: .freshwater,
            scientificName: "Carassius auratus",
            conservationStatus: .leastConcern,
            stageNames: fishStageNames,
            symbolPlaceholder: "fish.fill",
            imageAssetName: "goldfish"
        ),
        Species(
            id: "betta",
            theme: .freshwater,
            scientificName: "Betta splendens",
            conservationStatus: .vulnerable,
            stageNames: fishStageNames,
            symbolPlaceholder: "fish.fill",
            imageAssetName: "siamese-fighting-fish"
        ),
        Species(
            id: "guppy",
            theme: .freshwater,
            scientificName: "Poecilia reticulata",
            conservationStatus: .leastConcern,
            stageNames: fishStageNames,
            symbolPlaceholder: "fish.fill",
            imageAssetName: "guppy"
        ),

        // MARK: Tropical Reef (paid)
        Species(
            id: "clownfish",
            theme: .tropicalReef,
            scientificName: "Amphiprion ocellaris",
            conservationStatus: .leastConcern,
            stageNames: fishStageNames,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "blueTang",
            theme: .tropicalReef,
            scientificName: "Paracanthurus hepatus",
            conservationStatus: .leastConcern,
            stageNames: fishStageNames,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "angelfish",
            theme: .tropicalReef,
            scientificName: "Pterophyllum scalare",
            conservationStatus: .leastConcern,
            stageNames: fishStageNames,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "seaStar",
            theme: .tropicalReef,
            scientificName: "Asterias rubens",
            conservationStatus: .leastConcern,
            stageNames: seaStarStageNames,
            symbolPlaceholder: "star.fill"
        ),
        Species(
            id: "octopus",
            theme: .tropicalReef,
            scientificName: "Octopus vulgaris",
            conservationStatus: .leastConcern,
            stageNames: octopusStageNames,
            symbolPlaceholder: "circle.hexagongrid.fill",
            imageAssetName: "octopus"
        ),

        // MARK: Deep Sea (paid)
        Species(
            id: "anglerfish",
            theme: .deepSea,
            scientificName: "Melanocetus johnsonii",
            conservationStatus: .dataDeficient,
            stageNames: fishStageNames,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "lanternfish",
            theme: .deepSea,
            scientificName: "Myctophum punctatum",
            conservationStatus: .leastConcern,
            stageNames: fishStageNames,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "gulperEel",
            theme: .deepSea,
            scientificName: "Eurypharynx pelecanoides",
            conservationStatus: .leastConcern,
            stageNames: fishStageNames,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "jellyfish",
            theme: .deepSea,
            scientificName: "Aurelia aurita",
            conservationStatus: .dataDeficient,
            stageNames: jellyfishStageNames,
            symbolPlaceholder: "circle.dotted"
        ),
        Species(
            id: "giantSquid",
            theme: .deepSea,
            scientificName: "Architeuthis dux",
            conservationStatus: .leastConcern,
            stageNames: squidStageNames,
            symbolPlaceholder: "fish.fill"
        ),
    ]
}

extension DependencyValues {

    public var speciesRepository: any SpeciesRepository & Sendable {
        get { self[SpeciesRepositoryKey.self] }
        set { self[SpeciesRepositoryKey.self] = newValue }
    }

    public enum SpeciesRepositoryKey: DependencyKey {
        public static let liveValue: any SpeciesRepository & Sendable = BundledSpeciesRepository.shared
    }
}
