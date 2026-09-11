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

    /// The active tank carries its own Share pill (the day-N progress card), distinct from the
    /// completed screen's trophy-portrait Share. Existence + hittability only: tapping it presents
    /// the system share sheet, which is out-of-process and not worth the flake — the reducer test
    /// covers what the tap actually shares.
    func testActiveTankShowsProgressSharePill() {
        launchActiveTank()
        let share = element(AccessibilityID.Tank.shareProgress)
        XCTAssertTrue(share.waitForExistence(timeout: 5), "Progress Share pill missing on the active tank")
        XCTAssertTrue(share.isHittable, "Progress Share pill is not tappable")
        XCTAssertFalse(element(AccessibilityID.Tank.shareCompletion).exists,
                       "Completion Share pill should not appear on an in-progress tank")
    }

    /// The premium crown pill opens the *standard* paywall — straight to the prices,
    /// not the three-page pager. `root` sits on the standard branch's scroll view and
    /// nowhere else, so it already distinguishes the two; the negative on `guided` is
    /// belt-and-braces against that id ever being lifted onto the shared content, and
    /// it says which presentation this test is about without reading the source.
    func testPremiumPillOpensStandardPaywall() {
        launchActiveTank()
        let crown = element(AccessibilityID.Tank.premiumPill)
        XCTAssertTrue(crown.waitForExistence(timeout: 5), "Premium pill missing for a free user")
        crown.tap()
        XCTAssertTrue(element(AccessibilityID.Paywall.root).waitForExistence(timeout: 5),
                      "The premium pill did not open the paywall")
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "The premium pill opened the guided pager; it should go straight to the prices")
    }

    /// The other half of the gate, and the half that is the whole feature: there is
    /// nothing to sell somebody who has already bought, so the crown is absent rather
    /// than dimmed. The row goes back to its five pills, which the Share assertion
    /// below stands in for — it is the pill the crown sits next to.
    func testPremiumPillHiddenForSubscribers() {
        launch(onboardingSeen: true, seedActiveTank: true, premium: true)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 5),
                      "Active tank did not appear")
        XCTAssertTrue(element(AccessibilityID.Tank.shareProgress).waitForExistence(timeout: 5),
                      "Share pill missing, so the row never rendered")
        XCTAssertFalse(element(AccessibilityID.Tank.premiumPill).exists,
                       "A subscriber must not be shown the premium pill")
    }

    /// The crown is on the empty state too - the screen the app opens on for anyone
    /// without a tank, which is exactly the case this pill exists for. It is the only
    /// pill there: nothing else on that screen has anything to act on.
    func testPremiumPillOnEmptyState() {
        launch(onboardingSeen: true)
        XCTAssertTrue(element(AccessibilityID.CreateTank.entry).waitForExistence(timeout: 5),
                      "Empty state did not appear")
        let crown = element(AccessibilityID.Tank.premiumPill)
        XCTAssertTrue(crown.waitForExistence(timeout: 5), "Premium pill missing on the empty state")
        XCTAssertFalse(element(AccessibilityID.Tank.daysPill).exists,
                       "The empty state's row should carry the crown alone")
        crown.tap()
        XCTAssertTrue(element(AccessibilityID.Paywall.root).waitForExistence(timeout: 5),
                      "The premium pill did not open the paywall from the empty state")
    }

    /// The water quick-stat pill opens the WaterLog sheet.
    func testTodaysHydrationOpensWaterLogSheet() {
        launchActiveTank()
        tapAny(AccessibilityID.Tank.todaysHydration)
        XCTAssertTrue(element(AccessibilityID.WaterLog.root).waitForExistence(timeout: 5),
                      "The water pill did not open the WaterLog sheet")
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

    /// Tapping the creature's NAME on the top row opens the same detail sheet the long-press
    /// does. This is the door that matters: over 90 days of production the long-press was
    /// never once used by a real user, while the creature itself was tapped constantly.
    ///
    /// Note what this test does NOT need - `longPressAnywhere`. The gesture test above only
    /// passes because a DEBUG flag relaxes the scene's hit-test onto the drifting creature
    /// node. A labelled control needs no such help, which is most of the argument for it.
    func testTapCreatureNameOpensDetailAndCloses() {
        launchActiveTank()

        tapAny(AccessibilityID.Tank.creatureName)

        let detail = element(AccessibilityID.CreatureDetail.root)
        XCTAssertTrue(detail.waitForExistence(timeout: 5),
                      "Tapping the creature name did not present the creature detail")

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
    private func launchActiveTank(longPressAnywhere: Bool = false,
                                  file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launch(onboardingSeen: true, seedActiveTank: true,
               creatureLongPressAnywhere: longPressAnywhere)
        let tank = element(AccessibilityID.Tank.root)
        XCTAssertTrue(tank.waitForExistence(timeout: 5), "Active tank did not appear", file: file, line: line)
        return tank
    }
}
