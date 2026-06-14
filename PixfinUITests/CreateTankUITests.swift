import Models
import SharedUI
import XCTest

/// End-to-end create-tank flows (XCUITest): each starts from the empty Tank (DEBUG tank-state
/// reset) and walks theme → journey → species → naming, asserting the tank is created. Premium
/// themes (Tropical Reef, Deep Sea) require a seeded entitlement; on the free tier they open
/// the paywall instead of advancing.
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

    // MARK: - Helper

    /// Walks the full new-tank flow for `theme` (selecting `journeyID` + `speciesID`) and
    /// asserts the tank was created — the empty-state entry CTA disappears.
    private func createTank(theme: SpeciesTheme, journeyID: String, speciesID: String,
                            file: StaticString = #filePath, line: UInt = #line) {
        tapButton(AccessibilityID.CreateTank.entry)

        tapButton(AccessibilityID.CreateTank.theme(theme))
        tapButton(AccessibilityID.CreateTank.themeContinue)

        tapButton(AccessibilityID.CreateTank.journey(journeyID))
        tapButton(AccessibilityID.CreateTank.journeyContinue)

        tapButton(AccessibilityID.CreateTank.species(speciesID))
        tapButton(AccessibilityID.CreateTank.speciesContinue)

        let nameField = app.textFields[AccessibilityID.CreateTank.nameField]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5), "Name field not shown", file: file, line: line)
        tapButton(AccessibilityID.CreateTank.nameConfirm)

        XCTAssertTrue(
            app.buttons[AccessibilityID.CreateTank.entry].waitForNonExistence(timeout: 5),
            "Tank was not created — entry CTA still present", file: file, line: line
        )
    }
}
