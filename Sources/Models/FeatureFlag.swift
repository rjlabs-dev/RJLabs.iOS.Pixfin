// TODO: Remove before release.
//
// Dev/test feature gates. Lives in `Models` — the zero-dependency base that
// every feature builds against and that the App target reaches transitively
// via `Root` — so `AppDelegate` and package reducers (e.g. HealthSyncFeature)
// read the *same* in-process flags directly, with no UserDefaults / @Shared
// bridge.
//
// `nonisolated(unsafe)` because the values are assigned once at launch in
// `AppDelegate.didFinishLaunchingWithOptions` and only read afterward — safe
// for a dev-only toggle, and required to compile under the package's Swift 6
// strict-concurrency mode (`swiftLanguageModes: [.v6]`).
public enum FeatureFlag {

    /// When `false`, `HealthSyncFeature.start` skips
    /// `healthKitService.requestAuthorization()` so the system HealthKit
    /// permission sheet never presents (no access, no step observation —
    /// the correct "HealthKit not enabled" state). Defaults to `false` for
    /// dev/testing; flip to `true` to exercise the real HealthKit flow.
    nonisolated(unsafe) public static var isHealthKitEnabled = false
}
