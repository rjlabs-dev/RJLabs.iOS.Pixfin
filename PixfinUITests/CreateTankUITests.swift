import Models
import SharedUI
import XCTest

/// End-to-end create-tank flows (XCUITest): each starts from the empty Tank (DEBUG tank-state
/// reset) and walks theme → journey → species → naming, asserting the tank is created. Premium
/// themes (Tropical Reef, Deep Sea) require a seeded entitlement; on the free tier they open
/// the paywall instead of advancing. Each picker step selects a non-default option.
final class CreateTankUITests: PixfinUITestCase {

    /// Freshwater is the free tier — no entitlement needed.
    func testCreateFreshwaterTank() {
        launch(onboardingSeen: true, resetTankState: true)
        createTank(theme: .freshwater, journeyID: "quiet-pond", speciesID: "betta")
    }

    /// Tropical Reef is premium — seed an entitlement so it's unlocked.
    func testCreateTropicalReefTank() {
        launch(onboardingSeen: true, resetTankState: true, premium: true)
        createTank(theme: .tropicalReef, journeyID: "sunset-reef", speciesID: "blue-tang")
    }

    /// Deep Sea is premium — seed an entitlement so it's unlocked.
    func testCreateDeepSeaTank() {
        launch(onboardingSeen: true, resetTankState: true, premium: true)
        createTank(theme: .deepSea, journeyID: "bioluminescent-drift", speciesID: "giant-squid")
    }

    /// Naming step auto-focuses the field, so the keyboard is up on open with no tap; clear the
    /// prefilled name, type a custom one, and confirm. The naming screen is a `ScrollView`, so
    /// `tapButton`'s scroll-into-view reaches Confirm even though the keyboard covers it.
    func testCreateTankWithCustomName() {
        launch(onboardingSeen: true, resetTankState: true)
        walkToNaming(theme: .freshwater, journeyID: "quiet-pond", speciesID: "betta")

        // The step auto-focuses the field → keyboard is up without any tap.
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5),
                      "Naming step did not auto-focus the field / raise the keyboard")
        clearAndType(app.textFields[AccessibilityID.CreateTank.nameField], "Sir Bubbles")

        tapButton(AccessibilityID.CreateTank.nameConfirm)
        assertTankCreated()
    }

    /// On the free tier, tapping a premium theme opens the paywall instead of advancing.
    func testPremiumThemeOpensPaywallOnFreeTier() {
        launch(onboardingSeen: true, resetTankState: true)  // free tier — no entitlement seeded
        tapButton(AccessibilityID.CreateTank.entry)
        tapButton(AccessibilityID.CreateTank.theme(.tropicalReef))

        let paywall = app.descendants(matching: .any)
            .matching(identifier: AccessibilityID.Paywall.root).firstMatch
        XCTAssertTrue(paywall.waitForExistence(timeout: 5),
                      "Paywall did not open for a premium theme on the free tier")
        XCTAssertFalse(app.buttons[AccessibilityID.CreateTank.journeyContinue].exists,
                       "Should not have advanced past the theme step")
    }

    /// Full paywall purchase flow: free tier → premium theme opens the paywall → Subscribe
    /// completes the purchase (in-process mock) → the paywall dismisses → the premium theme is
    /// now selectable and the flow advances. (The theme is not auto-selected post-purchase, so
    /// it's tapped again.)
    func testPaywallPurchaseUnlocksPremiumTheme() {
        launch(onboardingSeen: true, resetTankState: true, freeTierSubscription: true)
        tapButton(AccessibilityID.CreateTank.entry)
        tapButton(AccessibilityID.CreateTank.theme(.tropicalReef))  // free tier → paywall

        let paywall = app.descendants(matching: .any)
            .matching(identifier: AccessibilityID.Paywall.root).firstMatch
        XCTAssertTrue(paywall.waitForExistence(timeout: 5), "Paywall did not open")

        // Purchase the default (yearly) plan — the mock completes it in-process and publishes a
        // premium entitlement, so TankFeature dismisses the sheet.
        tapButton(AccessibilityID.Paywall.subscribe)
        XCTAssertTrue(paywall.waitForNonExistence(timeout: 10),
                      "Paywall did not dismiss after a successful purchase")

        // Premium is unlocked: the theme now selects (no paywall) and the flow advances.
        tapButton(AccessibilityID.CreateTank.theme(.tropicalReef))
        tapButton(AccessibilityID.CreateTank.themeContinue)
        XCTAssertTrue(app.buttons[AccessibilityID.CreateTank.journeyContinue].waitForExistence(timeout: 5),
                      "Premium theme not unlocked after purchase — did not reach the journey step")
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
