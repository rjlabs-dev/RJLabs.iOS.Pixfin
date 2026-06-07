import SwiftUI
import WatchComplications
import WidgetKit

/// watchOS widget-extension entry point — the thin `@main` boundary. It owns no
/// logic: it mounts the `TankComplication` from the `WatchComplications`
/// package, mirroring how the app targets mount their package roots.
@main
struct PixfinWatchWidgetBundle: WidgetBundle {
    var body: some Widget {
        TankComplication()
    }
}
