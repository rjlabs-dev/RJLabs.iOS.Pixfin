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
    let weather: TankWidgetWeatherState

    public init(date: Date, snapshot: WatchTankSnapshot, sprite: UIImage? = nil) {
        self.init(date: date, snapshot: snapshot, sprite: sprite, weather: .hidden)
    }

    init(date: Date, snapshot: WatchTankSnapshot, sprite: UIImage?, weather: TankWidgetWeatherState) {
        self.date = date
        self.snapshot = snapshot
        self.sprite = sprite
        self.weather = weather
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
/// The timeline includes now and the next local midnight so the day
/// counter rolls over without a push; the app reloads on every change, so the
/// common case is reload-driven. The large and extra-large portrait widgets with
/// weather also schedule a refresh while keeping the last reading visible. Each entry projects the day counter
/// and walk onto its date. The tank and its step count carry forward unchanged.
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
        completion: @escaping @Sendable (Timeline<TankWidgetEntry>) -> Void
    ) {
        let current = entry(at: Date())
        let family = context.family
        guard Self.fetchesWeather(for: family), !context.isPreview, Self.wantsWeather(in: current) else {
            completion(Self.timeline(for: current))
            return
        }

        Task {
            guard await TankWidgetWeatherSource.isLocationAuthorized() else {
                // Weather is on, so the tall tile still draws its sky: the neutral one
                // of a failed fetch, with no readout claiming any weather. The large
                // tile has only a line of type to give, and gives nothing.
                completion(Self.timeline(for: current, fallback: Self.drawsSky(for: family) ? .unavailable : .hidden))
                return
            }
            let weather = await TankWidgetWeatherSource.shared.current()
            // Settings, location permission or the tank can change during the fetch.
            let locationAuthorized = await TankWidgetWeatherSource.isLocationAuthorized()
            let latest = Self.currentEntry()
            let showsWeather = locationAuthorized && Self.wantsWeather(in: latest)
            completion(Self.timeline(
                for: latest,
                weather: showsWeather ? weather : nil,
                refreshesWeather: showsWeather,
                fallback: !locationAuthorized && Self.wantsWeather(in: latest) && Self.drawsSky(for: family)
                    ? .unavailable : nil
            ))
        }
    }

    /// The families that fetch weather: the large tile's line of type and the
    /// extra-large portrait tile's sky. The others have no room for either.
    static func fetchesWeather(for family: WidgetFamily) -> Bool {
        family == .systemLarge || drawsSky(for: family)
    }

    /// The families that draw the tank's weather sky over their water.
    static func drawsSky(for family: WidgetFamily) -> Bool {
        family.isExtraLargePortrait
    }

    private static func wantsWeather(in entry: TankWidgetEntry) -> Bool {
        guard let tank = entry.snapshot.tank else { return false }
        return !tank.isCompleted && !tank.blocksWeather && WidgetSnapshotStore.weatherEnabled
    }

    /// `fallback` overrides what the timeline draws with no reading: by default the
    /// unavailable state while weather is being refreshed and nothing otherwise.
    private static func timeline(
        for current: TankWidgetEntry,
        weather: TankWidgetWeather? = nil,
        refreshesWeather: Bool = false,
        fallback override: TankWidgetWeatherState? = nil
    ) -> Timeline<TankWidgetEntry> {
        let midnight = nextLocalMidnight(after: current.date)
        let fallback: TankWidgetWeatherState = override ?? (refreshesWeather ? .unavailable : .hidden)
        // Like the Tank screen, keep the last reading until a refresh answers.
        // Midnight rolls the walk and day counter forward independently of weather.
        let weatherState = weather.map(TankWidgetWeatherState.current) ?? fallback
        let entries = [
            TankWidgetEntry(
                date: current.date,
                snapshot: current.snapshot,
                sprite: current.sprite,
                weather: weatherState
            ),
            TankWidgetEntry(
                date: midnight,
                snapshot: snapshot(from: current.snapshot, at: midnight),
                sprite: current.sprite,
                weather: weatherState
            ),
        ]
        // A transient location or network failure should be retried sooner than
        // a successful refresh. WidgetKit decides when the retry can run.
        let retry = current.date.addingTimeInterval(5 * 60)
        let refresh = refreshesWeather
            ? min(midnight, weather?.expiresAt ?? retry)
            : midnight
        return Timeline(entries: entries, policy: .after(refresh))
    }
}
