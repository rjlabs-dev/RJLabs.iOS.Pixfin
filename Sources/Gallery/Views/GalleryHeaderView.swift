import Models
import SharedUI
import SwiftUI

/// Lifetime-stats header at the top of the Gallery tab.
///
/// A 2×2 grid: Days active / Creatures raised on top, Steps / Water logs
/// below. Numbers always render — even on day 1 with zero creatures the header
/// gives climbing vanity numbers, avoiding PixelPot's harsh "Plants Grown: 0"
/// framing on a fresh install. Steps and water logs are shown separately (not
/// summed into one score) because they're different units — a combined number
/// would let steps swamp the log count and hide the water entirely.
struct GalleryHeaderView: View {

    let stats: GalleryStats
    let creaturesRaised: Int

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                StatPill(
                    value: stats.daysActiveCount,
                    labelKey: "Gallery.Stats.DaysActive"
                )
                StatPill(
                    value: creaturesRaised,
                    labelKey: "Gallery.Stats.CreaturesRaised"
                )
            }
            HStack(spacing: 12) {
                StatPill(
                    value: stats.lifetimeSteps,
                    labelKey: "Gallery.Stats.Steps"
                )
                StatPill(
                    value: stats.lifetimeWaterLogs,
                    labelKey: "Gallery.Stats.WaterLogs"
                )
            }
        }
    }
}

private struct StatPill: View {

    let value: Int
    let labelKey: LocalizedStringKey

    var body: some View {
        VStack(spacing: 4) {
            Text(value, format: .number)
                .font(.title2.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .sceneOverlayForegroundStyle()
            Text(labelKey, bundle: .module)
                .font(.caption)
                .sceneOverlayForegroundStyle(secondary: true)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .padding(.horizontal, 8)
        // Translucent clear Liquid Glass over the water — the same `clear: true`
        // treatment as the new-tank flow's theme/species cards, so the scene
        // reads through the pill rather than sitting behind a frosted panel
        // (falls back to an opaque panel under Reduce Transparency / in
        // snapshots). Display-only — the header pills aren't tappable, so no
        // `.contentShape` hit-region is needed.
        .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous), clear: true)
        // Merge the number and its label so VoiceOver reads "1,234, Days active" as one element —
        // the bare value is meaningless read on its own.
        .accessibilityElement(children: .combine)
    }
}
