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

public enum ConservationStatus: String, Hashable, Codable, Sendable, CaseIterable {
    case leastConcern
    case nearThreatened
    case vulnerable
    case endangered
    case criticallyEndangered
    case dataDeficient
}
