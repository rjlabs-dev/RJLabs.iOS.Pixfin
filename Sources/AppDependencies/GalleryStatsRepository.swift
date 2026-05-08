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
///  - `lifetimeSteps` ← `@Shared(.currentLifetimeSteps)` (HealthSync writer)
///  - `daysActiveCount` ← `@Shared(.daysActive).count` (HealthSync + WaterLog
///    writer-side extensions land later; until then this stays 0)
///  - `lifetimeWaterLogs` is hardcoded `0` here until WaterLog ships its
///    writer-side extension that increments a lifetime counter on every log.
///    The displayed composite score is therefore lifetime-steps-only in the
///    live path until that wiring lands. Mock implementations override this
///    for development + snapshot tests.
public struct GalleryStatsRepositoryImpl: GalleryStatsRepository, Sendable {

    @Shared(.currentLifetimeSteps) private var lifetimeSteps: Int
    @Shared(.daysActive) private var daysActive: Set<DayKey>

    public init() {}

    public func loadStats() async -> GalleryStats {
        GalleryStats(
            lifetimeSteps: lifetimeSteps,
            lifetimeWaterLogs: 0,
            daysActiveCount: daysActive.count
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
