//
//  RootFeature.swift
//  Pixfin
//
//  Created by Rokas on 27/04/2026.
//

import AppDependencies
import AppRoot
import ComposableArchitecture
import Foundation
import Models
import Onboarding
import SwiftUI

@Reducer
public struct RootFeature {

    @Reducer
    public enum Screen {
        case onboarding(OnboardingFeature)
        case app(AppFeature)
    }

    public init() {}

    @ObservableState
    public struct State: Equatable {
        @Shared(.appStorage("hasSeenOnboarding")) public var hasSeenOnboarding: Bool = false
        /// The user's app-wide Light/Dark override (Settings → Appearance),
        /// shared through the `.appearanceMode` key. `RootView` reads it to drive
        /// `.preferredColorScheme` at the window root, so a change in Settings
        /// re-tints every surface live. `.system` (the default) follows the
        /// device Appearance.
        @Shared(.appearanceMode) public var appearanceMode: AppearanceMode
        public var screen: Screen.State

        public init() {
            self.screen = _hasSeenOnboarding.wrappedValue
                ? .app(.init())
                : .onboarding(.init())
        }
    }

    public enum Action {
        case launch
        case screen(Screen.Action)
        case openURL(URL)
    }

    public var body: some ReducerOf<Self> {
        Scope(\.screen, action: \.screen) {
            Screen.body
        }
        Reduce { state, action in
            switch action {
            case .launch:
                // Arm launch-time coordination (HealthKit step observer, watch +
                // cloud sync, widget configs, entitlement reconcile) at process
                // start — dispatched by the app delegate so it runs even on a
                // UI-less HealthKit background relaunch, where no SwiftUI scene
                // mounts to drive it. No-op during onboarding; once that finishes
                // and the app screen mounts, the app screen's own view `.onLoad`
                // arms coordination (the idempotent guard dedupes the two paths).
                guard case .app = state.screen else { return .none }
                return .send(.screen(.app(.onLoad)))

            case .screen(.onboarding(.delegate(.completed))):
                state.$hasSeenOnboarding.withLock { $0 = true }
                state.screen = .app(.init())
                // No explicit onLoad dispatch: the app screen's view fires its
                // own `.onLoad` when it appears (the idempotent guard makes that
                // safe alongside the delegate's `.launch`).
                return .none

            // Inbound deep links (widget tap-throughs today) belong to the app
            // screen — forward when it's mounted, ignore during onboarding.
            case let .openURL(url):
                guard case .app = state.screen else { return .none }
                return .send(.screen(.app(.openURL(url))))

            default:
                return .none
            }
        }
    }
}

extension RootFeature.Screen.State: Equatable {}

public struct RootView: View {

    @Bindable var store: StoreOf<RootFeature>

    public init(store: StoreOf<RootFeature>) {
        self.store = store
    }

    public var body: some View {
        Group {
            switch store.screen {
            case .onboarding:
                if let store = store.scope(\.screen.onboarding, action: \.screen.onboarding) {
                    OnboardingView(store: store)
                }
            case .app:
                if let store = store.scope(\.screen.app, action: \.screen.app) {
                    AppView(store: store)
                }
            }
        }
        .onOpenURL { store.send(.openURL($0)) }
        // Applied once at the window root so it overrides the color scheme for
        // every SwiftUI surface and propagates the trait to the hosted SpriteKit
        // scene. Reading `store.appearanceMode` here re-evaluates this on any
        // change written from Settings.
        .preferredColorScheme(preferredColorScheme)
    }

    /// The forced scheme for the app-wide appearance override, or `nil` to
    /// follow the device's system Appearance (the `.system` default).
    private var preferredColorScheme: ColorScheme? {
        switch store.appearanceMode {
        case .system: return nil
        case .light:  return .light
        case .dark:   return .dark
        }
    }
}
