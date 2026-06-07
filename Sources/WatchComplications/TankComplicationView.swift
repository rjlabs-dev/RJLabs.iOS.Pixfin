import Models
import Progression
import SwiftUI
import WidgetKit

/// Renders the tank complication for whichever accessory family the watch face
/// asks for. Complications are system-tinted (a full-colour creature sprite
/// would desaturate to a silhouette), so this leans on text + gauges, which
/// read well under the tint.
struct TankComplicationView: View {

    @Environment(\.widgetFamily) private var family

    let entry: TankComplicationEntry

    var body: some View {
        switch family {
        case .accessoryCircular:    circular
        case .accessoryRectangular: rectangular
        case .accessoryInline:      inline
        default:                    circular
        }
    }

    // MARK: Families

    private var circular: some View {
        Gauge(value: metrics?.waterFraction ?? 0) {
            Image(systemName: "drop.fill")
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(.cyan)
    }

    @ViewBuilder
    private var rectangular: some View {
        if let metrics {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(verbatim: metrics.name)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text("Complication.Day \(metrics.dayNumber)", bundle: .module)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Gauge(value: metrics.waterFraction) {
                    Image(systemName: "drop.fill")
                }
                .gaugeStyle(.accessoryLinearCapacity)
                .tint(.cyan)
                Gauge(value: metrics.stepsFraction) {
                    Image(systemName: "figure.walk")
                }
                .gaugeStyle(.accessoryLinearCapacity)
                .tint(.green)
            }
        } else {
            emptyLabel
        }
    }

    @ViewBuilder
    private var inline: some View {
        if let metrics {
            // Inline complications are a single line — show today's water count.
            Label {
                Text(verbatim: "\(metrics.todayWaterCount)")
            } icon: {
                Image(systemName: "drop.fill")
            }
        } else {
            emptyLabel
        }
    }

    private var emptyLabel: some View {
        Label {
            Text("Complication.Empty", bundle: .module)
        } icon: {
            Image(systemName: "fish")
        }
    }

    // MARK: Derived metrics

    private struct Metrics {
        let name: String
        let dayNumber: Int
        let todayWaterCount: Int
        let waterFraction: Double
        let stepsFraction: Double
    }

    private var metrics: Metrics? {
        guard let tank = entry.snapshot.tank else { return nil }
        let waterSegment = ProgressionBudgets.waterSegment(
            logCount: tank.waterLogs.count,
            tankOrdinal: tank.tankOrdinal,
            segmentsPerBar: tank.waterSegmentsPerBar
        )
        let stepsSegment = ProgressionBudgets.stepsSegment(
            stepDelta: entry.snapshot.currentLifetimeSteps - tank.tankStartStepsSnapshot,
            tankOrdinal: tank.tankOrdinal,
            segmentsPerBar: tank.stepsSegmentsPerBar
        )
        return Metrics(
            name: tank.companionName.isEmpty ? tank.companionSpecies.id : tank.companionName,
            dayNumber: entry.snapshot.dayNumber,
            todayWaterCount: entry.snapshot.todayWaterCount,
            waterFraction: Double(waterSegment) / Double(max(1, tank.waterSegmentsPerBar)),
            stepsFraction: Double(stepsSegment) / Double(max(1, tank.stepsSegmentsPerBar))
        )
    }
}
