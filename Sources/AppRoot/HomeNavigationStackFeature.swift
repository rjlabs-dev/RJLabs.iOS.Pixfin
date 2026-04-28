//
//  HomeNavigationStackFeature.swift
//  Pixfin
//
//  Created by Rokas on 28/04/2026.
//

import ComposableArchitecture
import SwiftUI

@Reducer
public struct HomeNavigationStackFeature {

    @Reducer
    public enum Path {}

    @ObservableState
    public struct State: Hashable {
        var path = StackState<Path.State>()
        var home = HomeFeature.State()

        public init() {}
    }

    public enum Action {
        case path(StackAction<Path.State, Path.Action>)
        case home(HomeFeature.Action)
    }

    public init() {}

    public var body: some ReducerOf<Self> {
        Scope(state: \.home, action: \.home, child: HomeFeature.init)
        Reduce { _, _ in
            .none
        }
        .forEach(\.path, action: \.path)
    }
}

extension HomeNavigationStackFeature.Path.State: Hashable {}

public struct HomeNavigationStack: View {

    @Bindable var store: StoreOf<HomeNavigationStackFeature>

    public init(store: StoreOf<HomeNavigationStackFeature>) {
        self.store = store
    }

    public var body: some View {
        NavigationStack(path: $store.scope(state: \.path, action: \.path)) {
            HomeView(store: store.scope(state: \.home, action: \.home))
        } destination: { _ in
            EmptyView()
        }
    }
}

@Reducer
public struct HomeFeature {

    @ObservableState
    public struct State: Hashable {
        public init() {}
    }

    public enum Action: Sendable {}

    public init() {}

    public var body: some ReducerOf<Self> {
        EmptyReducer()
    }
}

struct HomeView: View {

    let store: StoreOf<HomeFeature>

    var body: some View {
        ContentUnavailableView {
            Label {
                Text("AppRoot.Home.Placeholder.Title", bundle: .module)
            } icon: {
                Image(systemName: "fish")
            }
        } description: {
            Text("AppRoot.Home.Placeholder.Subtitle", bundle: .module)
        }
        .navigationTitle(Text("AppRoot.Home.Title", bundle: .module))
    }
}
