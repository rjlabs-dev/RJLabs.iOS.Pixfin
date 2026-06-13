import Dependencies
import Foundation
import Models
import Sharing

public protocol GalleryStatsRepository: Sendable {
    /// Resolves the lifetime aggregates rendered above the gallery grid.
    func loadStats() async -> GalleryStats
}

/// Live `GalleryStatsRepository` reading aggregates from the `@Shared` slices
/// owned across the rest of the app:
///
///  - `lifetimeSteps` ← Σ each archived tank's `totalSteps` + the active
///    tank's in-progress delta (`currentLifetimeSteps - tankStartStepsSnapshot`).
///    `currentLifetimeSteps` is anchored at a fixed lifetime date (HealthSync),
///    so it's monotonic and the delta holds across days.
///  - `lifetimeWaterLogs` ← `hydrationLog.count` (the forever-accumulating
///    union of every water log across every tank).
///  - `daysActiveCount` ← `@Shared(.daysActive).count`.
///
/// The steps aggregation lives in `GalleryStats.contributed(...)` (pure,
/// unit-tested in `Models`); this type just feeds it the live slices. Mock
/// implementations override it for development + snapshot tests.
public struct GalleryStatsRepositoryImpl: GalleryStatsRepository, Sendable {

    @Shared(.currentLifetimeSteps) private var currentLifetimeSteps: Int
    @Shared(.daysActive) private var daysActive: Set<DayKey>
    @Shared(.galleryRecords) private var records: [GalleryRecord]
    @Shared(.currentTank) private var currentTank: Tank?
    @Shared(.hydrationLog) private var hydrationLog: [HydrationEntry]

    public init() {}

    public func loadStats() async -> GalleryStats {
        .contributed(
            records: records,
            currentTank: currentTank,
            currentLifetimeSteps: currentLifetimeSteps,
            lifetimeWaterLogs: hydrationLog.count,
            daysActive: daysActive.count
        )
    }
}

extension DependencyValues {

    public var galleryStatsRepository: any GalleryStatsRepository & Sendable {
        get { self[GalleryStatsRepositoryKey.self] }
        set { self[GalleryStatsRepositoryKey.self] = newValue }
    }

    public enum GalleryStatsRepositoryKey: DependencyKey {
        public static let liveValue: any GalleryStatsRepository & Sendable = GalleryStatsRepositoryImpl()
    }
}
