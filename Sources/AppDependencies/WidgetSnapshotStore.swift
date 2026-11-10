import Foundation
import Models

/// The phone's cache of the latest `WatchTankSnapshot`, written to the App
/// Group container so the home-screen widget — a separate extension process
/// sharing the same container — renders current state.
///
/// This is the iOS-widget analogue of `WatchSnapshotStore`. Rather than have the
/// widget re-read and re-derive the app's `@Shared` gameplay slices, the app
/// (via `WatchSyncFeature`) writes this fully-computed snapshot — the same
/// `WatchTankSnapshot` it pushes to the watch — on every change, and the widget
/// just renders it. One projection feeds both glance surfaces, so they can't
/// drift. Only the app writes it.
public enum WidgetSnapshotStore {

    public static let url = AppGroup.containerURL.appending(path: "widget-snapshot.json")

    private static let weatherPreferenceURL = AppGroup.containerURL.appending(path: "widget-weather-enabled")

    /// The widget treats weather as off until the app shares its preference.
    package static var weatherEnabled: Bool {
        (try? Data(contentsOf: weatherPreferenceURL)) == Data([1])
    }

    /// Returns whether WidgetKit needs to reload for a changed preference.
    package static func updateWeatherEnabled(_ enabled: Bool) -> Bool {
        guard enabled != weatherEnabled else { return false }
        do {
            try Data([enabled ? 1 : 0]).write(to: weatherPreferenceURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    public static func load() -> WatchTankSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WatchTankSnapshot.self, from: data)
    }

    public static func save(_ snapshot: WatchTankSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: url, options: [.atomic])
    }
}
