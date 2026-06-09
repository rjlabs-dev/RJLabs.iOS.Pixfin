import Foundation
#if os(iOS) || os(watchOS)
import Sentry
#endif

/// Starts Sentry crash reporting at app launch.
///
/// The DSN is read from the app's Info.plist (`SentryDSN`, populated from the
/// `SENTRY_DSN` build setting). A missing or empty DSN — the Debug/Shared
/// default — is a no-op, so dev builds never report to the dashboard. Called
/// once at launch: on iOS via `AppLaunch` (the `Root` product), on watchOS via
/// `WatchLaunch` (the `WatchUI` product).
///
/// Sentry is gated to iOS + watchOS — the platforms whose apps call `start()`.
/// `AppDependencies` also builds for the widget/complication extensions, which
/// never call it, so `start()` does real work only where it's invoked.
public enum CrashReporter {

    public static func start() {
        #if os(iOS) || os(watchOS)
        guard let dsn = Bundle.main.object(forInfoDictionaryKey: "SentryDSN") as? String,
              !dsn.isEmpty else { return }

        SentrySDK.start { options in
            options.dsn = dsn
            options.environment = "production"
            // Pixfin collects no PII and never forwards HealthKit data to third
            // parties; keep Sentry to anonymous crash reporting only.
            options.sendDefaultPii = false
        }
        #endif
    }
}
