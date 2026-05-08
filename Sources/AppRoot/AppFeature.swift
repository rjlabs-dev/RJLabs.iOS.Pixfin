//
//  AppFeature.swift
//  Pixfin
//
//  Created by Rokas on 28/04/2026.
//

import ComposableArchitecture
import Gallery
import Settings
import SwiftUI

@Reducer
public struct AppFeature {

    @CasePathable
    public enum Tab: Hashable, Sendable {
        case home
        case gallery
        case settings
    }

    @ObservableState
    public struct State: Equatable {
        var home: HomeNavigationStackFeature.State = .init()
        var gallery: GalleryListNavigationStackFeature.State = .init()
        var settings: SettingsFeature.State = .init()
        var selectedTab: Tab = .home

        public init() {}
    }

    public enum Action: BindableAction {
        case binding(BindingAction<State>)
        case home(HomeNavigationStackFeature.Action)
        case gallery(GalleryListNavigationStackFeature.Action)
        case settings(SettingsFeature.Action)
    }

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(state: \.home, action: \.home, child: HomeNavigationStackFeature.init)
        Scope(state: \.gallery, action: \.gallery, child: GalleryListNavigationStackFeature.init)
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

            GalleryListNavigationStack(
                store: store.scope(state: \.gallery, action: \.gallery)
            )
            .tabItem {
                Label {
                    Text("AppRoot.Tab.Gallery", bundle: .module)
                } icon: {
                    Image(systemName: "square.grid.2x2")
                }
            }
            .tag(AppFeature.Tab.gallery)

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
