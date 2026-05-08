import Models
import SwiftUI

/// Lifetime-stats header at the top of the Gallery tab.
///
/// Three columns: Days active / Creatures raised / Composite score. Numbers
/// always render — even on day 1 with zero creatures the header gives a
/// climbing vanity number, avoiding PixelPot's harsh "Plants Grown: 0"
/// framing on a fresh install.
struct GalleryHeaderView: View {

    let stats: GalleryStats
    let creaturesRaised: Int

    var body: some View {
        HStack(spacing: 12) {
            StatPill(
                value: stats.daysActiveCount,
                labelKey: "Gallery.Stats.DaysActive"
            )
            StatPill(
                value: creaturesRaised,
                labelKey: "Gallery.Stats.CreaturesRaised"
            )
            StatPill(
                value: stats.compositeScore,
                labelKey: "Gallery.Stats.CompositeScore"
            )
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
            Text(labelKey, bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .padding(.horizontal, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
