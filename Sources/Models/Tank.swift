import Foundation

/// A tank is a single in-progress aquarium run. The `tankStartStepsSnapshot`
/// records the user's lifetime HealthKit step count at tank-creation time so
/// the per-tank steps bar can render `(currentLifetimeSteps - snapshot)` —
/// HealthKit owns the lifetime counter and we can't reset it, so we subtract
/// the snapshot to get the per-tank delta. From the user's perspective the
/// bar reads 0 on tank start regardless of their lifetime walking history.
///
/// This is intentionally minimal — TankFeature will extend it with companion
/// species, water logs, decor placements, day counter, etc. when that target
/// lands. HealthSync only needs identity + start time + the steps snapshot.
public struct Tank: Identifiable, Hashable, Codable, Sendable {

    public let id: UUID
    public let startedAt: Date
    public let tankStartStepsSnapshot: Int

    public init(
        id: UUID = UUID(),
        startedAt: Date,
        tankStartStepsSnapshot: Int
    ) {
        self.id = id
        self.startedAt = startedAt
        self.tankStartStepsSnapshot = tankStartStepsSnapshot
    }
}
