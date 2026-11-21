import SharedUI
import XCTest

/// End-to-end tests for the walk-reminders sheet, opened from the Walk reminders row in
/// Settings - its only door.
///
/// Every launch starts from an empty schedule - the UI-test reset wipes the reminders file - so
/// each test adds what it needs. The row's count is read through its accessibility label, which
/// combines the title with what the row draws: the reminders that will actually fire, or "Off"
/// while none will.
final class WalkRemindersUITests: PixfinUITestCase {

    // MARK: - Opening and closing

    /// The row opens the sheet over Settings, and closing it returns to Settings.
    func testRemindersRowOpensTheSheetAndCloseReturnsToSettings() {
        launchActiveTank()
        let reminders = openReminders()
        closeReminders(reminders)
        XCTAssertTrue(remindersRow.waitForExistence(timeout: 5),
                      "Closing the Reminders sheet should return to Settings")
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

    // MARK: - The row's count

    /// The row counts the reminders that will actually fire, and reads "Off" while that is none.
    /// Off at first; one once a reminder is added, since a new one starts switched on; and Off
    /// again once that reminder is switched off, although it is still in the schedule. The count
    /// reaches the row through the schedule the row and the sheet share, so each reading is taken
    /// with the sheet closed.
    func testRowCountsOnlyEnabledReminders() {
        launchActiveTank()
        openSettings()
        let row = remindersRow
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Walk reminders row missing")
        assertLabel(row, contains: "Off")

        let reminders = openReminders()
        addReminder()
        assertCount(app.datePickers, equals: 1)
        closeReminders(reminders)
        assertLabel(row, contains: "1")

        let reopened = openReminders()
        let toggle = reminderSwitch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Reminder row's switch missing")
        // Disabled until the reopened sheet's authorization check lands, like Add.
        waitUntilEnabled(toggle, "Reminder switch")
        tapSwitch(toggle)
        assertValue(toggle, equals: "0")
        assertCount(app.datePickers, equals: 1)
        closeReminders(reopened)

        assertLabel(row, contains: "Off")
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

    /// The Walk reminders row in Settings.
    private var remindersRow: XCUIElement {
        app.buttons[AccessibilityID.Settings.walkRemindersRow]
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

    /// Launches straight onto the seeded active tank, so the reminders have a creature to speak
    /// for. The notifications mock grants by default; the two flags make it report a declined or a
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

    /// Brings the Settings tab forward, where the Walk reminders row is.
    private func openSettings(file: StaticString = #filePath, line: UInt = #line) {
        openTab(AccessibilityID.Tab.settings, label: "Settings", fallbackIndex: 3, file: file, line: line)
    }

    /// Opens the Reminders sheet from the Settings row (bringing Settings forward first) and
    /// returns its root.
    @discardableResult
    private func openReminders(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        if !remindersRow.exists { openSettings(file: file, line: line) }
        tapButton(AccessibilityID.Settings.walkRemindersRow, file: file, line: line)
        let sheet = element(AccessibilityID.WalkReminders.root)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "Reminders sheet did not open from the row",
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

    /// Waits until `element`'s accessibility value reads `expected` - a switch's 0 / 1 settles a
    /// moment after the change that moves it.
    private func assertValue(_ element: XCUIElement, equals expected: String, timeout: TimeInterval = 5,
                             file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "value == %@", expected)
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
                                      timeout: timeout)
        XCTAssertEqual(result, .completed, "value never became \"\(expected)\"", file: file, line: line)
    }
}
