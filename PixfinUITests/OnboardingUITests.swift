import Models
import SharedUI
import XCTest

/// End-to-end onboarding tests (XCUITest): the first-launch scene and the skip and grant
/// completion paths. (The Settings → Replay entry is covered by `SettingsUITests`.)
///
/// Launch + element plumbing come from `PixfinUITestCase`. Determinism: each UITest run isolates
/// appStorage to a wiped, UITest-only `UserDefaults` suite, so `hasSeenOnboarding` starts `false`
/// and onboarding shows; `launch(onboardingSeen: true)` flips it via the app-side
/// `completeOnboarding` hook. The HealthKit/Notifications services are mocked in DEBUG, so the
/// grant path advances without OS dialogs.
final class OnboardingUITests: PixfinUITestCase {

    // MARK: - Tests

    /// Onboarding is presented as the initial scene on a first launch — the standalone pager,
    /// not the Settings replay sheet (so there is no tab bar behind it).
    func testOnboardingShownOnFirstLaunch() {
        launch(onboardingSeen: false)
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Onboarding was not the first scene")
        XCTAssertFalse(app.tabBars.firstMatch.exists, "A tab bar should not be present during first-run onboarding")
        // The close button is replay-only — first-launch onboarding gates app entry, so it must
        // not offer an escape hatch.
        XCTAssertFalse(element(AccessibilityID.Onboarding.close).exists,
                       "First-launch onboarding must not show a close button")
    }

    /// First-launch onboarding where notifications are skipped. HealthKit no longer offers an
    /// in-app skip on its pre-request screen (App Store Guideline 5.1.1(iv) — the user must always
    /// reach the system sheet), so Health proceeds via "Continue" (mocked grant in DEBUG); only
    /// notifications is declined via "Not now". `notificationsNotDetermined` keeps notifications in
    /// the never-asked state so the "Allow" + "Not now" CTAs show (the mock otherwise reports
    /// authorized → the "already on" confirmation).
    func testOnboardingSkipPath() {
        launch(onboardingSeen: false, premium: false, notificationsNotDetermined: true)
        completeBySkipping()
        assertOnboardingDismissed()
        assertHardGatePresented()
        // The gate is what the tour hands over to, and nothing but a purchase takes
        // it down: the cover has no dismissal gesture and the sheet draws no ✕.
        XCTAssertFalse(element(AccessibilityID.CreateTank.entry).isHittable,
                       "The app must not be reachable behind the gate")
    }

    /// First-launch onboarding completed by granting both permissions (mocked in DEBUG).
    /// `notificationsNotDetermined` forces the never-asked state so the "Allow" CTA renders and
    /// the prompt path runs (the mock's `requestAuthorization` returns true).
    func testOnboardingGrantPath() {
        launch(onboardingSeen: false, premium: false, notificationsNotDetermined: true)
        walkPitchScreens()

        XCTAssertTrue(healthKitConnect.waitForExistence(timeout: 5), "HealthKit screen not shown")
        healthKitConnect.tap()

        XCTAssertTrue(notificationsAllow.waitForExistence(timeout: 5), "Notifications screen not shown after granting HealthKit")
        notificationsAllow.tap()

        assertOnboardingDismissed()
        assertHardGatePresented()
    }

    /// The one way past the gate. Buying opens the app, and with it every biome.
    func testPurchaseAtTheGateOpensTheApp() {
        launch(onboardingSeen: false, freeTierSubscription: true, notificationsNotDetermined: true)
        completeBySkipping()
        assertHardGatePresented()

        tapButton(AccessibilityID.Paywall.guidedValueNext)
        tapButton(AccessibilityID.Paywall.guidedTrialNext)
        tapButton(AccessibilityID.Paywall.subscribe)

        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForNonExistence(timeout: 10),
                      "A successful purchase must take the gate down")
        tapButton(AccessibilityID.CreateTank.entry)
        tapButton(AccessibilityID.CreateTank.theme(.tropicalReef))
        tapButton(AccessibilityID.CreateTank.themeContinue)
        XCTAssertTrue(app.buttons[AccessibilityID.CreateTank.journeyContinue].waitForExistence(timeout: 5),
                      "Purchasing after onboarding must unlock premium themes")
    }

    func testPremiumOnboardingSkipsTheGate() {
        launch(onboardingSeen: false, premium: true, notificationsNotDetermined: true)
        completeBySkipping()
        assertOnboardingDismissed()
        XCTAssertTrue(app.buttons[AccessibilityID.CreateTank.entry].waitForExistence(timeout: 5))
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "Existing premium users must go straight to the app")
    }

    /// A subscriber's returning launch, which is the only returning launch that
    /// reaches the app - `launch` defaults to one for that reason.
    func testReturningLaunchDoesNotPresentTheGate() {
        launch(onboardingSeen: true)
        XCTAssertTrue(app.buttons[AccessibilityID.CreateTank.entry].waitForExistence(timeout: 5))
        XCTAssertFalse(element(AccessibilityID.Onboarding.root).exists)
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "A returning launch must not repeat the initial guided paywall")
    }

    /// The Settings replay never re-runs the fresh-install handover, whatever tier
    /// it is run on.
    func testCompletingSettingsReplayDoesNotPresentPaywall() {
        launch(onboardingSeen: true, notificationsNotDetermined: true)
        openTab(AccessibilityID.Tab.settings, label: "Settings")
        tapButton(AccessibilityID.Settings.replayOnboardingRow)
        completeBySkipping()

        XCTAssertTrue(element(AccessibilityID.Onboarding.root).waitForNonExistence(timeout: 5))
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "Completing the Settings replay must not repeat the fresh-install offer")
        openTab(AccessibilityID.Tab.tank, label: "Tank")
        XCTAssertTrue(app.buttons[AccessibilityID.CreateTank.entry].waitForExistence(timeout: 5))
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists)
    }

    /// When Health access was previously denied, the system sheet won't reappear — so the
    /// HealthKit screen replaces "Connect" with "Open Health" (the Health app is the only place
    /// to re-enable). `denyPermissions` makes the mock report `.unnecessary` + not-readable.
    /// (The button isn't tapped: it would background the app to the Health app.)
    func testHealthDeniedShowsOpenHealth() {
        launch(onboardingSeen: false, denyPermissions: true)
        walkPitchScreens()

        let openHealth = app.buttons[AccessibilityID.Onboarding.healthKitOpenHealth]
        XCTAssertTrue(openHealth.waitForExistence(timeout: 5),
                      "Denied Health should show the 'Open Health' CTA")
        XCTAssertFalse(healthKitConnect.exists,
                       "The Connect CTA must not show when access was denied (it would silently no-op)")
    }

    /// A Health request that **throws** must not strand the user: the flow moves on to
    /// notifications and onboarding stays completable.
    ///
    /// This is the regression for the trap App Review found. It belongs at this layer rather
    /// than in `TestStore` because the defect was navigational, not logical - the reducer test
    /// that covered this branch asserted the step did *not* change and looked entirely correct
    /// while doing it. Only driving the real screen shows that the user has nowhere to go: the
    /// Health step deliberately has no skip affordance, so a failure that left the step alone
    /// meant tapping Continue forever. A reviewer did exactly that, six times, and never
    /// reached the app.
    ///
    /// Distinct from `testHealthDeniedShowsOpenHealth`: that covers a decision already made
    /// (the sheet won't reappear, so the screen offers Open Health + Not now). Here the request
    /// itself fails, so there is no sheet and no decision - only the forward path matters.
    func testHealthRequestFailureDoesNotTrapTheUser() {
        launch(onboardingSeen: false, notificationsNotDetermined: true, healthRequestFails: true)
        walkPitchScreens()

        // The pre-request screen looks exactly as it always does - the failure is only
        // observable after the tap, which is why nothing here is conditional on the flag.
        XCTAssertTrue(healthKitConnect.waitForExistence(timeout: 5), "HealthKit screen not shown")
        healthKitConnect.tap()

        // The alert explains the failure while the user is still on the screen they tapped.
        // Asserting the Health CTA is *still* there is the half that matters: an earlier cut
        // advanced immediately, so this alert rendered over the notifications screen and the
        // backdrop and page dots changed behind the modal.
        let alertOK = app.alerts.buttons.firstMatch
        XCTAssertTrue(alertOK.waitForExistence(timeout: 5), "A failed Health request should explain itself in an alert")
        XCTAssertTrue(healthKitConnect.exists, "The alert must be read against the Health screen, not a screen the flow already moved to")

        // Dismissing is what moves them on - and it has to, because this step has no skip.
        alertOK.tap()
        XCTAssertTrue(notificationsAllow.waitForExistence(timeout: 5),
                      "Acknowledging the failure must advance to notifications - leaving the user on the Health step is a dead end, since it has no skip")
        XCTAssertFalse(healthKitConnect.exists, "The Health step must not still be on screen after the alert was dismissed")

        // And the run completes: not being trapped is only worth anything if the user
        // actually reaches the app.
        notificationsAllow.tap()
        assertOnboardingDismissed()
    }

    /// When notifications were previously denied, iOS won't re-show the prompt — so the
    /// notifications screen replaces "Allow" with "Open Settings" (the only place to re-enable).
    /// `denyPermissions` makes the mock report `.denied`. Health is also denied under this flag, so
    /// reach notifications via "Not now". (Neither Open-button is tapped: they leave the app.)
    func testNotificationsDeniedShowsOpenSettings() {
        launch(onboardingSeen: false, denyPermissions: true)
        walkPitchScreens()

        // Health is blocked under denyPermissions (shows "Open Health"); skip to notifications.
        XCTAssertTrue(app.buttons[AccessibilityID.Onboarding.healthKitSkip].waitForExistence(timeout: 5),
                      "HealthKit screen not shown")
        app.buttons[AccessibilityID.Onboarding.healthKitSkip].tap()

        let openSettings = app.buttons[AccessibilityID.Onboarding.notificationsOpenSettings]
        XCTAssertTrue(openSettings.waitForExistence(timeout: 5),
                      "Denied notifications should show the 'Open Settings' CTA")
        XCTAssertFalse(notificationsAllow.exists,
                       "The Allow CTA must not show when notifications were denied (it would silently no-op)")
    }

    /// Replaying the tour when permissions are already granted: each permission screen
    /// confirms access and offers a forward button instead of the request CTA. `seedNearCompleteTank`
    /// seeds the HealthKit step mock (one step short of a 40,000-step tank, so the Health probe finds
    /// steps and reads connected) and the DEBUG notifications mock reports authorized by default, so
    /// both screens land in the "already granted" state.
    func testPermissionsAlreadyGrantedShowContinue() {
        launch(onboardingSeen: false, seedNearCompleteTank: true)
        walkPitchScreens()

        // HealthKit already connected → Continue, not Connect / Not now.
        let healthKitContinue = app.buttons[AccessibilityID.Onboarding.healthKitContinue]
        XCTAssertTrue(healthKitContinue.waitForExistence(timeout: 5),
                      "HealthKit screen should confirm the connection with a Continue button")
        XCTAssertFalse(healthKitConnect.exists,
                       "The Connect CTA must not show when Health is already connected")
        healthKitContinue.tap()

        // Notifications already on → Done, not Allow / Not now.
        let notificationsContinue = app.buttons[AccessibilityID.Onboarding.notificationsContinue]
        XCTAssertTrue(notificationsContinue.waitForExistence(timeout: 5),
                      "Notifications screen should confirm the enabled state with a Done button")
        XCTAssertFalse(notificationsAllow.exists,
                       "The Allow CTA must not show when notifications are already enabled")
        notificationsContinue.tap()

        assertOnboardingDismissed()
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

    /// From the first onboarding screen, proceeds through HealthKit via "Continue" (its
    /// pre-request screen has no in-app skip — the system sheet always shows, mocked as a grant in
    /// DEBUG) and then declines notifications via "Not now".
    private func completeBySkipping() {
        walkPitchScreens()
        XCTAssertTrue(healthKitConnect.waitForExistence(timeout: 5), "HealthKit screen not shown")
        healthKitConnect.tap()
        XCTAssertTrue(notificationsAllow.waitForExistence(timeout: 5), "Notifications screen not shown")
        app.buttons[AccessibilityID.Onboarding.notificationsSkip].tap()
    }

    // MARK: - Assertions

    private func assertHardGatePresented(file: StaticString = #filePath, line: UInt = #line) {
        assertOnboardingDismissed(file: file, line: line)
        // Ten seconds rather than five: the gate is held until the launch reconcile
        // answers, which is the whole reason a reinstalling subscriber is never
        // shown it by mistake.
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 10),
                      "Fresh-install onboarding must hand over to the hard gate", file: file, line: line)
        XCTAssertTrue(app.buttons[AccessibilityID.Paywall.guidedValueNext].waitForExistence(timeout: 5),
                      "The gate must start on the value page", file: file, line: line)
    }

    private func assertOnboardingDismissed(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            element(AccessibilityID.Onboarding.root).waitForNonExistence(timeout: 5),
            "Onboarding did not dismiss after completion", file: file, line: line
        )
    }
}
