import SharedUI
import XCTest

/// End-to-end tests for the Home tab's **active-tank** layout - the state once a tank exists
/// (scene + steps bar + actions), distinct from the create flow in `CreateTankUITests`.
/// Each test launches with `seedActiveTank` (a fresh freshwater betta, day 1, no steps) so it
/// lands straight on the active tank without walking the create flow.
///
/// The SpriteKit scene itself is opaque to XCUITest (custom-drawn, not in the a11y tree), so
/// progress is asserted through the SwiftUI chrome overlaying it - the steps bar is a combined
/// a11y element whose `.label` carries the "N / M" count. Steps are the tank's only progress now,
/// and a step delivery that moves them is driven end to end in `TankCompletionUITests`.
final class TankUITests: PixfinUITestCase {

    func testWeatherReadoutOpensForecast() {
        launch(onboardingSeen: true, seedActiveTank: true, weatherCondition: "rain")
        tapButton(AccessibilityID.Tank.weatherReadout)
        XCTAssertTrue(element(AccessibilityID.Tank.forecastSheet).waitForExistence(timeout: 5))
        XCTAssertTrue(element(AccessibilityID.Tank.weatherAttribution).exists)
        tapButton(AccessibilityID.Tank.forecastClose)
        XCTAssertTrue(element(AccessibilityID.Tank.forecastSheet).waitForNonExistence(timeout: 5))
        XCTAssertTrue(element(AccessibilityID.Tank.soundToggle).isHittable)
    }

    func testWeatherSkyKeepsAllQuickPillsVisible() {
        launch(onboardingSeen: true, seedActiveTank: true, weatherCondition: "clear")
        XCTAssertTrue(element(AccessibilityID.Tank.weatherReadout).waitForExistence(timeout: 5))
        // Past the former four-second fade, all three controls are still on screen.
        Thread.sleep(forTimeInterval: 6)
        for id in [AccessibilityID.Tank.remindersPill, AccessibilityID.Tank.soundToggle,
                   AccessibilityID.Tank.shareProgress] {
            XCTAssertTrue(element(id).exists)
            XCTAssertTrue(element(id).isHittable)
        }
    }

    func testLocationDeniedKeepsOriginalLayout() {
        launch(onboardingSeen: true, seedActiveTank: true, denyPermissions: true, weatherCondition: "clear")
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 5))
        XCTAssertFalse(element(AccessibilityID.Tank.weatherReadout).exists)
        XCTAssertTrue(element(AccessibilityID.Tank.creatureName).exists)
        XCTAssertTrue(element(AccessibilityID.Tank.soundToggle).isHittable)
    }


    /// The seeded active tank shows its scene and its steps bar - and not the new-tank flow,
    /// which is what the tab is rooted on while no tank exists.
    func testActiveTankShowsSceneAndStepsBar() {
        launchActiveTank()
        XCTAssertTrue(element(AccessibilityID.Tank.creatureScene).waitForExistence(timeout: 5),
                      "Creature scene missing on the active tank")
        XCTAssertTrue(element(AccessibilityID.Tank.stepsBar).waitForExistence(timeout: 5),
                      "Steps bar missing on the active tank")
        XCTAssertFalse(element(AccessibilityID.CreateTank.themeRoot).exists,
                       "The new-tank flow's theme step should be gone once a tank exists")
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

    // The three premium-crown cases are gone with the crown. It was the standing
    // upsell on the screen the app opens on, and the hard paywall removed every
    // entry point inside the app - onboarding is the only one now, and the gate
    // itself is what the user meets otherwise. The pill row is three now - Reminders,
    // Sound and Share - since the Stats pill's screen became the Progress tab.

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

    // MARK: - Resubscribe banner

    /// A cancelled free week puts the banner on the tank; Resubscribe opens the special offer
    /// on its own, and its close comes back to the tank with the banner still up.
    func testResubscribeBannerOpensTheOfferAndCloses() {
        launch(onboardingSeen: true, cancelledTrial: true, seedActiveTank: true)
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 5), "Active tank did not appear")

        let button = app.buttons[AccessibilityID.Tank.resubscribeBannerButton]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "Resubscribe banner missing for a cancelled trial")
        XCTAssertTrue(element(AccessibilityID.Tank.resubscribeBanner).exists, "Banner headline missing")
        button.tap()

        let claim = app.buttons[AccessibilityID.Paywall.specialOfferClaim]
        XCTAssertTrue(claim.waitForExistence(timeout: 5), "Resubscribe did not open the special offer")
        app.buttons[AccessibilityID.Paywall.specialOfferClose].tap()

        XCTAssertTrue(claim.waitForNonExistence(timeout: 5), "Close did not take the offer down")
        XCTAssertTrue(button.waitForExistence(timeout: 5), "The banner should still be up after a close")
    }

    /// Claiming the offer resubscribes: the offer closes onto the tank and the banner is gone.
    func testClaimingTheOfferTakesTheBannerDown() {
        launch(onboardingSeen: true, cancelledTrial: true, seedActiveTank: true)
        let button = app.buttons[AccessibilityID.Tank.resubscribeBannerButton]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "Resubscribe banner missing for a cancelled trial")
        button.tap()

        let claim = app.buttons[AccessibilityID.Paywall.specialOfferClaim]
        XCTAssertTrue(claim.waitForExistence(timeout: 5), "Resubscribe did not open the special offer")
        claim.tap()

        XCTAssertTrue(claim.waitForNonExistence(timeout: 10), "The purchase did not close the offer")
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 5), "Did not return to the tank")
        XCTAssertTrue(button.waitForNonExistence(timeout: 5), "The banner should be gone once resubscribed")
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
