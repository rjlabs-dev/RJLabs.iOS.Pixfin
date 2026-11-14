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
/// **The paywall is two pages.** The launch gate opens on the showcase, the reader's
/// plan told over their companion's tank, and its "Try for $0.00" leads to the prices:
/// the park photograph, the headline, the two plan cards with Yearly preselected under
/// "Most popular", "Cancel anytime", the purchase button, what it costs, and the small
/// print - Terms, Privacy and a code. Restore is at the navigation bar's trailing end,
/// beside the back arrow to the showcase. **Nothing on the prices scrolls on a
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

    /// Picking Monthly moves the selection and changes the button's words: it promises a free
    /// trial only while the tap can start one, and Monthly has none.
    func testSelectingMonthlyPlanMovesSelectionAndChangesCTA() {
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

    /// Restore is still there after a trip to the Terms. SwiftUI once hid the bar when the
    /// Terms page popped back to a page with nothing in its navigation bar, so the Restore the
    /// prices add went into a bar nobody could see: neither drawn nor tappable.
    func testThePricesKeepRestoreAfterATripToTheTerms() {
        forEachPresentation { presentation in
            assertLegalLinkOpensAndDismisses(AccessibilityID.Paywall.terms, presentation: presentation)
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

    /// The offer carries its own Terms and Privacy, pushed on its own stack: the paywall's is
    /// under it, where a pushed screen could not be seen and would be waiting once it closed.
    func testTheSpecialOffersTermsOpenOverTheOfferAndReturnToIt() {
        forEachPresentation { presentation in
            reachPaywall(presentation, scenario: .cancelledPurchase)
            assertCancellationOpensSpecialOffer()

            tapPaywallButton(AccessibilityID.Paywall.specialOfferTermsLink)
            let legal = element(AccessibilityID.Legal.root)
            XCTAssertTrue(legal.waitForExistence(timeout: 5), "The offer's Terms should open over it")
            tapBackButton()
            XCTAssertTrue(legal.waitForNonExistence(timeout: 5))
            XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.specialOfferClaim]),
                          "Back should return to the offer")

            closeSpecialOffer()
            XCTAssertFalse(legal.exists, "Nothing should be left pushed under the offer")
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

    /// The gift's close button goes back to the prices, with neither the gift nor the offer
    /// left over them, and the next cancel puts the gift up again.
    func testClosingTheGiftReturnsToThePrices() {
        forEachPresentation { presentation in
            let paywall = reachPaywall(presentation, scenario: .cancelledPurchase)
            assertCancellationOpensGift()
            let close = app.buttons[AccessibilityID.Paywall.giftClose]
            XCTAssertTrue(waitUntilHittable(close), "The gift needs a close button")
            XCTAssertGreaterThan(close.frame.midX, app.windows.firstMatch.frame.midX,
                                 "The close button stands at the trailing end")
            close.tap()
            XCTAssertTrue(element(AccessibilityID.Paywall.gift).waitForNonExistence(timeout: 5),
                          "Closing the gift should take it down")
            XCTAssertFalse(element(AccessibilityID.Paywall.specialOffer).exists,
                           "Closing the gift should not open the offer")
            XCTAssertTrue(paywall.exists, "Closing the gift should leave the paywall up")
            assertCancellationOpensGift()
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
    /// which is also what puts Restore in plain sight - and the terms and the small print under
    /// the button, where Apple and California's renewal law want them.
    func testThePricesFitOnTheScreenWithoutScrolling() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            let onScreen: [(String, XCUIElement)] = [
                ("headline", element(AccessibilityID.Paywall.plansHeadline)),
                ("yearly", app.buttons[AccessibilityID.Paywall.plan(.yearly)]),
                ("monthly", app.buttons[AccessibilityID.Paywall.plan(.monthly)]),
                ("cancel anytime", element(AccessibilityID.Paywall.cancelAnytime)),
                ("subscribe", app.buttons[AccessibilityID.Paywall.subscribe]),
                ("restore", app.buttons[AccessibilityID.Paywall.restore]),
                ("terms", app.buttons[AccessibilityID.Paywall.terms]),
                ("privacy", app.buttons[AccessibilityID.Paywall.privacy]),
            ]
            for (name, item) in onScreen {
                XCTAssertTrue(item.waitForExistence(timeout: 5), "\(name) missing")
                XCTAssertTrue(item.isHittable, "\(name) should be on screen without scrolling")
            }
            let renewal = element(AccessibilityID.Paywall.renewalTerms)
            XCTAssertTrue(renewal.waitForExistence(timeout: 5), "The prices should say what the button costs")
            XCTAssertTrue(renewal.label.contains(where: \.isNumber), "The terms should name the price")
        }
    }

    /// Restore stands at the navigation bar's trailing end, where a returning subscriber finds
    /// the way out at once, and the back arrow at its leading end returns to the reminder page,
    /// and from there to the showcase.
    func testThePricesHaveRestoreAndABackArrow() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            let restore = app.buttons[AccessibilityID.Paywall.restore]
            XCTAssertTrue(restore.isHittable, "Restore should be in the navigation bar")
            XCTAssertGreaterThan(restore.frame.midX, app.windows.firstMatch.frame.midX,
                                 "Restore stands at the bar's trailing end")
            let back = app.buttons[AccessibilityID.Paywall.back]
            XCTAssertTrue(waitUntilHittable(back), "The prices should have a way back")
            XCTAssertLessThan(back.frame.midX, app.windows.firstMatch.frame.midX,
                              "The back arrow stands at the bar's leading end")
            back.tap()
            XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.reminderContinue]),
                          "Back should return to the reminder page")
            XCTAssertTrue(waitUntilHittable(back), "The reminder page should have a way back")
            back.tap()
            XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.showcaseContinue]),
                          "Back should return to the showcase")
            XCTAssertTrue(back.waitForNonExistence(timeout: 5), "The first page has nothing behind it")
        }
    }

    /// The gate opens on the reader's plan, told over their companion's tank: the goal their
    /// week sets, or the one the tour's answers set when Health has none - the development
    /// build's Health mock holds no steps - in the sentences the loop types in. It names no price
    /// but the free trial's zero, and its button buys nothing: it leads on to the prices. No
    /// carousel: the reader chose their creature on the tour, and only the new-tank gate asks
    /// again. No back arrow either: it is the first page.
    func testTheGateOpensOnTheShowcase() {
        launch(onboardingSeen: true, freeTierSubscription: true)
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 10),
                      "The gate did not shut")

        let showcaseContinue = app.buttons[AccessibilityID.Paywall.showcaseContinue]
        XCTAssertTrue(waitUntilHittable(showcaseContinue), "The gate should open on the showcase")
        XCTAssertFalse(app.buttons[AccessibilityID.Paywall.guidedValueNext].exists,
                       "The launch gate draws no carousel")
        XCTAssertFalse(app.buttons[AccessibilityID.Paywall.back].exists, "The first page has nothing behind it")
        let captions = element(AccessibilityID.Paywall.showcaseStage)
        XCTAssertTrue(captions.waitForExistence(timeout: 5), "The showcase should tell the reader's plan")
        let saysItsNumbers = NSPredicate(format: "label MATCHES %@", ".*[0-9].*")
        // Any element: VoiceOver's copy of every scene's sentence, whatever type the tree gives it.
        let plan = captions.descendants(matching: .any).matching(saysItsNumbers).firstMatch
        XCTAssertTrue(plan.waitForExistence(timeout: 5), "The plan should say its numbers once Health has answered")
        // Queried by existence first: the prices page is not in the tree at all yet.
        let subscribe = app.buttons[AccessibilityID.Paywall.subscribe]
        XCTAssertFalse(subscribe.exists && subscribe.isHittable, "The showcase names no price")

        showcaseContinue.tap()
        passPaywallReminder()
        XCTAssertTrue(waitUntilHittable(subscribe), "The reminder page should lead to the prices")
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).exists,
                      "Continue buys nothing: the gate is still up")
    }

    /// The reminder page follows the showcase: two days to pick, "2 days before" preselected,
    /// and the other one a tap away. With notifications allowed (the development build's mock)
    /// its button moves on to the prices, buying nothing.
    func testTheReminderPagePreselectsTwoDaysThenMovesOn() {
        launch(onboardingSeen: true, freeTierSubscription: true)
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 10),
                      "The gate did not shut")
        tapButton(AccessibilityID.Paywall.showcaseContinue)

        let twoDays = app.buttons[AccessibilityID.Paywall.reminderOption(daysBefore: 2)]
        let threeDays = app.buttons[AccessibilityID.Paywall.reminderOption(daysBefore: 3)]
        XCTAssertTrue(waitUntilHittable(twoDays), "The showcase should lead to the reminder page")
        XCTAssertTrue(threeDays.isHittable, "Both days should be on screen")
        XCTAssertTrue(twoDays.isSelected, "2 days before is preselected")
        XCTAssertFalse(threeDays.isSelected, "...and only that one")
        XCTAssertTrue(app.buttons[AccessibilityID.Paywall.back].isHittable, "The reminder page has a way back")

        threeDays.tap()
        XCTAssertTrue(threeDays.isSelected, "The day tapped is picked")
        XCTAssertFalse(twoDays.isSelected, "...in place of the preselected one")
        app.buttons[AccessibilityID.Paywall.reminderContinue].tap()
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.subscribe]),
                      "With notifications allowed, the reminder page moves on to the prices")
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).exists, "The button buys nothing: the gate is still up")
    }

    /// Notifications declined before: iOS will not ask again, so the button puts up a friendly
    /// word that the reminder needs them, and its Not now moves on to the prices.
    func testTheReminderPageExplainsNotificationsOff() {
        launch(onboardingSeen: true, freeTierSubscription: true, denyPermissions: true)
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 10),
                      "The gate did not shut")
        tapButton(AccessibilityID.Paywall.showcaseContinue)
        let twoDays = app.buttons[AccessibilityID.Paywall.reminderOption(daysBefore: 2)]
        XCTAssertTrue(waitUntilHittable(twoDays))
        twoDays.tap()
        app.buttons[AccessibilityID.Paywall.reminderContinue].tap()

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Notifications off should be explained")
        XCTAssertEqual(alert.buttons.count, 2, "Open Settings and Not now")
        alert.buttons["Not now"].tap()
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.subscribe]),
                      "Not now should move on to the prices")
    }

    /// The showcase carries no small print: Terms, Privacy and Restore are under the prices'
    /// button, where money is asked for.
    func testTheShowcaseHasNoSmallPrint() {
        launch(onboardingSeen: true, freeTierSubscription: true)
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 10),
                      "The gate did not shut")
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.showcaseContinue]))

        for id in [AccessibilityID.Paywall.terms, AccessibilityID.Paywall.privacy, AccessibilityID.Paywall.restore] {
            XCTAssertFalse(app.buttons[id].exists, "\(id) is the prices page's, not the showcase's")
        }
    }

    /// The prices open on the headline over the plans, with the yearly card's badge on its top
    /// edge - an element of its own, reaching over the card's button, which still takes the tap.
    func testThePricesOpenOnTheHeadlineOverThePlans() {
        forEachPresentation { presentation in
            reachPaywall(presentation)
            let headline = element(AccessibilityID.Paywall.plansHeadline)
            XCTAssertTrue(headline.waitForExistence(timeout: 5), "The prices should open on their headline")
            let yearly = app.buttons[AccessibilityID.Paywall.plan(.yearly)]
            XCTAssertLessThanOrEqual(headline.frame.maxY, yearly.frame.minY,
                                     "The headline should head the page, over the first plan")

            let banner = element(AccessibilityID.Paywall.plansBanner)
            XCTAssertTrue(banner.exists, "The yearly card should carry its badge on its top edge")
            XCTAssertLessThan(banner.frame.minY, yearly.frame.minY, "The badge should reach above the yearly card")
            XCTAssertGreaterThan(banner.frame.maxY, yearly.frame.minY, "The badge should sit over the yearly card's top edge")
            XCTAssertGreaterThanOrEqual(banner.frame.minX, yearly.frame.minX, "The badge should sit on the yearly card, from its leading side")

            // The badge lets touches through to the card under it: a tap on the part of the badge
            // over the card picks the yearly plan. By coordinate, since the badge is not the
            // hit-test target.
            tapPaywallButton(AccessibilityID.Paywall.plan(.monthly))
            assertSelected(.monthly)
            let overCard = (yearly.frame.minY + banner.frame.maxY) / 2
            banner.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: (overCard - banner.frame.minY) / banner.frame.height)).tap()
            assertSelected(.yearly)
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
        // Compared rather than spelled out, since the words follow the simulator's language.
        // Read once the selection has moved, so the page has redrawn for the new plan.
        XCTAssertNotEqual(subscribe.label, yearlyCTA, "A plan with no free trial must not promise one",
                          file: file, line: line)
    }

    /// Taps the purchase button, which the mock answers with a cancel at Apple's sheet, and
    /// checks the gift goes up first, with no error.
    private func assertCancellationOpensGift(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(element(AccessibilityID.Paywall.gift).exists,
                       "The gift should not be up before a cancel", file: file, line: line)
        XCTAssertFalse(element(AccessibilityID.Paywall.specialOffer).exists,
                       "The offer should not be up before a cancel", file: file, line: line)
        tapPaywallButton(AccessibilityID.Paywall.subscribe, file: file, line: line)
        XCTAssertTrue(element(AccessibilityID.Paywall.gift).waitForExistence(timeout: 10),
                      "A cancel at Apple's sheet should put the gift up", file: file, line: line)
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.giftOpen]),
                      "The gift needs its one button", file: file, line: line)
        XCTAssertFalse(element(AccessibilityID.Paywall.specialOffer).exists,
                       "The offer waits behind the gift", file: file, line: line)
        XCTAssertFalse(element(AccessibilityID.Paywall.errorMessage).exists,
                       "The gift is the answer to the cancel, not an error", file: file, line: line)
    }

    /// A cancel at Apple's sheet, then "Open my gift", and the special offer is up over
    /// everything: its card, its terms and its one button, and no error, since the offer is the
    /// answer to the cancel. The paywall under it is hidden from the accessibility tree while it
    /// is up, so nothing here asks for the paywall.
    private func assertCancellationOpensSpecialOffer(file: StaticString = #filePath, line: UInt = #line) {
        assertCancellationOpensGift(file: file, line: line)
        app.buttons[AccessibilityID.Paywall.giftOpen].tap()
        XCTAssertTrue(element(AccessibilityID.Paywall.specialOffer).waitForExistence(timeout: 10),
                      "A cancel at Apple's sheet should open the special offer", file: file, line: line)
        let claim = app.buttons[AccessibilityID.Paywall.specialOfferClaim]
        XCTAssertTrue(waitUntilHittable(claim), "The offer needs its one button", file: file, line: line)
        XCTAssertFalse(claim.label.isEmpty, file: file, line: line)
        XCTAssertTrue(element(AccessibilityID.Paywall.specialOfferDiscount).label.contains(where: \.isNumber),
                      "The offer's card should state its saving", file: file, line: line)
        XCTAssertTrue(element(AccessibilityID.Paywall.specialOfferTerms).label.contains(where: \.isNumber),
                      "The offer should say what it costs", file: file, line: line)
        XCTAssertTrue(element(AccessibilityID.Paywall.specialOfferPrice).label.contains(where: \.isNumber),
                      "The offer should state its price a year", file: file, line: line)
        XCTAssertTrue(element(AccessibilityID.Paywall.specialOfferSaving).label.contains(where: \.isNumber),
                      "The offer should state its saving against the monthly plan", file: file, line: line)
        let cancelAnytime = element(AccessibilityID.Paywall.specialOfferCancelAnytime)
        XCTAssertTrue(cancelAnytime.exists, "The offer should say it can be cancelled", file: file, line: line)
        XCTAssertLessThan(cancelAnytime.frame.midY, claim.frame.minY,
                          "Cancel anytime stands over the offer's button", file: file, line: line)
        let restore = app.buttons[AccessibilityID.Paywall.specialOfferRestore]
        XCTAssertTrue(restore.exists, "The offer should carry Restore", file: file, line: line)
        XCTAssertGreaterThan(restore.frame.minY, element(AccessibilityID.Paywall.specialOfferTerms).frame.midY,
                             "Terms · Privacy · Restore sit under the offer's terms", file: file, line: line)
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

    /// The legal links are in the small print under the prices' button: each opens its
    /// document, and the back chevron returns to the prices.
    private func assertLegalLinkOpensAndDismisses(_ id: String, presentation: Presentation,
                                                  file: StaticString = #filePath, line: UInt = #line) {
        let paywall = reachPaywall(presentation, file: file, line: line)
        let link = app.buttons[id]
        XCTAssertTrue(waitUntilHittable(link), "\(id) should be on the prices page", file: file, line: line)
        link.tap()
        let legal = element(AccessibilityID.Legal.root)
        XCTAssertTrue(legal.waitForExistence(timeout: 5), file: file, line: line)
        tapBackButton(file: file, line: line)
        XCTAssertTrue(legal.waitForNonExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(paywall.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.subscribe]),
                      "Back should return to the prices", file: file, line: line)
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

    /// Use the real entry point and walk past the guided flow's showcase before querying
    /// plans; those controls are not on it.
    @discardableResult
    private func presentPaywall(_ presentation: Presentation,
                                file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let paywall = element(presentation.rootID)
        // Ten seconds rather than five: the gate is held until the launch
        // reconcile answers, which is the whole reason a subscriber is never
        // shown it by mistake.
        XCTAssertTrue(paywall.waitForExistence(timeout: 10), "The gate did not shut", file: file, line: line)
        let showcaseContinue = app.buttons[AccessibilityID.Paywall.showcaseContinue]
        XCTAssertTrue(waitUntilHittable(showcaseContinue), "The gate should open on the showcase",
                      file: file, line: line)
        showcaseContinue.tap()
        passPaywallReminder(file: file, line: line)
        // Hittable rather than merely present: while the pages move, the prices page is in
        // the tree beside the reminder page, so the purchase button exists before it arrives.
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
