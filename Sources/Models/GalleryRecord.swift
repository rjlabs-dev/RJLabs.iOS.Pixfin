import Foundation

/// A completed tank, archived to the user's lifetime creature gallery.
///
/// Derived from `Tank` at archive time: when the water bar reaches 5/5 the
/// active tank's state is projected into a `GalleryRecord` and appended to
/// `@Shared(.galleryRecords)`. The live `Tank` carries in-progress state
/// (current bar values, the running water log) that's noise once archived,
/// so this is a thinner snapshot of just the fields the gallery cell + detail
/// view need.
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
/// `decorPlacements` is empty for any tank archived before `DecorStoreFeature`
/// ships. The field is declared up front so the JSON shape (and any future
/// CloudKit record schema) doesn't need to gain a column later — record-type
/// schema additions in CloudKit are painful once a record is in the wild.
///
/// `seed` lets the future "re-render this tank" path in `CreatureDetailView`
/// reproduce the original placement randomization deterministically.
public struct GalleryRecord: Identifiable, Hashable, Codable, Sendable {

    public let id: UUID
    public let tankID: UUID
    public let tankOrdinal: Int
    public let creatureName: String
    public let species: Species
    public let theme: SpeciesTheme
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

    public init(
        id: UUID = UUID(),
        tankID: UUID,
        tankOrdinal: Int,
        creatureName: String,
        species: Species,
        theme: SpeciesTheme,
        startedAt: Date,
        completedAt: Date,
        daysToComplete: Int,
        totalSteps: Int,
        totalWaterLogs: Int,
        decorPlacements: [DecorPlacement] = [],
        seed: UInt64
    ) {
        self.id = id
        self.tankID = tankID
        self.tankOrdinal = tankOrdinal
        self.creatureName = creatureName
        self.species = species
        self.theme = theme
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.daysToComplete = daysToComplete
        self.totalSteps = totalSteps
        self.totalWaterLogs = totalWaterLogs
        self.decorPlacements = decorPlacements
        self.seed = seed
    }
}
