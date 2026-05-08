import Foundation
import Models
import Sharing

// MARK: - Shared persistence keys
//
// Keys live in `AppDependencies` (not `Models`) because they reference
// `AppGroup.containerURL` for file-backed storage in the App Group container.
// These slices are read by the iOS app, widget, and watch — file storage
// goes through the App Group container so all three targets see the same data.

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

extension SharedReaderKey where Self == AppStorageKey<SpeciesTheme?>.Default {

    /// User's preferred theme for the next tank they start. `nil` until the
    /// user picks one in Settings → Default theme. Read by tank-creation when
    /// it ships; written by SettingsFeature via the embedded ThemePicker.
    public static var preferredTheme: Self {
        Self[.appStorage("preferredTheme"), default: nil]
    }
}
