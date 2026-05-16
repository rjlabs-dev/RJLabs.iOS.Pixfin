//
//  RootFeature.swift
//  Pixfin
//
//  Created by Rokas on 27/04/2026.
//

import AppRoot
import ComposableArchitecture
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
        public var screen: Screen.State

        public init() {
            #if DEBUG
            // Dev builds skip onboarding entirely.
            // TODO: Remove before release — Release uses the real
            // `hasSeenOnboarding` gate in the `#else` branch.
            self.screen = .app(.init())
            #else
            // Read the wrapper's backing storage directly — `self.hasSeenOnboarding`
            // would route through `@ObservableState`'s observation access, which
            // requires `self` to be fully initialized (and `_screen` isn't yet).
            // `_hasSeenOnboarding` is the `Shared<Bool>` already initialized from
            // the declaration default; `.wrappedValue` reads the `Bool` without
            // touching `self`.
            self.screen = _hasSeenOnboarding.wrappedValue
                ? .app(.init())
                : .onboarding(.init())
            #endif
        }
    }

    public enum Action {
        case screen(Screen.Action)
    }

    public var body: some ReducerOf<Self> {
        Scope(state: \.screen, action: \.screen) {
            Screen.body
        }
        Reduce { state, action in
            switch action {
            case .screen(.onboarding(.delegate(.completed))):
                state.$hasSeenOnboarding.withLock { $0 = true }
                state.screen = .app(.init())
                return .none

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
                if let store = store.scope(state: \.screen.onboarding, action: \.screen.onboarding) {
                    OnboardingView(store: store)
                }
            case .app:
                if let store = store.scope(state: \.screen.app, action: \.screen.app) {
                    AppView(store: store)
                }
            }
        }
    }
}
