//
//  RootFeature.swift
//  Pixfin
//
//  Created by Rokas on 27/04/2026.
//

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

        public init() {
            self = .onboarding(.init())
        }
    }

    public enum Action: Sendable {
        case load
        case onboarding(OnboardingFeature.Action)
    }

    public var body: some Reducer<State, Action> {
        Reduce { state, action in
            switch action {
            case .load:
            if hasSeenOnboarding {
                // TODO: Finish.
            }
            return .none
                
            case .onboarding(.delegate(.completed)):
                $hasSeenOnboarding.withLock { $0 = true }
//                state = .login(.init())
                return .none

            default:
                return .none
            }
        }
        .ifCaseLet(\.onboarding, action: \.onboarding) {
            OnboardingFeature()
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
            }
        }.task {
            store.send(.load)
        }
    }
}
