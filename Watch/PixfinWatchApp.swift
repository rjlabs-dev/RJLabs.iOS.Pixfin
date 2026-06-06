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
/// It owns no app logic: it builds the root store and mounts `WatchAppView`
/// from the `WatchUI` package, mirroring how `App/EntryPoint.swift` mounts
/// `RootView` from the `Root` package on iOS. All watch behaviour lives behind
/// that package boundary.
@main
struct PixfinWatchApp: App {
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
