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

    /// The DEBUG "+5,000 steps" button advances the steps bar — the only way to move steps in a
    /// simulator with no HealthKit data (the button ships only in Debug, the config under test).
    func testDebugAddStepsAdvancesStepsBar() {
        launchActiveTank()
        let stepsBar = element(AccessibilityID.Tank.stepsBar)
        XCTAssertTrue(stepsBar.waitForExistence(timeout: 5), "Steps bar missing")
        let before = stepsBar.label

        tapButton(AccessibilityID.Tank.debugAddSteps)
        assertLabelChanges(stepsBar, from: before)
    }

    /// "View logs" opens the WaterLog sheet.
    func testViewLogsOpensWaterLogSheet() {
        launchActiveTank()
        tapButton(AccessibilityID.Tank.viewLogs)
        XCTAssertTrue(element(AccessibilityID.WaterLog.root).waitForExistence(timeout: 5),
                      "View logs did not open the WaterLog sheet")
    }

    /// The "days active" pill opens the weekly Stats sheet.
    func testDaysPillOpensStatsSheet() {
        launchActiveTank()
        tapAny(AccessibilityID.Tank.daysPill)
        XCTAssertTrue(element(AccessibilityID.Stats.root).waitForExistence(timeout: 5),
                      "Days pill did not open the Stats sheet")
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

    // MARK: - Helpers

    /// Launches straight onto the active-tank layout (seeded freshwater betta) and asserts it appeared.
    @discardableResult
    private func launchActiveTank(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launch(onboardingSeen: true, seedActiveTank: true)
        let tank = element(AccessibilityID.Tank.root)
        XCTAssertTrue(tank.waitForExistence(timeout: 5), "Active tank did not appear", file: file, line: line)
        return tank
    }

    /// An element by identifier, type-agnostic — combined a11y elements (bars, pills) don't
    /// always surface as `.buttons`/`.staticTexts`, and the root anchor sits on a ScrollView.
    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Taps an element by id regardless of its type, scrolling it into view first.
    private func tapAny(_ id: String, timeout: TimeInterval = 5,
                        file: StaticString = #filePath, line: UInt = #line) {
        let el = element(id)
        XCTAssertTrue(el.waitForExistence(timeout: timeout), "\(id) not found", file: file, line: line)
        scrollIntoView(el)
        el.tap()
    }

    /// Waits until `element`'s label differs from `old` — progress bars and the sound toggle
    /// update asynchronously after a tap (the water log persists through an effect).
    private func assertLabelChanges(_ element: XCUIElement, from old: String, timeout: TimeInterval = 5,
                                    file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "label != %@", old)
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
                                      timeout: timeout)
        XCTAssertEqual(result, .completed, "label never changed from \"\(old)\"", file: file, line: line)
    }
}
