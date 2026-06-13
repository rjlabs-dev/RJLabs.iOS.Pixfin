import AppDependencies
import ComposableArchitecture
import Foundation
import Models

/// Launch coordinator for CloudKit sync. No UI — `AppFeature` mounts it like
/// `HealthSyncFeature` / `WatchSyncFeature` and dispatches `.start` on launch.
///
/// Its one job is **first-launch restore**: if iCloud is available, each
/// mirrored slice that is locally empty is pulled down from the user's private
/// CloudKit DB and seated, so a delete + reinstall (or a fresh device) recovers
/// the user's tank, hydration log, gallery, and days-active history. Mirroring
/// *writes* is owned by the `.cloudKitMirroredFileStorage` keys themselves;
/// this feature only owns the read-back.
///
/// RELEASE-only in effect: in DEBUG the slices persist locally and
/// `cloudSyncService` is a no-op, so `.start` short-circuits at the account
/// check and never touches the network. A non-empty local slice is always the
/// freshest copy and is never overwritten.
@Reducer
public struct CloudSyncFeature {

    public init() {}

    @ObservableState
    public struct State: Equatable {
        @Shared var currentTank: Tank?
        @Shared var hydrationLog: [HydrationEntry]
        @Shared var galleryRecords: [GalleryRecord]
        @Shared var daysActive: Set<DayKey>
        @Shared var lifetimeTanksStarted: Int

        // Injected so tests can pass `Shared(value:)` and assert restore writes
        // exhaustively (a keyed `@Shared` is a reference to its persisted store,
        // which TestStore can't snapshot for before/after diffing). Production
        // uses the keyed defaults — the real slices.
        public init(
            currentTank: Shared<Tank?> = Shared(wrappedValue: nil, .currentTank),
            hydrationLog: Shared<[HydrationEntry]> = Shared(wrappedValue: [], .hydrationLog),
            galleryRecords: Shared<[GalleryRecord]> = Shared(wrappedValue: [], .galleryRecords),
            daysActive: Shared<Set<DayKey>> = Shared(wrappedValue: [], .daysActive),
            lifetimeTanksStarted: Shared<Int> = Shared(wrappedValue: 0, .lifetimeTanksStarted)
        ) {
            self._currentTank = currentTank
            self._hydrationLog = hydrationLog
            self._galleryRecords = galleryRecords
            self._daysActive = daysActive
            self._lifetimeTanksStarted = lifetimeTanksStarted
        }
    }

    public enum Action: Sendable {
        case start
        case restoredCurrentTank(Tank)
        case restoredHydrationLog([HydrationEntry])
        case restoredGalleryRecords([GalleryRecord])
        case restoredDaysActive(Set<DayKey>)
        case restoredLifetimeTanksStarted(Int)
    }

    @Dependency(\.cloudSyncService) var cloudSyncService

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .start:
                // Snapshot which slices are locally empty *now*; only those are
                // restore candidates. The fetched value is applied back through
                // a `.restored*` action so the write is observable + tested.
                let restoreTank = state.currentTank == nil
                let restoreHydration = state.hydrationLog.isEmpty
                let restoreGallery = state.galleryRecords.isEmpty
                let restoreDays = state.daysActive.isEmpty
                let restoreTanksStarted = state.lifetimeTanksStarted == 0
                return .run { [cloudSyncService] send in
                    guard await cloudSyncService.accountStatus() == .available else { return }
                    if restoreTank,
                       let value: Tank = await Self.fetch(cloudSyncService, "currentTank") {
                        await send(.restoredCurrentTank(value))
                    }
                    if restoreHydration,
                       let value: [HydrationEntry] = await Self.fetch(cloudSyncService, "hydrationLog") {
                        await send(.restoredHydrationLog(value))
                    }
                    if restoreGallery,
                       let value: [GalleryRecord] = await Self.fetch(cloudSyncService, "galleryRecords") {
                        await send(.restoredGalleryRecords(value))
                    }
                    if restoreDays,
                       let value: Set<DayKey> = await Self.fetch(cloudSyncService, "daysActive") {
                        await send(.restoredDaysActive(value))
                    }
                    if restoreTanksStarted,
                       let value: Int = await Self.fetch(cloudSyncService, "lifetimeTanksStarted") {
                        await send(.restoredLifetimeTanksStarted(value))
                    }
                }

            // Each `.restored*` re-checks emptiness before seating the value, so
            // a slice the user populated between snapshot and fetch is never
            // clobbered by the restore.
            case let .restoredCurrentTank(tank):
                guard state.currentTank == nil else { return .none }
                state.$currentTank.withLock { $0 = tank }
                return .none

            case let .restoredHydrationLog(entries):
                guard state.hydrationLog.isEmpty else { return .none }
                state.$hydrationLog.withLock { $0 = entries }
                return .none

            case let .restoredGalleryRecords(records):
                guard state.galleryRecords.isEmpty else { return .none }
                state.$galleryRecords.withLock { $0 = records }
                return .none

            case let .restoredDaysActive(days):
                guard state.daysActive.isEmpty else { return .none }
                state.$daysActive.withLock { $0 = days }
                return .none

            case let .restoredLifetimeTanksStarted(count):
                guard state.lifetimeTanksStarted == 0 else { return .none }
                state.$lifetimeTanksStarted.withLock { $0 = count }
                return .none
            }
        }
    }

    private static func fetch<Value: Decodable>(
        _ service: any CloudSyncService,
        _ recordName: String
    ) async -> Value? {
        guard let data = await service.fetch(recordName: recordName) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }
}
