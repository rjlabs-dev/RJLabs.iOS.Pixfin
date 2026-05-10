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

    // MARK: - Per-species growth-stage tables
    //
    // Each species's stage list reflects its actual lifecycle, not a global
    // "5 stages" convention. Common-knowledge fish ship at 5 stages
    // (hatchling → mature); livebearers and species with simpler observable
    // lifecycles ship at fewer; species with genuinely complex life cycles
    // (jellyfish) ship at more. The water bar's segment count is per-tank
    // (`Tank.waterSegmentsPerBar` snapshots `species.stageCount` at
    // creation), so a 3-stage gulper eel and a 6-stage jellyfish both
    // render through identical view code — the bar density just varies.
    //
    // Stage ids are biological terms (lowercase snake_case); localization
    // keys are flat under `GrowthStage.<id>` and live in SharedUI's
    // `Localizable.xcstrings` so multiple species sharing a stage term
    // (every "fish" species shares "hatchling") share one localized string.

    /// Standard 5-stage fish lifecycle: hatchling → fry → juvenile →
    /// sub-adult → mature. Used by goldfish, betta, clownfish, angelfish,
    /// and any other species that follow the textbook freshwater /
    /// reef-fish pattern without a distinct prolonged larval phase.
    private static let fishStages: [GrowthStage] = [
        GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
        GrowthStage(id: "fry",       nameKey: "GrowthStage.Fry"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub_adult", nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
    ]

    /// 5-stage fish with a distinct planktonic larval phase: hatchling →
    /// larva → juvenile → sub-adult → mature. Blue tangs, anglerfish, and
    /// lanternfish all spend significant time as visually distinct larvae
    /// before settling/metamorphosing.
    private static let larvalFishStages: [GrowthStage] = [
        GrowthStage(id: "hatchling", nameKey: "GrowthStage.Hatchling"),
        GrowthStage(id: "larva",     nameKey: "GrowthStage.Larva"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub_adult", nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
    ]

    /// 4-stage livebearer lifecycle: newborn → juvenile → sub-adult →
    /// mature. Guppies skip the egg/fry stages of egg-laying fish — they're
    /// born live as fully-formed miniature versions of the adult.
    private static let livebearerFishStages: [GrowthStage] = [
        GrowthStage(id: "newborn",   nameKey: "GrowthStage.Newborn"),
        GrowthStage(id: "juvenile",  nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub_adult", nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "mature",    nameKey: "GrowthStage.Mature"),
    ]

    /// 5-stage echinoderm (sea star) lifecycle with two distinct larval
    /// stages: bipinnaria (early planktonic) → brachiolaria (settling) →
    /// juvenile → sub-adult → adult. Sea stars don't have a "mature" vs
    /// "adult" distinction — adult is the terminal state.
    private static let seaStarStages: [GrowthStage] = [
        GrowthStage(id: "bipinnaria",   nameKey: "GrowthStage.Bipinnaria"),
        GrowthStage(id: "brachiolaria", nameKey: "GrowthStage.Brachiolaria"),
        GrowthStage(id: "juvenile",     nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub_adult",    nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "adult",        nameKey: "GrowthStage.Adult"),
    ]

    /// 4-stage octopus lifecycle: paralarva → juvenile → sub-adult → adult.
    /// Octopuses (Octopus vulgaris included) typically don't enjoy a
    /// prolonged "mature" phase — adults breed and die in semelparous
    /// reproduction shortly after reaching the adult stage. Modeling 5
    /// stages would inflate a phase that biologically doesn't exist.
    private static let octopusStages: [GrowthStage] = [
        GrowthStage(id: "paralarva",  nameKey: "GrowthStage.Paralarva"),
        GrowthStage(id: "juvenile",   nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub_adult",  nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "adult",      nameKey: "GrowthStage.Adult"),
    ]

    /// 6-stage jellyfish (Aurelia aurita / moon jelly) lifecycle, the most
    /// genuinely complex of any v1 species: polyp → strobila (segmenting,
    /// budding off ephyrae) → ephyra (free-swimming juvenile) → young
    /// medusa → sub-adult medusa → medusa. The planula larval stage is
    /// skipped here because it's microscopic and visually
    /// indistinguishable from plankton; the user can recognize the polyp
    /// onward.
    private static let jellyfishStages: [GrowthStage] = [
        GrowthStage(id: "polyp",            nameKey: "GrowthStage.Polyp"),
        GrowthStage(id: "strobila",         nameKey: "GrowthStage.Strobila"),
        GrowthStage(id: "ephyra",           nameKey: "GrowthStage.Ephyra"),
        GrowthStage(id: "young_medusa",     nameKey: "GrowthStage.YoungMedusa"),
        GrowthStage(id: "sub_adult_medusa", nameKey: "GrowthStage.SubAdultMedusa"),
        GrowthStage(id: "medusa",           nameKey: "GrowthStage.Medusa"),
    ]

    /// 4-stage giant squid lifecycle: paralarva → juvenile → sub-adult →
    /// adult. Giant squid are deep-sea and rarely observed alive, so the
    /// stages are intentionally coarse-grained — the visible biological
    /// detail simply isn't there to support a 5- or 6-stage breakdown.
    private static let squidStages: [GrowthStage] = [
        GrowthStage(id: "paralarva",  nameKey: "GrowthStage.Paralarva"),
        GrowthStage(id: "juvenile",   nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub_adult",  nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "adult",      nameKey: "GrowthStage.Adult"),
    ]

    /// 3-stage eel lifecycle: leptocephalus (transparent ribbon-like
    /// larva) → juvenile → adult. Gulper eels (Eurypharynx pelecanoides)
    /// have a strikingly simple visible lifecycle compared to most v1
    /// species; the leptocephalus phase is iconic enough to hold its own
    /// segment, but there's no meaningful sub-adult vs mature distinction
    /// in the literature accessible to laypeople.
    private static let gulperEelStages: [GrowthStage] = [
        GrowthStage(id: "leptocephalus", nameKey: "GrowthStage.Leptocephalus"),
        GrowthStage(id: "juvenile",      nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "adult",         nameKey: "GrowthStage.Adult"),
    ]

    /// 7-stage scleractinian (stony) coral lifecycle: planula (planktonic
    /// larva drifting in the current) → settler (just-attached to the
    /// substrate, beginning metamorphosis) → primary polyp (single
    /// individual polyp, the seed of the colony) → young colony (a few
    /// budded-off polyps) → juvenile colony (small visible colony with
    /// distinct branching) → mature colony (full structural form) →
    /// breeding colony (spawning-ready, releases gametes during the
    /// annual coral-spawning event). Genuinely 7 distinct visual phases
    /// — corals are unique among v1 species in being colonial organisms
    /// that grow from a single polyp into a structured aggregate.
    private static let coralStages: [GrowthStage] = [
        GrowthStage(id: "planula",          nameKey: "GrowthStage.Planula"),
        GrowthStage(id: "settler",          nameKey: "GrowthStage.Settler"),
        GrowthStage(id: "primary_polyp",    nameKey: "GrowthStage.PrimaryPolyp"),
        GrowthStage(id: "young_colony",     nameKey: "GrowthStage.YoungColony"),
        GrowthStage(id: "juvenile_colony",  nameKey: "GrowthStage.JuvenileColony"),
        GrowthStage(id: "mature_colony",    nameKey: "GrowthStage.MatureColony"),
        GrowthStage(id: "breeding_colony",  nameKey: "GrowthStage.BreedingColony"),
    ]

    /// 8-stage moray-eel lifecycle: yolk-sac larva (immediately post-hatch,
    /// barely mobile, transparent with attached yolk sac) → leptocephalus
    /// (leaf-shaped transparent planktonic larva, the iconic eel-larval
    /// form that drifts for months) → glass eel (transparent
    /// post-metamorphosis, eel-shaped, swimming actively) → elver (small
    /// just-pigmented eel settling onto the reef) → juvenile (pattern
    /// emerging, recognizably moray) → sub-adult → adult → mature. Real
    /// moray (Muraenidae) lifecycles do span this many distinct visual
    /// stages, with eels famously having the longest larval phase of any
    /// v1 species.
    private static let morayEelStages: [GrowthStage] = [
        GrowthStage(id: "yolk_sac_larva", nameKey: "GrowthStage.YolkSacLarva"),
        GrowthStage(id: "leptocephalus",  nameKey: "GrowthStage.Leptocephalus"),
        GrowthStage(id: "glass_eel",      nameKey: "GrowthStage.GlassEel"),
        GrowthStage(id: "elver",          nameKey: "GrowthStage.Elver"),
        GrowthStage(id: "juvenile",       nameKey: "GrowthStage.Juvenile"),
        GrowthStage(id: "sub_adult",      nameKey: "GrowthStage.SubAdult"),
        GrowthStage(id: "adult",          nameKey: "GrowthStage.Adult"),
        GrowthStage(id: "mature",         nameKey: "GrowthStage.Mature"),
    ]

    static let catalog: [Species] = [
        // MARK: Freshwater (free)
        Species(
            id: "goldfish",
            theme: .freshwater,
            scientificName: "Carassius auratus",
            conservationStatus: .leastConcern,
            growthStages: fishStages,
            symbolPlaceholder: "fish.fill",
            imageAssetName: "goldfish"
        ),
        Species(
            id: "betta",
            theme: .freshwater,
            scientificName: "Betta splendens",
            conservationStatus: .vulnerable,
            growthStages: fishStages,
            symbolPlaceholder: "fish.fill",
            imageAssetName: "siamese-fighting-fish"
        ),
        Species(
            id: "guppy",
            theme: .freshwater,
            scientificName: "Poecilia reticulata",
            conservationStatus: .leastConcern,
            growthStages: livebearerFishStages,
            symbolPlaceholder: "fish.fill",
            imageAssetName: "guppy"
        ),

        // MARK: Tropical Reef (paid)
        Species(
            id: "clownfish",
            theme: .tropicalReef,
            scientificName: "Amphiprion ocellaris",
            conservationStatus: .leastConcern,
            growthStages: fishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "blueTang",
            theme: .tropicalReef,
            scientificName: "Paracanthurus hepatus",
            conservationStatus: .leastConcern,
            growthStages: larvalFishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "angelfish",
            theme: .tropicalReef,
            scientificName: "Pterophyllum scalare",
            conservationStatus: .leastConcern,
            growthStages: fishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "seaStar",
            theme: .tropicalReef,
            scientificName: "Asterias rubens",
            conservationStatus: .leastConcern,
            growthStages: seaStarStages,
            symbolPlaceholder: "star.fill"
        ),
        Species(
            id: "octopus",
            theme: .tropicalReef,
            scientificName: "Octopus vulgaris",
            conservationStatus: .leastConcern,
            growthStages: octopusStages,
            symbolPlaceholder: "circle.hexagongrid.fill",
            imageAssetName: "octopus"
        ),
        // Showcase species for the variable-stage architecture: 7 distinct
        // life stages, the longest of any v1 fish/non-fish reef species
        // bar moray. Acropora millepora is a real Indo-Pacific reef-builder,
        // currently near-threatened due to climate-driven bleaching.
        Species(
            id: "coral",
            theme: .tropicalReef,
            scientificName: "Acropora millepora",
            conservationStatus: .nearThreatened,
            growthStages: coralStages,
            symbolPlaceholder: "tree.fill"
        ),
        // 8-stage species — the most stages in the v1 catalog. Snowflake
        // moray (Echidna nebulosa) is a popular reef-aquarium species and
        // a textbook example of the eel lifecycle, with the leaf-shaped
        // leptocephalus and transparent glass-eel phases as the visually
        // iconic developmental milestones.
        Species(
            id: "snowflakeMoray",
            theme: .tropicalReef,
            scientificName: "Echidna nebulosa",
            conservationStatus: .leastConcern,
            growthStages: morayEelStages,
            symbolPlaceholder: "fish.fill"
        ),

        // MARK: Deep Sea (paid)
        Species(
            id: "anglerfish",
            theme: .deepSea,
            scientificName: "Melanocetus johnsonii",
            conservationStatus: .dataDeficient,
            growthStages: larvalFishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "lanternfish",
            theme: .deepSea,
            scientificName: "Myctophum punctatum",
            conservationStatus: .leastConcern,
            growthStages: larvalFishStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "gulperEel",
            theme: .deepSea,
            scientificName: "Eurypharynx pelecanoides",
            conservationStatus: .leastConcern,
            growthStages: gulperEelStages,
            symbolPlaceholder: "fish.fill"
        ),
        Species(
            id: "jellyfish",
            theme: .deepSea,
            scientificName: "Aurelia aurita",
            conservationStatus: .dataDeficient,
            growthStages: jellyfishStages,
            symbolPlaceholder: "circle.dotted"
        ),
        Species(
            id: "giantSquid",
            theme: .deepSea,
            scientificName: "Architeuthis dux",
            conservationStatus: .leastConcern,
            growthStages: squidStages,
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
