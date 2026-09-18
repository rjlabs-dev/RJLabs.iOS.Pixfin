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
/// The timeline is two entries - now and the next local midnight - so the day
/// counter and today's count roll over without a delivery; the watch app calls
/// `WidgetCenter.reloadAllTimelines()` whenever fresh data lands, so the common
/// case is delivery-driven with the midnight entry as the only scheduled
/// fallback. Each entry recomputes `dayNumber` for its own date and resets
/// `todayWaterCount` to 0 once the date rolls past the day the phone built the
/// snapshot; the per-tank cumulative `tankWaterLogCount` (the bar) is carried
/// forward unchanged. Same shape as the iOS home-screen widget's provider, which
/// re-projects for the same reason.
///
/// **Why the entries cannot render the stored snapshot verbatim:** `dayNumber`
/// and `todayWaterCount` are baked in by the phone at push time, and the phone
/// pushes on gameplay change - nothing changes at midnight. Handing the stored
/// values straight through left the wrist on yesterday's day counter and
/// yesterday's count until the next water log or step delivery, which can be
/// most of a day. The previous hourly `.after` policy did not rescue that: it
/// re-ran the provider, but the provider recomputed nothing, so an hourly wake
/// spent refresh budget to render the identical stale entry.
public struct TankComplicationProvider: TimelineProvider {

    public init() {}

    /// The stored snapshot re-projected onto `date`, as one timeline entry.
    ///
    /// The tank and the lifetime counters are fixed across the timeline, so they
    /// ride through; only the two day-scoped readings are recomputed. Today's
    /// count resets to 0 once `date` rolls past the day the phone generated the
    /// snapshot - the watch cannot recount it, because the lifetime hydration
    /// log lives on the phone and never crosses the device boundary, so 0 is the
    /// honest answer for a day the phone has not reported on yet.
    ///
    /// One consequence worth knowing: `make` stamps `generatedAt` with the date
    /// it is given, so a re-projected snapshot's `generatedAt` is the *entry's*
    /// date rather than when the phone pushed. Nothing on this surface reads it
    /// (it exists for the watch app's newer-delivery-wins check), and the iOS
    /// widget re-projects the same way - but do not read it here as a "last
    /// synced" timestamp.
    ///
    /// Deliberately `internal` and `static` rather than folded into the private
    /// instance method below: the store it reads is a file in a shared App Group
    /// container that no dependency override reaches, so handing the stored
    /// snapshot in is the only way a test can exercise the roll-over without
    /// writing global state an unrelated test bundle then inherits.
    static func entry(
        from stored: WatchTankSnapshot,
        at date: Date,
        calendar: Calendar = .current
    ) -> TankComplicationEntry {
        let sameDay = calendar.isDate(date, inSameDayAs: stored.generatedAt)
        let snapshot = WatchTankSnapshot.make(
            tank: stored.tank,
            currentLifetimeSteps: stored.currentLifetimeSteps,
            tankWaterLogCount: stored.tankWaterLogCount,
            todayWaterCount: sameDay ? stored.todayWaterCount : 0,
            creaturesRaised: stored.creaturesRaised,
            daysActive: stored.daysActive,
            now: date,
            calendar: calendar
        )
        return TankComplicationEntry(date: date, snapshot: snapshot)
    }

    /// The first instant of the day after `date`.
    ///
    /// Taken from the calendar's own day boundary rather than by adding 86,400
    /// seconds, because in a zone that shifts its clocks at midnight that day has
    /// no 00:00 at all and a naive day's worth of seconds schedules the roll-over
    /// a whole day late.
    static func nextLocalMidnight(after date: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: date) ?? date)
    }

    private func entry(at date: Date) -> TankComplicationEntry {
        Self.entry(from: WatchSnapshotStore.load() ?? .empty, at: date)
    }

    public func placeholder(in context: Context) -> TankComplicationEntry {
        entry(at: Date())
    }

    public func getSnapshot(
        in context: Context,
        completion: @escaping (TankComplicationEntry) -> Void
    ) {
        completion(entry(at: Date()))
    }

    public func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<TankComplicationEntry>) -> Void
    ) {
        let now = Date()
        let nextMidnight = Self.nextLocalMidnight(after: now)
        // Entry now + one at the next local midnight so "Day N" and today's
        // count advance on the roll-over even with no intervening delivery.
        completion(
            Timeline(
                entries: [entry(at: now), entry(at: nextMidnight)],
                policy: .after(nextMidnight)
            )
        )
    }
}
