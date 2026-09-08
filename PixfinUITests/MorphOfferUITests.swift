import Models
import SharedUI
import XCTest

/// End-to-end coverage for the $0.99 colour morph, across both surfaces that
/// sell it: the row on the new-tank flow's naming step, and the morph button
/// on a running tank.
///
/// **No StoreKit, and no `.storekit` configuration file.** Every launch swaps
/// `morphPurchaseService` for an in-process mock, exactly as the paywall suite
/// does for subscriptions - so a purchase completes with no payment sheet, and
/// nothing depends on a product being resolvable from the simulator. That is a
/// correctness requirement rather than a convenience: the real service
/// reconciles from `Transaction.unfinished`, which lives in the simulator and
/// not in any container the launch reset can reach, so a morph bought by hand
/// in a dev run would otherwise replay into these tests as a free credit.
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

    /// Buying ends the flow. The user never returns to the naming screen to tap
    /// Start tank, which is the whole point: that step read as a receipt above a
    /// button, asking somebody who had just paid to confirm it again.
    func testBuyingAMorphAtTheNamingStepStartsTheTank() {
        launch(onboardingSeen: true)
        walkToNaming(speciesID: "betta")

        tapAny(AccessibilityID.CreateTank.morphRow)
        XCTAssertTrue(element(AccessibilityID.MorphOffer.root).waitForExistence(timeout: 5))

        tapAny(AccessibilityID.MorphOffer.buy)
        // No `nameConfirm` tap anywhere in this test - the purchase is the
        // confirm. If that regresses, the entry CTA is still on screen and this
        // fails rather than passing by way of a later tap.
        assertTankCreated()
    }

    /// A credit in hand makes the morph free, and the upsell is what says so:
    /// telling somebody who has already paid that a subscription would have made
    /// it free buries the thing they came back to apply.
    func testACreditInHandHidesTheSubscriptionPitch() {
        launch(onboardingSeen: true, morphCredit: true)
        walkToNaming(speciesID: "betta")

        tapAny(AccessibilityID.CreateTank.morphRow)
        XCTAssertTrue(element(AccessibilityID.MorphOffer.root).waitForExistence(timeout: 5))

        XCTAssertTrue(element(AccessibilityID.MorphOffer.buy).waitForExistence(timeout: 5),
                      "A free morph still needs a CTA to apply it")
        XCTAssertFalse(element(AccessibilityID.MorphOffer.upsell).exists,
                       "The subscription pitch must not show to someone who already paid")
    }

    /// Subscribing from the sheet's own pitch applies the morph and closes both
    /// layers. The paywall opens *over* the sheet rather than replacing it, so
    /// this is the one entry point where two presentations have to unwind in
    /// order - and the yes the user gave on the paywall is the same yes the Buy
    /// button is, so returning them to a CTA would be asking somebody who just
    /// paid for a year to confirm what they paid for.
    func testSubscribingFromTheMorphPitchAppliesTheMorph() {
        launch(onboardingSeen: true)
        walkToNaming(speciesID: "betta")

        tapAny(AccessibilityID.CreateTank.morphRow)
        XCTAssertTrue(element(AccessibilityID.MorphOffer.root).waitForExistence(timeout: 5))
        XCTAssertTrue(element(AccessibilityID.MorphOffer.upsell).waitForExistence(timeout: 5),
                      "A free user who would be charged must be told premium makes it free")

        tapAny(AccessibilityID.MorphOffer.upsell)
        XCTAssertTrue(element(AccessibilityID.Paywall.root).waitForExistence(timeout: 5),
                      "The pitch did not open the paywall over the sheet")

        tapButton(AccessibilityID.Paywall.subscribe)

        // The free-tier mock sleeps a second inside `purchase` before publishing
        // the entitlement, so these wait well past the default.
        XCTAssertTrue(element(AccessibilityID.Paywall.root).waitForNonExistence(timeout: 10),
                      "A successful purchase must dismiss the paywall")
        XCTAssertTrue(element(AccessibilityID.MorphOffer.root).waitForNonExistence(timeout: 10),
                      "Subscribing applies the selected morph, so the sheet closes with it")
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
        launch(onboardingSeen: true, seedActiveTank: true, morphCredit: true)

        tapAny(AccessibilityID.Tank.morphButton)
        let sheet = element(AccessibilityID.MorphOffer.root)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))

        tapAny(AccessibilityID.MorphOffer.buy)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "Applying did not dismiss the sheet")
        // Still a running tank, so the button is still there to change it again.
        XCTAssertTrue(element(AccessibilityID.Tank.morphButton).waitForExistence(timeout: 5),
                      "The tank did not survive applying a morph to it")
    }

    /// The way back. A morph is bought to be *changed* mid-tank, so being unable
    /// to change it back to the creature you started with left $0.99 buying a
    /// colour you were stuck with for the rest of a fortnight-long tank.
    func testAMorphCanBeTakenBackOffAfterItHasBeenBought() {
        launch(onboardingSeen: true, seedActiveTank: true, morphCredit: true)

        tapAny(AccessibilityID.Tank.morphButton)
        let sheet = element(AccessibilityID.MorphOffer.root)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))

        // Nothing bought yet, so the strip offers no way back - the creature
        // already is canonical, and the dismiss button says so in words.
        XCTAssertFalse(element(AccessibilityID.MorphOffer.option(nil)).exists,
                       "the way back must not be offered before there is one to take")
        tapAny(AccessibilityID.MorphOffer.buy)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))

        // Now it is on the creature, so the strip carries the species' own
        // colouring and applying it puts the creature back.
        tapAny(AccessibilityID.Tank.morphButton)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        let canonical = element(AccessibilityID.MorphOffer.option(nil))
        XCTAssertTrue(canonical.waitForExistence(timeout: 5),
                      "a bought morph has to be reversible")
        tapAny(AccessibilityID.MorphOffer.option(nil))
        tapAny(AccessibilityID.MorphOffer.buy)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "reverting did not dismiss the sheet")

        // And the tank is still running, so the morph can go straight back on -
        // the record of what was paid for outlives the colour it bought.
        tapAny(AccessibilityID.Tank.morphButton)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        XCTAssertTrue(element(AccessibilityID.MorphOffer.option(nil)).waitForExistence(timeout: 5))
    }

    // MARK: - The unpriced sheet

    /// The CTA used to have a branch for "free" and one for "priced" and none
    /// for a chargeable sheet that has no price yet, so this state rendered no
    /// button and no explanation. A product not yet live in App Store Connect
    /// looks exactly like this, which is the case most likely to greet the first
    /// users on launch day.
    func testAPriceThatWillNotLoadOffersARetryRatherThanAnEmptySheet() {
        launch(onboardingSeen: true, failingMorphPrice: true)
        walkToNaming(speciesID: "betta")

        // The naming row hides itself when it cannot price the morph, so the
        // button is the surface that has to cope. Confirm the tank, then reach
        // the sheet the way an existing user does.
        XCTAssertFalse(element(AccessibilityID.CreateTank.morphRow).exists,
                       "An unpriceable morph must not be offered as a row")
        tapButton(AccessibilityID.CreateTank.nameConfirm)
        assertTankCreated()

        tapAny(AccessibilityID.Tank.morphButton)
        let sheet = element(AccessibilityID.MorphOffer.root)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))

        let retry = element(AccessibilityID.MorphOffer.retryPrice)
        XCTAssertTrue(retry.waitForExistence(timeout: 5),
                      "An unpriced sheet must say so rather than showing nothing")
        XCTAssertFalse(element(AccessibilityID.MorphOffer.buy).exists,
                       "There is nothing to buy at a price we could not load")

        tapAny(AccessibilityID.MorphOffer.retryPrice)
        XCTAssertTrue(retry.waitForExistence(timeout: 5),
                      "The retry stays while the fetch keeps failing")
        XCTAssertTrue(sheet.exists, "A price that will not load must not dismiss the sheet")
    }

    // MARK: - Helpers

    /// Freshwater, default journey, named species, stopping at the naming step.
    /// A local copy rather than a shared one: `CreateTankUITests` keeps its
    /// equivalent private, and this suite only ever needs the free theme.
    private func walkToNaming(speciesID: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        tapButton(AccessibilityID.CreateTank.entry)
        tapButton(AccessibilityID.CreateTank.theme(.freshwater))
        tapButton(AccessibilityID.CreateTank.themeContinue)
        tapButton(AccessibilityID.CreateTank.journeyContinue)
        tapButton(AccessibilityID.CreateTank.species(speciesID))
        tapButton(AccessibilityID.CreateTank.speciesContinue)
        XCTAssertTrue(app.textFields[AccessibilityID.CreateTank.nameField].waitForExistence(timeout: 5),
                      "Name field not shown", file: file, line: line)
    }

    /// The empty-state entry CTA disappears once a tank exists.
    private func assertTankCreated(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            app.buttons[AccessibilityID.CreateTank.entry].waitForNonExistence(timeout: 5),
            "Tank was not created - entry CTA still present", file: file, line: line
        )
    }
}
