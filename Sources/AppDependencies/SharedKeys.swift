import Foundation
import Models
import Sharing

// MARK: - Shared persistence keys
//
// Keys live in `AppDependencies` (not `Models`) because they reference
// `AppGroup.containerURL` for file-backed storage in the App Group container.
// These slices are read by the iOS app, widget, and watch — file storage
// goes through the App Group container so all three targets see the same data.

// DEV NOTE: in-progress-state keys are `.inMemory` in DEBUG so dev builds
// reset on every launch. Release keeps `.fileStorage` — currentTank /
// galleryRecords / daysActive are irreplaceable user data that must
// survive app restart and reinstall; shipping them in-memory would be a
// silent data-loss bug. Do NOT delete the `#else` branches. (Strategy
// swap only — the key identifiers and persisted data shapes are identical
// across both branches, so reducers, views, and tests stay untouched.)
#if DEBUG
extension SharedReaderKey where Self == InMemoryKey<Tank?>.Default {

    /// DEBUG: in-memory — resets every launch. See DEV NOTE above.
    public static var currentTank: Self {
        Self[.inMemory("currentTank"), default: nil]
    }
}
#else
extension SharedReaderKey where Self == FileStorageKey<Tank?>.Default {

    /// The active in-progress tank. `nil` until the user starts their first
    /// tank. File-backed in the App Group container so widget + watch can read.
    public static var currentTank: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "currentTank.json")),
            default: nil
        ]
    }
}
#endif

#if DEBUG
extension SharedReaderKey where Self == InMemoryKey<Int>.Default {

    /// DEBUG: in-memory — resets every launch. See DEV NOTE above.
    public static var currentLifetimeSteps: Self {
        Self[.inMemory("currentLifetimeSteps"), default: 0]
    }

    /// DEBUG: in-memory — resets every launch so dev runs start as a
    /// pristine first-tank user (ordinal 1 → 15 logs / 50k steps) instead
    /// of inheriting a persisted high ordinal. See DEV NOTE above.
    public static var lifetimeTanksStarted: Self {
        Self[.inMemory("lifetimeTanksStarted"), default: 0]
    }
}
#else
extension SharedReaderKey where Self == AppStorageKey<Int>.Default {

    /// The user's most recently observed cumulative HealthKit step count.
    /// Updated by HealthSync on every `HKObserverQuery` tick. Per-tank delta
    /// is computed by the Tank feature as
    /// `currentLifetimeSteps - tank.tankStartStepsSnapshot`.
    public static var currentLifetimeSteps: Self {
        Self[.appStorage("currentLifetimeSteps"), default: 0]
    }

    /// Lifetime count of tanks the user has started. Incremented at
    /// tank-creation time (not tank-completion) so abandoning the app
    /// mid-tank-1 doesn't reset the ramp. Drives the ordinal-based budgets:
    /// 1st tank = 50k steps / 15 water logs, 2nd = 75k / 23, 3rd-and-onward =
    /// 100k / 30. ProgressionFeature does NOT read this directly — it reads
    /// `tank.tankOrdinal` (snapshot copy on the active Tank). Only the
    /// tank-creation flow writes this counter.
    public static var lifetimeTanksStarted: Self {
        Self[.appStorage("lifetimeTanksStarted"), default: 0]
    }
}
#endif

#if DEBUG
extension SharedReaderKey where Self == InMemoryKey<[GalleryRecord]>.Default {

    /// DEBUG: in-memory — resets every launch. See DEV NOTE above.
    public static var galleryRecords: Self {
        Self[.inMemory("galleryRecords"), default: []]
    }
}

extension SharedReaderKey where Self == InMemoryKey<Set<DayKey>>.Default {

    /// DEBUG: in-memory — resets every launch. See DEV NOTE above.
    public static var daysActive: Self {
        Self[.inMemory("daysActive"), default: []]
    }
}
#else
extension SharedReaderKey where Self == FileStorageKey<[GalleryRecord]>.Default {

    /// Lifetime gallery — every matured creature the user has raised, in
    /// archive order. Appended to when the active tank reaches its terminal
    /// segments on both bars (AND-gated; Tank's archive flow ships
    /// separately). File-backed in the App Group container so widget +
    /// watch can mirror the roster.
    public static var galleryRecords: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "galleryRecords.json")),
            default: []
        ]
    }
}

extension SharedReaderKey where Self == FileStorageKey<Set<DayKey>>.Default {

    /// Set of calendar days on which the user produced any tracked activity
    /// (a water log, or a HealthKit step delta). Drives the "Days active"
    /// pill in the Gallery lifetime-stats header. Writers (HealthSync +
    /// WaterLog) extend later — until then this stays empty in the live
    /// path, and the gallery shows `0` for the days-active count.
    public static var daysActive: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "daysActive.json")),
            default: []
        ]
    }
}
#endif

#if DEBUG
extension SharedReaderKey where Self == InMemoryKey<Bool>.Default {

    /// DEBUG: in-memory — resets every launch. See DEV NOTE above.
    public static var soundEnabled: Self {
        Self[.inMemory("soundEnabled"), default: false]
    }
}
#else
extension SharedReaderKey where Self == AppStorageKey<Bool>.Default {

    /// Whether the in-scene ambient soundscape plays. **Off by default** —
    /// audio is opt-in via the speaker toggle on the tank scene (Pixfin's
    /// "earn attention" principle: nothing auto-plays sound). App-group
    /// AppStorage so the preference is one value shared across surfaces.
    public static var soundEnabled: Self {
        Self[.appStorage("soundEnabled"), default: false]
    }
}
#endif

#if DEBUG
extension SharedReaderKey where Self == InMemoryKey<[HydrationEntry]>.Default {

    /// DEBUG: in-memory — resets every launch. See DEV NOTE above.
    public static var hydrationLog: Self {
        Self[.inMemory("hydrationLog"), default: []]
    }
}
#else
extension SharedReaderKey where Self == FileStorageKey<[HydrationEntry]>.Default {

    /// Lifetime hydration log — the union of every water log across all tanks
    /// (the per-tank slice lives on `Tank.waterLogs`). Written at log time,
    /// never derived. `HydrationRepositoryImpl` is the sole reader/writer;
    /// callers go through that repository, not this key directly.
    ///
    /// File-backed in the App Group container (so the widget can read it) and
    /// on the CloudKit-mirroring path: when sync lands it flips to
    /// `.cloudKitMirroredFileStorage` in one line and the repository is
    /// untouched, so hydration history survives a delete + reinstall.
    public static var hydrationLog: Self {
        Self[
            .fileStorage(AppGroup.containerURL.appending(path: "hydration-log.json")),
            default: []
        ]
    }
}
#endif
