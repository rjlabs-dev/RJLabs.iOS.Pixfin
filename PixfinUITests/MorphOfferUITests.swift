import Models
import SharedUI
import XCTest

/// End-to-end coverage for the colour morph, across both surfaces that offer
/// it: the row on the new-tank flow's naming step, and the morph button on a
/// running tank.
///
/// **No StoreKit anywhere in here, and that is no longer a seam this suite has
/// to arrange.** The morph was a $0.99 consumable, so every launch used to swap
/// `morphPurchaseService` for an in-process mock - a correctness requirement
/// rather than a convenience, since the real service reconciled from
/// `Transaction.unfinished`, which lives in the simulator and not in any
/// container the launch reset could reach, so a morph bought by hand in a dev
/// run would replay into these tests as a free credit. It is free to anyone who
/// can open the app now, so there is no service, no credit and no price.
///
/// The seeded active tank is a betta, which is one of the three species that
/// carry morphs - so the button is on screen for `seedActiveTank`.
final class MorphOfferUITests: PixfinUITestCase {

    // MARK: - The naming step

    /// The row is the fresh user's first meeting with the feature: Freshwater is
    /// the only free theme, so their species always has morphs.
    func testMorphRowOpensTheSheetAndDecliningReturnsToNaming() {
        launch(onboardingSeen: true)
        walkToNaming(speciesID: "betta")
        typeName("Ember")

        tapAny(AccessibilityID.CreateTank.morphRow)
        let sheet = element(AccessibilityID.MorphOffer.root)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "Morph row did not open the offer sheet")

        tapAny(AccessibilityID.MorphOffer.keepCanonical)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "Declining did not dismiss the sheet")

        // Declining leaves the flow exactly where it was, half-typed name and
        // all - the sheet is presented over the naming step, never in place of
        // it, so the tank is still there to be created.
        XCTAssertTrue(app.textFields[AccessibilityID.CreateTank.nameField].exists,
                      "Naming step did not survive the sheet")
        tapButton(AccessibilityID.CreateTank.nameConfirm)
        assertTankCreated()
    }

    /// Choosing a morph ends the flow. The user never returns to the naming
    /// screen to tap Start tank, which is the whole point: that step read as a
    /// receipt above a button, asking somebody who had just made a choice to
    /// confirm it again.
    func testChoosingAMorphAtTheNamingStepStartsTheTank() {
        launch(onboardingSeen: true)
        walkToNaming(speciesID: "betta")
        typeName("Ember")

        tapAny(AccessibilityID.CreateTank.morphRow)
        XCTAssertTrue(element(AccessibilityID.MorphOffer.root).waitForExistence(timeout: 5))

        tapAny(AccessibilityID.MorphOffer.apply)
        // No `nameConfirm` tap anywhere in this test - the apply is the confirm.
        // If that regresses, the entry CTA is still on screen and this fails
        // rather than passing by way of a later tap.
        assertTankCreated()
    }

    /// The name field opens empty, so the sheet can be reached - and its Raise this one tapped -
    /// before there is a name. That confirm is refused like a tapped Start tank with no name: the
    /// morph stays chosen, the step says what it waits for, and the keyboard comes back up to
    /// answer it. A name typed and Start tank tapped then starts the tank in that colouring.
    func testChoosingAMorphBeforeANameAsksForOne() {
        launch(onboardingSeen: true)
        walkToNaming(speciesID: "betta")

        tapAny(AccessibilityID.CreateTank.morphRow)
        let sheet = element(AccessibilityID.MorphOffer.root)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        tapAny(AccessibilityID.MorphOffer.apply)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "Raise this one should close the sheet")

        XCTAssertTrue(element(AccessibilityID.CreateTank.nameValidation).waitForExistence(timeout: 5),
                      "With no name yet, the step should say what it waits for")
        XCTAssertFalse(element(AccessibilityID.Tank.root).exists, "No name, no tank")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5),
                      "The keyboard should come back up to answer the line")

        app.textFields[AccessibilityID.CreateTank.nameField].typeText("Ember")
        tapButton(AccessibilityID.CreateTank.nameConfirm)
        assertTankCreated()
    }

    // MARK: - The tank button

    /// The button is the *existing* user's only route in - they have no naming
    /// step until their current tank ends, which is five to fifteen days away.
    func testMorphButtonOnARunningTankOpensTheSheet() {
        launch(onboardingSeen: true, seedActiveTank: true)

        tapAny(AccessibilityID.Tank.morphButton)
        XCTAssertTrue(element(AccessibilityID.MorphOffer.root).waitForExistence(timeout: 5),
                      "morph button did not open the offer sheet")
    }

    /// Applying mid-tank closes the sheet and leaves the tank running. Nothing
    /// is created, nothing is abandoned - a morph is pigment, so this is a field
    /// write and a sprite swap on a creature that keeps swimming.
    func testApplyingFromTheMorphButtonClosesTheSheetAndKeepsTheTank() {
        launch(onboardingSeen: true, seedActiveTank: true)

        tapAny(AccessibilityID.Tank.morphButton)
        let sheet = element(AccessibilityID.MorphOffer.root)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))

        // The sheet opens on the way back, because the seeded creature wears no
        // morph - so pick a colouring before confirming, or this applies
        // nothing.
        tapAny(AccessibilityID.MorphOffer.option("marble"))
        tapAny(AccessibilityID.MorphOffer.apply)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "Applying did not dismiss the sheet")
        // Still a running tank, so the button is still there to change it again.
        XCTAssertTrue(element(AccessibilityID.Tank.morphButton).waitForExistence(timeout: 5),
                      "The tank did not survive applying a morph to it")
    }

    /// The way back. A morph is applied to be *changed* mid-tank, so being
    /// unable to change it back to the creature you started with left a
    /// mis-tapped confirm costing the rest of a fortnight-long tank.
    ///
    /// **The way back is now on the strip from the first open**, which reverses
    /// the rule this test used to pin: it appeared only once the tank had a
    /// morph to come back from, because a reverted one had to stay free to put
    /// back on and the sheet had to remember that. Nothing costs anything, so
    /// there is nothing to remember - and the sheet can open on what the
    /// creature actually wears instead of on a variety it is not in.
    func testAMorphCanBeTakenBackOff() {
        launch(onboardingSeen: true, seedActiveTank: true)

        tapAny(AccessibilityID.Tank.morphButton)
        let sheet = element(AccessibilityID.MorphOffer.root)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))

        // The creature wears nothing, so the sheet opens on the way back - and
        // the way back is there to open on.
        XCTAssertTrue(element(AccessibilityID.MorphOffer.option(nil)).waitForExistence(timeout: 5),
                      "the way back is on the strip over any tank")
        tapAny(AccessibilityID.MorphOffer.option("marble"))
        tapAny(AccessibilityID.MorphOffer.apply)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))

        // Now it is on the creature, and applying the way back puts it right.
        tapAny(AccessibilityID.Tank.morphButton)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        tapAny(AccessibilityID.MorphOffer.option(nil))
        tapAny(AccessibilityID.MorphOffer.apply)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "reverting did not dismiss the sheet")

        // And the tank is still running, so the morph can go straight back on.
        tapAny(AccessibilityID.Tank.morphButton)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        XCTAssertTrue(element(AccessibilityID.MorphOffer.option("marble")).waitForExistence(timeout: 5))
    }

    // MARK: - Helpers

    /// Freshwater, its canonical drift scene, named species, stopping at the naming step.
    /// A local copy rather than a shared one: `CreateTankUITests` keeps its
    /// equivalent private, and this suite only ever needs the free theme.
    ///
    /// It opens *on* the theme step - with no tank that step is the Tank tab's root - and it
    /// taps a scene cell rather than letting Continue carry a seeded one: no step preselects
    /// any more, so Continue on an untouched scene step only surfaces its validation line.
    private func walkToNaming(speciesID: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(AccessibilityID.CreateTank.themeRoot).waitForExistence(timeout: 5),
                      "Theme step not showing", file: file, line: line)
        tapButton(AccessibilityID.CreateTank.theme(.freshwater))
        tapButton(AccessibilityID.CreateTank.themeContinue)
        tapButton(AccessibilityID.CreateTank.journey("freshwater-drift"))
        tapButton(AccessibilityID.CreateTank.journeyContinue)
        tapButton(AccessibilityID.CreateTank.species(speciesID))
        tapButton(AccessibilityID.CreateTank.speciesContinue)
        XCTAssertTrue(app.textFields[AccessibilityID.CreateTank.nameField].waitForExistence(timeout: 5),
                      "Name field not shown", file: file, line: line)
    }

    /// Types `name` into the naming step's field, which opens empty, once the keyboard the step
    /// raises on arrival is up.
    private func typeName(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5),
                      "Naming step did not auto-focus the field / raise the keyboard", file: file, line: line)
        clearAndType(app.textFields[AccessibilityID.CreateTank.nameField], name)
    }

    /// The tank is up once the flow confirms: the tab's root switches from the theme step to
    /// the tank itself, so the tank's own anchor is the positive assertion.
    private func assertTankCreated(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            element(AccessibilityID.Tank.root).waitForExistence(timeout: 5),
            "Tank was not created - the active tank never appeared", file: file, line: line
        )
    }
}
