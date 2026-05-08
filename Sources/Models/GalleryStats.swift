import Foundation

/// Lifetime aggregates surfaced in the Gallery tab's stats header.
///
/// `compositeScore` is the sum of `lifetimeSteps + lifetimeWaterLogs` — a
/// single vanity number that climbs from Day 1 (even before the user has
/// matured their first creature). Steps dominate the magnitude; water logs
/// are counted 1:1 alongside them.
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

    public var compositeScore: Int {
        lifetimeSteps + lifetimeWaterLogs
    }

    public static let zero = GalleryStats(
        lifetimeSteps: 0,
        lifetimeWaterLogs: 0,
        daysActiveCount: 0
    )
}
