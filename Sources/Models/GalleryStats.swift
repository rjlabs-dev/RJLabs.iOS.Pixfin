import Foundation

/// Lifetime aggregates surfaced in the Gallery tab's stats header.
///
/// `lifetimeSteps` is a *contribution* total — each archived tank's recorded
/// steps plus the active tank's in-progress delta (not a raw device counter).
/// Build with `contributed(records:currentTank:currentLifetimeSteps:daysActive:)`.
///
/// `creaturesRaisedCount` is intentionally absent — the Gallery feature
/// derives it from `state.records.count` directly, avoiding a redundant
/// stat that has to stay in sync with the records list.
public struct GalleryStats: Hashable, Codable, Sendable {

    public let lifetimeSteps: Int
    public let daysActiveCount: Int

    public init(
        lifetimeSteps: Int,
        daysActiveCount: Int
    ) {
        self.lifetimeSteps = lifetimeSteps
        self.daysActiveCount = daysActiveCount
    }

    public static let zero = GalleryStats(
        lifetimeSteps: 0,
        daysActiveCount: 0
    )

    /// Lifetime steps contributed across every tank: each archived record's
    /// `totalSteps` plus the active tank's steps. The active value is
    /// `currentLifetimeSteps` read directly — HealthSync anchors the step
    /// observer at the active tank's `startedAt`, so the counter already means
    /// "steps since this tank" and holds across day boundaries. (The legacy
    /// `tankStartStepsSnapshot` is ignored — subtracting it double-counted a
    /// stale baseline.) Contributes 0 when no tank is active.
    public static func contributed(
        records: [GalleryRecord],
        currentTank: Tank?,
        currentLifetimeSteps: Int,
        daysActive: Int
    ) -> GalleryStats {
        let archivedSteps = records.reduce(0) { $0 + $1.totalSteps }
        // `currentLifetimeSteps` is the active tank's own count (HealthSync
        // anchors the observer at the tank's `startedAt`), added directly — 0
        // when no tank is active, so the raw device counter never leaks in.
        let activeSteps = currentTank == nil ? 0 : max(0, currentLifetimeSteps)
        return GalleryStats(
            lifetimeSteps: archivedSteps + activeSteps,
            daysActiveCount: daysActive
        )
    }
}
