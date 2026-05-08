import AppDependencies
import Foundation
import Models

/// Canned `GalleryStatsRepository` returning fixed lifetime aggregates so
/// snapshot tests of the gallery stats header are deterministic.
///
/// Numbers are chosen to be visually plausible for a daily-target user
/// roughly 2–3 months into the app: ~487k lifetime steps (≈10k/day for ~50
/// days), 142 water logs (≈3/day for the same window), and 38 active days.
/// Composite score `lifetimeSteps + lifetimeWaterLogs = 487_142` reads as
/// a satisfying-looking 6-figure vanity number in the header.
public struct MockGalleryStatsRepository: GalleryStatsRepository, Sendable {

    public static let shared = MockGalleryStatsRepository()

    public static let stats = GalleryStats(
        lifetimeSteps: 487_000,
        lifetimeWaterLogs: 142,
        daysActiveCount: 38
    )

    public init() {}

    public func loadStats() async -> GalleryStats { Self.stats }
}
