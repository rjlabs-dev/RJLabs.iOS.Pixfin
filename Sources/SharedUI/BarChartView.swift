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
    /// The bar's goal, drawn as a short tick across it at that height, or `nil` for none. A bar
    /// whose value reaches its goal is met, which `BarChartView.Coloring.goals` draws in green.
    public let goal: Int?
    /// VoiceOver label for the bar; `nil` leaves it unlabelled (callers that
    /// don't want bars announced wrap the chart in `.accessibilityHidden(true)`).
    public let accessibilityLabel: String?

    public init(
        id: Int,
        value: Int,
        valueLabel: String,
        axisLabel: String,
        isHighlighted: Bool = false,
        goal: Int? = nil,
        accessibilityLabel: String? = nil
    ) {
        self.id = id
        self.value = value
        self.valueLabel = valueLabel
        self.axisLabel = axisLabel
        self.isHighlighted = isHighlighted
        self.goal = goal
        self.accessibilityLabel = accessibilityLabel
    }

    /// The bar reached its goal. A bar with no goal is never met: there was nothing to meet.
    public var isMet: Bool {
        goal.map { value >= $0 } ?? false
    }

    /// Whether the value's annotation sits on the bar itself, or on the goal's tick above it: a
    /// label over a bar short of its goal would run into the tick, so it goes over the tick instead.
    var labelSitsOnBar: Bool {
        goal.map { value >= $0 } ?? true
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
///
/// **Bars can carry goals.** An item's goal is drawn as a short tick across its bar at the goal's
/// height, and `Coloring.goals` draws a bar that reached its goal in the green of the daily-walk
/// ring and every other bar in a neutral grey - never red: a day short of its goal is only part of
/// the way there. The Progress tab's week of steps draws them; the gallery's breakdown passes no
/// goals and keeps the tint.
public struct BarChartView: View {

    /// How the bars are coloured.
    public enum Coloring: Equatable, Sendable {
        /// In the tint: every bar at full strength, or the highlighted one at full strength and the
        /// rest faded when one is highlighted.
        case tint
        /// Against each bar's goal: a bar that reached it in green, the rest in a neutral grey.
        case goals
    }

    let items: [BarChartItem]
    let minColumnWidth: CGFloat
    let scrollAnchor: UnitPoint
    let height: CGFloat
    let animates: Bool
    let coloring: Coloring

    public init(
        items: [BarChartItem],
        minColumnWidth: CGFloat = 48,
        scrollAnchor: UnitPoint = .trailing,
        height: CGFloat = 160,
        animates: Bool = true,
        coloring: Coloring = .tint
    ) {
        self.items = items
        self.minColumnWidth = minColumnWidth
        self.scrollAnchor = scrollAnchor
        self.height = height
        self.animates = animates
        self.coloring = coloring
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
                x: .value(Text("BarChart.Bar", bundle: .module), item.categoryKey),
                y: .value(Text("BarChart.Value", bundle: .module), item.value),
                width: barWidth
            )
            .foregroundStyle(color(for: item))
            .accessibilityLabel(Text(item.accessibilityLabel ?? ""))
            .accessibilityValue(Text(verbatim: item.value.formatted()))
            .annotation(position: .top, alignment: .center) {
                if item.labelSitsOnBar {
                    valueLabel(item)
                }
            }

            // The goal, a short tick across the bar at its height: inside a bar that reached it,
            // above one that did not - where the value's label moves to, over the tick.
            if let goal = item.goal {
                RectangleMark(
                    x: .value(Text("BarChart.Bar", bundle: .module), item.categoryKey),
                    y: .value(Text("BarChart.Goal", bundle: .module), goal),
                    width: .ratio(Self.goalTickWidth),
                    height: .fixed(Self.goalTickHeight)
                )
                .foregroundStyle(Color.primary.opacity(0.6))
                .accessibilityHidden(true)
                .annotation(position: .top, alignment: .center) {
                    if !item.labelSitsOnBar {
                        valueLabel(item)
                    }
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

    /// The value above its bar, or above its goal's tick when the bar falls short of it.
    @ViewBuilder
    private func valueLabel(_ item: BarChartItem) -> some View {
        if !item.valueLabel.isEmpty {
            Text(item.valueLabel)
                .font(.caption2)
                .foregroundStyle(.secondary)
                // Already in the bar's accessibilityValue.
                .accessibilityHidden(true)
        }
    }

    /// The tint's bars keep the chart's own width. Bars with goals are slimmer than the band, so
    /// the tick across each reads as a tick rather than as the bar's own top.
    private var barWidth: MarkDimension {
        switch coloring {
        case .tint:  .automatic
        case .goals: .ratio(Self.goalBarWidth)
        }
    }

    private func color(for item: BarChartItem) -> Color {
        switch coloring {
        case .tint:
            if item.isHighlighted { return .accentColor }
            // No emphasis anywhere → every bar at full tint.
            return anyHighlighted ? Color.accentColor.opacity(0.3) : .accentColor
        case .goals:
            // The daily-walk ring's green for a goal met; a neutral grey otherwise, never red.
            return item.isMet ? Color.green : Color.secondary.opacity(0.4)
        }
    }

    private func axisLabel(for key: String) -> String? {
        items.first { $0.categoryKey == key }?.axisLabel
    }

    /// A bar with a goal, as a share of its band.
    static let goalBarWidth: CGFloat = 0.5
    /// The goal's tick, as a share of the band: wider than the bar, so it reads across it.
    static let goalTickWidth: CGFloat = 0.8
    static let goalTickHeight: CGFloat = 2
}
