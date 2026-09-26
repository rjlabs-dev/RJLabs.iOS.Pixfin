import Charts
import SwiftUI

/// One bar in a `BarChartView`: its height value, the annotation shown above it,
/// the label shown beneath it on the axis, and whether it's emphasised.
public struct BarChartItem: Identifiable, Equatable, Sendable {
    public let id: Int
    public let value: Int
    /// Annotation above the bar; an empty string omits it (e.g. hide "0").
    public let valueLabel: String
    /// Label under the bar on the x-axis (a weekday, a day number, …).
    public let axisLabel: String
    /// Peak / emphasis — rendered at full tint while the rest dim.
    public let isHighlighted: Bool
    /// VoiceOver label for the bar; `nil` leaves it unlabelled (callers that
    /// don't want bars announced wrap the chart in `.accessibilityHidden(true)`).
    public let accessibilityLabel: String?

    public init(
        id: Int,
        value: Int,
        valueLabel: String,
        axisLabel: String,
        isHighlighted: Bool = false,
        accessibilityLabel: String? = nil
    ) {
        self.id = id
        self.value = value
        self.valueLabel = valueLabel
        self.axisLabel = axisLabel
        self.isHighlighted = isHighlighted
        self.accessibilityLabel = accessibilityLabel
    }

    /// Categorical x key — keeps the bars discrete, evenly spaced, and ordered.
    fileprivate var categoryKey: String { String(id) }
}

/// A horizontally-scrolling bar chart shared by the Progress tab and the gallery
/// per-tank breakdown so both render bars identically: each bar carries its own
/// value annotation (above) and axis label (below), the emphasised bar pops, and
/// the chart fills its width when the bars fit and scrolls — anchored as
/// requested — once they'd drop below `minColumnWidth`.
///
/// Built on Swift Charts so bar width and spacing stay proportional at any
/// column count. Pure presentation: the title / summary / loading / empty chrome
/// and any peak callout live in the feature that hosts it.
public struct BarChartView: View {

    let items: [BarChartItem]
    let minColumnWidth: CGFloat
    let scrollAnchor: UnitPoint
    let height: CGFloat
    let animates: Bool

    public init(
        items: [BarChartItem],
        minColumnWidth: CGFloat = 48,
        scrollAnchor: UnitPoint = .trailing,
        height: CGFloat = 160,
        animates: Bool = true
    ) {
        self.items = items
        self.minColumnWidth = minColumnWidth
        self.scrollAnchor = scrollAnchor
        self.height = height
        self.animates = animates
    }

    private var anyHighlighted: Bool { items.contains { $0.isHighlighted } }

    public var body: some View {
        GeometryReader { geo in
            ScrollView(.horizontal, showsIndicators: false) {
                chart
                    .frame(
                        width: max(geo.size.width, CGFloat(items.count) * minColumnWidth),
                        height: height
                    )
                    .animation(animates ? .default : nil, value: items)
            }
            .defaultScrollAnchor(scrollAnchor)
        }
        .frame(height: height)
    }

    private var chart: some View {
        Chart(items) { item in
            BarMark(
                x: .value("Bar", item.categoryKey),
                y: .value("Value", item.value)
            )
            .foregroundStyle(color(for: item))
            .accessibilityLabel(Text(item.accessibilityLabel ?? ""))
            .accessibilityValue(Text(verbatim: item.value.formatted()))
            .annotation(position: .top, alignment: .center) {
                if !item.valueLabel.isEmpty {
                    Text(item.valueLabel)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        // Already in the bar's accessibilityValue.
                        .accessibilityHidden(true)
                }
            }
        }
        // Preserve the items' order (categorical x would otherwise sort).
        .chartXScale(domain: items.map(\.categoryKey))
        .chartXAxis {
            AxisMarks(values: items.map(\.categoryKey)) { value in
                // `centered` places the label under its bar rather than at the
                // band's leading edge.
                AxisValueLabel(centered: true) {
                    if let key = value.as(String.self), let label = axisLabel(for: key) {
                        Text(label)
                            .font(.caption2)
                    }
                }
            }
        }
        .chartYAxis(.hidden)
    }

    private func color(for item: BarChartItem) -> Color {
        if item.isHighlighted { return .accentColor }
        // No emphasis anywhere → every bar at full tint (the Progress tab's case).
        return anyHighlighted ? Color.accentColor.opacity(0.3) : .accentColor
    }

    private func axisLabel(for key: String) -> String? {
        items.first { $0.categoryKey == key }?.axisLabel
    }
}
