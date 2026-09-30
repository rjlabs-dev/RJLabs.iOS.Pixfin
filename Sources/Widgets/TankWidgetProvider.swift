import AppDependencies
import Foundation
import Models
import Progression
import UIKit
import WidgetKit

/// One home-screen-widget timeline entry — a point-in-time view of the tank.
public struct TankWidgetEntry: TimelineEntry, Sendable {
    public let date: Date
    public let snapshot: WatchTankSnapshot
    /// The creature's growth-stage sprite, resolved by the provider from
    /// `CreatureSpriteCache` because this extension does not ship the art
    /// catalog (see `TankWidgetView.sprite`).
    ///
    /// It is carried on the entry rather than read inside the view so the view
    /// stays a pure function of its entry. The cache is a file in a shared App
    /// Group container, invisible to any `withDependencies` override, so a view
    /// that read it directly would render whatever that container happened to
    /// hold - making the snapshot baselines depend on state written by an
    /// unrelated test bundle or a previous dev run. This is the widget's
    /// equivalent of the watch gating on `WatchAppFeature.State.cachedSpriteKey`.
    ///
    /// `nil` in tests and previews, which is what makes them deterministic.
    public let sprite: UIImage?

    public init(date: Date, snapshot: WatchTankSnapshot, sprite: UIImage? = nil) {
        self.date = date
        self.snapshot = snapshot
        self.sprite = sprite
    }
}

/// Feeds the home-screen tank widget from the App Group snapshot the app caches
/// via `WidgetSnapshotStore` (written by `WatchSyncFeature` on every gameplay
/// change — the *same* `WatchTankSnapshot` the watch receives, so the surfaces
/// can't drift).
///
/// **Why a file and not the `@Shared` slices:** the snapshot is a fully-computed
/// `WatchTankSnapshot` (tank, step count, day) shared verbatim with the watch, so the widget renders without re-deriving anything and the two
/// glance surfaces can't drift. The app writes it to the App Group container on
/// every change; the widget process reads it.
///
/// The timeline is two entries — now and the next local midnight — so the day
/// counter rolls over without a push; the app reloads on every change, so the
/// common case is reload-driven with the midnight entry as the only scheduled
/// fallback. Each entry recomputes `dayNumber` for its date and carries today's
/// walk onto it (no steps yet against the last goal, once past midnight); the tank
/// and its step count (the bar) are carried forward unchanged.
public struct TankWidgetProvider: TimelineProvider {

    public init() {}

    /// The stored snapshot re-projected onto `date`.
    ///
    /// The tank and the lifetime counters are fixed across the timeline, so they
    /// ride through; the day counter is recomputed and today's walk carried onto the
    /// entry's day, so a future-dated entry advances the one and empties the other at
    /// midnight, when nothing has read the new day's steps yet.
    ///
    /// One consequence worth knowing: `make` stamps `generatedAt` with the date
    /// it is given, so a re-projected snapshot's `generatedAt` is the *entry's*
    /// date rather than when the app wrote it. Nothing on this surface reads it,
    /// and the watch complication re-projects the same way - but do not read it
    /// here as a "last written" timestamp.
    ///
    /// Deliberately `internal` and `static` rather than folded into the private
    /// instance method below, and deliberately returning the snapshot rather than
    /// a whole entry. The store it reads and the sprite cache the entry needs are
    /// both files in a shared App Group container that no dependency override
    /// reaches, so handing the stored snapshot in and leaving the sprite lookup
    /// outside is the only way a test can exercise the roll-over without writing
    /// global state an unrelated test bundle then inherits. Leaving the sprite
    /// out costs the test nothing: the creature it is chosen for derives from the
    /// tank and the bar, and this function changes neither.
    static func snapshot(
        from stored: WatchTankSnapshot,
        at date: Date,
        calendar: Calendar = .current
    ) -> WatchTankSnapshot {
        WatchTankSnapshot.make(
            tank: stored.tank,
            currentLifetimeSteps: stored.currentLifetimeSteps,
            dailyWalk: stored.dailyWalk,
            creaturesRaised: stored.creaturesRaised,
            daysActive: stored.daysActive,
            now: date,
            calendar: calendar
        )
    }

    /// The first instant of the day after `date`.
    ///
    /// Taken from the calendar's own day boundary rather than by adding 86,400
    /// seconds, because in a zone that shifts its clocks at midnight that day has
    /// no 00:00 at all and a naive day's worth of seconds schedules the roll-over
    /// a whole day late.
    ///
    /// Public for Settings, whose picture of the widget turns its day over where
    /// this timeline does.
    public static func nextLocalMidnight(after date: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: date) ?? date)
    }

    /// One timeline entry for `date`: the cached snapshot re-projected onto it,
    /// with the creature's sprite for that snapshot.
    private func entry(at date: Date) -> TankWidgetEntry {
        Self.currentEntry(at: date)
    }

    /// The entry the widget draws at `date`, from what the app has cached: the same one the
    /// system's widget gallery previews.
    ///
    /// Public for the app's widget how-to, whose picture of the gallery draws the reader's own
    /// tank through `TankWidgetShowcase` from exactly this, so the widget in the picture is the
    /// one they are about to add. It reads two files in the App Group container, the snapshot
    /// and the sprite, so call it off the main thread.
    public static func currentEntry(at date: Date = Date()) -> TankWidgetEntry {
        let snapshot = Self.snapshot(from: WidgetSnapshotStore.load() ?? .empty, at: date)
        return TankWidgetEntry(date: date, snapshot: snapshot, sprite: Self.sprite(for: snapshot))
    }

    /// The creature sprite for `snapshot`, from the App Group cache the host app
    /// writes on every gameplay change.
    ///
    /// The species and stage come from the same `WatchTankSnapshot.creature`
    /// derivation the watch uses, so the two glance surfaces can never disagree
    /// about which sprite is current. `nil` with no tank, or before the app has
    /// written one - the view then falls back to the species' SF Symbol.
    private static func sprite(for snapshot: WatchTankSnapshot) -> UIImage? {
        guard let creature = snapshot.creature else { return nil }
        return CreatureSpriteCache.image(
            species: creature.species,
            stage: creature.stage,
            variantID: creature.variantID
        )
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
        let nextMidnight = Self.nextLocalMidnight(after: now)
        // Entry now + one at the next local midnight so "Day N" and today's
        // count advance on the day rollover even with no intervening reload.
        let entries = [entry(at: now), entry(at: nextMidnight)]
        completion(Timeline(entries: entries, policy: .after(nextMidnight)))
    }
}
