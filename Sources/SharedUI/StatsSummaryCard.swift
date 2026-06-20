import Models
import SwiftUI

/// The shareable weekly-stats card that `SharingService` renders to a
/// `UIImage` — a self-contained summary of the rolling 7 days: the date
/// range, the week's step and water-log totals, and a 7-bar sparkline each.
/// Drawn with plain shapes (no Charts dependency) so it lives cleanly in
/// `SharedUI`. `internal`: only `SharingService` builds it, and
/// `@testable import SharedUI` exposes it to snapshot tests.
struct StatsSummaryCard: View {

    let data: StatsShareData

    /// Authored width + minimum height in points. `SharingService` renders at
    /// scale 3 → a 1080×1350 px image for the free (weekly-only) card; the
    /// premium card grows taller to fit the all-time records section (the width
    /// stays fixed, so the share clip's aspect just lengthens).
    static let size = CGSize(width: 360, height: 450)

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Share.Stats.DateRange \(rangeStart) \(rangeEnd)", bundle: .module)
                .font(.system(size: 24, weight: .bold, design: .rounded))

            statBlock(systemImage: "figure.walk", total: total(data.steps), series: data.steps)
            statBlock(systemImage: "drop.fill", total: total(data.water), series: data.water)

            if !data.records.isEmpty {
                recordsSection
            }

            // Free card: a fixed 450-pt frame, so the Spacer pins the wordmark to
            // the bottom. Premium card: natural content height (no Spacer), so the
            // wordmark simply follows the records — keeps every element on the
            // card rather than center-clipping the overflow.
            if data.records.isEmpty {
                Spacer(minLength: 0)
            }

            Text(verbatim: "Pixfin")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .tracking(3)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(28)
        // Width fixed. Free card pins to 450 pt (the Spacer fills it); the premium
        // card uses its natural height so the date range + records + wordmark all
        // fit, lengthening the share image rather than clipping it.
        .frame(width: Self.size.width, height: data.records.isEmpty ? Self.size.height : nil)
        .background(.background)
    }

    /// Premium-only all-time records — a labelled value per row (the Stats
    /// feature pre-formats label + value; the card just lays them out).
    private var recordsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Share.Stats.AllTime", bundle: .module)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(1)

            ForEach(data.records) { record in
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: record.label)
                        .font(.system(size: 17, weight: .medium, design: .rounded))
                    Spacer(minLength: 12)
                    Text(verbatim: record.value)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.quaternary)
        }
    }

    private var rangeStart: String {
        data.windowStart.formatted(.dateTime.month(.abbreviated).day())
    }

    /// `windowEnd` is exclusive (start-of-day after the last day), so the
    /// user-facing range ends on the last inclusive day.
    private var rangeEnd: String {
        let last = Calendar.current.date(byAdding: .day, value: -1, to: data.windowEnd) ?? data.windowEnd
        return last.formatted(.dateTime.month(.abbreviated).day())
    }

    private func total(_ series: [DayCount]) -> Int {
        series.reduce(0) { $0 + $1.count }
    }

    private func statBlock(systemImage: String, total: Int, series: [DayCount]) -> some View {
        HStack(spacing: 18) {
            Image(systemName: systemImage)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: total.formatted())
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                StatSparkline(series: series)
                    .frame(height: 30)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(20)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.quaternary)
        }
    }
}

/// A minimal 7-bar sparkline over a `[DayCount]` series, heights normalized
/// to the window max. Plain shapes, so no Charts dependency in `SharedUI`.
private struct StatSparkline: View {

    let series: [DayCount]

    var body: some View {
        let maxCount = max(1, series.map(\.count).max() ?? 1)
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(series) { day in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(.tint)
                    .opacity(day.count == 0 ? 0.25 : 1)
                    .frame(maxWidth: .infinity)
                    .frame(height: height(day.count, max: maxCount))
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private func height(_ count: Int, max maxCount: Int) -> CGFloat {
        let minBar: CGFloat = 3, full: CGFloat = 30
        return minBar + (full - minBar) * CGFloat(count) / CGFloat(maxCount)
    }
}
