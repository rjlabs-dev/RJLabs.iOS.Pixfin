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
/// `WatchTankSnapshot` (bars, stage, day, today's count) shared verbatim with
/// the watch, so the widget renders without re-deriving anything and the two
/// glance surfaces can't drift. The app writes it to the App Group container on
/// every change; the widget process reads it.
///
/// The timeline is two entries — now and the next local midnight — so the day
/// counter and today's count roll over without a push; the app reloads on every
/// change, so the common case is reload-driven with the midnight entry as the
/// only scheduled fallback. Each entry recomputes `dayNumber` for its date and
/// resets `todayWaterCount` to 0 once the date rolls past the snapshot's day; the
/// per-tank cumulative `tankWaterLogCount` (the bar) is carried forward unchanged.
public struct TankWidgetProvider: TimelineProvider {

    public init() {}

    /// The cached snapshot re-projected onto `date` — the stored tank + lifetime
    /// counters are fixed, but the day counter and today's water count are
    /// recomputed for `date` so a future-dated entry advances at midnight.
    private func entry(at date: Date) -> TankWidgetEntry {
        let stored = WidgetSnapshotStore.load() ?? .empty
        // The per-tank cumulative count is fixed across the timeline (the user
        // isn't logging while a future entry renders), so carry it forward;
        // today's count resets to 0 once `date` rolls past the day the phone
        // built the snapshot. The phone computes both from the lifetime log,
        // which the widget process doesn't read.
        let sameDay = Calendar.current.isDate(date, inSameDayAs: stored.generatedAt)
        let snapshot = WatchTankSnapshot.make(
            tank: stored.tank,
            currentLifetimeSteps: stored.currentLifetimeSteps,
            tankWaterLogCount: stored.tankWaterLogCount,
            todayWaterCount: sameDay ? stored.todayWaterCount : 0,
            creaturesRaised: stored.creaturesRaised,
            daysActive: stored.daysActive,
            now: date
        )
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
