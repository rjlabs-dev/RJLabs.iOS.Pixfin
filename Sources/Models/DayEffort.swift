/// One day of a tank's lifecycle — the steps taken and the water logged that
/// day. Frozen into `GalleryRecord.dailyEffort` at archival (day 1 → day N) so
/// the gallery's per-tank breakdown renders from the record alone, without
/// re-querying HealthKit or the lifetime hydration log.
public struct DayEffort: Hashable, Codable, Sendable {
    public let steps: Int
    public let waterLogs: Int

    public init(steps: Int, waterLogs: Int) {
        self.steps = steps
        self.waterLogs = waterLogs
    }
}
