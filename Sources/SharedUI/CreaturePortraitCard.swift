import Models
import SwiftUI

/// The shareable creature portrait — the completion trophy. Draws the
/// growth-stage sprite at `stageIndex` (the matured stage from the gallery
/// cell, or whichever stage the entry detail's scrubber is on) over the theme
/// gradient, with the creature's name, its stage, and the per-tank stats.
///
/// The stats carry text labels rather than bare icons: the card is seen by
/// people who have never opened Pixfin, and "5 · 52K · 15" under three glyphs
/// tells a stranger nothing. A soft radial bloom behind the creature and a
/// stage banner above it give the card a claim to make — "fully grown" — so it
/// reads as an achievement rather than a screenshot of a fish.
///
/// `internal`: only `SharingService` builds it, and `@testable import SharedUI`
/// exposes it to snapshot tests.
struct CreaturePortraitCard: View {

    let record: GalleryRecord
    /// Index into `record.species.growthStages` for the sprite to render
    /// (clamped). The entry detail passes the scrubber's selection; the
    /// gallery cell passes the matured index.
    let stageIndex: Int
    /// The journey the tank swam, resolved by the caller — the card can't reach
    /// the journey catalog from `SharedUI`. `nil` falls back to the flat theme
    /// gradient.
    let scene: JourneyScene?
    let format: ShareCardFormat

    /// `Int.formatted()` ignores SwiftUI's environment and reads
    /// `Locale.autoupdatingCurrent`, so the stat numbers would otherwise take
    /// the render process's locale rather than the card's context.
    @Environment(\.locale) private var locale

    /// See `TankProgressCard.ink` — the card follows the app's appearance, so
    /// the ink adapts rather than the water being forced dark.
    @Environment(\.colorScheme) private var colorScheme

    private var ink: ShareCardInk {
        ShareCardInk.resolve(scene: scene, theme: record.theme, colorScheme: colorScheme)
    }

    init(
        record: GalleryRecord,
        stageIndex: Int,
        scene: JourneyScene? = nil,
        format: ShareCardFormat = .feed
    ) {
        self.record = record
        self.stageIndex = stageIndex
        self.scene = scene
        self.format = format
    }

    var body: some View {
        VStack(spacing: 14) {
            stageBanner

            creatureSprite
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Same reason as the progress card: `scaledToFit` fills the
                // width, so the longest species would touch the card edge.
                // Padding sits inside the bloom so the glow still spans the
                // full creature area.
                .padding(.horizontal, 20)
                .background(alignment: .center) { bloom }

            VStack(spacing: 4) {
                Text(verbatim: record.creatureName)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(verbatim: record.species.scientificName)
                    .font(.system(size: 15).italic())
                    .foregroundStyle(ink.tier(0.85))
                    .lineLimit(1)
            }
            .foregroundStyle(ink.tier())

            statsRow

            Text(verbatim: "Pixfin")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .tracking(3)
                .foregroundStyle(ink.wordmark)
        }
        .padding(28)
        .frame(width: format.size.width, height: format.size.height)
        .background {
            // An archived tank is finished by definition, so its scene is the
            // journey's terminal keyframe — the water the creature matured in,
            // not the one it hatched in.
            ShareWaterBackdrop(scene: scene, theme: record.theme)
        }
    }

    /// A small capsule above the creature naming what it became. Reads
    /// "Fully grown" at the terminal stage (the completion share) and the
    /// stage's own name otherwise (the gallery scrubber's mid-stage share), so
    /// the banner is never a lie about a half-grown creature.
    private var stageBanner: some View {
        Group {
            if isTerminalStage {
                Text("Share.Portrait.FullyGrown", bundle: .module)
            } else {
                stageText
            }
        }
        .font(.system(size: 13, weight: .bold, design: .rounded))
        .textCase(.uppercase)
        .tracking(1.5)
        .foregroundStyle(ink.tier(0.95))
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background {
            Capsule().fill(ink.panelFill(0.18))
        }
    }

    /// Soft light behind the creature so the sprite sits in the scene instead
    /// of floating on a flat gradient. Decorative only.
    ///
    /// Drawn as a `Circle` sized to exactly twice `bloomRadius`, NOT as a
    /// gradient filling the background rect. A `RadialGradient` fills its
    /// container's rectangle, and the gradient only reaches zero at
    /// `endRadius` — so anywhere the rect extends past that radius (its whole
    /// top and bottom edge, on a wide sprite region) the fill cuts off while
    /// still partly opaque, and the bloom reads as a faint lit rectangle.
    /// Barely visible on the pale freshwater gradients; obvious on Deep Sea.
    /// A circle whose edge coincides with `endRadius` has nothing left to clip.
    private var bloom: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [.white.opacity(0.28), .white.opacity(0)],
                    center: .center,
                    startRadius: 0,
                    endRadius: bloomRadius
                )
            )
            .frame(width: bloomRadius * 2, height: bloomRadius * 2)
    }

    private var bloomRadius: CGFloat { format.size.width * 0.46 }

    /// The sprite for `stageIndex` — the creature as it appears in the gallery
    /// cell (matured) or as scrubbed on the entry detail. Falls back to the
    /// species' SF Symbol when that stage's imageset hasn't shipped (or
    /// `growthStages` is empty).
    @ViewBuilder
    private var creatureSprite: some View {
        if let stage = currentStage,
           let art = record.species.image(.stage(stage), variant: record.variantID) {
            art
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: record.species.symbolPlaceholder)
                .font(.system(size: 96, weight: .light))
                .foregroundStyle(ink.tier())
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

    private var isTerminalStage: Bool {
        let stages = record.species.growthStages
        guard !stages.isEmpty else { return true }
        return min(max(0, stageIndex), stages.count - 1) == stages.count - 1
    }

    /// Localized stage name from this bundle's catalog — the same source the
    /// Home tab's caption and the Encyclopedia read.
    private var stageText: Text {
        guard let currentStage else { return Text(verbatim: "") }
        return Text(LocalizedStringKey(currentStage.nameKey), bundle: .module)
    }

    private var statsRow: some View {
        HStack(spacing: 0) {
            stat(
                systemImage: "calendar",
                value: record.daysToComplete.formatted(.number.locale(locale)),
                caption: Text("Share.Stat.Days", bundle: .module)
            )
            divider
            stat(
                systemImage: "figure.walk",
                value: record.totalSteps.formatted(.number.notation(.compactName).locale(locale)),
                caption: Text("Share.Stat.Steps", bundle: .module)
            )
            divider
            stat(
                systemImage: "drop.fill",
                value: record.totalWaterLogs.formatted(.number.locale(locale)),
                caption: Text("Share.Stat.Water", bundle: .module)
            )
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(ink.panelFill(0.16))
        }
    }

    private func stat(systemImage: String, value: String, caption: Text) -> some View {
        VStack(spacing: 3) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ink.tier(0.9))
            Text(verbatim: value)
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .foregroundStyle(ink.tier())
                .monospacedDigit()
            caption
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .textCase(.uppercase)
                .tracking(0.6)
                .foregroundStyle(ink.tier(0.75))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private var divider: some View {
        Rectangle()
            .fill(ink.panelFill(0.22))
            .frame(width: 1, height: 40)
    }
}
