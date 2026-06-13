import Foundation

/// Lifetime aggregates surfaced in the Gallery tab's stats header.
///
/// `lifetimeSteps` is a *contribution* total — each archived tank's recorded
/// steps plus the active tank's in-progress delta (not a raw device counter).
/// `lifetimeWaterLogs` is the lifetime hydration-log count (every log across
/// every tank). They're shown as two explicit numbers in the header; an
/// earlier single "composite score" summed them, but steps and water logs are
/// different units (steps swamp the log count), so the sum was meaningless.
/// Build with `contributed(records:currentTank:currentLifetimeSteps:lifetimeWaterLogs:daysActive:)`.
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

    /// Lifetime steps contributed across every tank: each archived record's
    /// `totalSteps` plus the active tank's in-progress delta. The active delta
    /// is the value the home steps bar shows —
    /// `currentLifetimeSteps - tankStartStepsSnapshot`, clamped at 0. With the
    /// observer anchored at a fixed lifetime date, `currentLifetimeSteps` is
    /// monotonic, so this delta is correct across day boundaries.
    ///
    /// `lifetimeWaterLogs` is passed in (the hydration-log count — every log
    /// across every tank), not re-derived here.
    public static func contributed(
        records: [GalleryRecord],
        currentTank: Tank?,
        currentLifetimeSteps: Int,
        lifetimeWaterLogs: Int,
        daysActive: Int
    ) -> GalleryStats {
        let archivedSteps = records.reduce(0) { $0 + $1.totalSteps }
        let activeSteps = currentTank
            .map { max(0, currentLifetimeSteps - $0.tankStartStepsSnapshot) } ?? 0
        return GalleryStats(
            lifetimeSteps: archivedSteps + activeSteps,
            lifetimeWaterLogs: lifetimeWaterLogs,
            daysActiveCount: daysActive
        )
    }
}
