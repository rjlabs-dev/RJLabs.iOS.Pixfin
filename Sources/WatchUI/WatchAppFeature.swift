import AppDependencies
import ComposableArchitecture
import Models
import SharedUI
import SwiftUI

/// Root reducer for the watchOS app.
///
/// Mounted by `Watch/PixfinWatchApp.swift` — the thin `@main` boundary —
/// exactly the way the iOS app mounts `RootFeature` from the `Root` package.
/// The watch is a remote control + glance surface: it logs water from the
/// wrist and shows the current tank's creature + progress. The phone stays the
/// source of truth; gameplay state arrives as a `WatchTankSnapshot` over
/// `WatchSyncService` (WCSession) rather than the App Group, because App Group
/// containers do not cross the watch ⇄ phone device boundary.
@Reducer
public struct WatchAppFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        /// Latest gameplay state synced from the phone.
        var snapshot: WatchTankSnapshot
        /// Optimistic today-log delta not yet reflected in `snapshot` — lets a
        /// wrist tap bump the count instantly, before the phone's reconciling
        /// snapshot lands. Cleared when a newer snapshot arrives.
        var pendingLogs: Int
        /// Outcome of the most recent send, for a transient "queued" hint when
        /// the phone was unreachable.
        var lastDelivery: WatchLogDelivery?

        public init(
            snapshot: WatchTankSnapshot = .empty,
            pendingLogs: Int = 0,
            lastDelivery: WatchLogDelivery? = nil
        ) {
            self.snapshot = snapshot
            self.pendingLogs = pendingLogs
            self.lastDelivery = lastDelivery
        }

        /// Today's water count as shown on the wrist: the phone's authoritative
        /// count plus any optimistic taps awaiting reconciliation.
        var todayWaterCount: Int { snapshot.todayWaterCount + pendingLogs }
    }

    public enum Action: Sendable {
        case onLoad
        case snapshotLoaded(WatchTankSnapshot)
        case watchEvent(WatchSyncEvent)
        case logTapped
        case logDelivered(WatchLogDelivery)
    }

    @Dependency(\.watchSyncService) var watchSyncService

    private enum CancelID { case events }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .onLoad:
                return .merge(
                    .run { [watchSyncService] _ in await watchSyncService.activate() },
                    // Seed from the last snapshot the service cached to the App
                    // Group file, so the wrist shows known state immediately.
                    .run { send in
                        await send(.snapshotLoaded(WatchSnapshotStore.load() ?? .empty))
                    },
                    .run { [watchSyncService] send in
                        for await event in watchSyncService.events() {
                            await send(.watchEvent(event))
                        }
                    }
                    .cancellable(id: CancelID.events, cancelInFlight: true)
                )

            case let .snapshotLoaded(snapshot):
                state.adopt(snapshot)
                return .none

            case let .watchEvent(.snapshotReceived(snapshot)):
                state.adopt(snapshot)
                return .none

            case .watchEvent(.logWaterRequested), .watchEvent(.reachabilityChanged):
                // The watch sends logs and renders snapshots; it doesn't act on
                // the phone-side request or connectivity events.
                return .none

            case .logTapped:
                // Optimistic: bump the wrist count now; the phone's reconciling
                // snapshot clears `pendingLogs` once it lands. Every tap fires
                // its own send, so rapid logging isn't blocked.
                state.pendingLogs += 1
                return .run { [watchSyncService] send in
                    await send(.logDelivered(watchSyncService.sendLogWater()))
                }

            case let .logDelivered(delivery):
                state.lastDelivery = delivery
                return .none
            }
        }
    }
}

extension WatchAppFeature.State {

    /// Adopt a snapshot if it's at least as fresh as the current one, clearing
    /// the optimistic delta (the phone's count now supersedes it).
    ///
    /// A non-log snapshot (e.g. a steps update) landing between a tap and the
    /// log's own snapshot can briefly clear an optimistic bump early; the
    /// log's snapshot restores it a beat later. That window is small enough to
    /// accept rather than track per-log acknowledgements.
    mutating func adopt(_ snapshot: WatchTankSnapshot) {
        guard snapshot.generatedAt >= self.snapshot.generatedAt else { return }
        self.snapshot = snapshot
        self.pendingLogs = 0
    }
}

// MARK: - View

public struct WatchAppView: View {

    @Bindable var store: StoreOf<WatchAppFeature>

    public init(store: StoreOf<WatchAppFeature>) {
        self.store = store
    }

    public var body: some View {
        // A bare `TabView` paginates vertically on watchOS (Digital Crown
        // scrolls between pages) — log on top, the glance below.
        TabView {
            WaterLogPage(store: store)
            TankGlancePage(store: store)
        }
        .onLoad { store.send(.onLoad) }
    }
}
