import Models
import SharedUI
import SwiftUI

/// The per-tank breakdown shown in a gallery entry: how the tank's effort was
/// distributed across its days. Two per-day bar rows (steps, water) read
/// left → right as the tank's timeline (day 1 → completion); each bar is
/// labelled with its value above and its day number below, the peak day called
/// out and its bar highlighted.
///
/// Pure view, driven entirely by the frozen `record.dailyEffort` — no HealthKit
/// query or log filtering at render time. Renders through the shared
/// `BarChartView` so the bars match the Stats screen exactly. The caller only
/// mounts it when `dailyEffort` is non-empty.
struct TankBreakdownView: View {

    let dailyEffort: [DayEffort]

    private static let chartHeight: CGFloat = 80

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Gallery.Entry.Breakdown.Title", bundle: .module)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            metricRow(
                title: "Gallery.Entry.Breakdown.Steps",
                values: dailyEffort.map(\.steps),
                // Steps are large — compact ("8.4K", "14K") so the label fits.
                format: { $0.formatted(.number.notation(.compactName)) }
            )
            metricRow(
                title: "Gallery.Entry.Breakdown.Water",
                values: dailyEffort.map(\.waterLogs),
                format: { $0.formatted() }
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func metricRow(
        title: LocalizedStringKey,
        values: [Int],
        format: (Int) -> String
    ) -> some View {
        let peakIndex = (values.max() ?? 0) > 0
            ? values.indices.max(by: { values[$0] < values[$1] })
            : nil
        let items = values.indices.map { index in
            BarChartItem(
                id: index,
                value: values[index],
                valueLabel: format(values[index]),
                axisLabel: (index + 1).formatted(),  // day number
                isHighlighted: index == peakIndex
            )
        }

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title, bundle: .module)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                if let peakIndex {
                    Text("Gallery.Entry.Breakdown.Peak \(peakIndex + 1)", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            // Day 1 on the left; static archived data, so no entry animation.
            // VoiceOver gets the title + peak callout above, not each bar.
            BarChartView(
                items: items,
                minColumnWidth: 48,
                scrollAnchor: .leading,
                height: Self.chartHeight,
                animates: false
            )
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}
