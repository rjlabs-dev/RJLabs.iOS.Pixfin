import SwiftUI
import Widgets
import WidgetKit

/// iOS widget-extension entry point — the thin `@main` boundary. It owns no
/// logic: it mounts the `TankWidget` from the `Widgets` package, mirroring how
/// `WatchWidget` mounts `TankComplication` and how the app targets mount their
/// package roots.
@main
struct PixfinWidgetBundle: WidgetBundle {
    var body: some Widget {
        TankWidget()
    }
}
