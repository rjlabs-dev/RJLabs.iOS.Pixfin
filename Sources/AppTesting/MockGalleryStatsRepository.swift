import AppDependencies
import Foundation
import Models

/// Canned `GalleryStatsRepository` returning fixed lifetime aggregates so
/// snapshot tests of the gallery stats header are deterministic.
///
/// Numbers are chosen to be visually plausible for a daily-target user
/// roughly 2–3 months into the app: ~487k steps contributed across tanks
/// (≈10k/day for ~50 days) and 38 active days.
public struct MockGalleryStatsRepository: GalleryStatsRepository, Sendable {

    public static let stats = GalleryStats(
        lifetimeSteps: 487_000,
        daysActiveCount: 38
    )

    public init() {}

    public func loadStats() async -> GalleryStats { Self.stats }
}
