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

    @Shared(.appStorage("hasSeenOnboarding")) var hasSeenOnboarding: Bool = false

    public init() {}

    @ObservableState
    public enum State: Hashable {
        case onboarding(OnboardingFeature.State)
        case app(AppFeature.State)

        public init() {
            self = .onboarding(.init())
        }
    }

    public enum Action {
        case load
        case onboarding(OnboardingFeature.Action)
        case app(AppFeature.Action)
    }

    public var body: some Reducer<State, Action> {
        Reduce { state, action in
            switch action {
            case .load:
                if hasSeenOnboarding {
                    state = .app(.init())
                }
                return .none

            case .onboarding(.delegate(.completed)):
                $hasSeenOnboarding.withLock { $0 = true }
                state = .app(.init())
                return .none

            default:
                return .none
            }
        }
        .ifCaseLet(\.onboarding, action: \.onboarding) {
            OnboardingFeature()
        }
        .ifCaseLet(\.app, action: \.app) {
            AppFeature()
        }
    }
}

public struct RootView: View {

    @Bindable var store: StoreOf<RootFeature>

    public init(store: StoreOf<RootFeature>) {
        self.store = store
    }

    public var body: some View {
        Group {
            switch store.state {
            case .onboarding:
                if let store = store.scope(state: \.onboarding, action: \.onboarding) {
                    OnboardingView(store: store)
                }
            case .app:
                if let store = store.scope(state: \.app, action: \.app) {
                    AppView(store: store)
                }
            }
        }.task {
            store.send(.load)
        }
    }
}
