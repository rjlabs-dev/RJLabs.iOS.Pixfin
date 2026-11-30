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
/// the user's tank, gallery, memories, days-active history and the day their plan started.
/// It also hands the memories' photos their launch sync (`MemoryPhotoRepository.sync`).
/// Mirroring *writes* is owned by the `.cloudKitMirroredFileStorage` keys
/// themselves; this feature only owns the read-back.
///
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
        @Shared var galleryRecords: [GalleryRecord]
        @Shared var tankMemories: [TankMemory]
        @Shared var daysActive: Set<DayKey>
        @Shared var lifetimeTanksStarted: Int
        @Shared var planStartedOn: DayKey?

        // Injected so tests can pass `Shared(value:)` and assert restore writes
        // exhaustively (a keyed `@Shared` is a reference to its persisted store,
        // which TestStore can't snapshot for before/after diffing). Production
        // uses the keyed defaults — the real slices.
        public init(
            currentTank: Shared<Tank?> = Shared(wrappedValue: nil, .currentTank),
            galleryRecords: Shared<[GalleryRecord]> = Shared(wrappedValue: [], .galleryRecords),
            tankMemories: Shared<[TankMemory]> = Shared(wrappedValue: [], .tankMemories),
            daysActive: Shared<Set<DayKey>> = Shared(wrappedValue: [], .daysActive),
            lifetimeTanksStarted: Shared<Int> = Shared(wrappedValue: 0, .lifetimeTanksStarted),
            planStartedOn: Shared<DayKey?> = Shared(wrappedValue: nil, .planStartedOn)
        ) {
            self._currentTank = currentTank
            self._galleryRecords = galleryRecords
            self._tankMemories = tankMemories
            self._daysActive = daysActive
            self._lifetimeTanksStarted = lifetimeTanksStarted
            self._planStartedOn = planStartedOn
        }
    }

    public enum Action: Sendable {
        case start
        case restoredCurrentTank(Tank)
        case restoredDaysActive(Set<DayKey>)
        case restoredLifetimeTanksStarted(Int)
        case restoredPlanStartedOn(DayKey)
        // The append-collections reconcile (union) rather than restore-when-empty,
        // so a second device's appends merge in even when local already has data.
        case reconciledGalleryRecords([GalleryRecord])
        case reconciledTankMemories([TankMemory])
        case delegate(Delegate)
    }

    @CasePathable
    public enum Delegate: Equatable, Sendable {
        /// The launch restore has answered for every single-value slice - `currentTank`,
        /// `daysActive`, `lifetimeTanksStarted` and `planStartedOn` - each seated from the
        /// cloud, found absent there, or skipped because iCloud is unavailable. Sent once
        /// per `.start`, ahead of the gallery reconcile.
        ///
        /// It exists for whatever wants to write one of those slices at launch, since this
        /// restore only fills a slice that is still empty when it starts: anything written
        /// first stops the cloud's copy ever coming back, and then mirrors over it. A tank
        /// started at launch writes the first three - the tour's hand-off waits on this for
        /// that - and the app seats the plan's first day here, so a reinstall gets its old
        /// start back instead of today. The gallery is left out on purpose: it is reconciled
        /// by union, so nothing written first can cost it anything, and waiting on its query
        /// would only make the wait longer.
        case launchRestoreFinished
    }

    @Dependency(\.cloudSyncService) var cloudSyncService
    @Dependency(\.memoryPhotoRepository) var memoryPhotoRepository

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
                let restorePlanStart = state.planStartedOn == nil
                // The photos this device's memories point at: the ones whose files may still
                // be waiting to go up.
                let photoIDs = Set(state.tankMemories.map(\.photoID))
                return .run { [cloudSyncService, memoryPhotoRepository] send in
                    guard await cloudSyncService.accountStatus() == .available else {
                        // Nothing will come back, which is an answer too.
                        await send(.delegate(.launchRestoreFinished))
                        return
                    }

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
                    if restorePlanStart,
                       let value: DayKey = await Self.fetch(cloudSyncService, "planStartedOn") {
                        await send(.restoredPlanStartedOn(value))
                    }
                    // After the sends above, which the store has reduced by the time each
                    // returns, so whatever the cloud held is seated before anything hears
                    // this.
                    await send(.delegate(.launchRestoreFinished))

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
                    if let cloud = await cloudSyncService.fetchElements(collection: "tankMemories") {
                        let memories = cloud.compactMap {
                            try? JSONDecoder().decode(TankMemory.self, from: $0.data)
                        }
                        await send(.reconciledTankMemories(memories))
                    }

                    // Last, behind everything the launch shows: the photos that did not reach
                    // iCloud before, and the deletes that could not be sent.
                    await memoryPhotoRepository.sync(keeping: photoIDs)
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
                // Tanks started before, on another install: recorded in the Keychain as
                // well, so a later reinstall knows them without waiting for this restore.
                if count > 0 {
                    @Shared(.firstTankStarted) var firstTankStarted: Bool
                    $firstTankStarted.withLock { $0 = true }
                }
                if count > 1 {
                    @Shared(.secondTankStarted) var secondTankStarted: Bool
                    $secondTankStarted.withLock { $0 = true }
                }
                return .none

            case let .restoredPlanStartedOn(day):
                guard state.planStartedOn == nil else { return .none }
                state.$planStartedOn.withLock { $0 = day }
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

            // Union by id, still one memory per tank per day: a later memory from another
            // device takes the place of this one's for that day (it was replaced there), and
            // the photo of the one it replaced is taken back, here and in iCloud.
            case let .reconciledTankMemories(cloud):
                let (merged, displacedPhotoIDs) = state.tankMemories.merging(cloud: cloud)
                guard merged != state.tankMemories else { return .none }
                state.$tankMemories.withLock { $0 = merged }
                guard !displacedPhotoIDs.isEmpty else { return .none }
                return .run { [memoryPhotoRepository] _ in
                    for photoID in displacedPhotoIDs {
                        await memoryPhotoRepository.remove(id: photoID)
                    }
                }

            case .delegate:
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
