//
//  AppFeature.swift
//  Pixfin
//
//  Created by Rokas on 28/04/2026.
//

import ComposableArchitecture
import Settings
import SwiftUI

@Reducer
public struct AppFeature {

    @CasePathable
    public enum Tab: Hashable, Sendable {
        case home
        case settings
    }

    @ObservableState
    public struct State: Equatable {
        var home: HomeNavigationStackFeature.State = .init()
        var settings: SettingsFeature.State = .init()
        var selectedTab: Tab = .home

        public init() {}
    }

    public enum Action: BindableAction {
        case binding(BindingAction<State>)
        case home(HomeNavigationStackFeature.Action)
        case settings(SettingsFeature.Action)
    }

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(state: \.home, action: \.home, child: HomeNavigationStackFeature.init)
        Scope(state: \.settings, action: \.settings, child: SettingsFeature.init)
        Reduce { _, _ in
            .none
        }
    }
}

public struct AppView: View {

    @Bindable var store: StoreOf<AppFeature>

    public init(store: StoreOf<AppFeature>) {
        self.store = store
    }

    public var body: some View {
        TabView(selection: $store.selectedTab) {
            HomeNavigationStack(
                store: store.scope(state: \.home, action: \.home)
            )
            .tabItem {
                Label {
                    Text("AppRoot.Tab.Home", bundle: .module)
                } icon: {
                    Image(systemName: "fish")
                }
            }
            .tag(AppFeature.Tab.home)

            SettingsView(
                store: store.scope(state: \.settings, action: \.settings)
            )
            .tabItem {
                Label {
                    Text("AppRoot.Tab.Settings", bundle: .module)
                } icon: {
                    Image(systemName: "gearshape")
                }
            }
            .tag(AppFeature.Tab.settings)
        }
    }
}
