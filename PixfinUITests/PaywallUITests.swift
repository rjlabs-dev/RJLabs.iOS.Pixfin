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
/// **The paywall is two pages.** The launch gate opens on the walk page, and its
/// Continue leads to the prices: a wall of every creature, the headline, the two
/// plan cards with Yearly preselected under "Most popular", the timeline, "Cancel
/// anytime", the purchase button and one line of small print - Terms, Privacy and
/// a code. Restore is at the navigation bar's trailing end, and there is no way
/// back from the prices. **Nothing on the prices scrolls on a
/// phone**, so every control is hittable the moment the page arrives. The carousel
/// is the new-tank gate's alone, which `TankCompletionUITests` reaches.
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

    /// Picking Monthly moves the selection and leaves the button saying Continue: the cards and
    /// the timeline say what each plan costs, not the button.
    func testSelectingMonthlyPlanMovesSelectionAndKeepsCTA() {
        forEachPresentation { assertSelecting(.monthly, presentation: $0) }
    }

    /// Lifetime is no longer sold: the page draws the two subscriptions and nothing else.
    func testTwoPlansWithYearlyPreselectedAndNoLifetime() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            let yearly = app.buttons[AccessibilityID.Paywall.plan(.yearly)]
            let monthly = app.buttons[AccessibilityID.Paywall.plan(.monthly)]
            for (plan, card) in [(SubscriptionPlan.yearly, yearly), (.monthly, monthly)] {
                XCTAssertTrue(card.waitForExistence(timeout: 5), "\(plan) card missing")
                XCTAssertTrue(card.isHittable, "\(plan) should be on screen with the other")
                // A digit rather than merely non-empty: the card's label is its name and its
                // prices combined, so a name alone would pass an emptiness check while the
                // price was still the redacted skeleton.
                XCTAssertTrue(card.label.contains(where: \.isNumber),
                              "\(plan) should render a price, not a loading skeleton")
            }
            XCTAssertLessThan(yearly.frame.minY, monthly.frame.minY, "Yearly leads, as Brainrot's does")
            XCTAssertFalse(app.buttons[AccessibilityID.Paywall.plan(.lifetime)].exists,
                           "Lifetime is no longer sold")
            assertSelected(.yearly)
        }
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
            XCTAssertFalse(element(AccessibilityID.Paywall.specialOffer).exists,
                           "A generic purchase failure must not open the special offer")
            // The message takes the reassurance line's place, over the button.
            XCTAssertFalse(element(AccessibilityID.Paywall.cancelAnytime).exists,
                           "The error should stand where Cancel anytime was")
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

    /// Restore is still there after a trip to the Terms from the first page. The walk page is
    /// the first page on this gate, with nothing in its navigation bar, and SwiftUI hid the bar
    /// when the Terms page popped back to it, so the Restore the prices add went into a bar
    /// nobody could see: neither drawn nor tappable.
    func testThePricesKeepRestoreAfterATripToTheTerms() {
        forEachPresentation { presentation in
            assertLegalLinkOpensAndDismisses(AccessibilityID.Paywall.terms, presentation: presentation)
            app.buttons[AccessibilityID.Paywall.walkContinue].tap()
            XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.subscribe]),
                          "The walk page should lead to the prices")
            XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.restore]),
                          "Restore should be in the navigation bar after a trip to the Terms")
        }
    }

    /// A cancel at Apple's sheet opens the special offer over the whole paywall. Claiming it
    /// must actually buy the discounted yearly plan: this mock completes that purchase alone.
    func testCancellationOpensTheSpecialOfferAndClaimingItUnlocksPremium() {
        forEachPresentation { presentation in
            let paywall = reachPaywall(presentation, scenario: .specialOfferPurchase)
            assertCancellationOpensSpecialOffer()
            tapPaywallButton(AccessibilityID.Paywall.specialOfferClaim)
            XCTAssertTrue(element(AccessibilityID.Paywall.specialOffer).waitForNonExistence(timeout: 10),
                          "Claiming the offer should buy it and take the paywall down")
            XCTAssertTrue(paywall.waitForNonExistence(timeout: 10),
                          "Claiming the offer should buy it and take the paywall down")
            assertPremiumThemeUnlocked(presentation)
        }
    }

    /// The offer is not a one-off. Backing out of its own purchase leaves it up with the plain
    /// message; its close returns to the prices; and the next cancel there opens it again.
    func testCancellingTheOffersPurchaseLeavesItUpAndTheNextCancelOpensItAgain() {
        forEachPresentation { presentation in
            let paywall = reachPaywall(presentation, scenario: .cancelledPurchase)
            assertCancellationOpensSpecialOffer()

            tapPaywallButton(AccessibilityID.Paywall.specialOfferClaim)
            XCTAssertTrue(element(AccessibilityID.Paywall.errorMessage).waitForExistence(timeout: 10),
                          "A cancel over the offer should say so on the offer")
            XCTAssertTrue(element(AccessibilityID.Paywall.specialOffer).exists,
                          "A cancel over the offer must leave it up")

            closeSpecialOffer()
            XCTAssertTrue(paywall.exists, "Closing the offer should leave the paywall up")
            XCTAssertFalse(element(AccessibilityID.Paywall.errorMessage).exists,
                           "The offer's message goes with it")
            assertSelected(.yearly)

            assertCancellationOpensSpecialOffer()
        }
    }

    /// Monthly's cancel opens the same offer: a reader who backed out of the cheaper-looking
    /// plan is the one most likely to take a cheaper year.
    func testMonthlyCancellationOpensTheSpecialOfferToo() {
        forEachPresentation { presentation in
            reachPaywall(presentation, scenario: .cancelledPurchase)
            tapPaywallButton(AccessibilityID.Paywall.plan(.monthly))
            assertSelected(.monthly)
            assertCancellationOpensSpecialOffer()
            closeSpecialOffer()
            assertSelected(.monthly)
        }
    }

    /// The offer's way back is its close button, at the top trailing corner where one is looked
    /// for, and the offer's only control besides its one button.
    func testTheSpecialOfferClosesFromItsTrailingCorner() {
        forEachPresentation { presentation in
            reachPaywall(presentation, scenario: .cancelledPurchase)
            assertCancellationOpensSpecialOffer()
            let close = app.buttons[AccessibilityID.Paywall.specialOfferClose]
            XCTAssertTrue(waitUntilHittable(close), "The offer needs a close button")
            XCTAssertGreaterThan(close.frame.midX, app.windows.firstMatch.frame.midX,
                                 "The close button stands at the trailing end")
            XCTAssertLessThan(close.frame.midY, element(AccessibilityID.Paywall.specialOfferDiscount).frame.minY,
                              "The close button sits above the offer")
            closeSpecialOffer()
        }
    }

    /// The whole page on one screen: Brainrot's page, which the reader takes in at once rather
    /// than scrolls. Every control is hittable the moment it arrives, with no swipe first -
    /// which is also what puts Restore in plain sight. No small print: Terms, Privacy and a code
    /// are on the walk page, and the page ends on its button, as Brainrot's does.
    func testThePricesFitOnTheScreenWithoutScrolling() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            let onScreen: [(String, XCUIElement)] = [
                ("headline", element(AccessibilityID.Paywall.plansHeadline)),
                ("yearly", app.buttons[AccessibilityID.Paywall.plan(.yearly)]),
                ("monthly", app.buttons[AccessibilityID.Paywall.plan(.monthly)]),
                // A stop rather than the timeline's container, which is no hit-test target.
                ("timeline", element(AccessibilityID.Paywall.plansTimelineStop("today"))),
                ("cancel anytime", element(AccessibilityID.Paywall.cancelAnytime)),
                ("subscribe", app.buttons[AccessibilityID.Paywall.subscribe]),
                ("restore", app.buttons[AccessibilityID.Paywall.restore]),
            ]
            for (name, item) in onScreen {
                XCTAssertTrue(item.waitForExistence(timeout: 5), "\(name) missing")
                XCTAssertTrue(item.isHittable, "\(name) should be on screen without scrolling")
            }
            // Waited for rather than read once: the walk page is still in the tree while the
            // push that brought the prices in finishes.
            for id in [AccessibilityID.Paywall.terms, AccessibilityID.Paywall.privacy, AccessibilityID.Paywall.redeemCode] {
                XCTAssertTrue(app.buttons[id].waitForNonExistence(timeout: 5),
                              "\(id) is the walk page's, not the prices'")
            }
        }
    }

    /// Restore stands at the navigation bar's trailing end: a reader who has seen the plans goes
    /// forward or nowhere, and a returning subscriber finds the way out at once.
    func testThePricesHaveRestoreAndNoBackArrow() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            let restore = app.buttons[AccessibilityID.Paywall.restore]
            XCTAssertTrue(restore.isHittable, "Restore should be in the navigation bar")
            XCTAssertGreaterThan(restore.frame.midX, app.windows.firstMatch.frame.midX,
                                 "Restore stands at the bar's trailing end")
            XCTAssertFalse(app.buttons[AccessibilityID.Paywall.back].exists,
                           "There is no way back from the prices")
        }
    }

    /// The gate opens on the reader's walk: their week, or the plan the tour's answers set when
    /// Health has none - the development build's Health mock holds no steps - beside where the
    /// plan goes, the three rows, and the research the target comes from. It names no price,
    /// and its button buys nothing: it leads on to the prices. No carousel: the reader chose
    /// their creature on the tour, and only the new-tank gate asks again. No back arrow either:
    /// it is the first page.
    func testTheGateOpensOnTheWalkPage() {
        launch(onboardingSeen: true, freeTierSubscription: true)
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 10),
                      "The gate did not shut")

        let walkContinue = app.buttons[AccessibilityID.Paywall.walkContinue]
        XCTAssertTrue(waitUntilHittable(walkContinue), "The gate should open on the walk page")
        XCTAssertFalse(app.buttons[AccessibilityID.Paywall.guidedValueNext].exists,
                       "The launch gate draws no carousel")
        XCTAssertFalse(app.buttons[AccessibilityID.Paywall.back].exists, "The first page has nothing behind it")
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
        XCTAssertTrue(waitUntilHittable(subscribe), "The walk page should lead to the prices")
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).exists,
                      "Continue buys nothing: the gate is still up")
    }

    /// The paywall's small print is on its first page, under Continue: Terms and Privacy, which
    /// Apple asks the purchase flow for and which every gate passes here on its way to the price,
    /// and the code link, since most people close the guided flow before its last page and
    /// anyone holding a code is shown it.
    func testGuidedFirstPageCarriesTheSmallPrint() {
        launch(onboardingSeen: true, freeTierSubscription: true)
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 10),
                      "The gate did not shut")

        for id in [AccessibilityID.Paywall.terms, AccessibilityID.Paywall.privacy, AccessibilityID.Paywall.walkRedeemCode] {
            let link = app.buttons[id]
            XCTAssertTrue(link.waitForExistence(timeout: 5), "First page has no \(id)")
            XCTAssertTrue(link.isHittable, "The first page's \(id) should be on screen")
        }
        // Still on the first page: the links must not have taken the reader past it.
        XCTAssertTrue(app.buttons[AccessibilityID.Paywall.walkContinue].isHittable)
    }

    /// The prices open on the wall of creatures and the headline over the plans, with "Most
    /// popular" across the top of the yearly card - an element of its own, over the card's
    /// button, which still takes the tap.
    func testThePricesOpenOnTheHeadlineOverThePlans() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            let headline = element(AccessibilityID.Paywall.plansHeadline)
            XCTAssertTrue(headline.waitForExistence(timeout: 5), "The prices should open on their headline")
            let yearly = app.buttons[AccessibilityID.Paywall.plan(.yearly)]
            XCTAssertLessThanOrEqual(headline.frame.maxY, yearly.frame.minY,
                                     "The headline should head the page, over the first plan")

            let banner = element(AccessibilityID.Paywall.plansBanner)
            XCTAssertTrue(banner.exists, "The yearly card should carry Most popular across its top")
            XCTAssertTrue(yearly.frame.contains(CGPoint(x: banner.frame.midX, y: banner.frame.midY)),
                          "The banner should sit on the yearly card")
            XCTAssertLessThan(banner.frame.midY, yearly.frame.midY, "The banner should head the yearly card")

            // The banner lets touches through to the card under it: a tap on the banner itself
            // picks the yearly plan. By coordinate, since the banner is not the hit-test target.
            tapPaywallButton(AccessibilityID.Paywall.plan(.monthly))
            assertSelected(.monthly)
            banner.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            assertSelected(.yearly)
        }
    }

    /// The timeline is where the trial reminder page's promise lives now: today everything
    /// unlocks, in five days a reminder, in seven the year's price. The mock notification
    /// service says notifications are on, as the tour leaves them for most readers.
    func testTheTimelinePromisesTheReminder() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            XCTAssertTrue(element(AccessibilityID.Paywall.plansTimelineStop("reminder")).waitForExistence(timeout: 5),
                          "With notifications on, the timeline should promise the reminder")
            XCTAssertFalse(element(AccessibilityID.Paywall.plansTimelineStop("deadline")).exists)
            XCTAssertTrue(element(AccessibilityID.Paywall.plansTimelineStop("end")).exists,
                          "The timeline should end on the day the year begins")
        }
    }

    /// The reminder only shows if notifications are on when it comes due, so a reader who never
    /// allowed them is promised none: the middle stop names the last day a cancellation costs
    /// nothing instead.
    func testTheTimelineNamesTheLastFreeDayWhenNotificationsAreOff() {
        launch(onboardingSeen: true, freeTierSubscription: true, notificationsNotDetermined: true)
        presentPaywall(.guided)
        XCTAssertTrue(element(AccessibilityID.Paywall.plansTimelineStop("deadline")).waitForExistence(timeout: 5),
                      "With notifications never allowed, the timeline should name the last free day")
        XCTAssertFalse(element(AccessibilityID.Paywall.plansTimelineStop("reminder")).exists,
                       "No reminder can be promised with notifications off")
    }

    /// The free week is the yearly plan's: a reader who picks Monthly is shown how Monthly
    /// renews, and no free week.
    func testPickingMonthlyShowsHowItRenews() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            tapPaywallButton(AccessibilityID.Paywall.plan(.monthly))
            assertSelected(.monthly)
            XCTAssertTrue(element(AccessibilityID.Paywall.plansTimelineStop("renews")).waitForExistence(timeout: 5),
                          "Monthly's timeline should say it renews")
            XCTAssertFalse(element(AccessibilityID.Paywall.plansTimelineStop("reminder")).exists,
                           "Monthly has no free week to remind anybody of")
        }
    }

    // MARK: - Assertions

    private func assertSelecting(_ plan: SubscriptionPlan, presentation: Presentation,
                                 file: StaticString = #filePath, line: UInt = #line) {
        reachPaywall(presentation, file: file, line: line)
        let yearly = app.buttons[AccessibilityID.Paywall.plan(.yearly)]
        let subscribe = app.buttons[AccessibilityID.Paywall.subscribe]
        XCTAssertTrue(subscribe.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(yearly.isSelected, "Yearly should be selected by default", file: file, line: line)
        XCTAssertFalse(app.buttons[AccessibilityID.Paywall.plan(plan)].isSelected, file: file, line: line)
        let yearlyCTA = subscribe.label
        XCTAssertFalse(yearlyCTA.isEmpty, file: file, line: line)

        tapPaywallButton(AccessibilityID.Paywall.plan(plan), file: file, line: line)
        assertSelected(plan, file: file, line: line)
        XCTAssertFalse(yearly.isSelected, file: file, line: line)
        // The button says Continue whichever plan is picked. Read once the selection has
        // moved, so the page has redrawn for the new plan.
        XCTAssertEqual(subscribe.label, yearlyCTA, "The button's words should not follow the plan",
                       file: file, line: line)
    }

    /// Taps the purchase button, which the mock answers with a cancel at Apple's sheet, and
    /// checks the special offer is up over everything: its card, its terms and its one button,
    /// and no error, since the offer is the answer to the cancel. The paywall under it is hidden
    /// from the accessibility tree while it is up, so nothing here asks for the paywall.
    private func assertCancellationOpensSpecialOffer(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(element(AccessibilityID.Paywall.specialOffer).exists,
                       "The offer should not be up before a cancel", file: file, line: line)
        tapPaywallButton(AccessibilityID.Paywall.subscribe, file: file, line: line)
        XCTAssertTrue(element(AccessibilityID.Paywall.specialOffer).waitForExistence(timeout: 10),
                      "A cancel at Apple's sheet should open the special offer", file: file, line: line)
        let claim = app.buttons[AccessibilityID.Paywall.specialOfferClaim]
        XCTAssertTrue(waitUntilHittable(claim), "The offer needs its one button", file: file, line: line)
        XCTAssertFalse(claim.label.isEmpty, file: file, line: line)
        XCTAssertTrue(element(AccessibilityID.Paywall.specialOfferDiscount).label.contains(where: \.isNumber),
                      "The offer's card should state its saving", file: file, line: line)
        XCTAssertTrue(element(AccessibilityID.Paywall.specialOfferTerms).label.contains(where: \.isNumber),
                      "The offer should say what it costs", file: file, line: line)
        XCTAssertFalse(element(AccessibilityID.Paywall.errorMessage).exists,
                       "The offer is the answer to the cancel, not an error", file: file, line: line)
    }

    /// The offer's close button, back to the prices.
    private func closeSpecialOffer(file: StaticString = #filePath, line: UInt = #line) {
        let close = app.buttons[AccessibilityID.Paywall.specialOfferClose]
        XCTAssertTrue(waitUntilHittable(close), "The offer needs a close button", file: file, line: line)
        close.tap()
        XCTAssertTrue(element(AccessibilityID.Paywall.specialOffer).waitForNonExistence(timeout: 5),
                      "Closing the offer should take it down", file: file, line: line)
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.subscribe]),
                      "Closing the offer should return to the prices", file: file, line: line)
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

    /// The legal links are in the walk page's small print, which every gate passes on its way to
    /// the prices: each opens its document, and the back chevron returns to the walk page.
    private func assertLegalLinkOpensAndDismisses(_ id: String, presentation: Presentation,
                                                  file: StaticString = #filePath, line: UInt = #line) {
        let paywall = reachWalkPage(presentation, file: file, line: line)
        let link = app.buttons[id]
        XCTAssertTrue(waitUntilHittable(link), "\(id) should be on the walk page", file: file, line: line)
        link.tap()
        let legal = element(AccessibilityID.Legal.root)
        XCTAssertTrue(legal.waitForExistence(timeout: 5), file: file, line: line)
        tapBackButton(file: file, line: line)
        XCTAssertTrue(legal.waitForNonExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(paywall.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.walkContinue]),
                      "Back should return to the walk page", file: file, line: line)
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
        case cancelledPurchase, specialOfferPurchase
    }

    private func forEachPresentation(_ scenario: (Presentation) -> Void) {
        for presentation in Presentation.allCases {
            XCTContext.runActivity(named: "\(presentation.rawValue) paywall") { _ in
                scenario(presentation)
            }
        }
    }

    /// Relaunch before each presentation so entitlement and purchase history never leak.
    @discardableResult
    private func reachPaywall(_ presentation: Presentation, scenario: SubscriptionScenario = .free,
                              file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launchIntoGate(scenario)
        return presentPaywall(presentation, file: file, line: line)
    }

    /// The gate's first page, the walk page, without moving on from it.
    @discardableResult
    private func reachWalkPage(_ presentation: Presentation, scenario: SubscriptionScenario = .free,
                               file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launchIntoGate(scenario)
        let paywall = element(presentation.rootID)
        XCTAssertTrue(paywall.waitForExistence(timeout: 10), "The gate did not shut", file: file, line: line)
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.walkContinue]),
                      "The gate should open on the walk page", file: file, line: line)
        return paywall
    }

    /// No tap: a free launch with no tank *is* the entry point now.
    private func launchIntoGate(_ scenario: SubscriptionScenario) {
        launch(onboardingSeen: true,
               freeTierSubscription: scenario == .free,
               restorePremium: scenario == .restorePremium,
               failingPurchase: scenario == .failingPurchase,
               cancelledPurchase: scenario == .cancelledPurchase,
               specialOfferPurchase: scenario == .specialOfferPurchase,
               failingProductLoad: scenario == .failingProductLoad)
    }

    /// Use the real entry point and walk past the guided flow's walk page before querying
    /// plans; those controls are not on it.
    @discardableResult
    private func presentPaywall(_ presentation: Presentation,
                                file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let paywall = element(presentation.rootID)
        // Ten seconds rather than five: the gate is held until the launch
        // reconcile answers, which is the whole reason a subscriber is never
        // shown it by mistake.
        XCTAssertTrue(paywall.waitForExistence(timeout: 10), "The gate did not shut", file: file, line: line)
        let walkContinue = app.buttons[AccessibilityID.Paywall.walkContinue]
        XCTAssertTrue(waitUntilHittable(walkContinue), "The gate should open on the walk page",
                      file: file, line: line)
        walkContinue.tap()
        // Hittable rather than merely present: while the pages move, the prices page is in
        // the tree beside the walk page, so the purchase button exists before it arrives.
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.subscribe]),
                      "Paywall did not reach the plans", file: file, line: line)
        return paywall
    }

    /// Taps a control on the prices page. The page fits the screen, so nothing needs scrolling
    /// on a phone; the swipes only matter at the larger text sizes, where the page scrolls.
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
