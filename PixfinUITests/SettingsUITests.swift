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
        XCTAssertTrue(app.buttons[AccessibilityID.Settings.whatsNewRow].exists, "What's New row missing")
        XCTAssertTrue(app.buttons[AccessibilityID.Settings.websiteRow].exists, "Website row missing")
        XCTAssertTrue(app.buttons[AccessibilityID.Settings.privacyRow].exists, "Privacy row missing")
        // Presence only — tapping deep-links out to the App Store review composer, which can't be
        // driven deterministically on the simulator.
        XCTAssertTrue(app.buttons[AccessibilityID.Settings.writeReviewRow].exists, "Write a Review row missing")
    }

    /// Free tier: the premium card walks the guided pages; closing returns to Settings.
    func testSubscriptionCardOpensGuidedPaywallOnFreeTier() {
        let settings = openSettings()   // free tier — no entitlement seeded
        let settingsScreenshot = XCTAttachment(screenshot: app.screenshot())
        settingsScreenshot.name = "Settings premium card"
        settingsScreenshot.lifetime = .keepAlways
        add(settingsScreenshot)

        tapButton(AccessibilityID.Settings.subscriptionRow)
        let paywall = element(AccessibilityID.Paywall.guided)
        XCTAssertTrue(paywall.waitForExistence(timeout: 5), "Premium card did not open the guided paywall")
        let paywallScreenshot = XCTAttachment(screenshot: app.screenshot())
        paywallScreenshot.name = "Settings guided paywall"
        paywallScreenshot.lifetime = .keepAlways
        add(paywallScreenshot)
        tapButton(AccessibilityID.Paywall.guidedValueNext)
        tapButton(AccessibilityID.Paywall.guidedTrialNext)
        XCTAssertTrue(app.buttons[AccessibilityID.Paywall.subscribe].waitForExistence(timeout: 5),
                      "Guided paywall did not reach the plans page")

        tapButton(AccessibilityID.Paywall.close)
        XCTAssertTrue(paywall.waitForNonExistence(timeout: 5), "Closing did not dismiss the paywall")
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Did not return to Settings")
    }

    /// Buying from the premium card updates the card itself, on the screen the
    /// user comes back to. Settings reads the shared entitlement live, so this is
    /// a regression guard rather than a fix - and the card is the one surface
    /// where a stale gate would be unmissable, since it is what the user just
    /// paid through.
    ///
    /// Asserts the row's *label changes* rather than matching copy: the free and
    /// subscribed states are localized strings this suite has no business
    /// pinning, and "it stopped saying what it said" is the whole claim.
    func testPurchasingFromTheSubscriptionCardUpdatesItInPlace() {
        let settings = openSettings()   // free tier - no entitlement seeded

        let card = element(AccessibilityID.Settings.subscriptionRow)
        XCTAssertTrue(card.waitForExistence(timeout: 5), "Premium card missing")
        let freeTierLabel = card.label

        tapButton(AccessibilityID.Settings.subscriptionRow)
        let paywall = element(AccessibilityID.Paywall.guided)
        XCTAssertTrue(paywall.waitForExistence(timeout: 5), "Premium card did not open the guided paywall")
        tapButton(AccessibilityID.Paywall.guidedValueNext)
        tapButton(AccessibilityID.Paywall.guidedTrialNext)
        tapButton(AccessibilityID.Paywall.subscribe)

        // The free-tier mock sleeps a second inside `purchase` before publishing
        // the entitlement, so these wait well past the default.
        XCTAssertTrue(paywall.waitForNonExistence(timeout: 10),
                      "A successful purchase must dismiss the guided paywall")
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "Did not return to Settings")
        assertLabelChanges(card, from: freeTierLabel)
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

    /// The Appearance section is a single-select group (System / Light / Dark). System is selected
    /// after the launch reset (the default), and tapping Light or Dark moves the selection there —
    /// exposed to XCUITest as the `.isSelected` accessibility trait on each row `Button`. (The
    /// resulting app-wide light/dark rendering is a snapshot/manual concern; here we assert the
    /// selection contract that drives it.)
    func testAppearanceSelectionSwitchesMode() {
        openSettings()

        let system = app.buttons[AccessibilityID.Settings.appearanceSystem]
        let light = app.buttons[AccessibilityID.Settings.appearanceLight]
        let dark = app.buttons[AccessibilityID.Settings.appearanceDark]

        // Default after the launch reset: System selected, the other two clear.
        XCTAssertTrue(system.waitForExistence(timeout: 5), "Appearance rows missing")
        scrollIntoView(system)
        XCTAssertTrue(system.isSelected, "System should be the default appearance selection")
        XCTAssertFalse(light.isSelected, "Light should not be selected by default")
        XCTAssertFalse(dark.isSelected, "Dark should not be selected by default")

        // Pick Dark → it becomes selected and System clears (single-select group).
        tapButton(AccessibilityID.Settings.appearanceDark)
        assertSelected(dark)
        XCTAssertFalse(system.isSelected, "System should clear once Dark is picked")

        // Pick Light → selection moves again.
        tapButton(AccessibilityID.Settings.appearanceLight)
        assertSelected(light)
        XCTAssertFalse(dark.isSelected, "Dark should clear once Light is picked")

        // Back to System.
        tapButton(AccessibilityID.Settings.appearanceSystem)
        assertSelected(system)
        XCTAssertFalse(light.isSelected, "Light should clear once System is re-picked")
    }

    /// The Language row sits under Appearance and deep-links out to Pixfin's own pane in iOS
    /// Settings - the only place iOS exposes "Preferred Language", since the app deliberately ships
    /// no in-app switcher (a live switch couldn't carry the widget, the watch, or queued
    /// notifications with it).
    ///
    /// What's asserted is that Pixfin *leaves the foreground*, not anything Settings.app then shows:
    /// that pane is Apple's, localized, and out of process. The URL itself is pinned in
    /// `SettingsFeatureTests.languageRowTappedOpensSystemSettings`; the gap only an e2e run closes
    /// is that the row is on a real screen, reachable below the fold, and wired to that effect.
    /// Unlike "Write a Review" (the App Store composer, absent on the simulator), Settings.app is
    /// present here, so this deep link genuinely runs.
    func testLanguageRowOpensSystemSettings() {
        let settings = openSettings()

        XCTAssertTrue(app.buttons[AccessibilityID.Settings.languageRow].waitForExistence(timeout: 5),
                      "Language row missing")

        tapButton(AccessibilityID.Settings.languageRow)
        assertLeftForeground()

        // Come back rather than stranding the simulator in Settings.app for whatever runs next -
        // and prove the round trip leaves Pixfin intact. (iOS only restarts the app when the
        // language actually changes, which this test doesn't do.)
        app.activate()
        XCTAssertTrue(settings.waitForExistence(timeout: 5),
                      "Did not return to Settings after the deep link")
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

    /// The What's New row pushes the changelog, and system back returns to Settings.
    ///
    /// A read-only pushed leaf, so there is nothing to drive on it: the assertion that earns
    /// its keep is that the screen exists at all, since the row and the screen are wired
    /// through a plain `Bool` with no reducer between them.
    ///
    /// The sheet that presents itself after an update is a launch behaviour rather than a
    /// Settings one, so it lives in `WhatsNewUITests` along with the badge it clears.
    func testWhatsNewOpensChangelogScreen() {
        let settings = openSettings()

        tapButton(AccessibilityID.Settings.whatsNewRow)
        let changelog = element(AccessibilityID.WhatsNew.root)
        XCTAssertTrue(changelog.waitForExistence(timeout: 5), "What's New did not push the changelog screen")

        tapBackButton()
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Back did not return to Settings")
    }

    /// The Website row pushes the landing page as an in-app web screen (never Safari), and
    /// system back returns to Settings.
    func testWebsiteOpensInAppWebScreen() {
        let settings = openSettings()

        tapButton(AccessibilityID.Settings.websiteRow)
        let website = element(AccessibilityID.Settings.websiteScreen)
        XCTAssertTrue(website.waitForExistence(timeout: 5), "Website did not push the in-app web screen")
        // Still inside Pixfin: had the row punted to Safari, the app under test would have
        // gone to the background and the screen would never appear.
        XCTAssertEqual(app.state, .runningForeground, "Website row left the app")
        // Presence only - tapping presents the system share sheet, which can't be driven
        // deterministically on the simulator.
        XCTAssertTrue(app.buttons[AccessibilityID.Settings.websiteShare].exists,
                      "Website screen is missing its share button")

        tapBackButton()
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Back did not return to Settings")
    }

    /// Restore Purchases: the in-process mock recovers premium, so the row shows a result message.
    func testRestorePurchasesShowsResult() {
        openSettings(restorePremium: true)
        tapButton(AccessibilityID.Settings.restoreRow)
        XCTAssertTrue(element(AccessibilityID.Settings.restoreMessage).waitForExistence(timeout: 5),
                      "Restore did not show a result message")
        XCTAssertTrue(element(AccessibilityID.Settings.subscriptionRow).exists,
                      "Lifetime access should remain visible after restoring")
        XCTAssertFalse(app.buttons[AccessibilityID.Settings.subscriptionRow].exists,
                       "Lifetime access should be informational, without a purchase button")
    }

    /// "Redeem a code" sits under Restore for a free user. Presence only - tapping opens
    /// Apple's redemption sheet, which can't be driven deterministically on the simulator.
    func testRedeemCodeRowIsOffered() {
        openSettings()
        let redeem = app.buttons[AccessibilityID.Settings.redeemCodeRow]
        XCTAssertTrue(redeem.waitForExistence(timeout: 5), "Settings has no redeem row")
        XCTAssertTrue(redeem.isEnabled)
    }

    /// Anyone already premium has nothing a code could add, so the row is not drawn. Run as
    /// a Lifetime owner, the only premium state the launch hooks seed; the reducer tests
    /// cover a trial and a subscription.
    func testRedeemCodeRowIsHiddenForPremium() {
        launch(onboardingSeen: true, premium: true)
        openTab(AccessibilityID.Tab.settings, label: "Settings")
        XCTAssertTrue(element(AccessibilityID.Settings.root).waitForExistence(timeout: 5),
                      "Settings tab did not appear")
        // The premium card has rendered, so the section the row would sit in is on screen.
        XCTAssertTrue(element(AccessibilityID.Settings.subscriptionRow).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons[AccessibilityID.Settings.redeemCodeRow].exists,
                       "A premium user should not be offered a code")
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

    /// Waits until `element` reports the `.isSelected` accessibility trait — selection settles
    /// asynchronously after a tap round-trips through the reducer + the shared `appearanceMode`
    /// slice, so a synchronous read right after the tap can race the re-render.
    private func assertSelected(_ element: XCUIElement, timeout: TimeInterval = 5,
                                file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "isSelected == YES")
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
                                      timeout: timeout)
        XCTAssertEqual(result, .completed, "element never became selected", file: file, line: line)
    }

    /// Waits until Pixfin is no longer the foreground app - the observable half of a deep link out
    /// to another app, and as far as an XCUITest of *this* target should go (Settings.app is a
    /// separate, Apple-owned process).
    ///
    /// Deliberately "not foreground" rather than `app.wait(for: .runningBackground, timeout:)`: a
    /// backgrounded app settles on to `.runningBackgroundSuspended` within a few seconds, so waiting
    /// on that one exact state can miss the transition between polls and fail a working deep link.
    private func assertLeftForeground(timeout: TimeInterval = 10,
                                      file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "state != %ld", XCUIApplication.State.runningForeground.rawValue)
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: app)],
                                      timeout: timeout)
        XCTAssertEqual(result, .completed, "app never left the foreground - the deep link did not open",
                       file: file, line: line)
    }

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
