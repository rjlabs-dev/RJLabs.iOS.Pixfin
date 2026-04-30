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
    public static var containerURL: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
            ?? URL.documentsDirectory
    }
}
