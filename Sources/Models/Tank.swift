import Foundation

/// A single in-progress aquarium run.
///
/// Three snapshot fields are captured at tank-creation time and don't change:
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
/// `waterLogs` is the only mutable field — appended by ProgressionFeature as
/// the user logs water. The lifetime hydration log lives separately in
/// `HydrationRepository`; this list is the per-tank slice that drives the
/// water bar and tank-completion gate.
public struct Tank: Identifiable, Hashable, Codable, Sendable {

    public let id: UUID
    public let startedAt: Date
    public let tankStartStepsSnapshot: Int
    public let tankOrdinal: Int
    public let companionSpecies: Species
    public var waterLogs: [HydrationEntry]

    public init(
        id: UUID = UUID(),
        startedAt: Date,
        tankStartStepsSnapshot: Int,
        tankOrdinal: Int,
        companionSpecies: Species,
        waterLogs: [HydrationEntry] = []
    ) {
        self.id = id
        self.startedAt = startedAt
        self.tankStartStepsSnapshot = tankStartStepsSnapshot
        self.tankOrdinal = tankOrdinal
        self.companionSpecies = companionSpecies
        self.waterLogs = waterLogs
    }
}
