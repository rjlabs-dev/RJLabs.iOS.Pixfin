//
//  RootFeature.swift
//  Pixfin
//
//  Created by Rokas on 27/04/2026.
//

import AppRoot
import ComposableArchitecture
import Foundation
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
        #if DEBUG
        // Dev: in-memory so it never persists across launches, consistent
        // with the other dev-state keys. Functionally inert in DEBUG anyway
        // — `init()` below forces `.app`, skipping onboarding entirely.
        @Shared(.inMemory("hasSeenOnboarding")) public var hasSeenOnboarding: Bool = true
        #else
        @Shared(.appStorage("hasSeenOnboarding")) public var hasSeenOnboarding: Bool = false
        #endif
        public var screen: Screen.State

        public init() {
            self.screen = _hasSeenOnboarding.wrappedValue
                ? .app(.init())
                : .onboarding(.init())
        }
    }

    public enum Action {
        case screen(Screen.Action)
        case openURL(URL)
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
                if let store = store.scope(state: \.screen.onboarding, action: \.screen.onboarding) {
                    OnboardingView(store: store)
                }
            case .app:
                if let store = store.scope(state: \.screen.app, action: \.screen.app) {
                    AppView(store: store)
                }
            }
        }
        .onOpenURL { store.send(.openURL($0)) }
    }
}
