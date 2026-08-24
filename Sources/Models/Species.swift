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
/// from newborn to mature. The water bar's segment count for a tank is
/// `stageCount - 1` — one segment per stage *transition* — snapshotted into
/// `Tank.waterSegmentsPerBar` at tank creation, so the bar fills exactly as
/// the creature reaches its terminal stage (a 7-stage species → 6-segment
/// water bar). Different species → different bar density. The total tank
/// effort (water-log budget) is set by `tankOrdinal` and remains the same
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
    /// completion. Length is the species's contribution to the water bar's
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

    /// The number of growth stages this species defines. The water bar's
    /// segment count is `stageCount - 1` (one segment per stage transition,
    /// snapshotted into `Tank.waterSegmentsPerBar` at tank creation). At
    /// least 1; bundled catalog guarantees ≥ 4 for v1.
    public var stageCount: Int { growthStages.count }

    /// Returns the growth stage at a given segment index, clamped to the
    /// species's stage range. Segment 0 → newborn, segment `stageCount - 1`
    /// (the full water bar) → mature (the terminal stage; tank completion
    /// fires there). Out-of-range indices clamp rather than crash so a
    /// snapshot-stored segment from a future build that briefly went beyond
    /// the range still renders.
    public func growthStage(forWaterSegment segment: Int) -> GrowthStage {
        // Empty `growthStages` is a build-time bug, but the placeholder
        // keeps the renderer alive instead of crashing the home tab.
        guard !growthStages.isEmpty else { return .placeholder }
        let clamped = max(0, min(growthStages.count - 1, segment))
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

    /// Last-resort fallback used by `Species.growthStage(forWaterSegment:)`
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
