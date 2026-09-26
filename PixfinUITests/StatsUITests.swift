import SharedUI
import XCTest

/// End-to-end tests for the **Progress** tab, second in the tab bar. Each test launches onto an
/// active tank and switches to the tab. The charts are opaque to XCUITest, so assertions ride
/// the SwiftUI chrome: the tab's root anchor, the share button in its navigation bar, the
/// days-active figure and the Connect-Apple-Health prompt.
///
/// This file is still named for the Stats sheet the tab replaced; renaming it is a change to the
/// Xcode project, not to this code.
final class ProgressUITests: PixfinUITestCase {

    /// The tab opens from the tab bar, and its Share button is in the navigation bar and
    /// reachable. Share isn't tapped - it presents the system share sheet, which is fragile to
    /// assert/dismiss across iOS versions; its presentation is a reducer-test concern, so the
    /// e2e just confirms the button is present and hittable. There is no close button: the tab
    /// bar is the way off a tab.
    func testProgressTabOpensWithShare() {
        openProgress()

        let share = app.buttons[AccessibilityID.Progress.share]
        XCTAssertTrue(share.waitForExistence(timeout: 5), "Share button missing from the Progress tab")
        XCTAssertTrue(share.isHittable, "Share button is not reachable")
    }

    /// The tab states how many days the user has been active.
    ///
    /// A count, not just a container: the figure moved off the tank's quick-stat pill when the
    /// pills lost their captions, and shipped for one commit rendered on neither surface - the
    /// spec asserted the destination before the destination existed. Asserting the label alone
    /// would have passed against an empty card, so this reads the element's text and requires a
    /// digit in it.
    func testProgressShowsDaysActiveCount() {
        openProgress()
        let daysActive = element(AccessibilityID.Progress.daysActive)
        XCTAssertTrue(daysActive.waitForExistence(timeout: 5),
                      "The Progress tab does not show a days-active figure")
        XCTAssertTrue(daysActive.label.contains(where: \.isNumber),
                      "Days-active element carries no number: \(daysActive.label)")
    }

    /// With HealthKit authorization denied, the tab's steps cards show the "Connect Apple
    /// Health" prompt in place of their charts. (`denyPermissions` makes the in-process
    /// HealthKit mock report unauthorized, so `stepsAccess` resolves to `.denied`.) Every steps
    /// card draws one, so the first is enough.
    func testProgressShowsConnectHealthPromptWhenHealthKitDenied() {
        openProgress(denyPermissions: true)
        let prompt = app.buttons.matching(identifier: AccessibilityID.Progress.connectHealth).firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: 5),
                      "The Progress tab did not show the Connect Apple Health prompt with HealthKit denied")
    }

    // MARK: - Helpers

    /// Launches onto an active tank, switches to the Progress tab, and asserts it appeared.
    /// Returns the tab's root element.
    @discardableResult
    private func openProgress(denyPermissions: Bool = false,
                              file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launch(onboardingSeen: true, seedActiveTank: true, denyPermissions: denyPermissions)
        let tank = element(AccessibilityID.Tank.root)
        XCTAssertTrue(tank.waitForExistence(timeout: 5), "Active tank did not appear", file: file, line: line)

        openTab(AccessibilityID.Tab.progress, label: "Progress", fallbackIndex: 1, file: file, line: line)
        let progress = element(AccessibilityID.Progress.root)
        XCTAssertTrue(progress.waitForExistence(timeout: 5),
                      "The tab bar did not open the Progress tab", file: file, line: line)
        return progress
    }
}
