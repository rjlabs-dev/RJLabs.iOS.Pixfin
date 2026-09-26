import Foundation

/// A single calendar day paired with a non-negative count value.
///
/// Used by the per-day aggregation methods on `HealthKitService` - the
/// Progress tab's one read of the reader's history, which every card there
/// slices, and the week today's walk is set from. Producers MUST emit one
/// `DayCount` per calendar day in the queried `[from, to)` window, including
/// zero-count days, so consumers can render a fixed-length bar series without
/// compensating for missing buckets.
///
/// Identified by `day`, so a `[DayCount]` is directly `Identifiable` in
/// SwiftUI Charts / `ForEach` without an explicit `id:` keypath.
public struct DayCount: Hashable, Codable, Sendable, Identifiable {

    public var id: DayKey { day }
    public let day: DayKey
    public let count: Int

    public init(day: DayKey, count: Int) {
        self.day = day
        self.count = count
    }
}
