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
        case restoredDaysActive(Set<DayKey>)
        case restoredLifetimeTanksStarted(Int)
        // The append-collections reconcile (union) rather than restore-when-empty,
        // so a second device's appends merge in even when local already has data.
        case reconciledGalleryRecords([GalleryRecord])
        case reconciledHydrationLog([HydrationEntry])
    }

    @Dependency(\.cloudSyncService) var cloudSyncService

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            case .start:
                // Single-value slices: snapshot which are locally empty *now*;
                // only those are restore candidates (a populated local copy is
                // the freshest and is never overwritten). The append-collections
                // are pulled unconditionally below and merged by union.
                let restoreTank = state.currentTank == nil
                let restoreDays = state.daysActive.isEmpty
                let restoreTanksStarted = state.lifetimeTanksStarted == 0
                return .run { [cloudSyncService] send in
                    guard await cloudSyncService.accountStatus() == .available else { return }

                    if restoreTank,
                       let value: Tank = await Self.fetch(cloudSyncService, "currentTank") {
                        await send(.restoredCurrentTank(value))
                    }
                    if restoreDays,
                       let value: Set<DayKey> = await Self.fetch(cloudSyncService, "daysActive") {
                        await send(.restoredDaysActive(value))
                    }
                    if restoreTanksStarted,
                       let value: Int = await Self.fetch(cloudSyncService, "lifetimeTanksStarted") {
                        await send(.restoredLifetimeTanksStarted(value))
                    }

                    // Append-collections: union the cloud element set into local
                    // on *every* launch (not just when empty), so a second
                    // device's appends land here. Union-only — never drops a
                    // local element — so a local-only entry (e.g. an offline add
                    // not yet mirrored) is preserved.
                    if let cloud = await cloudSyncService.fetchElements(collection: "galleryRecords") {
                        let records = cloud.compactMap {
                            try? JSONDecoder().decode(GalleryRecord.self, from: $0.data)
                        }
                        await send(.reconciledGalleryRecords(records))
                    }
                    if let cloud = await cloudSyncService.fetchElements(collection: "hydrationLog") {
                        let entries = cloud.compactMap {
                            try? JSONDecoder().decode(HydrationEntry.self, from: $0.data)
                        }
                        await send(.reconciledHydrationLog(entries))
                    }
                }

            // The single-value `.restored*` cases re-check emptiness before
            // seating the value, so a slice the user populated between snapshot
            // and fetch is never clobbered by the restore.
            case let .restoredCurrentTank(tank):
                guard state.currentTank == nil else { return .none }
                state.$currentTank.withLock { $0 = tank }
                return .none

            case let .restoredDaysActive(days):
                guard state.daysActive.isEmpty else { return .none }
                state.$daysActive.withLock { $0 = days }
                return .none

            case let .restoredLifetimeTanksStarted(count):
                guard state.lifetimeTanksStarted == 0 else { return .none }
                state.$lifetimeTanksStarted.withLock { $0 = count }
                return .none

            // Union the pulled cloud roster into local by id. Local wins on id
            // collisions (never lose a local edit); cloud-only creatures are
            // appended. Skip the write when nothing new arrived so we don't
            // churn observers (or re-trigger the mirror) every launch.
            case let .reconciledGalleryRecords(cloud):
                let merged = Self.union(local: state.galleryRecords, cloud: cloud) {
                    $0.completedAt < $1.completedAt
                }
                guard merged.count != state.galleryRecords.count else { return .none }
                state.$galleryRecords.withLock { $0 = merged }
                return .none

            case let .reconciledHydrationLog(cloud):
                let merged = Self.union(local: state.hydrationLog, cloud: cloud) {
                    $0.loggedAt < $1.loggedAt
                }
                guard merged.count != state.hydrationLog.count else { return .none }
                state.$hydrationLog.withLock { $0 = merged }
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

    /// Union two collections of `Identifiable` elements by id — every local
    /// element kept (local wins on id collision), every cloud-only element
    /// added — returned in a stable order. Union-only: a local element absent
    /// from `cloud` is preserved (we never let a stale cloud set delete local
    /// data), so the worst case is a cross-device delete not propagating to an
    /// already-populated peer until it reinstalls — never lost adds.
    private static func union<Element: Identifiable>(
        local: [Element],
        cloud: [Element],
        sortedBy areInIncreasingOrder: (Element, Element) -> Bool
    ) -> [Element] {
        var byID = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for element in cloud where byID[element.id] == nil {
            byID[element.id] = element
        }
        return byID.values.sorted(by: areInIncreasingOrder)
    }
}
