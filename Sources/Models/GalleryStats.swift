import Foundation

/// Lifetime aggregates surfaced in the Gallery tab's stats header.
///
/// `lifetimeSteps` and `lifetimeWaterLogs` are *contribution* totals — the
/// sum across every tank the user has had (each archived tank's recorded
/// totals plus the active tank's in-progress amount), not raw device
/// counters. They're shown as two explicit numbers in the header; an earlier
/// single "composite score" summed them, but steps and water logs are
/// different units (steps swamp the log count), so the sum was meaningless.
/// Build them with `contributed(records:currentTank:currentLifetimeSteps:daysActive:)`.
///
/// `creaturesRaisedCount` is intentionally absent — the Gallery feature
/// derives it from `state.records.count` directly, avoiding a redundant
/// stat that has to stay in sync with the records list.
public struct GalleryStats: Hashable, Codable, Sendable {

    public let lifetimeSteps: Int
    public let lifetimeWaterLogs: Int
    public let daysActiveCount: Int

    public init(
        lifetimeSteps: Int,
        lifetimeWaterLogs: Int,
        daysActiveCount: Int
    ) {
        self.lifetimeSteps = lifetimeSteps
        self.lifetimeWaterLogs = lifetimeWaterLogs
        self.daysActiveCount = daysActiveCount
    }

    public static let zero = GalleryStats(
        lifetimeSteps: 0,
        lifetimeWaterLogs: 0,
        daysActiveCount: 0
    )

    /// Lifetime contributions summed across every tank: each archived
    /// record's totals plus the active tank's in-progress amount. The active
    /// tank's step contribution is the same delta the home steps bar shows —
    /// `currentLifetimeSteps - tankStartStepsSnapshot`, clamped at 0 so a
    /// mid-day snapshot or a HealthKit day-reset can't push it negative.
    public static func contributed(
        records: [GalleryRecord],
        currentTank: Tank?,
        currentLifetimeSteps: Int,
        daysActive: Int
    ) -> GalleryStats {
        let archivedSteps = records.reduce(0) { $0 + $1.totalSteps }
        let archivedWaterLogs = records.reduce(0) { $0 + $1.totalWaterLogs }
        let activeSteps = currentTank
            .map { max(0, currentLifetimeSteps - $0.tankStartStepsSnapshot) } ?? 0
        let activeWaterLogs = currentTank?.waterLogs.count ?? 0
        return GalleryStats(
            lifetimeSteps: archivedSteps + activeSteps,
            lifetimeWaterLogs: archivedWaterLogs + activeWaterLogs,
            daysActiveCount: daysActive
        )
    }
}
