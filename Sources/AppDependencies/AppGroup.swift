import Foundation

/// App Group identifier used by `@Shared(.fileStorage(...))` so the iOS app,
/// widget, and watch can read the same persisted state. The Debug build appends
/// `.dev` to keep dev installs side-by-side with TestFlight/App Store builds —
/// matches the `BASE_GROUP` xcconfig pattern in `App/Configs/`.
public enum AppGroup {

    public static let identifier: String = {
        #if DEBUG
        return "group.app.rjlabs.pixfin.dev"
        #else
        return "group.app.rjlabs.pixfin"
        #endif
    }()

    /// Returns the shared container URL when entitlements are wired up; falls
    /// back to the documents directory otherwise so unit tests and previews
    /// (which may run outside the entitled host) still get a writable URL.
    ///
    /// **A UITest run (DEBUG only) gets an isolated, ephemeral container instead** — every
    /// file-backed `@Shared` slice routes through here, so without this a UITest that seeds or
    /// completes a tank would leave that state in the real `.dev` container and the next *manual*
    /// dev launch (which reads `.dev`) would show it. The isolated container also means running
    /// the UI suite no longer wipes the dev's own in-progress tank.
    public static var containerURL: URL {
        #if DEBUG
        if isUITestRun {
            return uiTestContainerURL
        }
        #endif
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
            ?? URL.documentsDirectory
    }

    #if DEBUG
    /// Mirrors `UITestLaunchArgument.uiTestRun` (in `SharedUI`, which this target can't import —
    /// the dependency DAG forbids it). Keep this key string in sync with that flag's raw value.
    private static var isUITestRun: Bool {
        UserDefaults.standard.bool(forKey: "uitest-run")
    }

    /// A unique-per-process temp directory used for UITest file storage — created once, isolated
    /// from the `.dev` App Group container, and never read by a normal launch. Each `XCUIApplication`
    /// launch is a fresh process, so each run gets its own directory; the `resetPersistedSharedState`
    /// hook then starts it clean.
    private static let uiTestContainerURL: URL = {
        let dir = URL.temporaryDirectory.appending(path: "pixfin-uitest-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
    #endif
}
