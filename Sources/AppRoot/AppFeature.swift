//
//  AppFeature.swift
//  Pixfin
//
//  Created by Rokas on 28/04/2026.
//

import ComposableArchitecture
import Gallery
import HealthSync
import SharedUI
import Settings
import SwiftUI
import Tank

@Reducer
public struct AppFeature {

    @CasePathable
    public enum Tab: Hashable, Sendable {
        case tank
        case gallery
        case settings
    }

    @ObservableState
    public struct State: Equatable {
        var tank: TankNavigationStackFeature.State = .init()
        var gallery: GalleryListNavigationStackFeature.State = .init()
        var settings: SettingsFeature.State = .init()
        var healthSync: HealthSyncFeature.State = .init()
        var watchSync: WatchSyncFeature.State = .init()
        var selectedTab: Tab = .tank

        public init() {}
    }

    public enum Action: BindableAction {
        case binding(BindingAction<State>)
        case onLoad
        case tank(TankNavigationStackFeature.Action)
        case gallery(GalleryListNavigationStackFeature.Action)
        case settings(SettingsFeature.Action)
        case healthSync(HealthSyncFeature.Action)
        case watchSync(WatchSyncFeature.Action)
    }

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(state: \.tank, action: \.tank, child: TankNavigationStackFeature.init)
        Scope(state: \.gallery, action: \.gallery, child: GalleryListNavigationStackFeature.init)
        Scope(state: \.settings, action: \.settings, child: SettingsFeature.init)
        Scope(state: \.healthSync, action: \.healthSync, child: HealthSyncFeature.init)
        Scope(state: \.watchSync, action: \.watchSync, child: WatchSyncFeature.init)
        Reduce { state, action in
            switch action {

            case .onLoad:
                return .merge(
                    .send(.healthSync(.start)),
                    .send(.watchSync(.start))
                )

            // Tank → HealthSync: every water log mirrors to Apple Health via
            // the count-based write (HealthSync owns the canonical sample
            // size internally).
            case let .tank(.tank(.delegate(.waterLogged(entry)))):
                return .send(.healthSync(.waterLogged(entry)))

            // Tank-completion broadcast — Gallery auto-mirrors via
            // @Shared(.galleryRecords) so no explicit refresh is needed for
            // v1. Hook stays here for future cross-tab work (e.g., a toast
            // confirming archival, or a tab-badge nudge).
            case .tank(.tank(.delegate(.tankCompleted))):
                return .none

            // Gallery pill tap inside Tank routes through the AppFeature
            // tab switcher (Tank doesn't own the tab selector).
            case .tank(.tank(.delegate(.openGallery))):
                state.selectedTab = .gallery
                return .none

            // Watch → phone: a wrist water-log request runs the canonical
            // quick-add path (persist → progression → stage / completion →
            // HealthKit mirror), exactly like tapping "Log" on the phone —
            // tagged `.watch` so analytics can attribute wrist logs apart from
            // phone-screen taps.
            case .watchSync(.delegate(.logWaterRequested)):
                return .send(.tank(.tank(.quickAddWaterTapped(.watch))))

            default:
                return .none
            }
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
            TankNavigationStack(
                store: store.scope(state: \.tank, action: \.tank)
            )
            .tabItem {
                Label {
                    Text("AppRoot.Tab.Tank", bundle: .module)
                } icon: {
                    Image(systemName: "fish")
                }
            }
            .tag(AppFeature.Tab.tank)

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
        .onLoad { store.send(.onLoad) }
    }
}
