import Models
import SharedUI
import XCTest

/// End-to-end create-tank flows (XCUITest): each starts from the empty Tank (every UI-test launch
/// resets to a clean slate) and walks theme → journey → species → naming, asserting the tank is
/// created. Premium
/// themes (Tropical Reef, Deep Sea) require a seeded entitlement; on the free tier they open
/// the paywall instead of advancing. Each picker step selects a non-default option.
final class CreateTankUITests: PixfinUITestCase {

    /// Freshwater is the free tier - but starting a tank is a premium act under
    /// the hard paywall, so this is a subscriber's Freshwater tank. `launch`
    /// defaults to a subscription for that reason.
    func testCreateFreshwaterTank() {
        launch(onboardingSeen: true)
        createTank(theme: .freshwater, journeyID: "quiet-pond", speciesID: "betta")
    }

    func testCreateTropicalReefTank() {
        launch(onboardingSeen: true)
        createTank(theme: .tropicalReef, journeyID: "sunset-reef", speciesID: "blue-tang")
    }

    func testCreateDeepSeaTank() {
        launch(onboardingSeen: true)
        createTank(theme: .deepSea, journeyID: "bioluminescent-drift", speciesID: "giant-squid")
    }

    /// Naming step auto-focuses the field, so the keyboard is up on open with no tap; clear the
    /// prefilled name, type a custom one, and confirm. The naming screen is a `ScrollView`, so
    /// `tapButton`'s scroll-into-view reaches Confirm even though the keyboard covers it.
    func testCreateTankWithCustomName() {
        launch(onboardingSeen: true)
        walkToNaming(theme: .freshwater, journeyID: "quiet-pond", speciesID: "betta")

        // The step auto-focuses the field → keyboard is up without any tap.
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5),
                      "Naming step did not auto-focus the field / raise the keyboard")
        clearAndType(app.textFields[AccessibilityID.CreateTank.nameField], "Sir Bubbles")

        tapButton(AccessibilityID.CreateTank.nameConfirm)
        assertTankCreated()
    }

    /// The name field refuses input past the cap, and the counter says so.
    ///
    /// The reducer tests prove the clamp; this proves the *field* honours it end to end -
    /// which is the thing a user actually experiences, and the thing a view-layer change
    /// (a `formatter`, a stray second binding) could silently break without failing a
    /// TestStore assertion.
    func testNameFieldStopsAtTheCharacterLimit() {
        launch(onboardingSeen: true)
        walkToNaming(theme: .freshwater, journeyID: "quiet-pond", speciesID: "betta")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5),
                      "Naming step did not auto-focus the field / raise the keyboard")

        let limit = Tank.companionNameMaxLength
        let field = app.textFields[AccessibilityID.CreateTank.nameField]
        // Deliberately well past the cap, and one character per keystroke, so this
        // exercises typing rather than a paste - the reducer bounds both, but only
        // typing is what "you cannot type more than 32" is about.
        clearAndType(field, String(repeating: "a", count: limit + 12))

        let value = (field.value as? String) ?? ""
        XCTAssertEqual(value.count, limit,
                       "Field accepted \(value.count) characters, expected it to stop at \(limit)")

        // And the counter is on screen saying why the keyboard went quiet. Its label is the
        // spoken form ("32 of 32 characters"), so assert it carries both numbers rather than
        // matching the visible "32/32" ratio, which is not what the a11y layer exposes.
        let counter = element(AccessibilityID.Common.characterCount)
        XCTAssertTrue(counter.waitForExistence(timeout: 5), "Character counter missing")
        XCTAssertTrue(counter.label.contains("\(limit)"),
                      "Counter label '\(counter.label)' does not mention the limit")
    }


    /// The flow is premium-only now, and this is where the hard paywall says so:
    /// "Create your first tank" from a free user opens the gate instead of the
    /// theme step. Requirement 1.2 is the same tap on a finished tank.
    ///
    /// The two cases this replaces were a locked *theme* opening the paywall and
    /// buying from it. Neither is reachable: a free user never sees the theme
    /// step, and a subscriber has every biome.
    func testStartingATankOnTheFreeTierOpensTheGate() {
        launch(onboardingSeen: true, premium: false)
        // The gate is already up at launch - a free user with no tank never sees
        // the empty state for long - so this waits on the paywall rather than
        // tapping the CTA behind it.
        // `Paywall.guided`, not `.root`: the gate seats the guided pager, and
        // `.root` is the standard sheet's scroll view, which no entry point
        // constructs any more.
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 10),
                      "A free user with no tank should be behind the hard paywall")
        XCTAssertFalse(app.buttons[AccessibilityID.CreateTank.themeContinue].exists,
                       "The new-tank flow must not be reachable past the gate")
    }

    /// Naming starts the tank, and nothing is presented over it.
    func testTankCreationPresentsNoPaywall() {
        launch(onboardingSeen: true)
        walkToNaming(theme: .freshwater, journeyID: "quiet-pond", speciesID: "betta")
        tapButton(AccessibilityID.CreateTank.nameConfirm)

        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 5))
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "Nothing is sold to somebody who has just started a tank")
        assertTankCreated()
    }

    // MARK: - Helpers

    /// Walks entry → theme → journey → species (selecting `journeyID` + `speciesID`), leaving the
    /// naming step showing.
    private func walkToNaming(theme: SpeciesTheme, journeyID: String, speciesID: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        tapButton(AccessibilityID.CreateTank.entry)
        tapButton(AccessibilityID.CreateTank.theme(theme))
        tapButton(AccessibilityID.CreateTank.themeContinue)
        tapButton(AccessibilityID.CreateTank.journey(journeyID))
        tapButton(AccessibilityID.CreateTank.journeyContinue)
        tapButton(AccessibilityID.CreateTank.species(speciesID))
        tapButton(AccessibilityID.CreateTank.speciesContinue)
        XCTAssertTrue(app.textFields[AccessibilityID.CreateTank.nameField].waitForExistence(timeout: 5),
                      "Name field not shown", file: file, line: line)
    }

    /// Walks the full flow and confirms with the prefilled name, then asserts creation.
    private func createTank(theme: SpeciesTheme, journeyID: String, speciesID: String,
                            file: StaticString = #filePath, line: UInt = #line) {
        walkToNaming(theme: theme, journeyID: journeyID, speciesID: speciesID, file: file, line: line)
        tapButton(AccessibilityID.CreateTank.nameConfirm)
        assertTankCreated(file: file, line: line)
    }

    /// The empty-state entry CTA disappears once a tank exists.
    private func assertTankCreated(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            app.buttons[AccessibilityID.CreateTank.entry].waitForNonExistence(timeout: 5),
            "Tank was not created — entry CTA still present", file: file, line: line
        )
    }
}
