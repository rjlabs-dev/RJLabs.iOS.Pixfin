import AppDependencies
import Combine
import ComposableArchitecture
import Foundation
import Models

/// Phone-side WCSession coordinator. No UI surface — `AppFeature` mounts it for
/// the app's lifetime, mirroring `HealthSyncFeature`.
///
/// The phone is the source of truth, so this feature:
///  1. Activates the `WCSession` on launch.
///  2. Pushes a `WatchTankSnapshot` whenever **any** synced slice changes —
///     `currentTank` (covers logs, stage advances, renames, and new tanks),
///     the gallery roster, days-active, and lifetime steps — by observing each
///     `@Shared` value's publisher. `Shared.publisher` prepends the current
///     value on subscribe, so this also fires a launch push; the bursts
///     coalesce because `updateApplicationContext` only keeps the latest.
///  3. Re-pushes current state when the session activates or the watch
///     reconnects (`reachabilityChanged`) — the launch push in (2) can race
///     `WCSession` activation and be dropped, so this is what guarantees a
///     freshly launched phone resyncs the wrist (e.g. clears a stale tank).
///  4. Forwards an inbound "log water" request up as a delegate; `AppFeature`
///     routes it into Tank's canonical `quickAddWaterTapped` path so a watch
///     log behaves exactly like a phone log (persist → progression → stage /
///     completion → HealthKit mirror → analytics).
@Reducer
public struct WatchSyncFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        @Shared(.currentTank) var currentTank: Tank?
        @Shared(.galleryRecords) var galleryRecords: [GalleryRecord]
        @Shared(.daysActive) var daysActive: Set<DayKey>
        @Shared(.currentLifetimeSteps) var currentLifetimeSteps: Int

        public init() {}
    }

    public enum Action: Sendable {
        case start
        case sharedStateChanged
        case watchEvent(WatchSyncEvent)
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// The watch asked to log water; `AppFeature` runs the canonical
        /// quick-add path in response.
        case logWaterRequested
    }

    @Dependency(\.watchSyncService) var watchSyncService
    @Dependency(\.date.now) var now

    private enum CancelID { case events, observation }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .start:
                return .merge(
                    .run { [watchSyncService] _ in await watchSyncService.activate() },
                    .run { [watchSyncService] send in
                        for await event in watchSyncService.events() {
                            await send(.watchEvent(event))
                        }
                    }
                    .cancellable(id: CancelID.events, cancelInFlight: true),
                    .publisher { [
                        tank = state.$currentTank,
                        gallery = state.$galleryRecords,
                        days = state.$daysActive,
                        steps = state.$currentLifetimeSteps
                    ] in
                        Publishers.MergeMany([
                            tank.publisher.map { _ in Action.sharedStateChanged }.eraseToAnyPublisher(),
                            gallery.publisher.map { _ in Action.sharedStateChanged }.eraseToAnyPublisher(),
                            days.publisher.map { _ in Action.sharedStateChanged }.eraseToAnyPublisher(),
                            steps.publisher.map { _ in Action.sharedStateChanged }.eraseToAnyPublisher(),
                        ])
                    }
                    .cancellable(id: CancelID.observation, cancelInFlight: true)
                )

            case .sharedStateChanged:
                let snapshot = state.makeSnapshot(now: now)
                return .run { [watchSyncService] _ in await watchSyncService.pushSnapshot(snapshot) }

            case .watchEvent(.logWaterRequested):
                return .send(.delegate(.logWaterRequested))

            case .watchEvent(.reachabilityChanged):
                // Activation (or a watch reconnect) just completed — re-push
                // current state. The publisher's initial push on `.start` can
                // fire before the `WCSession` finishes activating and get
                // dropped by the activation guard, which would otherwise strand
                // the watch on a stale tank: after the phone relaunches with a
                // fresh (or empty) tank, nothing reaches the wrist until the
                // next progress event pushes again.
                let snapshot = state.makeSnapshot(now: now)
                return .run { [watchSyncService] _ in await watchSyncService.pushSnapshot(snapshot) }

            case .watchEvent(.snapshotReceived):
                // The phone sends snapshots; it never consumes them.
                return .none

            case .delegate:
                return .none
            }
        }
    }
}

extension WatchSyncFeature.State {

    /// Build the watch projection from the current synced slices. Today's
    /// water count is derived from the active tank's logs (all of today's logs
    /// land in the current tank) so the snapshot stays synchronous.
    func makeSnapshot(now: Date) -> WatchTankSnapshot {
        let calendar = Calendar.current
        let todayWaterCount = currentTank?.waterLogs.filter {
            calendar.isDate($0.loggedAt, inSameDayAs: now)
        }.count ?? 0
        // 1-based day counter via calendar-day math (so it rolls at local
        // midnight, not on a 24h boundary); 0 when there's no active tank.
        let dayNumber: Int = currentTank.map { tank in
            let elapsed = calendar.dateComponents(
                [.day],
                from: calendar.startOfDay(for: tank.startedAt),
                to: calendar.startOfDay(for: now)
            ).day ?? 0
            return max(1, elapsed + 1)
        } ?? 0
        return WatchTankSnapshot(
            tank: currentTank,
            currentLifetimeSteps: currentLifetimeSteps,
            todayWaterCount: todayWaterCount,
            dayNumber: dayNumber,
            creaturesRaised: galleryRecords.count,
            daysActive: daysActive.count,
            generatedAt: now
        )
    }
}
