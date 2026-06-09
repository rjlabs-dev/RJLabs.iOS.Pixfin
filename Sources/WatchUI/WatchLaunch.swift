import AppDependencies

/// Launch-time bootstrap invoked once from the watchOS app's entry point.
///
/// Lives in `WatchUI` — the only package product the watch app target links —
/// so the thin `PixfinWatchApp` can trigger launch setup without importing the
/// service layer (or any SDK) directly. The watch analogue of `Root.AppLaunch`.
/// Currently starts crash reporting; further launch-time setup belongs here too.
public enum WatchLaunch {

    public static func bootstrap() {
        CrashReporter.start()
    }
}
