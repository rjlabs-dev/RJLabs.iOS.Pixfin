import Foundation
import Models

/// The phone's cache of the latest `WatchTankSnapshot`, written to the App
/// Group container so the home-screen widget — a separate extension process
/// sharing the same container — renders current state.
///
/// This is the iOS-widget analogue of `WatchSnapshotStore`. The widget can't
/// read the app's `@Shared` gameplay slices directly: in DEBUG they're
/// `.inMemory`, which doesn't cross the process boundary, so a widget that read
/// them would always see an empty store. The app (via `WatchSyncFeature`)
/// writes this snapshot — the same `WatchTankSnapshot` it pushes to the watch —
/// on every change, and the widget reads it. A plain App Group file crosses
/// processes in DEBUG and Release alike, so this works in both without
/// disturbing the `.inMemory` dev-reset convention (a launch writes the
/// reset/empty snapshot, so dev still starts clean). Only the app writes it.
public enum WidgetSnapshotStore {

    public static let url = AppGroup.containerURL.appending(path: "widget-snapshot.json")

    public static func load() -> WatchTankSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WatchTankSnapshot.self, from: data)
    }

    public static func save(_ snapshot: WatchTankSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: url, options: [.atomic])
    }
}
