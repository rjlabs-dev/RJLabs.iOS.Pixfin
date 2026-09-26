import Testing

@testable import SharedUI

/// Covers a bar's goal, which the Progress tab's week of steps draws as a tick across each day's
/// bar: when a bar is met, and where its value's label sits so it never runs into the tick.
struct BarChartItemTests {

    /// A bar is met from the moment its value reaches its goal - at it, not only past it - and a
    /// bar with no goal is never met: there was nothing to meet.
    @Test("a bar is met at its goal, and never without one")
    func metAtItsGoal() {
        #expect(Self.bar(4_999, goal: 5_000).isMet == false)
        #expect(Self.bar(5_000, goal: 5_000).isMet)
        #expect(Self.bar(9_000, goal: 5_000).isMet)
        #expect(Self.bar(9_000, goal: nil).isMet == false)
    }

    /// The label sits on the bar when the tick is inside it or there is no tick, and moves up onto
    /// the tick when the bar falls short of it - where the label would otherwise cross the tick.
    @Test("the label sits on the bar, or on the goal's tick above a bar short of it")
    func labelSitsAboveTheTick() {
        #expect(Self.bar(9_000, goal: nil).labelSitsOnBar)
        #expect(Self.bar(5_000, goal: 5_000).labelSitsOnBar)
        #expect(Self.bar(4_999, goal: 5_000).labelSitsOnBar == false)
        #expect(Self.bar(0, goal: 5_000).labelSitsOnBar == false)
    }

    /// The gallery's breakdown passes no goal, so its bars are drawn as they always were.
    @Test("an item made without a goal has none")
    func noGoalByDefault() {
        let item = BarChartItem(id: 0, value: 8_400, valueLabel: "8.4K", axisLabel: "1", isHighlighted: true)
        #expect(item.goal == nil)
        #expect(item.isMet == false)
        #expect(item.labelSitsOnBar)
    }

    private static func bar(_ value: Int, goal: Int?) -> BarChartItem {
        BarChartItem(id: 0, value: value, valueLabel: value.formatted(), axisLabel: "Mon", goal: goal)
    }
}
