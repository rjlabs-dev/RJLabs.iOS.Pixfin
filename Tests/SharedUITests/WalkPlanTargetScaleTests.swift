#if os(iOS)
import CoreGraphics
import Testing

@testable import SharedUI

/// Covers where the plan's scale puts its two pointers and their labels (`WalkPlanTargetScale`), the
/// picture a plan at 8,000 a day or past it is drawn as on onboarding's plan page, the Progress tab's
/// Your plan card and its share card.
struct WalkPlanTargetScaleTests {

    // MARK: - The pointers

    /// The scale starts at nothing, so the plan's stretch and the target's are as long as their
    /// numbers say: 11,100 is 1.3875 times 8,000, and so is its pointer's distance from the start.
    @Test("the pointers stand as far from the start as their numbers say")
    func pointersAreProportional() {
        let geometry = WalkPlanScaleGeometry(goal: 11_100, target: 8_000)
        #expect(abs(geometry.goalFraction / geometry.targetFraction - 11_100.0 / 8_000.0) < 0.000_001)
    }

    /// The scale runs a tenth past the larger number, whichever it is, so the further pointer never
    /// sits on the bar's end.
    @Test("the further pointer stands a tenth short of the end", arguments: [(11_100, 8_000), (20_000, 8_000), (5_000, 8_000)])
    func furtherPointerIsATenthShortOfTheEnd(goal: Int, target: Int) {
        let geometry = WalkPlanScaleGeometry(goal: goal, target: target)
        let further = max(geometry.goalFraction, geometry.targetFraction)
        #expect(abs(further - 1 / WalkPlanScaleGeometry.headroom) < 0.000_001)
    }

    /// Past the target the bar turns green between the two pointers; a plan exactly on the target
    /// shares its pointer and is not past it; and a plan whose goal has fallen below a target it
    /// started past - which the Progress tab can draw - points short of it.
    @Test("past the target, on it, and short of it")
    func pastOnAndShortOfTheTarget() {
        #expect(WalkPlanScaleGeometry(goal: 8_100, target: 8_000).isPastTarget)

        let onIt = WalkPlanScaleGeometry(goal: 8_000, target: 8_000)
        #expect(!onIt.isPastTarget)
        #expect(onIt.goalFraction == onIt.targetFraction)

        let shortOfIt = WalkPlanScaleGeometry(goal: 7_600, target: 8_000)
        #expect(!shortOfIt.isPastTarget)
        #expect(shortOfIt.goalFraction < shortOfIt.targetFraction)
    }

    // MARK: - The labels

    /// A label is centred on its pointer, and held inside the scale where centring it would hang it
    /// past either end.
    @Test("a label is centred on its pointer, and held inside the scale")
    func labelsAreCentredAndHeldInside() {
        let bounds = CGRect(x: 20, y: 0, width: 300, height: 20)
        let width: CGFloat = 100

        // Centred: 20 + 150 - 50.
        let centred: CGFloat = 120
        #expect(WalkPlanScaleMarkLayout.origin(fraction: 0.5, width: width, in: bounds) == centred)

        // Near the right end it ends at the scale's right edge: 320 - 100.
        let heldRight: CGFloat = 220
        #expect(WalkPlanScaleMarkLayout.origin(fraction: 0.95, width: width, in: bounds) == heldRight)

        // Near the left end it starts at the scale's left edge.
        let heldLeft: CGFloat = 20
        #expect(WalkPlanScaleMarkLayout.origin(fraction: 0.02, width: width, in: bounds) == heldLeft)
    }
}
#endif
