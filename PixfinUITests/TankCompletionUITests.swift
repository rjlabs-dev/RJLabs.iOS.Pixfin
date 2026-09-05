import Models
import SharedUI
import XCTest

/// End-to-end tests for the tank-completion payoff — the core loop's reward moment, which had no
/// e2e coverage. The tank is seeded one water log short of completion with steps already at the
/// tank-#1 terminal (5/5), so a single quick-add water trips the AND-gate, archives the tank, and
/// presents the guided modal at completions 1, 3, 6, 9... for free users. Dismissing it reveals
/// the completed-tank celebration; its "Start a new tank" CTA opens the next-tank
/// flow, and a Share button offers the matured creature.
///
/// The completion *logic* (the AND-gate, the archived `GalleryRecord`) is exercised in
/// ProgressionFeature / TankFeature reducer tests — these drive the real on-screen payoff.
final class TankCompletionUITests: PixfinUITestCase {

    /// Logging the final water completes the tank and shows the completion screen + its CTA.
    func testQuickAddCompletesTankAndShowsCompletionScreen() {
        completeTank()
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

    func testFirstCompletionPresentsGuidedPaywall() {
        assertCompletionPresentsGuidedPaywall(ordinal: 1, walkPages: true)
        // Returning to the celebration is an appearance, not another completion.
        openTab(AccessibilityID.Tab.gallery, label: "Gallery")
        openTab(AccessibilityID.Tab.tank, label: "Tank")
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons[AccessibilityID.Paywall.close].exists,
                       "Returning to the celebration must not reopen a dismissed paywall")
    }

    func testThirdCompletionPresentsGuidedPaywall() {
        assertCompletionPresentsGuidedPaywall(ordinal: 3)
    }

    func testSixthCompletionPresentsGuidedPaywall() {
        assertCompletionPresentsGuidedPaywall(ordinal: 6)
    }

    func testNinthCompletionPresentsGuidedPaywall() {
        assertCompletionPresentsGuidedPaywall(ordinal: 9)
    }

    func testInterveningCompletionsDoNotPresentPaywall() {
        for ordinal in [2, 4, 5, 7, 8, 10] {
            triggerCompletion(ordinal: ordinal)
            XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons[AccessibilityID.Paywall.close].exists,
                           "Completion \(ordinal) must not present a paywall")
        }
    }

    func testPremiumCompletionsDoNotPresentPaywall() {
        for ordinal in [1, 3, 6, 9] {
            triggerCompletion(ordinal: ordinal, premium: true)
            XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons[AccessibilityID.Paywall.close].exists,
                           "A premium user must not receive a paywall after completion \(ordinal)")
        }
    }

    // MARK: - Helpers

    private func triggerCompletion(ordinal: Int, premium: Bool = false,
                                   file: StaticString = #filePath, line: UInt = #line) {
        launch(onboardingSeen: true, premium: premium,
               seedNearCompleteTank: true, nearCompleteTankOrdinal: ordinal)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertFalse(app.buttons[AccessibilityID.Paywall.close].exists,
                       "The paywall must wait until the tank is completed", file: file, line: line)
        tapButton(AccessibilityID.Tank.quickAddWater, file: file, line: line)
    }

    private func assertCompletionPresentsGuidedPaywall(ordinal: Int, walkPages: Bool = false,
                                                      file: StaticString = #filePath, line: UInt = #line) {
        triggerCompletion(ordinal: ordinal, file: file, line: line)
        let guided = element(AccessibilityID.Paywall.guided)
        XCTAssertTrue(guided.waitForExistence(timeout: 5),
                      "Completion \(ordinal) must present the guided paywall", file: file, line: line)
        XCTAssertTrue(app.buttons[AccessibilityID.Paywall.guidedValueNext].waitForExistence(timeout: 5),
                      "The modal must start on the value page", file: file, line: line)
        if walkPages {
            tapButton(AccessibilityID.Paywall.guidedValueNext, file: file, line: line)
            tapButton(AccessibilityID.Paywall.guidedTrialNext, file: file, line: line)
            XCTAssertTrue(app.buttons[AccessibilityID.Paywall.subscribe].waitForExistence(timeout: 5),
                          "The guided modal must reach the plans page", file: file, line: line)
        }
        tapButton(AccessibilityID.Paywall.close, file: file, line: line)
        XCTAssertTrue(guided.waitForNonExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: 5),
                      "Dismissing the paywall must reveal the completed tank", file: file, line: line)
    }

    /// Complete the first tank, dismiss its guided modal, then exercise the payoff.
    private func completeTank(file: StaticString = #filePath, line: UInt = #line) {
        assertCompletionPresentsGuidedPaywall(ordinal: 1, file: file, line: line)
    }
}
