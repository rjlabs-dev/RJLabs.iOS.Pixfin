import SharedUI
import XCTest

/// End-to-end tests for the WaterLog sheet (opened from the active tank's water
/// quick-stat pill) and the Reminders sheet, which is reachable two ways: the bell inside the WaterLog
/// sheet, and the tank's own Reminders pill. Both routes are covered, because the pill exists
/// precisely because the bell was never found. Hydration entries are mocked via `seedWaterLog`
/// (3 entries dated today seeded into `@Shared(.hydrationLog)`), so the history is deterministic.
final class WaterLogUITests: PixfinUITestCase {

    // MARK: - WaterLog

    /// The mocked hydration log (3 entries) renders in the history list.
    func testWaterLogShowsMockedEntries() {
        openWaterLog()
        assertCount(entryRows, equals: 3)
    }

    /// "Log water" adds an entry to the history.
    func testWaterLogLogButtonAddsEntry() {
        openWaterLog()
        XCTAssertTrue(entryRows.firstMatch.waitForExistence(timeout: 5), "History not loaded")
        let before = entryRows.count
        tapButton(AccessibilityID.WaterLog.logButton)
        assertCount(entryRows, equals: before + 1)
    }

    /// Swipe-to-delete removes an entry from the history.
    func testWaterLogDeleteRemovesEntry() {
        openWaterLog()
        XCTAssertTrue(entryRows.firstMatch.waitForExistence(timeout: 5), "No history rows to delete")
        let before = entryRows.count

        // Swipe a real entry CELL — `app.cells` index 0 is the section header (no swipe action),
        // so target index 1 (the first entry row). Counting still goes through `entryRows`.
        app.cells.element(boundBy: 1).swipeLeft()
        // A partial swipe reveals the action; a full swipe may auto-delete — guard the tap so
        // both paths land on one fewer row.
        let delete = app.buttons[AccessibilityID.WaterLog.deleteEntry]
        if delete.waitForExistence(timeout: 2) { delete.tap() }

        assertCount(entryRows, equals: before - 1)
    }

    /// The bell button opens the Reminders sheet.
    func testWaterLogOpensReminders() {
        openWaterLog()
        tapButton(AccessibilityID.WaterLog.reminders)
        XCTAssertTrue(element(AccessibilityID.WaterReminders.root).waitForExistence(timeout: 5),
                      "Reminders sheet did not open from the WaterLog bell")
    }

    /// Close dismisses the WaterLog sheet.
    func testWaterLogCloseDismisses() {
        let sheet = openWaterLog()
        tapButton(AccessibilityID.WaterLog.close)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "Close did not dismiss the WaterLog sheet")
    }

    // MARK: - Reminders (opened from WaterLog)

    /// Tapping Add creates a reminder. Counted via `app.datePickers` (one per row); NOT
    /// `app.switches` — a row's Toggle surfaces as TWO nested Switch elements, so switches
    /// double-count. The list is reset to empty at launch (`seedWaterLog`), so 0 → 1.
    func testRemindersAddCreatesReminder() {
        openRemindersAndAddOne()
        assertCount(app.datePickers, equals: 1)
    }

    /// Swipe-to-delete removes a reminder (1 → 0).
    func testRemindersDeleteRemovesReminder() {
        openRemindersAndAddOne()
        assertCount(app.datePickers, equals: 1)

        // Scope cells to the reminders CollectionView — the WaterLog sheet underneath also has
        // cells. Cell 0 is the "Scheduled" section header, so the reminder row is cell 1.
        app.collectionViews[AccessibilityID.WaterReminders.root].cells.element(boundBy: 1).swipeLeft()
        let delete = app.buttons[AccessibilityID.WaterReminders.deleteReminder]
        if delete.waitForExistence(timeout: 2) { delete.tap() }

        assertCount(app.datePickers, equals: 0)
    }

    /// Close dismisses the Reminders sheet, returning to the WaterLog sheet.
    func testRemindersCloseDismisses() {
        let reminders = openReminders()
        tapButton(AccessibilityID.WaterReminders.close)
        XCTAssertTrue(reminders.waitForNonExistence(timeout: 5),
                      "Close did not dismiss the Reminders sheet")
        XCTAssertTrue(element(AccessibilityID.WaterLog.root).exists,
                      "Dismissing Reminders should return to the WaterLog sheet")
    }

    // MARK: - Reminders (opened from the Tank pill)

    /// The tank's Reminders pill opens the same sheet directly.
    ///
    /// The second assertion is the one that matters: the pill must present Reminders over
    /// the tank, not stack it on a WaterLog sheet the user never asked for. That is why it
    /// is seated on `TankFeature` rather than routed through the sheet's existing bell.
    func testTankRemindersPillOpensRemindersDirectly() {
        launch(onboardingSeen: true, seedActiveTank: true, seedWaterLog: true)
        tapAny(AccessibilityID.Tank.remindersPill)
        XCTAssertTrue(element(AccessibilityID.WaterReminders.root).waitForExistence(timeout: 5),
                      "Reminders sheet did not open from the Tank pill")
        XCTAssertFalse(element(AccessibilityID.WaterLog.root).exists,
                       "The pill must open Reminders over the tank, not over the WaterLog sheet")
    }

    /// Closing it returns to the tank, not to a WaterLog sheet that was never opened.
    func testTankRemindersPillCloseReturnsToTank() {
        launch(onboardingSeen: true, seedActiveTank: true, seedWaterLog: true)
        tapAny(AccessibilityID.Tank.remindersPill)
        let reminders = element(AccessibilityID.WaterReminders.root)
        XCTAssertTrue(reminders.waitForExistence(timeout: 5), "Reminders sheet did not open")

        tapButton(AccessibilityID.WaterReminders.close)
        XCTAssertTrue(reminders.waitForNonExistence(timeout: 5),
                      "Close did not dismiss the Reminders sheet")
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 5),
                      "Dismissing Reminders opened from the pill should return to the tank")
    }

    // MARK: - Helpers

    /// History rows are combined a11y elements tagged with `WaterLog.entryRow` — matched
    /// type-agnostically (a combined element isn't a `.cell`, and the row id doesn't reach the
    /// cell anyway; the section header *is* a cell, so `app.cells` can't isolate entries).
    private var entryRows: XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: AccessibilityID.WaterLog.entryRow)
    }

    /// Launches into the seeded active tank with a mocked hydration log, then opens the WaterLog
    /// sheet via the Tank's water quick-stat pill.
    @discardableResult
    private func openWaterLog(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launch(onboardingSeen: true, seedActiveTank: true, seedWaterLog: true)
        tapAny(AccessibilityID.Tank.todaysHydration, file: file, line: line)
        let sheet = element(AccessibilityID.WaterLog.root)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "WaterLog sheet did not open", file: file, line: line)
        return sheet
    }

    /// Opens WaterLog, then the Reminders sheet from its bell button.
    @discardableResult
    private func openReminders(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        openWaterLog(file: file, line: line)
        tapButton(AccessibilityID.WaterLog.reminders, file: file, line: line)
        let sheet = element(AccessibilityID.WaterReminders.root)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "Reminders sheet did not open", file: file, line: line)
        return sheet
    }

    /// Opens the Reminders sheet (empty after the `seedWaterLog` reset) and taps Add once,
    /// waiting out the async auth gate (Add is disabled until the DEBUG mock grants). Leaves
    /// exactly one reminder.
    private func openRemindersAndAddOne(file: StaticString = #filePath, line: UInt = #line) {
        openReminders(file: file, line: line)
        let add = app.buttons[AccessibilityID.WaterReminders.add]
        XCTAssertTrue(add.waitForExistence(timeout: 5), "Add button missing", file: file, line: line)
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: add)
        XCTAssertEqual(XCTWaiter().wait(for: [enabled], timeout: 5), .completed,
                       "Add button never enabled", file: file, line: line)
        add.tap()
    }
}
