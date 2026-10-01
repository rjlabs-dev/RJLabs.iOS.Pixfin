import Models
import SharedUI
import XCTest

/// Runs each scenario against the **hard gate** - the one paywall presentation
/// left. It is not reached by tapping anything: the gate covers the app at launch
/// for anybody without a subscription and without a tank still running
/// (`PremiumGate`), so a free launch *is* the entry point. Every scenario gets a
/// fresh app launch and an in-process subscription mock; none depends on StoreKit
/// dialogs.
///
/// The two routes this suite used to drive - a locked theme opening the standard
/// sheet, and Settings' premium card opening the guided one - are both gone. Only
/// `.guided` survives as a shape, which is what the gate seats; the standard
/// sheet is still drawn by `PaywallView` and covered by the reducer suite, but no
/// entry point constructs it.
///
/// **The sheet's layout is load-bearing for several of these.** The companion's hero
/// band and the prices sit at the top, restore directly under them, the benefit list
/// below that, and the purchase CTA is pinned *outside* the scroll view - so `subscribe`, `relief`,
/// `errorMessage` and the recovery card are on screen whatever the scroll position
/// is, while `terms` and `privacy` are at the far end of the content. Both
/// presentations draw the same thing; the guided one just reaches it on page four,
/// past the walk page and the two trial pages. The launch gate is the one this suite
/// drives, and it opens on the walk page: the carousel is the new-tank gate's alone,
/// which `TankCompletionUITests` reaches.
final class PaywallUITests: PixfinUITestCase {

    /// **The "hard" in hard paywall.** A full-screen cover has no dismissal gesture
    /// and the sheet draws no close button, so there is nothing to tap here: the
    /// assertion is that the gate is up and the app is not reachable behind it.
    ///
    /// The ✕ was drawn and inert for one release, and this test tapped it. What
    /// stops it coming back is that `AccessibilityID.Paywall.close` went with it -
    /// re-adding the button means re-adding the identifier, which is a diff rather
    /// than a silent regression.
    func testTheGateHasNoWayOutButAPurchase() {
        forEachPresentation { presentation in
            let paywall = reachPaywall(presentation)
            XCTAssertTrue(paywall.exists, "The gate is the only thing on screen")
            // With no tank the Tank tab is rooted on the new-tank flow's theme step, so that
            // step is what sits behind the cover - and must stay unreachable through it.
            XCTAssertFalse(element(AccessibilityID.CreateTank.themeRoot).isHittable,
                           "The app must not be reachable behind the gate")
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

    // Gone with the ✕: a case asserting the sheet could still be closed while the
    // recovery offer was up. Nothing closes a hard gate but a purchase, so there is
    // no "can it still be closed" left to ask. What the offer does and does not do
    // is covered by the three cases around this one.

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

    /// The gate opens on the reader's walk: their week, or the plan the tour's answers set when
    /// Health has none - the development build's Health mock holds no steps - beside where the
    /// plan goes, the three rows, and the research the target comes from. It names no price,
    /// and its button buys nothing: it leads on to the free week. No carousel: the reader chose
    /// their creature on the tour, and only the new-tank gate asks again.
    func testTheGateOpensOnTheWalkPage() {
        launch(onboardingSeen: true, freeTierSubscription: true)
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 10),
                      "The gate did not shut")

        let walkContinue = app.buttons[AccessibilityID.Paywall.walkContinue]
        XCTAssertTrue(waitUntilHittable(walkContinue), "The gate should open on the walk page")
        XCTAssertFalse(app.buttons[AccessibilityID.Paywall.guidedValueNext].exists,
                       "The launch gate draws no carousel")
        XCTAssertTrue(element(AccessibilityID.Paywall.walk).exists, "The walk page should be up")
        let comparison = element(AccessibilityID.Paywall.walkComparison)
        XCTAssertTrue(comparison.waitForExistence(timeout: 5), "The walk page should draw the reader's plan")
        XCTAssertTrue(comparison.label.contains(where: \.isNumber), "The card should say its numbers")
        XCTAssertTrue(element(AccessibilityID.Paywall.walkResearch).exists,
                      "The walk page should name the research behind the target")
        // Queried by existence first: the prices page is not in the tree at all yet.
        let subscribe = app.buttons[AccessibilityID.Paywall.subscribe]
        XCTAssertFalse(subscribe.exists && subscribe.isHittable, "The walk page names no price")

        walkContinue.tap()
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.trialOfferContinue]),
                      "The walk page should lead to the free week")
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).exists,
                      "Continue buys nothing: the gate is still up")
    }

    /// Most people close the guided flow before its last page, and anyone holding a code
    /// is shown it, so the link is on the first page as well as under Restore.
    func testGuidedFirstPageOffersRedeemCode() {
        launch(onboardingSeen: true, freeTierSubscription: true)
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 10),
                      "The gate did not shut")

        let redeem = app.buttons[AccessibilityID.Paywall.walkRedeemCode]
        XCTAssertTrue(redeem.waitForExistence(timeout: 5), "First page has no redeem link")
        XCTAssertTrue(redeem.isHittable, "The first page's redeem link should be on screen")
        // Still on the first page: the link must not have taken the reader past it.
        XCTAssertTrue(app.buttons[AccessibilityID.Paywall.walkContinue].isHittable)
    }

    /// The only way through the pages is their buttons, and the only way back is the arrow in
    /// the navigation bar: on every page but the first, where there is nothing behind it and
    /// the gate has no way out.
    func testTheBackArrowReturnsToThePageBefore() {
        launch(onboardingSeen: true, freeTierSubscription: true)
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 10),
                      "The gate did not shut")
        let walkContinue = app.buttons[AccessibilityID.Paywall.walkContinue]
        XCTAssertTrue(waitUntilHittable(walkContinue), "The gate should open on the walk page")
        let back = app.buttons[AccessibilityID.Paywall.back]
        XCTAssertFalse(back.exists, "The first page has nothing behind it")

        walkContinue.tap()
        let tryItFree = app.buttons[AccessibilityID.Paywall.trialOfferContinue]
        XCTAssertTrue(waitUntilHittable(tryItFree), "The free week should follow the walk page")
        XCTAssertTrue(waitUntilHittable(back), "The free week should have a way back")

        back.tap()
        XCTAssertTrue(waitUntilHittable(walkContinue), "The back arrow should return to the walk page")
        XCTAssertTrue(back.waitForNonExistence(timeout: 5), "Back on the first page, the arrow goes")

        // Forward again, two pages, and back one: to the free week, not the walk page.
        walkContinue.tap()
        XCTAssertTrue(waitUntilHittable(tryItFree))
        tryItFree.tap()
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.trialReminderContinue]))
        XCTAssertTrue(waitUntilHittable(back))
        back.tap()
        XCTAssertTrue(waitUntilHittable(tryItFree), "The back arrow should return one page at a time")
    }

    /// The free week has a page of its own between the walk page and the prices while the
    /// trial is on offer, which the mock StoreKit's is. It names no price, and its button
    /// buys nothing: it leads on to the trial reminder, and the prices after that, where the
    /// purchase button starts the free week.
    func testTrialOfferComesBeforeThePrices() {
        launch(onboardingSeen: true, freeTierSubscription: true)
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 10),
                      "The gate did not shut")
        passWalkPage()

        let tryItFree = app.buttons[AccessibilityID.Paywall.trialOfferContinue]
        XCTAssertTrue(waitUntilHittable(tryItFree), "The trial offer should follow the walk page")
        XCTAssertTrue(element(AccessibilityID.Paywall.trialOffer).exists, "The trial offer page should be up")
        // Queried by existence first: the prices page may not be in the tree at all yet.
        let yearly = app.buttons[AccessibilityID.Paywall.plan(.yearly)]
        XCTAssertFalse(yearly.exists && yearly.isHittable, "The trial offer names no price")
        let subscribe = app.buttons[AccessibilityID.Paywall.subscribe]
        XCTAssertFalse(subscribe.exists && subscribe.isHittable,
                       "The purchase button is the next page's, not the trial offer's")

        tryItFree.tap()
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.trialReminderContinue]),
                      "Try it free should lead to the trial reminder")
        XCTAssertFalse(subscribe.isHittable, "The prices come after the trial reminder")
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).exists,
                      "Try it free buys nothing: the gate is still up")
    }

    /// The trial reminder sits between the trial offer and the prices: the promise of a
    /// reminder two days before the charge, over the free week's timeline, with no price on
    /// it. Its button buys nothing either. The mock notification service says notifications
    /// are on, as the tour leaves them for most readers, so the line saying the reminder needs
    /// them is not drawn.
    func testTrialReminderComesBetweenTheTrialOfferAndThePrices() {
        launch(onboardingSeen: true, freeTierSubscription: true)
        reachTrialReminder()

        XCTAssertTrue(element(AccessibilityID.Paywall.trialReminder).exists, "The trial reminder page should be up")
        XCTAssertFalse(element(AccessibilityID.Paywall.trialReminderNotificationsOff).exists,
                       "With notifications on there is no condition to state")
        // Queried by existence first: the prices page may not be in the tree at all yet.
        let yearly = app.buttons[AccessibilityID.Paywall.plan(.yearly)]
        XCTAssertFalse(yearly.exists && yearly.isHittable, "The trial reminder names no price")
        let subscribe = app.buttons[AccessibilityID.Paywall.subscribe]
        XCTAssertFalse(subscribe.exists && subscribe.isHittable,
                       "The purchase button is the prices page's, not the trial reminder's")

        app.buttons[AccessibilityID.Paywall.trialReminderContinue].tap()
        XCTAssertTrue(waitUntilHittable(subscribe), "Continue for free should lead to the prices")
        XCTAssertTrue(yearly.isHittable, "The prices follow the trial reminder")
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).exists,
                      "Continue for free buys nothing: the gate is still up")
    }

    /// The reminder is queued whatever the permission, and iOS shows it only if notifications
    /// are on by the time it comes due - so a reader who never allowed them is told the one
    /// condition on the promise, under the title.
    func testTrialReminderSaysItNeedsNotificationsWhenTheyAreOff() {
        launch(onboardingSeen: true, freeTierSubscription: true, notificationsNotDetermined: true)
        reachTrialReminder()

        let caption = element(AccessibilityID.Paywall.trialReminderNotificationsOff)
        XCTAssertTrue(caption.waitForExistence(timeout: 5),
                      "With notifications never allowed, the page should say the reminder needs them")
        XCTAssertTrue(caption.isHittable, "The condition should be on screen with the promise")
    }

    /// The prices open on the companion: a band of its tank and a headline over the plans,
    /// costing about the tank's height so the rows stay above the fold. A gate's reader who
    /// passes the carousel choosing nobody gets page one's betta and the headline without a
    /// name. The mock StoreKit offers the free week, so the yearly row carries it across its
    /// top - an element of its own, over the row's button, which still takes the tap.
    func testThePricesOpenOnTheCompanionOverThePlans() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            let hero = element(AccessibilityID.Paywall.plansHero)
            XCTAssertTrue(hero.waitForExistence(timeout: 5), "The prices should open on the companion")
            let monthly = app.buttons[AccessibilityID.Paywall.plan(.monthly)]
            XCTAssertTrue(monthly.isHittable, "The plans should stay above the fold under the hero")
            XCTAssertLessThanOrEqual(hero.frame.maxY, monthly.frame.minY,
                                     "The hero should head the page, over the first plan")

            let strip = element(AccessibilityID.Paywall.plansTrialStrip)
            XCTAssertTrue(strip.exists, "The yearly row should carry the free week across its top")
            let yearly = app.buttons[AccessibilityID.Paywall.plan(.yearly)]
            XCTAssertTrue(yearly.frame.contains(CGPoint(x: strip.frame.midX, y: strip.frame.midY)),
                          "The strip should sit on the yearly card")
            XCTAssertLessThan(strip.frame.midY, yearly.frame.midY, "The strip should head the yearly card")

            // The strip lets touches through to the card under it: a tap on the strip itself
            // picks the yearly plan. By coordinate, since the strip is not the hit-test target.
            tapPaywallButton(AccessibilityID.Paywall.plan(.monthly))
            assertSelected(.monthly)
            strip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            assertSelected(.yearly)
        }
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
    /// It runs from its first row down to the indie-developer card that closes it.
    func testBenefitListRendersOnBothPresentations() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            let benefits = element(AccessibilityID.Paywall.benefits)
            XCTAssertTrue(benefits.waitForExistence(timeout: 5),
                          "The benefit list should follow the prices")
            scrollIntoView(benefits)
            XCTAssertTrue(benefits.isHittable, "Could not scroll to the benefit list")

            let indieDeveloper = element(AccessibilityID.Paywall.indieDeveloper)
            XCTAssertTrue(indieDeveloper.waitForExistence(timeout: 5),
                          "The indie-developer card should close the benefit list")
            scrollIntoView(indieDeveloper)
            XCTAssertTrue(indieDeveloper.isHittable, "Could not scroll to the indie-developer card")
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
        // Every plan names what its tap does, so the button changes whichever one is
        // picked: Yearly starts the free week the mock StoreKit offers, Monthly
        // subscribes, and Lifetime buys once.
        assertLabelChanges(subscribe, from: yearlyCTA, file: file, line: line)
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
        // The gate is down, so the app is reachable - and with no tank that means the Tank tab
        // is already rooted on the flow's theme step, with nothing left to tap to open it.
        XCTAssertTrue(element(AccessibilityID.CreateTank.themeRoot).waitForExistence(timeout: 5),
                      "The gate came down on nothing - the new-tank flow should be showing",
                      file: file, line: line)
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

    /// One case, deliberately kept as an enum rather than inlined: the suite's
    /// scenarios are written against it, and a second presentation returning has
    /// somewhere obvious to go.
    private enum Presentation: String, CaseIterable {
        case guided

        var rootID: String { AccessibilityID.Paywall.guided }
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
        // No tap: a free launch with no tank *is* the entry point now.
        launch(onboardingSeen: true,
               freeTierSubscription: scenario == .free,
               restorePremium: scenario == .restorePremium,
               failingPurchase: scenario == .failingPurchase,
               cancelledPurchase: scenario == .cancelledPurchase,
               recoveryPurchase: scenario == .recoveryPurchase,
               failingProductLoad: scenario == .failingProductLoad)
        return presentPaywall(presentation, file: file, line: line)
    }

    /// Use the real entry points and walk past the guided flow's opening page, its walk page
    /// and its two trial pages before querying plans; those controls are on none of them.
    /// Every mock StoreKit here offers the free week - the one whose price fetch fails stays
    /// optimistic - so both trial pages are always on the flow.
    @discardableResult
    private func presentPaywall(_ presentation: Presentation,
                                file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let paywall = element(presentation.rootID)
        reachTrialReminder(file: file, line: line)
        app.buttons[AccessibilityID.Paywall.trialReminderContinue].tap()
        // Hittable rather than merely present: while the pages move, the prices page is in
        // the tree beside the trial reminder, so the purchase button exists before it arrives.
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.subscribe]),
                      "Paywall did not reach the plans", file: file, line: line)
        return paywall
    }

    /// From a launch that shuts the gate to the trial reminder: past the walk page and the
    /// trial offer, waiting on each page's own button, since a page arriving is in the tree
    /// before it is on screen.
    private func reachTrialReminder(file: StaticString = #filePath, line: UInt = #line) {
        // Ten seconds rather than five: the gate is held until the launch
        // reconcile answers, which is the whole reason a subscriber is never
        // shown it by mistake.
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 10),
                      "The gate did not shut", file: file, line: line)
        passWalkPage(file: file, line: line)
        let tryItFree = app.buttons[AccessibilityID.Paywall.trialOfferContinue]
        XCTAssertTrue(waitUntilHittable(tryItFree), "The trial offer should follow the walk page",
                      file: file, line: line)
        tryItFree.tap()
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.trialReminderContinue]),
                      "The trial reminder should follow the trial offer", file: file, line: line)
    }

    /// Waits for the walk page's Continue and taps it: the launch gate's first page, before
    /// the free week.
    private func passWalkPage(file: StaticString = #filePath, line: UInt = #line) {
        let walkContinue = app.buttons[AccessibilityID.Paywall.walkContinue]
        XCTAssertTrue(waitUntilHittable(walkContinue), "The gate should open on the walk page",
                      file: file, line: line)
        walkContinue.tap()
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
