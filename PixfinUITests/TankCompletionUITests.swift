import Models
import SharedUI
import XCTest

/// End-to-end tests for the tank-completion payoff - the core loop's reward moment. The tank is
/// seeded one step short of its budget (a freshwater betta, tank #1 unless a test asks for another
/// ordinal), and the DEBUG HealthKit mock delivers that last step about four seconds after launch,
/// the way a real step delivery fills the bar. So nothing is tapped: each test launches, waits for
/// the completion, and asserts what it put on screen: the completed-tank celebration, whose
/// "Start a new tank" CTA opens the next-tank flow and whose Share pill offers the matured
/// creature.
///
/// **Nothing is presented over the celebration, and that is the product rule** - a creature that
/// matures while the user is watching keeps its moment, and the hard paywall arrives at their
/// next launch or the moment they ask for another tank (`PremiumGate`). The 1/3/6/9 guided-offer
/// cadence that used to cover this screen is gone with every other paywall entry point.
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


    /// Nothing covers the celebration, on any ordinal. The four cases this replaces
    /// asserted the guided modal at 1, 3, 6 and 9.
    func testCompletionPresentsNoPaywall() {
        for ordinal in [1, 3, 6, 9] {
            awaitCompletion(ordinal: ordinal)
            XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                           "Completion \(ordinal) must not present a paywall")
        }
    }

    /// Requirement 1.2 as the user meets it: the tank they were running finishes, they
    /// tap "Start a new tank", and the gate is what they get instead of the theme step.
    ///
    /// A free user is only here at all because an unfinished tank granted them grace;
    /// this is the tap that ends it.
    func testStartNewTankOnTheFreeTierOpensTheGate() {
        launch(onboardingSeen: true, premium: false,
               seedNearCompleteTank: true, nearCompleteTankOrdinal: 1)
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: Self.completionTimeout),
                      "The completion never landed, so grace was never the thing under test")
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "The celebration keeps its moment - the gate waits for the next tank")

        tapButton(AccessibilityID.Tank.startNewTank)

        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 5),
                      "Asking for another tank without a subscription must open the gate")
        XCTAssertFalse(app.buttons[AccessibilityID.CreateTank.themeContinue].exists,
                       "The new-tank flow must not be reachable past the gate")
    }

    // MARK: - Helpers

    /// Launches onto a tank one step short of completion. The seeded step delivery completes it.
    private func launchNearCompleteTank(ordinal: Int, premium: Bool? = nil) {
        launch(onboardingSeen: true, premium: premium,
               seedNearCompleteTank: true, nearCompleteTankOrdinal: ordinal)
    }

    /// Launches onto a near-complete tank and waits for the delivered step to complete it.
    private func awaitCompletion(ordinal: Int, premium: Bool? = nil,
                                 file: StaticString = #filePath, line: UInt = #line) {
        launchNearCompleteTank(ordinal: ordinal, premium: premium)
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: Self.completionTimeout),
                      "Completion \(ordinal) never landed - check that the seed scheduled the final step",
                      file: file, line: line)
    }

    /// Complete the first tank, then exercise the payoff.
    private func completeTank(file: StaticString = #filePath, line: UInt = #line) {
        awaitCompletion(ordinal: 1, file: file, line: line)
    }
}
