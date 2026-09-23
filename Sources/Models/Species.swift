import Foundation

/// A bundled marine species — fish, octopus, jellyfish, squid, seahorse, etc.
///
/// **Growth stages are species-defined.** Real marine biology has different
/// numbers of recognizable life stages per taxon: a goldfish has the
/// hatchling → fry → juvenile → sub-adult → mature progression (5), an
/// octopus has just paralarva → juvenile → adult (3), and a moon jellyfish
/// has six (polyp → strobila → ephyra → young medusa → sub-adult medusa →
/// medusa). Pegging every species to a fixed 5-stage enum loses that
/// biological texture — the 3-stage octopus and 6-stage jellyfish would
/// each have to fake it or break a global enum.
///
/// Each `Species` ships its own ordered list of `GrowthStage`s, ordered
/// from newborn to mature. The steps bar's segment count for a tank is
/// `stageCount - 1` — one segment per stage *transition* — snapshotted into
/// `Tank.growthSegmentsPerBar` at tank creation, so the bar fills exactly as
/// the creature reaches its terminal stage (a 7-stage species → 6-segment
/// steps bar). Different species → different bar density. The total tank
/// effort (steps budget) is set by `tankOrdinal` and remains the same
/// regardless of species; only the *granularity* of feedback varies. A
/// more-staged species gives the user more frequent stage-advance
/// celebrations along the way to the same completion.
public struct Species: Hashable, Codable, Sendable, Identifiable {

    public let id: String
    public let theme: SpeciesTheme
    public let scientificName: String
    public let conservationStatus: ConservationStatus

    /// Ordered list of growth stages from newborn to mature, **at least
    /// one entry**. The last entry is the visible-mature state at tank
    /// completion. Length is the species's contribution to the steps bar's
    /// segment count.
    public let growthStages: [GrowthStage]

    public let symbolPlaceholder: String

    public init(
        id: String,
        theme: SpeciesTheme,
        scientificName: String,
        conservationStatus: ConservationStatus,
        growthStages: [GrowthStage],
        symbolPlaceholder: String
    ) {
        self.id = id
        self.theme = theme
        self.scientificName = scientificName
        self.conservationStatus = conservationStatus
        self.growthStages = growthStages
        self.symbolPlaceholder = symbolPlaceholder
    }

    /// Growth-stage localization keys that moved after the species shipped:
    /// species id → stage id → the key that stage uses now.
    ///
    /// A `Species` is persisted by value inside every `Tank` and
    /// `GalleryRecord`, stage keys included, so re-pointing a stage in the
    /// bundled catalog on its own reaches only creatures started afterwards: a
    /// tank already running, and everything in the gallery, would keep
    /// rendering the old name indefinitely. Decoding runs the stored stages
    /// through this table instead, so every surface agrees with the catalog.
    ///
    /// Only the key ever moves. A stage id is a sprite-asset suffix and an
    /// analytics value, so it is frozen once a species ships.
    public static let repointedStageKeys: [String: [String: String]] = [
        // Until 3.0.0 the firefly's larva borrowed the larval fishes' key.
        // Japanese and Chinese name an insect larva 幼虫 and a fish larva
        // 幼生, so the shared key read wrong for the one insect using it.
        "genji-firefly": ["larva": "GrowthStage.InsectLarva"],
    ]

    /// The synthesized decoder, plus `repointedStageKeys`.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .id)
        let repointed = Self.repointedStageKeys[id] ?? [:]
        self.id = id
        self.theme = try container.decode(SpeciesTheme.self, forKey: .theme)
        self.scientificName = try container.decode(String.self, forKey: .scientificName)
        self.conservationStatus = try container.decode(ConservationStatus.self, forKey: .conservationStatus)
        self.growthStages = try container.decode([GrowthStage].self, forKey: .growthStages).map { stage in
            repointed[stage.id].map { GrowthStage(id: stage.id, nameKey: $0) } ?? stage
        }
        self.symbolPlaceholder = try container.decode(String.self, forKey: .symbolPlaceholder)
    }

    /// The number of growth stages this species defines. The steps bar's
    /// segment count is `stageCount - 1` (one segment per stage transition,
    /// snapshotted into `Tank.growthSegmentsPerBar` at tank creation). At
    /// least 1; bundled catalog guarantees ≥ 3.
    public var stageCount: Int { growthStages.count }

    /// Returns the growth stage at a given stage index, clamped to the
    /// species's stage range. Index 0 → newborn, index `stageCount - 1`
    /// (a full steps bar) → mature (the terminal stage; tank completion fires
    /// there). Out-of-range indices clamp rather than crash so an index from a
    /// future build that briefly went beyond the range still renders.
    public func growthStage(at index: Int) -> GrowthStage {
        // Empty `growthStages` is a build-time bug, but the placeholder
        // keeps the renderer alive instead of crashing the home tab.
        guard !growthStages.isEmpty else { return .placeholder }
        let clamped = max(0, min(growthStages.count - 1, index))
        return growthStages[clamped]
    }
}

/// A single growth phase of a marine species.
///
/// Identified by a stable id (used in analytics, persisted in
/// `Tank` / `GalleryRecord` references when needed) plus a localization
/// key the renderer resolves to a user-visible name. Per-species, ordered.
///
/// Replaces the previous fixed `CreatureStage` enum (stage1…stage5). The
/// design rule is: the species owns its growth-stage vocabulary; the
/// progression layer just counts and advances through whatever the species
/// declares. A jellyfish with 6 stages and a goldfish with 5 stages render
/// through the exact same renderer; the only difference is `growthStages.count`.
public struct GrowthStage: Hashable, Codable, Sendable, Identifiable {

    /// Stable kebab-case id, e.g. `"hatchling"`, `"sub-adult"`, `"medusa"`.
    /// Matches the creature image-naming convention — the id maps directly
    /// to its sprite asset token with no transform.
    /// Used in analytics events and as the key for any future per-stage
    /// lookups (e.g. localized stage names, stage-specific decor unlocks).
    /// Never change an id after a species ships — see `Journey`'s permanent
    /// registry rule for the same reasoning.
    public let id: String

    /// Localization key resolved against the SharedUI bundle's
    /// `Localizable.xcstrings`. Convention: `"GrowthStage.<id>.Name"`.
    /// Stored as a key (not a literal) so stage names stay localizable.
    public let nameKey: String

    public init(id: String, nameKey: String) {
        self.id = id
        self.nameKey = nameKey
    }

    /// Last-resort fallback used by `Species.growthStage(at:)`
    /// when a malformed bundle ships a species with zero growth stages.
    /// Renders an empty stage so the rest of the tank scene stays readable.
    public static let placeholder = GrowthStage(id: "", nameKey: "")
}

/// IUCN Red List category, in the Red List's own order (least to most
/// concerning, then the two non-judgements).
///
/// `dataDeficient` and `notEvaluated` are different claims and must not be
/// used interchangeably: **Data Deficient** means the IUCN assessed the
/// species and found the evidence too thin to judge extinction risk, while
/// **Not Evaluated** means nobody has ever assessed it. Showing DD for an
/// unassessed species asserts an assessment that does not exist — which is
/// what happened to every stomatopod, echinoderm, scyphozoan and insect in
/// the catalog while this enum had no `notEvaluated` case to reach for.
/// Reach for `notEvaluated` whenever a Red List search returns no record at
/// all, and for `dataDeficient` only when an assessment exists and says DD.
public enum ConservationStatus: String, Hashable, Codable, Sendable, CaseIterable {
    case leastConcern
    case nearThreatened
    case vulnerable
    case endangered
    case criticallyEndangered
    case dataDeficient
    case notEvaluated

    /// Decodes an unrecognised category as ``notEvaluated`` rather than
    /// throwing.
    ///
    /// `Species` is persisted **by value** inside `Tank.companionSpecies` and
    /// `GalleryRecord.species`, so a status written by a newer build reaches
    /// stores an older build may read — the App Group file, and CloudKit,
    /// where two of a user's devices can sit on different app versions. The
    /// synthesized decoder throws on an unknown raw value, and since a status
    /// is one leaf of a much larger record, that single unfamiliar string
    /// would fail the entire tank or gallery entry rather than one badge.
    ///
    /// The fallback is honest here specifically because this enum owns a case
    /// meaning "no assessment is known", which is precisely the reading
    /// build's situation when it does not recognise a category — it degrades
    /// to a true label rather than to a guess.
    ///
    /// Do **not** copy this to `SpeciesTheme`. A theme selects the species
    /// roster, the palette and the journey, so it has no value it could fall
    /// back to without drawing the wrong scene; freezing its raw values is the
    /// right trade there, and the asymmetry between the two is deliberate.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ConservationStatus(rawValue: raw) ?? .notEvaluated
    }
}
