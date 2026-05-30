import Models
import SwiftUI

/// The shareable creature portrait — a fixed-size, 4:5 card that
/// `SharingService` renders to a `UIImage`. Draws the growth-stage sprite at
/// `stageIndex` (the matured stage from the gallery cell, or whichever stage
/// the entry detail's scrubber is on) over the theme gradient, with the
/// creature's name, scientific name, and per-tank stats.
///
/// Stats use SF Symbols rather than text labels, so the card carries no
/// localizable copy beyond user data (the creature name) and the species'
/// Latin scientific name — both rendered verbatim. `internal`: only
/// `SharingService` builds it, and `@testable import SharedUI` exposes it to
/// snapshot tests.
struct CreaturePortraitCard: View {

    let record: GalleryRecord
    /// Index into `record.species.growthStages` for the sprite to render
    /// (clamped). The entry detail passes the scrubber's selection; the
    /// gallery cell passes the matured index.
    let stageIndex: Int

    /// Authored size in points. `SharingService` renders at scale 3 → a
    /// 1080×1350 px share image.
    static let size = CGSize(width: 360, height: 450)

    var body: some View {
        VStack(spacing: 16) {
            creatureSprite
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 4) {
                Text(verbatim: record.creatureName)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(verbatim: record.species.scientificName)
                    .font(.system(size: 15).italic())
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)

            statsRow

            Text(verbatim: "Pixfin")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .tracking(3)
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(28)
        .frame(width: Self.size.width, height: Self.size.height)
        .background {
            LinearGradient(
                colors: record.theme.galleryGradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    /// The sprite for `stageIndex` — the creature as it appears in the gallery
    /// cell (matured) or as scrubbed on the entry detail. Falls back to the
    /// species' SF Symbol when that stage's imageset hasn't shipped (or
    /// `growthStages` is empty).
    @ViewBuilder
    private var creatureSprite: some View {
        if let stage = currentStage,
           let art = record.species.image(.stage(stage)) {
            art
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: record.species.symbolPlaceholder)
                .font(.system(size: 96, weight: .light))
                .foregroundStyle(.white)
                .symbolRenderingMode(.hierarchical)
        }
    }

    /// `stageIndex` clamped to a valid stage, mirroring the entry detail's
    /// scrubber so a stale/out-of-range index renders the nearest stage
    /// rather than crashing.
    private var currentStage: GrowthStage? {
        guard !record.species.growthStages.isEmpty else { return nil }
        let clamped = max(0, min(record.species.growthStages.count - 1, stageIndex))
        return record.species.growthStages[clamped]
    }

    private var statsRow: some View {
        HStack(spacing: 0) {
            stat(systemImage: "calendar", value: "\(record.daysToComplete)")
            divider
            stat(systemImage: "figure.walk", value: record.totalSteps.formatted(.number.notation(.compactName)))
            divider
            stat(systemImage: "drop.fill", value: "\(record.totalWaterLogs)")
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.white.opacity(0.16))
        }
    }

    private func stat(systemImage: String, value: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
            Text(verbatim: value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }

    private var divider: some View {
        Rectangle()
            .fill(.white.opacity(0.22))
            .frame(width: 1, height: 30)
    }
}
