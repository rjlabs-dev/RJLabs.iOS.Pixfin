/// One day of a tank's lifecycle — the steps taken that day. Frozen into
/// `GalleryRecord.dailyEffort` at archival (day 1 → day N) so the gallery's
/// per-tank breakdown renders from the record alone, without re-querying
/// HealthKit.
public struct DayEffort: Hashable, Codable, Sendable {
    public let steps: Int

    public init(steps: Int) {
        self.steps = steps
    }
}
