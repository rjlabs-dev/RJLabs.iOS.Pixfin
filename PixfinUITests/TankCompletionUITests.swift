import Models
import SharedUI
import XCTest

/// End-to-end tests for the tank-completion payoff - the core loop's reward moment. The tank is
/// seeded one step short of its budget (a freshwater betta, tank #1 unless a test asks for another
/// ordinal), and the DEBUG HealthKit mock delivers that last step about four seconds after launch,
/// the way a real step delivery fills the bar. So nothing is tapped: each test launches, waits for
/// the completion, and asserts what it put on screen. For free users the completion presents the
/// guided modal at completions 1, 3, 6, 9...; dismissing it reveals the completed-tank celebration,
/// whose "Start a new tank" CTA opens the next-tank flow and whose Share pill offers the matured
/// creature.
///
/// There is deliberately no check on the screen before the step lands. The step is scheduled
/// against the clock from launch, while `launch()` returns whenever the app settles, so how much of
/// that window a test gets to see is not the test's to decide - an assertion pinned inside it would
/// be an assertion about how fast the simulator is.
///
/// The completion *logic* (the full steps bar, the archived `GalleryRecord`) is exercised in
/// ProgressionFeature / TankFeature reducer tests - these drive the real on-screen payoff.
final class TankCompletionUITests: PixfinUITestCase {

    /// How long a test waits for the completion to land. The step arrives about four seconds after
    /// launch, and a cold simulator can spend most of that just launching, so this covers both.
    private static let completionTimeout: TimeInterval = 15

    /// The step that fills the bar completes the tank and shows the completion screen + its CTA.
    func testStepDeliveryCompletesTankAndShowsCompletionScreen() {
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
    /// concern), so the e2e only confirms the pill is present and hittable - mirroring the Stats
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
            awaitCompletion(ordinal: ordinal)
            XCTAssertFalse(app.buttons[AccessibilityID.Paywall.close].exists,
                           "Completion \(ordinal) must not present a paywall")
        }
    }

    func testPremiumCompletionsDoNotPresentPaywall() {
        for ordinal in [1, 3, 6, 9] {
            awaitCompletion(ordinal: ordinal, premium: true)
            XCTAssertFalse(app.buttons[AccessibilityID.Paywall.close].exists,
                           "A premium user must not receive a paywall after completion \(ordinal)")
        }
    }

    // MARK: - Helpers

    /// Launches onto a tank one step short of completion. The seeded step delivery completes it.
    private func launchNearCompleteTank(ordinal: Int, premium: Bool = false) {
        launch(onboardingSeen: true, premium: premium,
               seedNearCompleteTank: true, nearCompleteTankOrdinal: ordinal)
    }

    /// Launches onto a near-complete tank and waits for the delivered step to complete it - for
    /// the ordinals and tiers where no paywall covers the celebration.
    private func awaitCompletion(ordinal: Int, premium: Bool = false,
                                 file: StaticString = #filePath, line: UInt = #line) {
        launchNearCompleteTank(ordinal: ordinal, premium: premium)
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: Self.completionTimeout),
                      "Completion \(ordinal) never landed - check that the seed scheduled the final step",
                      file: file, line: line)
    }

    private func assertCompletionPresentsGuidedPaywall(ordinal: Int, walkPages: Bool = false,
                                                      file: StaticString = #filePath, line: UInt = #line) {
        launchNearCompleteTank(ordinal: ordinal)
        let guided = element(AccessibilityID.Paywall.guided)
        XCTAssertTrue(guided.waitForExistence(timeout: Self.completionTimeout),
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
