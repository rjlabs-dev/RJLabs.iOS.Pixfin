import Models
import Progression
import SharedUI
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
        content(for: family)
    }

    /// Family-specific content, taking the family explicitly so snapshot tests
    /// can render a given accessory family directly — the `\.widgetFamily`
    /// environment value is read-only, so it can't be injected via
    /// `.environment(_:_:)`.
    @ViewBuilder
    func content(for family: WidgetFamily) -> some View {
        switch family {
        case .accessoryCircular:    circular
        case .accessoryRectangular: rectangular
        case .accessoryInline:      inline
        default:                    circular
        }
    }

    // MARK: Families

    private var circular: some View {
        Gauge(value: metrics?.stepsFraction ?? 0) {
            Image(systemName: "figure.walk")
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(.green)
    }

    @ViewBuilder
    private var rectangular: some View {
        if let metrics {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    metrics.nameText
                        .font(.headline)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text("Complication.Day \(metrics.dayNumber)", bundle: .module)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                bar(icon: "figure.walk", value: metrics.stepsFraction, tint: .green)
            }
        } else {
            emptyLabel
        }
    }

    /// A compact icon + progress bar on one line, keeping the rectangular
    /// complication within its height. (The `.accessoryLinearCapacity` gauge
    /// stacks the icon *above* the bar, which overflowed and clipped the title
    /// row off the top when this family carried two bars.)
    private func bar(icon: String, value: Double, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption2)
                .frame(width: 14)
            ProgressView(value: value)
                .tint(tint)
        }
    }

    @ViewBuilder
    private var inline: some View {
        if let metrics {
            // Inline complications are a single line - show how far the tank
            // has been walked, which is how far it is from completing.
            Label {
                Text(metrics.stepsFraction, format: .percent.precision(.fractionLength(0)))
            } icon: {
                Image(systemName: "figure.walk")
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
        /// A `Text`, not a `String`: an unnamed creature falls back to its
        /// species name, and resolving that eagerly reads the process language
        /// instead of the environment locale.
        let nameText: Text
        let dayNumber: Int
        let stepsFraction: Double
    }

    private var metrics: Metrics? {
        guard let tank = entry.snapshot.tank else { return nil }
        return Metrics(
            nameText: tank.companionName.isEmpty
                ? tank.companionSpecies.displayNameText
                : Text(verbatim: tank.companionName),
            dayNumber: entry.snapshot.dayNumber,
            // A continuous fill - the gauge and bar move on every walk instead
            // of only at whole-segment milestones.
            stepsFraction: ProgressionBudgets.stepsFraction(
                stepDelta: entry.snapshot.tankStepDelta,
                tankOrdinal: tank.tankOrdinal
            )
        )
    }
}
