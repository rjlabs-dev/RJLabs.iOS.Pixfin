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
        QuickActionSceneDelegate.store = store
        store.send(.launch)
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = connectingSceneSession.configuration
        configuration.delegateClass = QuickActionSceneDelegate.self
        return configuration
    }
}

@MainActor
final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    static var store: StoreOf<RootFeature>?
    private var pendingShortcut: UIApplicationShortcutItem?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        pendingShortcut = connectionOptions.shortcutItem
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        guard let shortcut = pendingShortcut else { return }
        pendingShortcut = nil
        _ = handle(shortcut)
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(handle(shortcutItem))
    }

    private func handle(_ shortcut: UIApplicationShortcutItem) -> Bool {
        guard shortcut.type == HomeScreenQuickAction.giftType, let store = Self.store else {
            return false
        }
        store.send(.homeScreenGiftRequested)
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
