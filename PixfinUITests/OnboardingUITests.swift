import SharedUI
import XCTest

/// End-to-end onboarding tests (XCUITest): the first-launch scene, the skip and grant
/// completion paths, and the Settings → Replay entry.
///
/// Launch + element plumbing come from `PixfinUITestCase`. Determinism is via the argument
/// domain — `launch(onboardingSeen:)` forces `hasSeenOnboarding` for the run (the
/// highest-precedence `UserDefaults` domain that `@Shared(.appStorage)` reads), pinning the
/// entry state regardless of persisted value. The HealthKit/Notifications services are mocked
/// in DEBUG, so the grant path advances without OS dialogs.
final class OnboardingUITests: PixfinUITestCase {

    // MARK: - Tests

    /// Onboarding is presented as the initial scene on a first launch — the standalone pager,
    /// not the Settings replay sheet (so there is no tab bar behind it).
    func testOnboardingShownOnFirstLaunch() {
        launch(onboardingSeen: false)
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Onboarding was not the first scene")
        XCTAssertFalse(app.tabBars.firstMatch.exists, "A tab bar should not be present during first-run onboarding")
    }

    /// First-launch onboarding completed by skipping both permission prompts.
    func testOnboardingSkipPath() {
        launch(onboardingSeen: false)
        completeBySkipping()
        assertOnboardingDismissed()
    }

    /// First-launch onboarding completed by granting both permissions (mocked in DEBUG).
    func testOnboardingGrantPath() {
        launch(onboardingSeen: false)
        walkPitchScreens()

        XCTAssertTrue(healthKitConnect.waitForExistence(timeout: 5), "HealthKit screen not shown")
        healthKitConnect.tap()

        XCTAssertTrue(notificationsAllow.waitForExistence(timeout: 5), "Notifications screen not shown after granting HealthKit")
        notificationsAllow.tap()

        assertOnboardingDismissed()
    }

    /// With onboarding already completed, the Settings → Replay entry re-opens it.
    func testReplayOnboardingTour() {
        launch(onboardingSeen: true)
        dismissOnboardingIfPresent()
        openOnboardingViaSettings()
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Settings → Replay did not open onboarding")
    }

    // MARK: - Element shortcuts

    private var conceptNext: XCUIElement { app.buttons[AccessibilityID.Onboarding.conceptNext] }
    private var healthKitConnect: XCUIElement { app.buttons[AccessibilityID.Onboarding.healthKitConnect] }
    private var notificationsAllow: XCUIElement { app.buttons[AccessibilityID.Onboarding.notificationsAllow] }

    // MARK: - Flow helpers

    /// Advances through the three pitch screens, leaving the HealthKit screen showing.
    private func walkPitchScreens() {
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Onboarding did not appear")
        conceptNext.tap()
        tapButton(AccessibilityID.Onboarding.surfaceNext)
        tapButton(AccessibilityID.Onboarding.depthNext)
    }

    /// From the first onboarding screen, completes onboarding by skipping both permissions.
    private func completeBySkipping() {
        walkPitchScreens()
        XCTAssertTrue(healthKitConnect.waitForExistence(timeout: 5), "HealthKit screen not shown")
        app.buttons[AccessibilityID.Onboarding.healthKitSkip].tap()
        XCTAssertTrue(notificationsAllow.waitForExistence(timeout: 5), "Notifications screen not shown")
        app.buttons[AccessibilityID.Onboarding.notificationsSkip].tap()
    }

    /// Fallback for the replay test: if the argument-domain override didn't take and the
    /// first-run pager is up, skip through it to reach the main app.
    private func dismissOnboardingIfPresent() {
        guard conceptNext.waitForExistence(timeout: 2) else { return }
        completeBySkipping()
        _ = conceptNext.waitForNonExistence(timeout: 5)
    }

    private func openOnboardingViaSettings() {
        // Settings rows have no AccessibilityID yet, so these match on visible label text.
        let settingsTab = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5), "Settings tab not found")
        settingsTab.tap()
        let replay = app.staticTexts["Replay onboarding tour"]
        XCTAssertTrue(replay.waitForExistence(timeout: 5), "Replay onboarding tour row not found")
        scrollIntoView(replay)
        replay.tap()
    }

    // MARK: - Assertions

    private func assertOnboardingDismissed(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            conceptNext.waitForNonExistence(timeout: 5),
            "Onboarding did not dismiss after completion", file: file, line: line
        )
    }
}
