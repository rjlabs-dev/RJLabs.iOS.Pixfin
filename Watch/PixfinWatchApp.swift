//
//  PixfinWatchApp.swift
//  PixfinWatch Watch App
//
//  Created by Rokas on 25/04/2026.
//

import ComposableArchitecture
import SwiftUI
import WatchUI

/// watchOS entry point — the thin `@main` boundary.
///
/// It owns minimal launch logic — `init()` starts crash reporting via
/// `WatchLaunch.bootstrap()` — then builds the root store and mounts
/// `WatchAppView` from the `WatchUI` package, mirroring how
/// `App/EntryPoint.swift` bootstraps and mounts `RootView` on iOS. All watch
/// behaviour lives behind that package boundary.
@main
struct PixfinWatchApp: App {

    init() {
        WatchLaunch.bootstrap()
    }

    var body: some Scene {
        WindowGroup {
            WatchAppView(
                store: Store(initialState: WatchAppFeature.State()) {
                    WatchAppFeature()
                }
            )
        }
    }
}
