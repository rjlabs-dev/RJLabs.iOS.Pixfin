import Foundation

/// A single in-progress aquarium run.
///
/// Snapshot fields captured at tank-creation time and immutable for the
/// tank's life:
///  - `tankStartStepsSnapshot` records the user's lifetime HealthKit step count
///    so the per-tank steps bar can render `(currentLifetimeSteps - snapshot)`.
///    HealthKit owns the lifetime counter and can't be reset; the snapshot lets
///    us render the per-tank delta. From the user's perspective the bar reads 0
///    on tank start regardless of their lifetime walking history.
///  - `tankOrdinal` is the user's lifetime tank number (1st-ever / 2nd-ever /
///    3rd-and-onward), captured from `lifetimeTanksStarted` at creation time.
///    Drives the ordinal-based progression budgets (50k/75k/100k steps,
///    15/23/30 water logs).
///  - `companionSpecies` is the species the user picked at tank creation;
///    locked for the tank's lifetime.
///
/// Mutable fields:
///  - `waterLogs` — appended by ProgressionFeature as the user logs water.
///    The lifetime hydration log lives separately in `HydrationRepository`;
///    this list is the per-tank slice that drives the water bar and
///    tank-completion gate.
///  - `completedAt` — set when the water bar reaches 5/5 and the creature
///    matures. Stays `nil` for the tank's active life. Once non-nil the tank
///    is archived to the gallery and surplus water logs are dropped.
///  - `companionName` — the user's chosen name for the central creature.
///    Set at tank creation, editable via the active-tank rename window
///    (long-press creature → name edit) but frozen at archive time.
///  - `decorPlacements` — cosmetic items the user has placed in the tank.
///    Initialized at creation to the theme's 2–3 default starter items;
///    mutated as the user opens the decor catalog and rearranges.
public struct Tank: Identifiable, Hashable, Codable, Sendable {

    public let id: UUID
    public let startedAt: Date
    public let tankStartStepsSnapshot: Int
    public let tankOrdinal: Int
    public let companionSpecies: Species
    public var companionName: String
    public var waterLogs: [HydrationEntry]
    public var decorPlacements: [DecorPlacement]
    public var completedAt: Date?

    public init(
        id: UUID = UUID(),
        startedAt: Date,
        tankStartStepsSnapshot: Int,
        tankOrdinal: Int,
        companionSpecies: Species,
        companionName: String = "",
        waterLogs: [HydrationEntry] = [],
        decorPlacements: [DecorPlacement] = [],
        completedAt: Date? = nil
    ) {
        self.id = id
        self.startedAt = startedAt
        self.tankStartStepsSnapshot = tankStartStepsSnapshot
        self.tankOrdinal = tankOrdinal
        self.companionSpecies = companionSpecies
        self.companionName = companionName
        self.waterLogs = waterLogs
        self.decorPlacements = decorPlacements
        self.completedAt = completedAt
    }

    /// Whether the tank has reached `mature` and been archived. Derived from
    /// `completedAt` — call sites read this instead of tracking a separate
    /// phase enum, so persistence (`@Shared(.fileStorage) Tank?`) stays
    /// single-blob without a parallel state field.
    public var isCompleted: Bool { completedAt != nil }
}
