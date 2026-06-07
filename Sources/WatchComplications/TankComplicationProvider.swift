import AppDependencies
import Foundation
import Models
import WidgetKit

/// One complication timeline entry — a point-in-time view of the synced tank.
public struct TankComplicationEntry: TimelineEntry, Sendable {
    public let date: Date
    public let snapshot: WatchTankSnapshot

    public init(date: Date, snapshot: WatchTankSnapshot) {
        self.date = date
        self.snapshot = snapshot
    }
}

/// Feeds the tank complication from the latest `WatchTankSnapshot` the watch app
/// cached to the App Group container (written by `WatchSyncService` on each
/// WCSession delivery).
///
/// The timeline is a single entry: the watch app calls
/// `WidgetCenter.reloadAllTimelines()` when fresh data arrives, so the
/// complication updates on data change rather than a fixed schedule. A coarse
/// hourly `.after` policy is the only fallback, so the day counter still
/// advances if no sync happens for a while.
public struct TankComplicationProvider: TimelineProvider {

    public init() {}

    private func currentEntry() -> TankComplicationEntry {
        TankComplicationEntry(date: Date(), snapshot: WatchSnapshotStore.load() ?? .empty)
    }

    public func placeholder(in context: Context) -> TankComplicationEntry {
        currentEntry()
    }

    public func getSnapshot(
        in context: Context,
        completion: @escaping (TankComplicationEntry) -> Void
    ) {
        completion(currentEntry())
    }

    public func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<TankComplicationEntry>) -> Void
    ) {
        let next = Date().addingTimeInterval(60 * 60)
        completion(Timeline(entries: [currentEntry()], policy: .after(next)))
    }
}
