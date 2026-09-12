import Foundation

/// A completed tank, archived to the user's lifetime creature gallery.
///
/// Derived from `Tank` at archive time: when both bars reach their
/// per-tank terminal segment (water at `tank.waterSegmentsPerBar`, steps
/// at `tank.stepsSegmentsPerBar`), the active tank's state is projected
/// into a `GalleryRecord` and appended to `@Shared(.galleryRecords)`. The
/// live `Tank` carries in-progress state (current bar values, the running
/// water log) that's noise once archived, so this is a thinner snapshot
/// of just the fields the gallery cell + detail view need.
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
/// embedded by value) because the journey catalog is permanent — once a
/// journey ships and a tank references its id, the catalog entry must
/// remain in the bundle forever (see `Journey`'s registry rule). Renderers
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
    /// Snapshotted from the tank at archive time. Preserves the bar density
    /// the user actually saw, so a "Re-render this tank" path inside
    /// `CreatureDetailView` shows the same number of bar segments the
    /// original tank rendered — important if the species's `stageCount`
    /// changes in a future bundle revision.
    public let waterSegmentsPerBar: Int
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
    public let totalWaterLogs: Int
    public let decorPlacements: [DecorPlacement]
    public let seed: UInt64
    /// Per-day steps + water across the tank's lifecycle (day 1 → day N),
    /// powering the gallery's per-tank breakdown (peak day + daily-effort
    /// chart). `var`, defaulted to `[]`, because it's filled by an async patch
    /// right after the synchronous archival insert — capturing per-day steps
    /// needs a HealthKit query that can't run inline in the completion reducer.
    /// An empty value (a pre-patch read, or a rare archival-query failure) just
    /// hides the breakdown; the frozen totals above are unaffected.
    public var dailyEffort: [DayEffort]

    /// The colour morph this creature was raised as, or `nil` for the canonical
    /// species art. Frozen from the tank at archival, like everything else on
    /// this record - the gallery is a photo album, not a live mutation surface.
    ///
    /// Read by every surface that draws this one creature - the gallery cell
    /// for the species' most recent raising, the roster row, the entry, the
    /// share cards. It buys no extra slot: a morph creature counts toward the
    /// free-tier gallery cap like any other, and only wins its kept place ahead
    /// of a canonical one.
    public let variantID: String?

    /// Every morph bought for this tank, variant id to the transaction that
    /// paid for it - carried forward from the tank so the morph reconcile can
    /// still recognise its own work after the tank has been archived and
    /// replaced.
    ///
    /// The whole map rather than the applied one's transaction: each morph is
    /// its own purchase, and a replay of any of them has to be recognised.
    public let purchasedMorphs: [String: UInt64]

    /// Whether the tank behind this record ever carried a colour morph: one on
    /// it at archival, or one it bought and had since taken back off.
    ///
    /// **"Ever" rather than "now", because a morph can be reverted**, and its
    /// one reader asks about the money rather than the sprite: the paywall's
    /// buyer cohort is the whole measurement the $0.99 morph exists for, and
    /// reading `variantID` alone would drop a payer out of it the moment they
    /// changed their mind about the colour.
    ///
    /// It also decides the free-tier cap's **kept-slot preference**: within the
    /// three creatures the cap keeps, a commissioned one is preferred over a
    /// canonical one. That is deliberately a preference and no longer an
    /// exemption - exempting them outright let a $0.99 consumable buyable on
    /// every tank purchase the unlimited gallery a subscription sells.
    public var everCarriedMorph: Bool { variantID != nil || !purchasedMorphs.isEmpty }

    /// Whether $0.99 was ever actually spent on a morph here.
    ///
    /// **The narrower sibling of `everCarriedMorph`, and the difference is a
    /// subscriber.** Premium makes every morph free, so applying one sets
    /// `variantID` and records no purchase at all - which means the wider
    /// predicate calls a subscriber who never paid a morph buyer. That is right
    /// for the free-tier cap, which is asking "did somebody commission this
    /// creature" and should prefer a subscriber's morph too, and wrong for the
    /// analytics cohort, which exists to ask whether **buyers** subscribe more
    /// than matched non-buyers. One predicate cannot answer both.
    ///
    /// `purchasedMorphs` alone is enough for the buyer question, including the
    /// case the wider one was widened for: taking a morph back off deliberately
    /// leaves this map standing, so a payer who changed their mind about the
    /// colour is still here.
    public var everPurchasedMorph: Bool { !purchasedMorphs.isEmpty }

    public init(
        id: UUID = UUID(),
        tankID: UUID,
        tankOrdinal: Int,
        creatureName: String,
        species: Species,
        theme: SpeciesTheme,
        journeyID: String = "",
        waterSegmentsPerBar: Int = 5,
        stepsSegmentsPerBar: Int = 5,
        startedAt: Date,
        completedAt: Date,
        daysToComplete: Int,
        totalSteps: Int,
        totalWaterLogs: Int,
        decorPlacements: [DecorPlacement] = [],
        seed: UInt64,
        dailyEffort: [DayEffort] = [],
        variantID: String? = nil,
        purchasedMorphs: [String: UInt64] = [:]
    ) {
        self.id = id
        self.tankID = tankID
        self.tankOrdinal = tankOrdinal
        self.creatureName = creatureName
        self.species = species
        self.theme = theme
        self.journeyID = journeyID
        self.waterSegmentsPerBar = max(1, waterSegmentsPerBar)
        self.stepsSegmentsPerBar = max(1, stepsSegmentsPerBar)
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.daysToComplete = daysToComplete
        self.totalSteps = totalSteps
        self.totalWaterLogs = totalWaterLogs
        self.decorPlacements = decorPlacements
        self.seed = seed
        self.dailyEffort = dailyEffort
        self.variantID = variantID
        self.purchasedMorphs = purchasedMorphs
    }

    // MARK: Codable

    /// Backwards-compatible decoder so an archived gallery record from a
    /// build that pre-dates the `journeyID` field still decodes (defaults
    /// to `""`, which renderers translate to the theme's default journey).
    /// Same reasoning as `Tank`'s custom decoder — the gallery is the user's
    /// permanent record of past tanks, and an additive schema must never
    /// reject older entries.
    private enum CodingKeys: String, CodingKey {
        case id
        case tankID
        case tankOrdinal
        case creatureName
        case species
        case theme
        case journeyID
        case waterSegmentsPerBar
        case stepsSegmentsPerBar
        case startedAt
        case completedAt
        case daysToComplete
        case totalSteps
        case totalWaterLogs
        case decorPlacements
        case seed
        case dailyEffort
        case variantID
        case purchasedMorphs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.tankID = try c.decode(UUID.self, forKey: .tankID)
        self.tankOrdinal = try c.decode(Int.self, forKey: .tankOrdinal)
        self.creatureName = try c.decode(String.self, forKey: .creatureName)
        self.species = try c.decode(Species.self, forKey: .species)
        self.theme = try c.decode(SpeciesTheme.self, forKey: .theme)
        self.journeyID = try c.decodeIfPresent(String.self, forKey: .journeyID) ?? ""
        self.waterSegmentsPerBar = max(1, try c.decodeIfPresent(Int.self, forKey: .waterSegmentsPerBar) ?? 5)
        self.stepsSegmentsPerBar = max(1, try c.decodeIfPresent(Int.self, forKey: .stepsSegmentsPerBar) ?? 5)
        self.startedAt = try c.decode(Date.self, forKey: .startedAt)
        self.completedAt = try c.decode(Date.self, forKey: .completedAt)
        self.daysToComplete = try c.decode(Int.self, forKey: .daysToComplete)
        self.totalSteps = try c.decode(Int.self, forKey: .totalSteps)
        self.totalWaterLogs = try c.decode(Int.self, forKey: .totalWaterLogs)
        self.decorPlacements = try c.decode([DecorPlacement].self, forKey: .decorPlacements)
        self.seed = try c.decode(UInt64.self, forKey: .seed)
        self.dailyEffort = try c.decodeIfPresent([DayEffort].self, forKey: .dailyEffort) ?? []
        // Absent means the canonical creature - every record archived before
        // morphs shipped, and every creature whose owner did not buy one.
        self.variantID = try c.decodeIfPresent(String.self, forKey: .variantID)
        self.purchasedMorphs =
            try c.decodeIfPresent([String: UInt64].self, forKey: .purchasedMorphs) ?? [:]
    }
}
