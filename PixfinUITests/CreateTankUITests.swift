import Models
import SharedUI
import XCTest

/// End-to-end create-tank flows (XCUITest): each starts on the flow's theme step - with no tank,
/// that step *is* the Tank tab's root, and every UI-test launch resets to a clean slate - then
/// walks theme → journey → species → naming, asserting the tank is created. Premium
/// themes (Tropical Reef, Deep Sea) require a seeded entitlement; on the free tier they open
/// the paywall instead of advancing. Each picker step selects a non-default option: no step
/// preselects anything any more, so every one of them has to be chosen before Continue advances.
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

    /// **Continue with nothing chosen asks for a choice rather than doing nothing.** None of
    /// the three picker steps preselects any more, so this is the state every user starts in
    /// - and since the Continue buttons stopped being `.disabled`, the line is the only thing
    /// standing between the user and a control that appears not to work.
    ///
    /// The theme step, because it is the tab's root with no tank, so this costs no navigation
    /// at all. Its two siblings raise the same shared label from the same flag; a species-step
    /// version would need the full walk to reach the same assertion.
    func testContinueWithNoThemeChosenAsksForOne() {
        launch(onboardingSeen: true)
        XCTAssertTrue(element(AccessibilityID.CreateTank.themeRoot).waitForExistence(timeout: 5),
                      "Theme step not showing")
        XCTAssertFalse(element(AccessibilityID.CreateTank.themeValidation).exists,
                       "The line must not be up before Continue has refused anything")

        tapButton(AccessibilityID.CreateTank.themeContinue)

        XCTAssertTrue(element(AccessibilityID.CreateTank.themeValidation).waitForExistence(timeout: 5),
                      "Continue with no theme chosen should say what it is waiting for")
        // And it did not advance: the scene step's Continue would be here if it had.
        XCTAssertFalse(app.buttons[AccessibilityID.CreateTank.journeyContinue].exists,
                       "A refused Continue must not push the next step")

        // Choosing answers it.
        tapButton(AccessibilityID.CreateTank.theme(.freshwater))
        XCTAssertTrue(element(AccessibilityID.CreateTank.themeValidation).waitForNonExistence(timeout: 5),
                      "Choosing a theme should clear the line")
    }

    /// Naming step auto-focuses the field, so the keyboard is up on open with no tap; type a name
    /// into the empty field and confirm. The naming screen is a `ScrollView`, so `tapButton`'s
    /// scroll-into-view reaches Confirm even though the keyboard covers it.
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

    /// **Start tank with no name asks for one rather than doing nothing.** The field opens empty,
    /// with the creature's suggested name only as its placeholder, so this is one tap from where
    /// every user starts - and Start tank is live, as the pickers' Continue is, so the line is
    /// what stands between the user and a button that appears not to work.
    func testStartTankWithNoNameAsksForOne() {
        launch(onboardingSeen: true)
        walkToNaming(theme: .freshwater, journeyID: "quiet-pond", speciesID: "betta")
        XCTAssertFalse(element(AccessibilityID.CreateTank.nameValidation).exists,
                       "The line must not be up before Start tank has refused anything")

        tapButton(AccessibilityID.CreateTank.nameConfirm)

        XCTAssertTrue(element(AccessibilityID.CreateTank.nameValidation).waitForExistence(timeout: 5),
                      "Start tank with no name should say what it is waiting for")
        XCTAssertFalse(element(AccessibilityID.Tank.root).exists, "A refused Start tank must not start a tank")

        // Typing a name answers it.
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "The keyboard should be up to answer it")
        app.textFields[AccessibilityID.CreateTank.nameField].typeText("Lucky")
        XCTAssertTrue(element(AccessibilityID.CreateTank.nameValidation).waitForNonExistence(timeout: 5),
                      "Typing a name should clear the line")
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


    /// A free user with no tank, who has spent their free tanks and already named a new one and
    /// stopped at the paywall, meets the gate at launch rather than the theme step the tab
    /// would otherwise be rooted on.
    func testStartingATankOnTheFreeTierOpensTheGate() {
        // The free tanks spent, and a tank kept at the naming confirm: a launch shuts the gate
        // only on that.
        launch(onboardingSeen: true, premium: false, freeTanksSpent: true, newTankKept: true)
        // The gate is already up at launch - the tab's theme step is behind the
        // cover rather than in front of it - so this waits on the paywall
        // rather than walking anything.
        // `Paywall.guided`, not `.root`: the gate seats the guided flow, and
        // `.root` is the standard sheet's scroll view, which no entry point
        // constructs any more.
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 10),
                      "A free user with no tank should be behind the hard paywall")
        // `isHittable`, not `exists` - the same predicate the other two gate assertions use
        // (`OnboardingUITests`, `PaywallUITests`). It used to be safe to ask whether the flow's
        // Continue button existed at all, because a free user with no tank got the empty state
        // and the theme step was never built. That step is the tab's root now, and while it
        // happens to be withheld from the hierarchy under the cover as well, "unreachable" is
        // the thing this test actually means - and the one that stays true if the mount rule
        // ever changes.
        XCTAssertFalse(app.buttons[AccessibilityID.CreateTank.themeContinue].isHittable,
                       "The new-tank flow must not be reachable past the gate")
    }

    /// A free user past their free tanks who never named the next one opens the app as they
    /// left it: no gate at launch, the theme step in front, and the door waits for the naming
    /// confirm.
    func testALaunchWithNothingNamedOpensTheFlowNotTheGate() {
        launch(onboardingSeen: true, premium: false, freeTanksSpent: true)
        XCTAssertTrue(element(AccessibilityID.CreateTank.themeRoot).waitForExistence(timeout: 10),
                      "With nothing named, a launch should open on the new-tank flow")
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "A launch shuts the gate only on a tank kept at the naming confirm")
    }

    /// Naming starts the tank, and nothing is presented over it.
    func testTankCreationPresentsNoPaywall() {
        launch(onboardingSeen: true)
        walkToNaming(theme: .freshwater, journeyID: "quiet-pond", speciesID: "betta")
        typeName("Lucky")
        tapButton(AccessibilityID.CreateTank.nameConfirm)

        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 5))
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "Nothing is sold to somebody who has just started a tank")
        assertTankCreated()
    }

    // MARK: - Helpers

    /// Walks theme → journey → species (selecting `journeyID` + `speciesID`), leaving the
    /// naming step showing.
    ///
    /// It opens *on* the theme step rather than tapping into it: with no tank, that step is the
    /// Tank tab's root, so waiting for its anchor is what the entry CTA's tap used to do here.
    private func walkToNaming(theme: SpeciesTheme, journeyID: String, speciesID: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(AccessibilityID.CreateTank.themeRoot).waitForExistence(timeout: 5),
                      "Theme step not showing", file: file, line: line)
        tapButton(AccessibilityID.CreateTank.theme(theme))
        tapButton(AccessibilityID.CreateTank.themeContinue)
        tapButton(AccessibilityID.CreateTank.journey(journeyID))
        tapButton(AccessibilityID.CreateTank.journeyContinue)
        tapButton(AccessibilityID.CreateTank.species(speciesID))
        tapButton(AccessibilityID.CreateTank.speciesContinue)
        XCTAssertTrue(app.textFields[AccessibilityID.CreateTank.nameField].waitForExistence(timeout: 5),
                      "Name field not shown", file: file, line: line)
    }

    /// Walks the full flow, names the creature and confirms, then asserts creation.
    private func createTank(theme: SpeciesTheme, journeyID: String, speciesID: String,
                            file: StaticString = #filePath, line: UInt = #line) {
        walkToNaming(theme: theme, journeyID: journeyID, speciesID: speciesID, file: file, line: line)
        typeName("Pip", file: file, line: line)
        tapButton(AccessibilityID.CreateTank.nameConfirm)
        assertTankCreated(file: file, line: line)
    }

    /// Types `name` into the naming step's field, which opens empty - its suggestion is only a
    /// placeholder - once the keyboard the step raises on arrival is up.
    private func typeName(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5),
                      "Naming step did not auto-focus the field / raise the keyboard", file: file, line: line)
        clearAndType(app.textFields[AccessibilityID.CreateTank.nameField], name)
    }

    /// The tank is up once the flow confirms: the tab's root switches from the theme step to the
    /// tank itself, so the tank's own anchor is the positive assertion. (It used to be the entry
    /// CTA's disappearance, which is no longer a thing that can happen.)
    private func assertTankCreated(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            element(AccessibilityID.Tank.root).waitForExistence(timeout: 5),
            "Tank was not created - the active tank never appeared", file: file, line: line
        )
    }
}
