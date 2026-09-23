import SharedUI
import XCTest

/// End-to-end tests for the walk-reminders sheet, opened from the Reminders pill on the active
/// tank.
///
/// The file keeps its water-reminders name only because it belongs to an Xcode target, where a
/// rename is a project edit; the class is `WalkRemindersUITests`.
///
/// Every launch starts from an empty schedule - the UI-test reset wipes the reminders file - so
/// each test adds what it needs. The pill's count is read through its accessibility value, which
/// carries the number the pill draws: the reminders that will actually fire, and nothing while
/// none will.
final class WalkRemindersUITests: PixfinUITestCase {

    // MARK: - Opening and closing

    /// The pill opens the sheet over the tank, and closing it returns to the tank.
    func testRemindersPillOpensTheSheetAndCloseReturnsToTank() {
        launchActiveTank()
        let reminders = openReminders()
        closeReminders(reminders)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 5),
                      "Closing the Reminders sheet should return to the tank")
    }

    // MARK: - Editing the schedule

    /// Add creates a reminder. Counted via `app.datePickers` (one per row), NOT `app.switches`:
    /// a row's Toggle surfaces as TWO nested Switch elements, so switches double-count. The
    /// schedule starts empty, so 0 → 1.
    func testAddCreatesReminder() {
        launchActiveTank()
        openReminders()
        addReminder()
        assertCount(app.datePickers, equals: 1)
    }

    /// Swipe-to-delete removes a reminder (1 → 0).
    func testDeleteRemovesReminder() {
        launchActiveTank()
        openReminders()
        addReminder()
        assertCount(app.datePickers, equals: 1)

        // Target the row by the date picker it contains, never by index: the list's leading
        // cells (the description paragraph, the section header) are cells too, so any index
        // moves the day the screen gains something above the schedule - which is exactly
        // what the description block did.
        remindersList.cells.containing(.datePicker, identifier: nil).firstMatch.swipeLeft()
        // A partial swipe reveals the action; a full swipe may delete outright. Guard the tap so
        // both paths land on an empty schedule.
        let delete = app.buttons[AccessibilityID.WalkReminders.deleteReminder]
        if delete.waitForExistence(timeout: 2) { delete.tap() }

        assertCount(app.datePickers, equals: 0)
    }

    // MARK: - The pill's count

    /// The pill counts the reminders that will actually fire, and draws no count while that is
    /// none - a 0 is left off, so the pill is the bell alone. No count at first; one once a
    /// reminder is added, since a new one starts switched on; and no count again once that
    /// reminder is switched off, although it is still in the schedule. The count reaches the pill
    /// through the schedule the pill and the sheet share, so each reading is taken with the sheet
    /// closed.
    func testPillCountsOnlyEnabledReminders() {
        launchActiveTank()
        let pill = remindersPill
        XCTAssertTrue(pill.waitForExistence(timeout: 5), "Reminders pill missing")
        assertNoCount(pill)

        let reminders = openReminders()
        addReminder()
        assertCount(app.datePickers, equals: 1)
        closeReminders(reminders)
        assertValue(pill, equals: "1")

        let reopened = openReminders()
        let toggle = reminderSwitch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Reminder row's switch missing")
        // Disabled until the reopened sheet's authorization check lands, like Add.
        waitUntilEnabled(toggle, "Reminder switch")
        tapSwitch(toggle)
        assertValue(toggle, equals: "0")
        assertCount(app.datePickers, equals: 1)
        closeReminders(reopened)

        assertNoCount(pill)
    }

    // MARK: - Notification permission

    /// Never asked: the card offers the system prompt, and granting it makes the schedule
    /// usable. The DEBUG notifications mock grants without showing a dialog.
    func testUndecidedNotificationsOfferAllowAndGrantingEnablesAdd() {
        launchActiveTank(notificationsNotDetermined: true)
        openReminders()

        let allow = app.buttons[AccessibilityID.WalkReminders.allowNotifications]
        XCTAssertTrue(allow.waitForExistence(timeout: 5), "The card did not offer Allow while never asked")
        XCTAssertFalse(app.buttons[AccessibilityID.WalkReminders.openSettings].exists,
                       "Open Settings is for a declined permission, not one that can still be asked")

        allow.tap()
        waitUntilEnabled(app.buttons[AccessibilityID.WalkReminders.add], "Add button")
        XCTAssertTrue(allow.waitForNonExistence(timeout: 5), "The card stayed up after the grant")
    }

    /// Declined: iOS will not show the prompt twice, so the card routes to Settings in place
    /// of an "Allow" that would silently do nothing - and the button really leaves the app,
    /// which is the one thing the dead "Allow" it replaces never did.
    ///
    /// Waiting for Open Settings first matters: the card starts out as "Allow" until the
    /// permission check lands, so only after that is the absence of "Allow" meaningful.
    func testDeclinedNotificationsOfferOpenSettingsWhichLeavesTheApp() {
        launchActiveTank(denyPermissions: true)
        openReminders()

        let openSettings = app.buttons[AccessibilityID.WalkReminders.openSettings]
        XCTAssertTrue(openSettings.waitForExistence(timeout: 5),
                      "The card did not route to Settings with notifications declined")
        XCTAssertFalse(app.buttons[AccessibilityID.WalkReminders.allowNotifications].exists,
                       "A declined permission cannot be prompted again, so Allow must not be offered")

        openSettings.tap()
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10),
                      "Open Settings did not bring the Settings app forward")
    }

    // MARK: - Helpers

    /// The Reminders pill on the tank's top row. A combined a11y element, so it is matched
    /// type-agnostically rather than under `app.buttons`.
    private var remindersPill: XCUIElement {
        element(AccessibilityID.Tank.remindersPill)
    }

    /// The sheet's list. Row queries are scoped to it so nothing on the tank beneath can shift
    /// an index.
    private var remindersList: XCUIElement {
        app.collectionViews[AccessibilityID.WalkReminders.root]
    }

    /// The first reminder row's switch.
    private var reminderSwitch: XCUIElement {
        remindersList.switches.firstMatch
    }

    /// Launches straight onto the seeded active tank, whose top row carries the Reminders pill.
    /// The notifications mock grants by default; the two flags make it report a declined or a
    /// never-asked permission instead.
    private func launchActiveTank(denyPermissions: Bool = false,
                                  notificationsNotDetermined: Bool = false,
                                  file: StaticString = #filePath, line: UInt = #line) {
        launch(onboardingSeen: true, seedActiveTank: true,
               denyPermissions: denyPermissions,
               notificationsNotDetermined: notificationsNotDetermined)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 5),
                      "Active tank did not appear", file: file, line: line)
    }

    /// Opens the Reminders sheet from the tank's pill and returns its root.
    @discardableResult
    private func openReminders(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        tapAny(AccessibilityID.Tank.remindersPill, file: file, line: line)
        let sheet = element(AccessibilityID.WalkReminders.root)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "Reminders sheet did not open from the pill",
                      file: file, line: line)
        return sheet
    }

    /// Closes the sheet with its close button and waits for it to go.
    private func closeReminders(_ sheet: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        tapButton(AccessibilityID.WalkReminders.close, file: file, line: line)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "Close did not dismiss the Reminders sheet",
                      file: file, line: line)
    }

    /// Taps Add once. The button stays disabled until the sheet's authorization check lands (the
    /// DEBUG notifications mock grants it), so this waits for it to enable first.
    private func addReminder(file: StaticString = #filePath, line: UInt = #line) {
        let add = app.buttons[AccessibilityID.WalkReminders.add]
        XCTAssertTrue(add.waitForExistence(timeout: 5), "Add button missing", file: file, line: line)
        waitUntilEnabled(add, "Add button", file: file, line: line)
        add.tap()
    }

    /// Taps a SwiftUI `Toggle`. It can surface as a Switch wrapping a second Switch, and the inner
    /// one is the control itself, so the tap goes there when it exists.
    private func tapSwitch(_ toggle: XCUIElement) {
        let inner = toggle.switches.firstMatch
        (inner.exists ? inner : toggle).tap()
    }

    private func waitUntilEnabled(_ element: XCUIElement, _ name: String,
                                  file: StaticString = #filePath, line: UInt = #line) {
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"),
                                                object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [enabled], timeout: 5), .completed,
                       "\(name) never enabled", file: file, line: line)
    }

    /// Waits until `element`'s accessibility value reads `expected` - the pill's count and a
    /// switch's 0 / 1 both settle a moment after the change that moves them.
    private func assertValue(_ element: XCUIElement, equals expected: String, timeout: TimeInterval = 5,
                             file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "value == %@", expected)
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
                                      timeout: timeout)
        XCTAssertEqual(result, .completed, "value never became \"\(expected)\"", file: file, line: line)
    }

    /// Waits until `element` carries no count at all - the Reminders pill with nothing switched
    /// on, which draws the bell alone rather than a 0. An empty accessibility value can surface
    /// as either nil or an empty string, so both count as no count.
    private func assertNoCount(_ element: XCUIElement, timeout: TimeInterval = 5,
                               file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "value == nil OR value == %@", "")
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
                                      timeout: timeout)
        XCTAssertEqual(result, .completed, "expected no count, got \"\(element.value ?? "nil")\"",
                       file: file, line: line)
    }
}
