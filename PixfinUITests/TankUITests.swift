import SharedUI
import XCTest

/// End-to-end tests for the Home tab's **active-tank** layout — the state once a tank exists
/// (scene + progress bars + actions), distinct from the create flow in `CreateTankUITests`.
/// Each test launches with `seedActiveTank` (a fresh freshwater betta, day 1, 0 logs) so it
/// lands straight on the active tank without walking the create flow.
///
/// The SpriteKit scene itself is opaque to XCUITest (custom-drawn, not in the a11y tree), so
/// progress is asserted through the SwiftUI chrome overlaying it — the water/steps bars are
/// combined a11y elements whose `.label` carries the "N / M" count.
final class TankUITests: PixfinUITestCase {

    /// The seeded active tank shows its controls — and not the empty-state CTA.
    func testActiveTankShowsSceneAndControls() {
        launchActiveTank()
        XCTAssertTrue(app.buttons[AccessibilityID.Tank.quickAddWater].waitForExistence(timeout: 5),
                      "Quick-add water CTA missing on the active tank")
        XCTAssertFalse(app.buttons[AccessibilityID.CreateTank.entry].exists,
                       "Empty-state entry CTA should be gone once a tank exists")
    }

    /// Logging water advances the water bar (its count label moves, e.g. "0 / 15" → "1 / 15").
    func testQuickAddWaterAdvancesWaterBar() {
        launchActiveTank()
        let waterBar = element(AccessibilityID.Tank.waterBar)
        XCTAssertTrue(waterBar.waitForExistence(timeout: 5), "Water bar missing")
        let before = waterBar.label

        tapButton(AccessibilityID.Tank.quickAddWater)
        assertLabelChanges(waterBar, from: before)
    }

    /// The "Today's hydration" button opens the WaterLog sheet.
    func testTodaysHydrationOpensWaterLogSheet() {
        launchActiveTank()
        tapButton(AccessibilityID.Tank.todaysHydration)
        XCTAssertTrue(element(AccessibilityID.WaterLog.root).waitForExistence(timeout: 5),
                      "Today's hydration did not open the WaterLog sheet")
    }

    /// The "days active" pill opens the weekly Stats sheet; its Share button is reachable and
    /// Close dismisses it. Share isn't tapped — it presents the system share sheet, which is
    /// fragile to assert/dismiss across iOS versions; its presentation is a reducer-test concern,
    /// so the e2e just confirms the button is present and hittable.
    func testDaysPillStatsSheetShareAndClose() {
        launchActiveTank()
        tapAny(AccessibilityID.Tank.daysPill)

        let stats = element(AccessibilityID.Stats.root)
        XCTAssertTrue(stats.waitForExistence(timeout: 5), "Days pill did not open the Stats sheet")

        let share = app.buttons[AccessibilityID.Stats.share]
        XCTAssertTrue(share.waitForExistence(timeout: 5), "Share button missing from the Stats sheet")
        XCTAssertTrue(share.isHittable, "Share button is not reachable")

        tapButton(AccessibilityID.Stats.close)
        XCTAssertTrue(stats.waitForNonExistence(timeout: 5), "Close did not dismiss the Stats sheet")
    }

    /// With HealthKit authorization denied, the Stats sheet's steps half shows the "Connect Apple
    /// Health" empty-state CTA in place of the chart. (`denyPermissions` makes the in-process
    /// HealthKit mock report unauthorized, so `stepsAccess` resolves to `.denied`.)
    func testStatsShowsConnectHealthPromptWhenHealthKitDenied() {
        launchActiveTank(denyPermissions: true)
        tapAny(AccessibilityID.Tank.daysPill)

        XCTAssertTrue(element(AccessibilityID.Stats.root).waitForExistence(timeout: 5),
                      "Days pill did not open the Stats sheet")
        XCTAssertTrue(app.buttons[AccessibilityID.Stats.connectHealth].waitForExistence(timeout: 5),
                      "Stats did not show the Connect Apple Health prompt with HealthKit denied")
    }

    /// The "creatures raised" pill switches to the Gallery tab.
    func testCreaturesPillOpensGallery() {
        launchActiveTank()
        tapAny(AccessibilityID.Tank.creaturesPill)
        XCTAssertTrue(element(AccessibilityID.Gallery.root).waitForExistence(timeout: 5),
                      "Creatures pill did not switch to the Gallery tab")
    }

    /// The in-scene speaker toggles ambient sound — its accessibility label flips
    /// ("Play ambient sound" → "Mute ambient sound").
    func testSoundToggleFlipsLabel() {
        launchActiveTank()
        let toggle = app.buttons[AccessibilityID.Tank.soundToggle]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Sound toggle missing")
        let before = toggle.label

        toggle.tap()
        assertLabelChanges(toggle, from: before)
    }

    /// Long-pressing the creature opens the "Your creature" detail sheet; Close dismisses it.
    /// The scene's hit-test is relaxed (`longPressAnywhere`) so the press needn't land on the
    /// drifting creature node.
    func testLongPressCreatureOpensDetailAndCloses() {
        launchActiveTank(longPressAnywhere: true)

        let scene = element(AccessibilityID.Tank.creatureScene)
        XCTAssertTrue(scene.waitForExistence(timeout: 5), "Creature scene missing")
        scene.press(forDuration: 0.8)   // longer than the scene's 0.4s long-press threshold

        let detail = element(AccessibilityID.CreatureDetail.root)
        XCTAssertTrue(detail.waitForExistence(timeout: 5),
                      "Long-press did not present the creature detail")

        app.buttons[AccessibilityID.CreatureDetail.close].tap()
        XCTAssertTrue(detail.waitForNonExistence(timeout: 5),
                      "Close did not dismiss the creature detail")
    }

    /// Renaming the creature in the detail sheet persists. The seeded creature is "Goldie";
    /// renaming it and tapping the X (which commits the edit to `currentTank.companionName` —
    /// swipe-down would discard it) then reopening shows the new name in the field.
    func testRenameCreaturePersists() {
        launchActiveTank(longPressAnywhere: true)
        let scene = element(AccessibilityID.Tank.creatureScene)
        XCTAssertTrue(scene.waitForExistence(timeout: 5), "Creature scene missing")

        scene.press(forDuration: 0.8)
        let field = app.textFields[AccessibilityID.CreatureDetail.nameField]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Name field missing in the detail sheet")
        // Double-tap selects the current single-word name ("Goldie"); typing replaces it — robust
        // against where a plain tap would drop the cursor in a centered field.
        field.doubleTap()
        field.typeText("Bubbles")

        // The rename commits on close (the X), not on swipe-down.
        tapButton(AccessibilityID.CreatureDetail.close)
        XCTAssertTrue(element(AccessibilityID.CreatureDetail.root).waitForNonExistence(timeout: 5),
                      "Close did not dismiss the detail")

        // Reopen — the committed name should be reflected in the field.
        scene.press(forDuration: 0.8)
        let renamed = app.textFields[AccessibilityID.CreatureDetail.nameField]
        XCTAssertTrue(renamed.waitForExistence(timeout: 5), "Name field missing on reopen")
        let showsNewName = NSPredicate(format: "value == %@", "Bubbles")
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: showsNewName, object: renamed)],
                                      timeout: 5)
        XCTAssertEqual(result, .completed,
                       "Rename did not persist — the reopened detail should show the new name")
    }

    // MARK: - Helpers

    /// Launches straight onto the active-tank layout (seeded freshwater betta) and asserts it appeared.
    @discardableResult
    private func launchActiveTank(longPressAnywhere: Bool = false, denyPermissions: Bool = false,
                                  file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launch(onboardingSeen: true, seedActiveTank: true,
               creatureLongPressAnywhere: longPressAnywhere, denyPermissions: denyPermissions)
        let tank = element(AccessibilityID.Tank.root)
        XCTAssertTrue(tank.waitForExistence(timeout: 5), "Active tank did not appear", file: file, line: line)
        return tank
    }
}
