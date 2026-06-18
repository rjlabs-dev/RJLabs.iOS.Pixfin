import Models
import SharedUI
import XCTest

/// End-to-end paywall flows (XCUITest). The paywall is a `@Presents` sheet on `TankFeature`,
/// reached from the create-tank theme step: on the free tier, tapping a premium theme
/// (Tropical Reef) opens the paywall instead of advancing. Each test starts from the empty Tank
/// (DEBUG tank-state reset) and uses an in-process subscription mock so the purchase / restore
/// outcome is deterministic (no system StoreKit sheet) — see the `*SubscriptionMock` launch flags.
final class PaywallUITests: PixfinUITestCase {

    /// Tapping Close dismisses the paywall, and because no purchase happened the premium theme
    /// stays gated — re-tapping it re-opens the paywall.
    func testCloseDismissesPaywallAndPremiumThemeStaysGated() {
        let paywall = reachPaywall(freeTierSubscription: true)

        tapButton(AccessibilityID.Paywall.close)
        XCTAssertTrue(paywall.waitForNonExistence(timeout: 5),
                      "Paywall did not dismiss when Close was tapped")

        // Still free → the premium theme re-opens the paywall rather than advancing.
        tapButton(AccessibilityID.CreateTank.theme(.tropicalReef))
        XCTAssertTrue(paywallRoot().waitForExistence(timeout: 5),
                      "Premium theme should stay gated after dismissing the paywall without purchasing")
    }

    /// Default selection is Yearly; selecting Monthly moves the selection trait off Yearly and
    /// changes the Subscribe CTA label.
    func testSelectingMonthlyPlanSelectsItAndChangesCTA() {
        assertSelecting(.monthly)
    }

    /// Same as Monthly, for the one-time Lifetime card lower on the sheet.
    func testSelectingLifetimePlanSelectsItAndChangesCTA() {
        assertSelecting(.lifetime)
    }

    /// "Restore Purchases" recovers a premium entitlement (in-process mock) → the paywall
    /// dismisses and the premium theme is unlocked (the flow now advances past the theme step).
    func testRestorePurchasesSuccessUnlocksPremiumTheme() {
        let paywall = reachPaywall(restorePremium: true)

        tapButton(AccessibilityID.Paywall.restore)
        XCTAssertTrue(paywall.waitForNonExistence(timeout: 10),
                      "Paywall did not dismiss after a successful restore")

        // Premium unlocked: the theme selects and the flow advances to the journey step.
        tapButton(AccessibilityID.CreateTank.theme(.tropicalReef))
        tapButton(AccessibilityID.CreateTank.themeContinue)
        XCTAssertTrue(app.buttons[AccessibilityID.CreateTank.journeyContinue].waitForExistence(timeout: 5),
                      "Premium theme not unlocked after restore — did not reach the journey step")
    }

    /// A failed purchase surfaces the error message and leaves the paywall presented (no dismiss).
    func testPurchaseFailureShowsErrorAndKeepsPaywall() {
        let paywall = reachPaywall(failingPurchase: true)

        tapButton(AccessibilityID.Paywall.subscribe)
        XCTAssertTrue(app.staticTexts[AccessibilityID.Paywall.errorMessage].waitForExistence(timeout: 10),
                      "A failed purchase did not surface its error message")
        XCTAssertTrue(paywall.exists, "Paywall should stay presented after a failed purchase")
    }

    /// A failed StoreKit price fetch surfaces the tap-to-retry control; tapping it re-fetches and
    /// — because the mock keeps failing — the control returns, with the paywall never dismissed by
    /// a price-load error. (Recovery on a *succeeding* re-fetch is covered by the reducer test;
    /// an XCUITest can't reliably script "fail the load, succeed the retry" because the paywall's
    /// load effect may run more than once.) Queried type-agnostically via `element`/`tapAny`: the
    /// control is an icon+text `Label` button that doesn't reliably surface under `app.buttons`.
    func testPriceLoadFailureSurfacesRetryControl() {
        let paywall = reachPaywall(failingProductLoad: true)

        let retry = element(AccessibilityID.Paywall.retryPrices)
        XCTAssertTrue(retry.waitForExistence(timeout: 5),
                      "A failed price fetch did not surface the retry control")

        tapAny(AccessibilityID.Paywall.retryPrices)
        XCTAssertTrue(retry.waitForExistence(timeout: 5),
                      "Retry control should remain available after a still-failing retry")
        XCTAssertTrue(paywall.exists, "Paywall should stay presented through a price-load failure")
    }

    /// The footer "Terms of Use" link pushes the native legal screen; the nav-bar back button pops
    /// it and the paywall stays presented.
    func testTermsLinkOpensAndDismissesLegalScreen() {
        assertLegalLinkOpensAndDismisses(AccessibilityID.Paywall.terms)
    }

    /// The footer "Privacy Policy" link pushes the native legal screen; the nav-bar back button pops
    /// it and the paywall stays presented.
    func testPrivacyLinkOpensAndDismissesLegalScreen() {
        assertLegalLinkOpensAndDismisses(AccessibilityID.Paywall.privacy)
    }

    // MARK: - Helpers

    /// Asserts that tapping `plan`'s card selects it (the `.isSelected` trait moves off the
    /// default Yearly) and changes the Subscribe CTA label. The full plan list lives in a plain
    /// (non-lazy) `VStack`, so every card and the Subscribe button are in the accessibility tree
    /// from the start — `.isSelected` and `.label` read without scrolling; `tapButton` scrolls
    /// the target card into view to tap it.
    private func assertSelecting(_ plan: SubscriptionPlan,
                                 file: StaticString = #filePath, line: UInt = #line) {
        reachPaywall(freeTierSubscription: true, file: file, line: line)

        let yearly = app.buttons[AccessibilityID.Paywall.plan(.yearly)]
        let target = app.buttons[AccessibilityID.Paywall.plan(plan)]
        let subscribe = app.buttons[AccessibilityID.Paywall.subscribe]
        XCTAssertTrue(subscribe.waitForExistence(timeout: 5), "Subscribe CTA not found", file: file, line: line)

        // Default = Yearly.
        XCTAssertTrue(yearly.isSelected, "Yearly should be selected by default", file: file, line: line)
        XCTAssertFalse(target.isSelected, "\(plan) should not be selected by default", file: file, line: line)
        let yearlyCTA = subscribe.label
        XCTAssertFalse(yearlyCTA.isEmpty, "Subscribe CTA should be labeled", file: file, line: line)

        // Selecting the target plan moves the selection trait and changes the CTA label.
        tapButton(AccessibilityID.Paywall.plan(plan), file: file, line: line)
        XCTAssertTrue(target.isSelected, "\(plan) should be selected after tapping it", file: file, line: line)
        XCTAssertFalse(yearly.isSelected, "Yearly should deselect when \(plan) is chosen", file: file, line: line)
        XCTAssertNotEqual(subscribe.label, yearlyCTA,
                          "Subscribe CTA label should change with the selected plan", file: file, line: line)
    }

    /// Reaches the paywall, scrolls the footer link `id` into view and taps it, asserts the shared
    /// native legal screen (`Legal.root`) was pushed, then taps the nav-bar back button and asserts
    /// the legal screen popped while the paywall stayed presented. The paywall is a modal sheet, so
    /// the create-tank stack behind it is accessibility-hidden — the only navigation bar in the tree
    /// is the pushed legal screen's, so `tapBackButton` resolves its back chevron unambiguously.
    private func assertLegalLinkOpensAndDismisses(_ id: String,
                                                  file: StaticString = #filePath, line: UInt = #line) {
        let paywall = reachPaywall(freeTierSubscription: true, file: file, line: line)
        tapButton(id, file: file, line: line)

        let legal = element(AccessibilityID.Legal.root)
        XCTAssertTrue(legal.waitForExistence(timeout: 5),
                      "Footer legal link did not push the legal screen", file: file, line: line)

        tapBackButton(file: file, line: line)
        XCTAssertTrue(legal.waitForNonExistence(timeout: 5),
                      "Back button did not dismiss the legal screen", file: file, line: line)
        XCTAssertTrue(paywall.waitForExistence(timeout: 5),
                      "Paywall should stay presented after the legal screen is dismissed", file: file, line: line)
    }

    /// Launches free (empty Tank) and walks entry → premium theme so the paywall is presented.
    /// Pass exactly one subscription-mock flag to script the purchase / restore / price-load outcome.
    @discardableResult
    private func reachPaywall(freeTierSubscription: Bool = false,
                              restorePremium: Bool = false,
                              failingPurchase: Bool = false,
                              failingProductLoad: Bool = false,
                              file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launch(onboardingSeen: true,
               freeTierSubscription: freeTierSubscription,
               restorePremium: restorePremium,
               failingPurchase: failingPurchase,
               failingProductLoad: failingProductLoad)
        tapButton(AccessibilityID.CreateTank.entry, file: file, line: line)
        tapButton(AccessibilityID.CreateTank.theme(.tropicalReef), file: file, line: line)  // free → paywall
        let paywall = paywallRoot()
        XCTAssertTrue(paywall.waitForExistence(timeout: 5), "Paywall did not open", file: file, line: line)
        return paywall
    }

    /// The paywall root anchor is on the `ScrollView` (not a button), so match it across any
    /// element type — mirrors the gate check in `CreateTankUITests`.
    private func paywallRoot() -> XCUIElement {
        app.descendants(matching: .any)
            .matching(identifier: AccessibilityID.Paywall.root).firstMatch
    }
}
