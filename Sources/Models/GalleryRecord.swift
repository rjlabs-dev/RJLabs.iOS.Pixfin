import Foundation

/// A completed tank, archived to the user's lifetime creature gallery.
///
/// Derived from `Tank` at archive time: when the steps bar reaches its
/// terminal segment (`tank.growthSegmentsPerBar`), the active tank's state is
/// projected into a `GalleryRecord` and appended to `@Shared(.galleryRecords)`.
/// The live `Tank` carries in-progress state (the current bar value) that's
/// noise once archived, so this is a thinner snapshot of just the fields the
/// gallery cell + detail view need.
///
/// `species` is captured by value (not by id-reference) because the bundled
/// species catalog can grow across releases; an archived tank's species
/// snapshot must keep displaying its original name + symbol even if the
/// catalog entry later changes.
///
/// `theme` is denormalized from `species.theme` so cell rendering doesn't
/// need to traverse `species` for every row at scroll time. The two fields
/// are guaranteed equal at archive time.
///
/// `decorPlacements` is always empty in v1 — decor is deferred to a future
/// release. The field is declared up front so the JSON shape (and any future
/// CloudKit record schema) doesn't need to gain a column later — record-type
/// schema additions in CloudKit are painful once a record is in the wild.
///
/// `seed` lets the future "re-render this tank" path in `CreatureDetailView`
/// reproduce the original placement randomization deterministically.
///
/// `journeyID` snapshots the journey the user swam through. Held by id (not
/// embedded by value) because journey ids remain resolvable forever, either
/// through their catalog entry or a permanent replacement mapping (see
/// `Journey`'s registry rule). Renderers
/// that re-display this archived tank look the journey up at render time,
/// so future visual upgrades to the same journey id (e.g., we add
/// scenery sprites in v1.2) automatically benefit older archived tanks.
public struct GalleryRecord: Identifiable, Hashable, Codable, Sendable {

    public let id: UUID
    public let tankID: UUID
    public let tankOrdinal: Int
    public let creatureName: String
    public let species: Species
    public let theme: SpeciesTheme
    public let journeyID: String
    /// Snapshotted from the tank at archive time: the creature's growth-stage
    /// transitions, which is also the steps bar's segment count. Preserves the
    /// bar density the user actually saw - important if the species's
    /// `stageCount` changes in a future bundle revision. Persisted under the
    /// legacy key `waterSegmentsPerBar`; see `Tank.growthSegmentsPerBar`.
    public let growthSegmentsPerBar: Int
    /// Snapshotted from the tank at archive time. Preserves the journey's
    /// segment density at the moment the tank was running, even if the
    /// bundled journey catalog later ships a revised count.
    public let stepsSegmentsPerBar: Int
    public let startedAt: Date
    public let completedAt: Date
    /// Whole calendar days between tank start and tank completion, captured
    /// at archive time. Stored (not computed from `startedAt`/`completedAt`)
    /// so the displayed value is deterministic regardless of the runtime
    /// calendar / timezone — important for snapshot stability and for
    /// matching the count the user actually saw on the tank's day counter.
    public let daysToComplete: Int
    public let totalSteps: Int
    public let decorPlacements: [DecorPlacement]
    public let seed: UInt64
    /// Per-day steps across the tank's lifecycle (day 1 → day N), powering the
    /// gallery's per-tank breakdown (peak day + daily-effort chart).
    /// `var`, defaulted to `[]`, because it's filled by an async patch right
    /// after the synchronous archival insert — capturing per-day steps needs a
    /// HealthKit query that can't run inline in the completion reducer. An
    /// empty value (a pre-patch read, or a rare archival-query failure) just
    /// hides the breakdown; the frozen totals above are unaffected.
    public var dailyEffort: [DayEffort]

    /// The colour morph this creature was raised as, or `nil` for the canonical
    /// species art. Frozen from the tank at archival, like everything else on
    /// this record - the gallery is a photo album, not a live mutation surface.
    ///
    /// Read by every surface that draws this one creature - the gallery cell
    /// for the species' most recent raising, the roster row, the entry, the
    /// share cards. It changes what a creature looks like, never what it
    /// counts as.
    public let variantID: String?

    public init(
        id: UUID = UUID(),
        tankID: UUID,
        tankOrdinal: Int,
        creatureName: String,
        species: Species,
        theme: SpeciesTheme,
        journeyID: String = "",
        growthSegmentsPerBar: Int = 5,
        stepsSegmentsPerBar: Int = 5,
        startedAt: Date,
        completedAt: Date,
        daysToComplete: Int,
        totalSteps: Int,
        decorPlacements: [DecorPlacement] = [],
        seed: UInt64,
        dailyEffort: [DayEffort] = [],
        variantID: String? = nil
    ) {
        self.id = id
        self.tankID = tankID
        self.tankOrdinal = tankOrdinal
        self.creatureName = creatureName
        self.species = species
        self.theme = theme
        self.journeyID = Journey.canonicalID(journeyID)
        self.growthSegmentsPerBar = max(1, growthSegmentsPerBar)
        self.stepsSegmentsPerBar = max(1, stepsSegmentsPerBar)
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.daysToComplete = daysToComplete
        self.totalSteps = totalSteps
        self.decorPlacements = decorPlacements
        self.seed = seed
        self.dailyEffort = dailyEffort
        self.variantID = variantID
    }

    // MARK: Codable

    /// Backwards-compatible decoder so an archived gallery record from a
    /// build that pre-dates the `journeyID` field still decodes (defaults
    /// to `""`, which renderers translate to the theme's default journey).
    /// Same reasoning as `Tank`'s custom decoder — the gallery is the user's
    /// permanent record of past tanks, and an additive schema must never
    /// reject older entries. Raw values are the stored JSON keys and never
    /// change, which is why the growth segment count still reads
    /// `waterSegmentsPerBar`.
    /// Replaced journey ids normalize here too, so an archived River Storm
    /// restored from iCloud opens in Emerald Shallows without changing its stats.
    private enum CodingKeys: String, CodingKey {
        case id
        case tankID
        case tankOrdinal
        case creatureName
        case species
        case theme
        case journeyID
        case growthSegmentsPerBar = "waterSegmentsPerBar"
        case stepsSegmentsPerBar
        case startedAt
        case completedAt
        case daysToComplete
        case totalSteps
        case decorPlacements
        case seed
        case dailyEffort
        case variantID
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.tankID = try c.decode(UUID.self, forKey: .tankID)
        self.tankOrdinal = try c.decode(Int.self, forKey: .tankOrdinal)
        self.creatureName = try c.decode(String.self, forKey: .creatureName)
        self.species = try c.decode(Species.self, forKey: .species)
        self.theme = try c.decode(SpeciesTheme.self, forKey: .theme)
        self.journeyID = Journey.canonicalID(
            try c.decodeIfPresent(String.self, forKey: .journeyID) ?? ""
        )
        self.growthSegmentsPerBar = max(1, try c.decodeIfPresent(Int.self, forKey: .growthSegmentsPerBar) ?? 5)
        self.stepsSegmentsPerBar = max(1, try c.decodeIfPresent(Int.self, forKey: .stepsSegmentsPerBar) ?? 5)
        self.startedAt = try c.decode(Date.self, forKey: .startedAt)
        self.completedAt = try c.decode(Date.self, forKey: .completedAt)
        self.daysToComplete = try c.decode(Int.self, forKey: .daysToComplete)
        self.totalSteps = try c.decode(Int.self, forKey: .totalSteps)
        self.decorPlacements = try c.decode([DecorPlacement].self, forKey: .decorPlacements)
        self.seed = try c.decode(UInt64.self, forKey: .seed)
        self.dailyEffort = try c.decodeIfPresent([DayEffort].self, forKey: .dailyEffort) ?? []
        // Absent means the canonical creature - every record archived before
        // morphs shipped, and every creature whose owner did not buy one.
        self.variantID = try c.decodeIfPresent(String.self, forKey: .variantID)
    }
}
