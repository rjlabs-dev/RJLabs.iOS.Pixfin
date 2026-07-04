import Models
import SharedUI
import XCTest

/// End-to-end tests for the tank-completion payoff — the core loop's reward moment, which had no
/// e2e coverage. The tank is seeded one water log short of completion with steps already at the
/// tank-#1 terminal (5/5), so a single quick-add water trips the AND-gate, archives the tank, and
/// surfaces the completed-tank celebration screen; its "Start a new tank" CTA opens the next-tank
/// flow, and a Share button offers the matured creature.
///
/// The completion *logic* (the AND-gate, the archived `GalleryRecord`) is exercised in
/// ProgressionFeature / TankFeature reducer tests — these drive the real on-screen payoff.
final class TankCompletionUITests: PixfinUITestCase {

    /// Logging the final water completes the tank and shows the completion screen + its CTA.
    func testQuickAddCompletesTankAndShowsCompletionScreen() {
        launch(onboardingSeen: true, seedNearCompleteTank: true)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 5),
                      "Near-complete tank did not open onto the active layout")

        tapButton(AccessibilityID.Tank.quickAddWater)

        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 5),
                      "Final water log did not complete the tank / show the completion screen")
        XCTAssertTrue(app.buttons[AccessibilityID.Tank.startNewTank].waitForExistence(timeout: 5),
                      "Completion screen is missing the Start a new tank CTA")
    }

    /// "Start a new tank" on the completion screen opens the next-tank (theme) flow.
    func testStartNewTankOpensCreateFlow() {
        completeTank()
        tapButton(AccessibilityID.Tank.startNewTank)
        XCTAssertTrue(app.buttons[AccessibilityID.CreateTank.theme(.freshwater)].waitForExistence(timeout: 5),
                      "Start a new tank did not open the theme picker")
    }

    /// The completion screen's Share pill is reachable. It presents the system share sheet,
    /// which is fragile to assert/dismiss across iOS versions (its presentation is a reducer-test
    /// concern), so the e2e only confirms the pill is present and hittable — mirroring the Stats
    /// share check. Queried via `element` (type-agnostic): the Share pill is a combined
    /// accessibility element, so it doesn't surface under `app.buttons`.
    func testCompletionShareButtonIsReachable() {
        completeTank()
        let share = element(AccessibilityID.Tank.shareCompletion)
        XCTAssertTrue(share.waitForExistence(timeout: 5), "Completion screen is missing the Share pill")
        XCTAssertTrue(share.isHittable, "Share pill is not reachable")
    }

    // MARK: - Helpers

    /// Launches the near-complete tank and logs the final water to complete it, asserting the
    /// completion screen appeared.
    private func completeTank(file: StaticString = #filePath, line: UInt = #line) {
        launch(onboardingSeen: true, seedNearCompleteTank: true)
        tapButton(AccessibilityID.Tank.quickAddWater, file: file, line: line)
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 5),
                      "Tank did not complete after the final water log", file: file, line: line)
    }
}
