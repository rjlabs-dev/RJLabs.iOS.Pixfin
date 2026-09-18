import Models
import SharedUI
import XCTest

/// Runs each scenario against the regular paywall from a locked theme and the
/// guided paywall from Settings. Every presentation gets a fresh app launch and
/// an in-process subscription mock; no scenario depends on StoreKit dialogs.
///
/// **The sheet's layout is load-bearing for several of these.** Prices sit at the
/// top, restore directly under them, the benefit list below that, and the purchase
/// CTA is pinned *outside* the scroll view - so `subscribe`, `relief`,
/// `errorMessage` and the recovery card are on screen whatever the scroll position
/// is, while `terms` and `privacy` are at the far end of the content. Both
/// presentations draw the same thing; the guided one just reaches it on page three.
final class PaywallUITests: PixfinUITestCase {

    func testCloseDismissesPaywallAndFreeAccessStaysGated() {
        forEachPresentation { presentation in
            let paywall = reachPaywall(presentation)
            tapButton(AccessibilityID.Paywall.close)
            XCTAssertTrue(paywall.waitForNonExistence(timeout: 5))
            // Both entry points must still offer premium after closing without buying.
            presentPaywall(presentation)
        }
    }

    /// Yearly and Monthly share the benefits CTA; only the trial/commitment line changes.
    func testSelectingMonthlyPlanUpdatesSelectionAndRelief() {
        forEachPresentation { assertSelecting(.monthly, presentation: $0) }
    }

    func testSelectingLifetimePlanSelectsItAndChangesCTA() {
        forEachPresentation { assertSelecting(.lifetime, presentation: $0) }
    }

    func testRestorePurchasesSuccessUnlocksPremiumTheme() {
        forEachPresentation { presentation in
            let paywall = reachPaywall(presentation, scenario: .restorePremium)
            tapPaywallButton(AccessibilityID.Paywall.restore)
            XCTAssertTrue(paywall.waitForNonExistence(timeout: 10),
                          "Paywall did not dismiss after a successful restore")
            assertPremiumThemeUnlocked(presentation)
        }
    }

    func testPurchaseFailureShowsErrorAndKeepsPaywall() {
        forEachPresentation { presentation in
            let paywall = reachPaywall(presentation, scenario: .failingPurchase)
            tapPaywallButton(AccessibilityID.Paywall.subscribe)
            assertPurchaseError(paywall)
            XCTAssertFalse(element(AccessibilityID.Paywall.recovery).exists,
                           "A generic purchase failure must not offer monthly recovery")
        }
    }

    func testPriceLoadFailureSurfacesRetryControl() {
        forEachPresentation { presentation in
            let paywall = reachPaywall(presentation, scenario: .failingProductLoad)
            let retry = element(AccessibilityID.Paywall.retryPrices)
            XCTAssertTrue(retry.waitForExistence(timeout: 5), "Price retry control missing")
            tapAny(AccessibilityID.Paywall.retryPrices)
            XCTAssertTrue(retry.waitForExistence(timeout: 5),
                          "Retry should remain available when the price fetch keeps failing")
            XCTAssertTrue(paywall.exists, "A price-load failure must not dismiss the paywall")
        }
    }

    func testTermsLinkOpensAndDismissesLegalScreen() {
        forEachPresentation {
            assertLegalLinkOpensAndDismisses(AccessibilityID.Paywall.terms, presentation: $0)
        }
    }

    func testPrivacyLinkOpensAndDismissesLegalScreen() {
        forEachPresentation {
            assertLegalLinkOpensAndDismisses(AccessibilityID.Paywall.privacy, presentation: $0)
        }
    }

    /// Cancelling yearly shows "Not ready for a whole year?". Accepting must
    /// actually buy Monthly: this mock succeeds only for a monthly purchase.
    func testYearlyCancellationOffersMonthlyAndAcceptanceUnlocksPremium() {
        forEachPresentation { presentation in
            let paywall = reachPaywall(presentation, scenario: .recoveryPurchase)
            assertYearlyCancellationShowsRecovery(paywall)
            tapPaywallButton(AccessibilityID.Paywall.recoveryAccept)
            XCTAssertTrue(paywall.waitForNonExistence(timeout: 10),
                          "Accepting the offer should purchase Monthly and dismiss the paywall")
            assertPremiumThemeUnlocked(presentation)
        }
    }

    /// Cancelling the recovery purchase leaves Monthly selected and does not
    /// repeat the pitch, even if the user switches back to Yearly and cancels again.
    func testRecoveryPurchaseCancellationKeepsPaywallAndOfferAppearsOnlyOnce() {
        forEachPresentation { presentation in
            let paywall = reachPaywall(presentation, scenario: .cancelledPurchase)
            assertYearlyCancellationShowsRecovery(paywall)
            tapPaywallButton(AccessibilityID.Paywall.recoveryAccept)
            assertPurchaseError(paywall)
            assertSelected(.monthly)
            XCTAssertFalse(app.buttons[AccessibilityID.Paywall.plan(.yearly)].isSelected)
            XCTAssertFalse(element(AccessibilityID.Paywall.recovery).exists,
                           "Cancelling Monthly must not repeat the recovery offer")

            tapPaywallButton(AccessibilityID.Paywall.plan(.yearly))
            assertSelected(.yearly)
            tapPaywallButton(AccessibilityID.Paywall.subscribe)
            assertPurchaseError(paywall)
            XCTAssertFalse(element(AccessibilityID.Paywall.recovery).exists,
                           "A second yearly cancellation must not repeat the offer")
        }
    }

    func testRecoveryOfferCanBeClosedWithoutUnlockingPremium() {
        forEachPresentation { presentation in
            let paywall = reachPaywall(presentation, scenario: .cancelledPurchase)
            assertYearlyCancellationShowsRecovery(paywall)
            tapButton(AccessibilityID.Paywall.close)
            XCTAssertTrue(paywall.waitForNonExistence(timeout: 5),
                          "Close must remain available while the recovery offer is shown")
            presentPaywall(presentation)
        }
    }

    func testSelectingAnotherPlanDismissesRecoveryOffer() {
        forEachPresentation { presentation in
            let paywall = reachPaywall(presentation, scenario: .cancelledPurchase)
            assertYearlyCancellationShowsRecovery(paywall)
            tapPaywallButton(AccessibilityID.Paywall.plan(.lifetime))
            assertSelected(.lifetime)
            XCTAssertTrue(element(AccessibilityID.Paywall.recovery).waitForNonExistence(timeout: 5),
                          "Selecting a plan manually should dismiss the recovery offer")
            XCTAssertTrue(paywall.exists)
        }
    }

    func testMonthlyAndLifetimeCancellationsDoNotOfferRecovery() {
        forEachPresentation { presentation in
            for plan in [SubscriptionPlan.monthly, .lifetime] {
                XCTContext.runActivity(named: "Cancel \(plan)") { _ in
                    let paywall = reachPaywall(presentation, scenario: .cancelledPurchase)
                    tapPaywallButton(AccessibilityID.Paywall.plan(plan))
                    tapPaywallButton(AccessibilityID.Paywall.subscribe)
                    assertPurchaseError(paywall)
                    XCTAssertFalse(element(AccessibilityID.Paywall.recovery).exists,
                                   "Only a yearly cancellation should offer monthly recovery")
                }
            }
        }
    }

    /// The reason the CTA moved out of the scroll view: it used to be parked at the
    /// end of a sheet most readers never reached. Hittable on arrival **and** still
    /// hittable at the far end of the content is the whole guarantee.
    func testPurchaseCTAStaysVisibleAtEveryScrollPosition() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            let subscribe = app.buttons[AccessibilityID.Paywall.subscribe]
            let relief = element(AccessibilityID.Paywall.relief)
            XCTAssertTrue(subscribe.isHittable,
                          "The purchase CTA must be tappable without scrolling")
            XCTAssertTrue(relief.isHittable, "Its relief line is pinned with it")

            // The footer is the far end of the scroll; getting there must not take the
            // CTA off screen, which is exactly what a non-pinned button would do.
            let privacy = app.buttons[AccessibilityID.Paywall.privacy]
            scrollIntoView(privacy)
            XCTAssertTrue(privacy.isHittable, "Could not reach the footer links")
            XCTAssertTrue(subscribe.isHittable,
                          "The CTA must stay on screen at the bottom of the sheet")
            XCTAssertTrue(relief.isHittable)
        }
    }

    /// Restore sits directly under the prices so a returning user does not read a
    /// pitch aimed at somebody who has never paid in order to find it. Apple wants
    /// the control prominent; above the fold is what makes that true here.
    func testRestoreIsReachableWithoutScrolling() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            XCTAssertTrue(app.buttons[AccessibilityID.Paywall.restore].isHittable,
                          "Restore should be above the fold, under the plan rows")
        }
    }

    /// The redeem link rides directly under Restore, so it is above the fold on both
    /// presentations for the same reason. Presence only: tapping opens Apple's
    /// redemption sheet, which can't be driven deterministically on the simulator.
    func testRedeemCodeIsReachableWithoutScrolling() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            XCTAssertTrue(app.buttons[AccessibilityID.Paywall.redeemCode].isHittable,
                          "Redeem should be above the fold, under Restore")
        }
    }

    /// Most people close the guided flow before its last page, and anyone holding a code
    /// is shown it, so the link is on the first page as well as under Restore.
    func testGuidedFirstPageOffersRedeemCode() {
        launch(onboardingSeen: true, freeTierSubscription: true)
        openTab(AccessibilityID.Tab.settings, label: "Settings", fallbackIndex: 2)
        tapButton(AccessibilityID.Settings.subscriptionRow)
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 5),
                      "Guided paywall did not open")

        let redeem = app.buttons[AccessibilityID.Paywall.guidedRedeemCode]
        XCTAssertTrue(redeem.waitForExistence(timeout: 5), "First page has no redeem link")
        XCTAssertTrue(redeem.isHittable, "The first page's redeem link should be on screen")
        // Still on the first page: the link must not have taken the reader past it.
        XCTAssertTrue(app.buttons[AccessibilityID.Paywall.guidedValueNext].isHittable)
    }

    /// All three plans are one stack now - Lifetime lost its "Prefer to pay once?"
    /// header - and Yearly is the pre-selected middle row.
    func testAllThreePlansAreOnOneStackWithYearlyPreselected() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            for plan in [SubscriptionPlan.monthly, .yearly, .lifetime] {
                let row = app.buttons[AccessibilityID.Paywall.plan(plan)]
                XCTAssertTrue(row.waitForExistence(timeout: 5), "\(plan) row missing")
                XCTAssertTrue(row.isHittable, "\(plan) should be above the fold with the others")
                // A digit rather than merely non-empty: the row's label is its title,
                // term and price combined, so a title alone would pass an emptiness
                // check while the price column was still the redacted skeleton.
                XCTAssertTrue(row.label.contains(where: \.isNumber),
                              "\(plan) should render a price, not a loading skeleton")
            }
            assertSelected(.yearly)
        }
    }

    /// The benefit list is the sheet's only answer to "what am I buying?", and it
    /// renders on both presentations - the guided flow's last page used to drop it.
    func testBenefitListRendersOnBothPresentations() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            let benefits = element(AccessibilityID.Paywall.benefits)
            XCTAssertTrue(benefits.waitForExistence(timeout: 5),
                          "The benefit list should follow the prices")
            scrollIntoView(benefits)
            XCTAssertTrue(benefits.isHittable, "Could not scroll to the benefit list")
        }
    }

    // MARK: - Assertions

    private func assertSelecting(_ plan: SubscriptionPlan, presentation: Presentation,
                                 file: StaticString = #filePath, line: UInt = #line) {
        reachPaywall(presentation, file: file, line: line)
        let yearly = app.buttons[AccessibilityID.Paywall.plan(.yearly)]
        let subscribe = app.buttons[AccessibilityID.Paywall.subscribe]
        let relief = element(AccessibilityID.Paywall.relief)
        XCTAssertTrue(subscribe.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(relief.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(yearly.isSelected, "Yearly should be selected by default", file: file, line: line)
        XCTAssertFalse(app.buttons[AccessibilityID.Paywall.plan(plan)].isSelected, file: file, line: line)
        let yearlyCTA = subscribe.label
        let yearlyRelief = relief.label
        XCTAssertFalse(yearlyCTA.isEmpty, file: file, line: line)
        XCTAssertFalse(yearlyRelief.isEmpty, file: file, line: line)

        tapPaywallButton(AccessibilityID.Paywall.plan(plan), file: file, line: line)
        assertSelected(plan, file: file, line: line)
        XCTAssertFalse(yearly.isSelected, file: file, line: line)
        assertLabelChanges(relief, from: yearlyRelief, file: file, line: line)
        XCTAssertFalse(relief.label.isEmpty, file: file, line: line)
        if plan == .monthly {
            XCTAssertEqual(subscribe.label, yearlyCTA,
                           "Monthly and Yearly share the recurring-plan benefits CTA", file: file, line: line)
        } else {
            assertLabelChanges(subscribe, from: yearlyCTA, file: file, line: line)
        }
    }

    private func assertYearlyCancellationShowsRecovery(_ paywall: XCUIElement,
                                                        file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(element(AccessibilityID.Paywall.recovery).exists,
                       "Recovery should not appear before a purchase cancellation", file: file, line: line)
        assertSelected(.yearly, file: file, line: line)
        let monthlyPriceLabel = app.buttons[AccessibilityID.Paywall.plan(.monthly)].label
        XCTAssertFalse(monthlyPriceLabel.isEmpty, file: file, line: line)
        tapPaywallButton(AccessibilityID.Paywall.subscribe, file: file, line: line)
        XCTAssertTrue(element(AccessibilityID.Paywall.recovery).waitForExistence(timeout: 10),
                      "Yearly cancellation should show the monthly recovery offer", file: file, line: line)
        XCTAssertTrue(app.buttons[AccessibilityID.Paywall.recoveryAccept].exists,
                      "Recovery offer needs its Switch to monthly action", file: file, line: line)
        XCTAssertFalse(app.buttons[AccessibilityID.Paywall.recoveryAccept].label.isEmpty, file: file, line: line)
        XCTAssertFalse(element(AccessibilityID.Paywall.errorMessage).exists,
                       "The first yearly cancellation should show recovery instead of an error", file: file, line: line)
        XCTAssertTrue(paywall.exists, file: file, line: line)
    }

    private func assertPurchaseError(_ paywall: XCUIElement,
                                     file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(AccessibilityID.Paywall.errorMessage).waitForExistence(timeout: 10),
                      "The purchase outcome should be shown", file: file, line: line)
        XCTAssertTrue(paywall.exists, "Paywall should remain presented", file: file, line: line)
    }

    private func assertSelected(_ plan: SubscriptionPlan,
                                file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "selected == true")
        let expectation = XCTNSPredicateExpectation(
            predicate: predicate, object: app.buttons[AccessibilityID.Paywall.plan(plan)]
        )
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: 5), .completed,
                       "\(plan) should be selected", file: file, line: line)
    }

    private func assertPremiumThemeUnlocked(_ presentation: Presentation,
                                            file: StaticString = #filePath, line: UInt = #line) {
        if presentation == .guided {
            openTab(AccessibilityID.Tab.tank, label: "Tank", fallbackIndex: 0, file: file, line: line)
            tapButton(AccessibilityID.CreateTank.entry, file: file, line: line)
        }
        tapButton(AccessibilityID.CreateTank.theme(.tropicalReef), file: file, line: line)
        tapButton(AccessibilityID.CreateTank.themeContinue, file: file, line: line)
        XCTAssertTrue(app.buttons[AccessibilityID.CreateTank.journeyContinue].waitForExistence(timeout: 5),
                      "Purchase or restore should unlock the premium theme", file: file, line: line)
    }

    private func assertLegalLinkOpensAndDismisses(_ id: String, presentation: Presentation,
                                                  file: StaticString = #filePath, line: UInt = #line) {
        let paywall = reachPaywall(presentation, file: file, line: line)
        tapPaywallButton(id, file: file, line: line)
        let legal = element(AccessibilityID.Legal.root)
        XCTAssertTrue(legal.waitForExistence(timeout: 5), file: file, line: line)
        tapBackButton(file: file, line: line)
        XCTAssertTrue(legal.waitForNonExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(paywall.waitForExistence(timeout: 5), file: file, line: line)
    }

    // MARK: - Navigation

    private enum Presentation: String, CaseIterable {
        case regular, guided

        var rootID: String {
            self == .guided ? AccessibilityID.Paywall.guided : AccessibilityID.Paywall.root
        }
    }

    private enum SubscriptionScenario {
        case free, restorePremium, failingPurchase, failingProductLoad
        case cancelledPurchase, recoveryPurchase
    }

    private func forEachPresentation(_ scenario: (Presentation) -> Void) {
        for presentation in Presentation.allCases {
            XCTContext.runActivity(named: "\(presentation.rawValue) paywall") { _ in
                scenario(presentation)
            }
        }
    }

    /// Relaunch before each presentation so entitlement and recovery history never leak.
    @discardableResult
    private func reachPaywall(_ presentation: Presentation, scenario: SubscriptionScenario = .free,
                              file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launch(onboardingSeen: true,
               freeTierSubscription: scenario == .free,
               restorePremium: scenario == .restorePremium,
               failingPurchase: scenario == .failingPurchase,
               cancelledPurchase: scenario == .cancelledPurchase,
               recoveryPurchase: scenario == .recoveryPurchase,
               failingProductLoad: scenario == .failingProductLoad)
        if presentation == .regular {
            tapButton(AccessibilityID.CreateTank.entry, file: file, line: line)
        } else {
            openTab(AccessibilityID.Tab.settings, label: "Settings", fallbackIndex: 2, file: file, line: line)
        }
        return presentPaywall(presentation, file: file, line: line)
    }

    /// Use the real entry points and walk the guided value/trial pages before
    /// querying plans; those controls are not on the guided flow's first page.
    @discardableResult
    private func presentPaywall(_ presentation: Presentation,
                                file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        if presentation == .regular {
            tapButton(AccessibilityID.CreateTank.theme(.tropicalReef), file: file, line: line)
        } else {
            tapButton(AccessibilityID.Settings.subscriptionRow, file: file, line: line)
        }
        let paywall = element(presentation.rootID)
        XCTAssertTrue(paywall.waitForExistence(timeout: 5), "Paywall did not open", file: file, line: line)
        if presentation == .guided {
            tapButton(AccessibilityID.Paywall.guidedValueNext, file: file, line: line)
            // These mocks all offer the yearly trial (including the optimistic
            // price-failure state), so skipping this page would be a regression.
            tapButton(AccessibilityID.Paywall.guidedTrialNext, file: file, line: line)
        }
        XCTAssertTrue(app.buttons[AccessibilityID.Paywall.subscribe].waitForExistence(timeout: 5),
                      "Paywall did not reach the plans", file: file, line: line)
        return paywall
    }

    /// Scrolls either way before tapping. Most targets need it in one direction
    /// only - the plan rows are above, `terms` / `privacy` at the far end below -
    /// but a test that has scrolled to the footer and then reaches back for a plan
    /// needs the other. The pinned bar's controls (`subscribe`, `relief`,
    /// `recoveryAccept`) never need either; they go through here anyway so one
    /// helper serves the whole suite.
    private func tapPaywallButton(_ id: String,
                                   file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "\(id) missing", file: file, line: line)
        scrollIntoView(button)
        for _ in 0..<6 {
            if button.isHittable { break }
            app.swipeDown()
        }
        XCTAssertTrue(button.isHittable, "\(id) could not be scrolled into view", file: file, line: line)
        button.tap()
    }
}
