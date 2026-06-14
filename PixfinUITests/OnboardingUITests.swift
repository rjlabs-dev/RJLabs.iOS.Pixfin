import XCTest

/// End-to-end onboarding walkthrough (XCUITest): drives all five onboarding
/// screens — concept → surface → depth → HealthKit → notifications — and
/// asserts onboarding dismisses on completion.
///
/// Reaching onboarding: on a fresh install it shows at launch; otherwise this
/// opens it non-destructively via Settings → Help → "Replay onboarding tour"
/// (the same entry the Maestro replay flow uses). Reliable first-launch state
/// control (and the grant-path variant) will come with the planned `UITEST_*`
/// launch reset hook; until then this handles whichever state the app starts in.
///
/// Selectors use the raw `AccessibilityID` string values. Link the `SharedUI`
/// product to this target to swap them for type-safe `AccessibilityID.Onboarding.*`.
final class OnboardingUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    func testOnboardingWalkthrough() {
        let conceptNext = app.buttons["onboarding.concept.next"]

        // Reach onboarding — already showing on a fresh install, else via Replay.
        if !conceptNext.waitForExistence(timeout: 2) {
            openOnboardingViaSettings()
            XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Onboarding did not open")
        }

        // Pitch screen 1 (concept), then 2 (surface) and 3 (depth).
        conceptNext.tap()
        tapNext("onboarding.surface.next")
        tapNext("onboarding.depth.next")

        // HealthKit screen — mocked in DEBUG, so no OS dialog. Skip to advance.
        let connect = app.buttons["onboarding.health-kit.connect"]
        XCTAssertTrue(connect.waitForExistence(timeout: 5), "HealthKit screen not shown")
        app.buttons["onboarding.health-kit.skip"].tap()

        // Notifications screen — skip to complete onboarding.
        let allow = app.buttons["onboarding.notifications.allow"]
        XCTAssertTrue(allow.waitForExistence(timeout: 5), "Notifications screen not shown")
        app.buttons["onboarding.notifications.skip"].tap()

        // Completion: onboarding is gone (transitioned to the app, or sheet dismissed).
        XCTAssertTrue(
            app.buttons["onboarding.notifications.skip"].waitForNonExistence(timeout: 5),
            "Onboarding did not dismiss after completion"
        )
    }

    // MARK: - Helpers

    /// Waits for the next screen's primary button, then advances.
    private func tapNext(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "\(id) not visible", file: file, line: line)
        button.tap()
    }

    private func openOnboardingViaSettings() {
        app.tabBars.buttons["Settings"].tap()
        let replay = app.staticTexts["Replay onboarding tour"]
        XCTAssertTrue(replay.waitForExistence(timeout: 5), "Replay onboarding tour row not found")
        scrollIntoView(replay)
        replay.tap()
    }

    private func scrollIntoView(_ element: XCUIElement, maxSwipes: Int = 6) {
        var swipes = 0
        while !element.isHittable && swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
        }
    }
}
