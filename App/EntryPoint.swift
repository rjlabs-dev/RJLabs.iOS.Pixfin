//
//  EntryPoint.swift
//  RJLabs.iOS.Pixfin
//
//  Created by Rokas on 26/04/2026.
//

import ComposableArchitecture
import Models
import Root
import SwiftUI

class AppDelegate: NSObject, UIApplicationDelegate {
    
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        #if DEBUG
            FeatureFlag.isHealthKitEnabled = false
        #else
            FeatureFlag.isHealthKitEnabled = true
        #endif
        return true
    }
}

@main
struct EntryPoint: App {
    
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    
    var body: some Scene {
        WindowGroup {
            RootView(store: .init(initialState: .init(), reducer: { RootFeature() }))
                .preferredColorScheme(.light) // TODO: Remove it before launch.
        }
    }
}
