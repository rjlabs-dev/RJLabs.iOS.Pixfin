import AppDependencies
import Foundation
import Models
import WidgetKit

/// One home-screen-widget timeline entry — a point-in-time view of the tank.
public struct TankWidgetEntry: TimelineEntry, Sendable {
    public let date: Date
    public let snapshot: WatchTankSnapshot

    public init(date: Date, snapshot: WatchTankSnapshot) {
        self.date = date
        self.snapshot = snapshot
    }
}

/// Feeds the home-screen tank widget from the App Group snapshot the app caches
/// via `WidgetSnapshotStore` (written by `WatchSyncFeature` on every gameplay
/// change — the *same* `WatchTankSnapshot` the watch receives, so the surfaces
/// can't drift).
///
/// **Why a file and not the `@Shared` slices:** the snapshot is a fully-computed
/// `WatchTankSnapshot` (bars, stage, day, today's count) shared verbatim with
/// the watch, so the widget renders without re-deriving anything and the two
/// glance surfaces can't drift. The app writes it to the App Group container on
/// every change; the widget process reads it.
///
/// The timeline is two entries — now and the next local midnight — so the day
/// counter and today's count roll over without a push; the app reloads on every
/// change, so the common case is reload-driven with the midnight entry as the
/// only scheduled fallback. Each entry re-derives the date-dependent fields
/// (`dayNumber`, `todayWaterCount`) from the stored tank for that entry's date.
public struct TankWidgetProvider: TimelineProvider {

    public init() {}

    /// The cached snapshot re-projected onto `date` — the stored tank + lifetime
    /// counters are fixed, but the day counter and today's water count are
    /// recomputed for `date` so a future-dated entry advances at midnight.
    private func entry(at date: Date) -> TankWidgetEntry {
        let stored = WidgetSnapshotStore.load() ?? .empty
        let snapshot = WatchTankSnapshot.make(
            tank: stored.tank,
            currentLifetimeSteps: stored.currentLifetimeSteps,
            creaturesRaised: stored.creaturesRaised,
            daysActive: stored.daysActive,
            now: date
        )
        return TankWidgetEntry(date: date, snapshot: snapshot)
    }

    public func placeholder(in context: Context) -> TankWidgetEntry {
        entry(at: Date())
    }

    public func getSnapshot(
        in context: Context,
        completion: @escaping (TankWidgetEntry) -> Void
    ) {
        completion(entry(at: Date()))
    }

    public func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<TankWidgetEntry>) -> Void
    ) {
        let now = Date()
        let calendar = Calendar.current
        let startOfTomorrow = calendar.startOfDay(
            for: calendar.date(byAdding: .day, value: 1, to: now) ?? now
        )
        // Entry now + one at the next local midnight so "Day N" and today's
        // count advance on the day rollover even with no intervening reload.
        let entries = [entry(at: now), entry(at: startOfTomorrow)]
        completion(Timeline(entries: entries, policy: .after(startOfTomorrow)))
    }
}
