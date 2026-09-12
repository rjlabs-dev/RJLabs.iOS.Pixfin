//
//  EntryPoint.swift
//  RJLabs.iOS.Pixfin
//
//  Created by Rokas on 26/04/2026.
//

import ComposableArchitecture
import Root
import SwiftUI

class AppDelegate: NSObject, UIApplicationDelegate {

    /// The root store, created here (after `bootstrap`) rather than inside the
    /// SwiftUI `WindowGroup` so it exists on every process launch without waiting
    /// on a view. A background relaunch of a terminated app usually connects the
    /// scene and builds the window content anyway, with nobody looking - but a
    /// launch that connects no scene never runs that closure at all. `.launch` arms
    /// launch-time coordination (the HealthKit step observer, watch + cloud sync,
    /// entitlement reconcile) at process start, so a background step delivery can
    /// complete a tank and fire its milestone push even when the app was killed.
    var store: StoreOf<RootFeature>?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        AppLaunch.bootstrap()
        let store = Store(initialState: RootFeature.State(), reducer: { RootFeature() })
        self.store = store
        store.send(.launch)
        return true
    }
}

@main
struct EntryPoint: App {

    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        WindowGroup {
            if let store = delegate.store {
                RootView(store: store)
            }
        }
    }
}
