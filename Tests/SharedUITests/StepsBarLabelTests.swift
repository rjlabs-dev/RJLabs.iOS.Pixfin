import Testing

@testable import SharedUI

/// The steps bar's label: the fill's count while the bar fills, and every step actually walked
/// once it is full, past the budget too ("200,000 / 40,000"), where it used to stop at the
/// budget.
@MainActor
struct StepsBarLabelTests {

    @Test("while the bar fills, the label prints the fill's count")
    func fillingPrintsTheFill() {
        #expect(StepsBarView.shownSteps(stepDelta: 16_052, stepBudget: 40_000, actualSteps: 16_052) == 16_052)
        // Mid-travel toward a full bar: the count travels with the fill, not ahead of it.
        #expect(StepsBarView.shownSteps(stepDelta: 31_000, stepBudget: 40_000, actualSteps: 200_000) == 31_000)
    }

    @Test("once the bar is full, the label prints every step walked, past the budget")
    func fullPrintsActualSteps() {
        #expect(StepsBarView.shownSteps(stepDelta: 40_000, stepBudget: 40_000, actualSteps: 200_000) == 200_000)
        #expect(StepsBarView.shownSteps(stepDelta: 40_000, stepBudget: 40_000, actualSteps: 40_000) == 40_000)
    }

    @Test("without the actual steps, or a budget, the label prints the fill's count")
    func noActualStepsPrintsTheFill() {
        #expect(StepsBarView.shownSteps(stepDelta: 40_000, stepBudget: 40_000, actualSteps: nil) == 40_000)
        #expect(StepsBarView.shownSteps(stepDelta: 0, stepBudget: 0, actualSteps: 5_000) == 0)
    }
}
