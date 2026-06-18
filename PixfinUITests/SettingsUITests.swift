import SharedUI
import XCTest

/// End-to-end tests for the **Settings tab** — the subscription/restore rows, the ambient-sound
/// toggle, the help sheets (widget guide, replay onboarding, feedback), and the pushed legal
/// screens. Every row is a `Button` tagged via `AccessibilityID.Settings.*`, so the suite drives
/// each without matching localized titles.
final class SettingsUITests: PixfinUITestCase {

    /// The Settings tab renders its key rows across sections (eager `VStack`, so off-screen rows
    /// still exist in the tree).
    func testSettingsShowsKeyRows() {
        openSettings()
        XCTAssertTrue(app.buttons[AccessibilityID.Settings.subscriptionRow].waitForExistence(timeout: 5),
                      "Subscription row missing")
        // The sound row embeds a Toggle, so it surfaces as a switch (not a plain button) — match
        // it type-agnostically.
        XCTAssertTrue(element(AccessibilityID.Settings.soundToggle).exists, "Sound toggle missing")
        XCTAssertTrue(app.buttons[AccessibilityID.Settings.privacyRow].exists, "Privacy row missing")
        // Presence only — tapping deep-links out to the App Store review composer, which can't be
        // driven deterministically on the simulator.
        XCTAssertTrue(app.buttons[AccessibilityID.Settings.writeReviewRow].exists, "Write a Review row missing")
    }

    /// Free tier: the Current Plan row opens the paywall; closing it returns to Settings.
    func testSubscriptionRowOpensPaywallOnFreeTier() {
        let settings = openSettings()   // free tier — no entitlement seeded

        tapButton(AccessibilityID.Settings.subscriptionRow)
        let paywall = element(AccessibilityID.Paywall.root)
        XCTAssertTrue(paywall.waitForExistence(timeout: 5), "Current Plan row did not open the paywall")

        tapButton(AccessibilityID.Paywall.close)
        XCTAssertTrue(paywall.waitForNonExistence(timeout: 5), "Closing did not dismiss the paywall")
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Did not return to Settings")
    }

    /// The ambient-sound row turns the soundscape on — its switch flips off → on (it starts off
    /// after the launch reset). The whole row is the tap target; the switch is a read-only mirror.
    func testSoundToggleTurnsSoundOn() {
        openSettings()

        // The row embeds a read-only Toggle, so it surfaces as a switch — read the switch's 0/1
        // value, and tap the id-bearing row type-agnostically (it isn't a plain button).
        let soundSwitch = app.switches.firstMatch   // the sound row holds the only switch on screen
        XCTAssertTrue(soundSwitch.waitForExistence(timeout: 5), "Sound toggle switch not found")
        XCTAssertEqual(soundSwitch.value as? String, "0", "Sound should start off")

        tapAny(AccessibilityID.Settings.soundToggle)

        let isOn = NSPredicate(format: "value == %@", "1")
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: isOn, object: soundSwitch)],
                                      timeout: 5)
        XCTAssertEqual(result, .completed, "Sound toggle did not turn on")
    }

    /// The "How to add widget" row opens the instructional sheet; its close button dismisses it.
    func testWidgetGuideOpensAndCloses() {
        openSettings()

        tapButton(AccessibilityID.Settings.widgetGuideRow)
        let sheet = element(AccessibilityID.Settings.widgetGuideSheet)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "Widget guide row did not open the sheet")

        tapButton(AccessibilityID.Settings.widgetGuideClose)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "Close did not dismiss the widget guide")
    }

    /// "Replay onboarding tour" re-presents the first-run onboarding pager. Replayed from Settings
    /// it carries a close button (first-launch onboarding has none, by design) — tapping it
    /// dismisses the sheet back to Settings without walking the flow.
    func testReplayOnboardingShowsOnboarding() {
        let settings = openSettings()

        tapButton(AccessibilityID.Settings.replayOnboardingRow)
        let onboarding = element(AccessibilityID.Onboarding.root)
        XCTAssertTrue(onboarding.waitForExistence(timeout: 5),
                      "Replay onboarding did not present the onboarding pager")

        tapButton(AccessibilityID.Onboarding.close)
        XCTAssertTrue(onboarding.waitForNonExistence(timeout: 5),
                      "Close did not dismiss the replayed onboarding")
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Did not return to Settings")
    }

    /// The About rows push the native Privacy and Terms screens; system back returns each time.
    func testPrivacyAndTermsOpenLegalScreens() {
        let settings = openSettings()

        tapButton(AccessibilityID.Settings.privacyRow)
        let legal = element(AccessibilityID.Legal.root)
        XCTAssertTrue(legal.waitForExistence(timeout: 5), "Privacy did not push the legal screen")
        tapBackButton()
        XCTAssertTrue(legal.waitForNonExistence(timeout: 5), "Back did not pop the privacy screen")

        tapButton(AccessibilityID.Settings.termsRow)
        XCTAssertTrue(element(AccessibilityID.Legal.root).waitForExistence(timeout: 5),
                      "Terms did not push the legal screen")
        tapBackButton()
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Did not return to Settings")
    }

    /// Restore Purchases: the in-process mock recovers premium, so the row shows a result message.
    func testRestorePurchasesShowsResult() {
        openSettings(restorePremium: true)
        tapButton(AccessibilityID.Settings.restoreRow)
        XCTAssertTrue(element(AccessibilityID.Settings.restoreMessage).waitForExistence(timeout: 5),
                      "Restore did not show a result message")
    }

    /// "Send feedback" opens the feedback sheet; its close button dismisses it.
    func testFeedbackOpensAndCloses() {
        openSettings()

        tapButton(AccessibilityID.Settings.feedbackRow)
        let feedback = element(AccessibilityID.Feedback.root)
        XCTAssertTrue(feedback.waitForExistence(timeout: 5), "Send feedback did not open the feedback sheet")

        tapButton(AccessibilityID.Feedback.close)
        XCTAssertTrue(feedback.waitForNonExistence(timeout: 5), "Close did not dismiss the feedback sheet")
    }

    /// With both permissions denied, the Permissions section reflects it: the HealthKit row reads
    /// "Not connected" and the Notifications row "Disabled". Each status is part of its row button's
    /// accessibility label (a `Button` composing title + trailing status text).
    func testPermissionRowsReflectDeniedState() {
        openSettings(denyPermissions: true)

        let healthKit = app.buttons[AccessibilityID.Settings.healthKitRow]
        XCTAssertTrue(healthKit.waitForExistence(timeout: 5), "HealthKit permission row missing")
        assertLabel(healthKit, contains: "Not connected")

        let notifications = app.buttons[AccessibilityID.Settings.notificationsRow]
        XCTAssertTrue(notifications.waitForExistence(timeout: 5), "Notifications permission row missing")
        assertLabel(notifications, contains: "Disabled")
    }

    // MARK: - Helpers

    /// Launches past onboarding, switches to the Settings tab, and asserts it appeared.
    /// `restorePremium` swaps in the mock whose "Restore Purchases" recovers a premium entitlement;
    /// `denyPermissions` makes the HealthKit + Notifications mocks report unauthorized.
    @discardableResult
    private func openSettings(restorePremium: Bool = false, denyPermissions: Bool = false,
                              file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launch(onboardingSeen: true, restorePremium: restorePremium, denyPermissions: denyPermissions)
        openTab(AccessibilityID.Tab.settings, label: "Settings", file: file, line: line)
        let settings = element(AccessibilityID.Settings.root)
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Settings tab did not appear", file: file, line: line)
        return settings
    }
}
