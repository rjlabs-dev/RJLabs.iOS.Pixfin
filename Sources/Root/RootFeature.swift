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
import GlanceShowcase
import Models
import Onboarding
import Paywall
import SharedUI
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
                // cloud sync, entitlement reconcile) at process start - dispatched by
                // the app delegate so it runs on every launch without depending on a
                // view. A background relaunch usually does connect the scene and
                // build the views, with nobody looking, but not always, and a launch
                // that connects no scene must still arm the observer. Nothing armed
                // here may assume the user is looking; `AppFeature` waits for an
                // activation before anything that does. No-op during onboarding; once
                // that finishes and the app screen mounts, the app screen's own view
                // `.onLoad` arms coordination (the idempotent guard dedupes the two).
                guard case .app = state.screen else { return .none }
                return .send(.screen(.app(.onLoad)))

            case .screen(.onboarding(.delegate(.completed))):
                state.$hasSeenOnboarding.withLock { $0 = true }
                var app = AppFeature.State()
                // Onboarding is replaced by the app. Its Home tab presents the
                // existing guided paywall as a separate modal, outside the pager.
                app.presentGuidedPaywall(entryPoint: .onboardingCompleted)
                state.screen = .app(app)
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
            #if DEBUG
            // Two App Store frames replace the app rather than living somewhere
            // in it, because what they show isn't reachable from inside it: the
            // widget is a separate extension process and the watch a separate
            // device. Same shape as every other screenshot override in the
            // codebase - a DEBUG check at the exact render site.
            if let page = watchShowcasePage {
                // The watch deck. watchOS has no XCUITest, so each page renders
                // inside a real watch point canvas here and is cropped out of
                // the capture to the exact watch pixel size by the lane.
                WatchShowcaseView(page: page)
            } else if UITestLaunchArgument.screenshotGlances.isEnabled {
                // 07_WidgetAndWatch - the widget and the watch glance composited
                // over the empty tank's water.
                GlanceShowcaseView()
            } else {
                screen
            }
            #else
            screen
            #endif
        }
        .onOpenURL { store.send(.openURL($0)) }
        // Applied once at the window root so it overrides the color scheme for
        // every SwiftUI surface and propagates the trait to the hosted SpriteKit
        // scene. Reading `store.appearanceMode` here re-evaluates this on any
        // change written from Settings.
        .preferredColorScheme(preferredColorScheme)
    }

    #if DEBUG
    /// The watch page the App Store watch deck asked for, if any. Presence of a
    /// parseable value is what arms the showcase - there is no separate Bool
    /// flag, the same shape the video capture's `videoShot` uses.
    private var watchShowcasePage: WatchShowcaseView.Page? {
        UITestLaunchValue.screenshotWatchPage.stringValue.flatMap(WatchShowcaseView.Page.init(rawValue:))
    }
    #endif

    @ViewBuilder
    private var screen: some View {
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
