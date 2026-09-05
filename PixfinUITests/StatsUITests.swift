import SharedUI
import XCTest

/// End-to-end tests for the **Stats** sheet - the stats screen reached from the Home tab's
/// Stats pill. Each test seeds an active tank (so the pill exists) and taps through to the
/// sheet. The chart internals + SpriteKit scene are opaque to XCUITest, so assertions ride the
/// SwiftUI chrome: the Stats root anchor, the share/close toolbar buttons, the locked premium
/// cards' Unlock CTAs, and the Connect-Apple-Health prompt.
final class StatsUITests: PixfinUITestCase {

    /// The Stats pill opens the Stats sheet; its Share button is reachable and
    /// Close dismisses it. Share isn't tapped — it presents the system share sheet, which is
    /// fragile to assert/dismiss across iOS versions; its presentation is a reducer-test concern,
    /// so the e2e just confirms the button is present and hittable.
    func testDaysPillStatsSheetShareAndClose() {
        let stats = openStats()

        let share = app.buttons[AccessibilityID.Stats.share]
        XCTAssertTrue(share.waitForExistence(timeout: 5), "Share button missing from the Stats sheet")
        XCTAssertTrue(share.isHittable, "Share button is not reachable")

        tapButton(AccessibilityID.Stats.close)
        XCTAssertTrue(stats.waitForNonExistence(timeout: 5), "Close did not dismiss the Stats sheet")
    }

    /// The screen states how many days the user has been active.
    ///
    /// A count, not just a container: the figure moved here off the tank's quick-stat pill when
    /// the pills lost their captions, and shipped for one commit rendered on neither surface -
    /// the spec asserted the destination before the destination existed. Asserting the label
    /// alone would have passed against an empty card, so this reads the element's text and
    /// requires a digit in it.
    func testStatsShowsDaysActiveCount() {
        openStats()
        let daysActive = element(AccessibilityID.Stats.daysActive)
        XCTAssertTrue(daysActive.waitForExistence(timeout: 5),
                      "Stats does not show a days-active figure")
        XCTAssertTrue(daysActive.label.contains(where: \.isNumber),
                      "Days-active element carries no number: \(daysActive.label)")
    }

    /// With HealthKit authorization denied, the Stats sheet's steps half shows the "Connect Apple
    /// Health" empty-state CTA in place of the chart. (`denyPermissions` makes the in-process
    /// HealthKit mock report unauthorized, so `stepsAccess` resolves to `.denied`.)
    func testStatsShowsConnectHealthPromptWhenHealthKitDenied() {
        openStats(denyPermissions: true)
        XCTAssertTrue(app.buttons[AccessibilityID.Stats.connectHealth].waitForExistence(timeout: 5),
                      "Stats did not show the Connect Apple Health prompt with HealthKit denied")
    }

    /// Every premium card is locked on the free tier, and each one's Unlock CTA presents the paywall
    /// (a sheet over the Stats sheet); Close returns to Stats. One launch, each card top → bottom —
    /// `tapButton` scrolls the below-the-fold cards into view, and each iteration waits for the
    /// paywall to dismiss before tapping the next.
    func testEachLockedCardPresentsPaywall() {
        openStats()  // free tier → all premium cards locked

        for unlock in Self.lockedCardUnlocks {
            tapButton(unlock)
            let paywall = element(AccessibilityID.Paywall.root)
            XCTAssertTrue(paywall.waitForExistence(timeout: 5),
                          "\(unlock) did not present the paywall")

            tapButton(AccessibilityID.Paywall.close)
            XCTAssertTrue(paywall.waitForNonExistence(timeout: 5),
                          "Paywall did not dismiss after \(unlock)")
        }
    }

    /// Purchasing from a locked card refreshes Stats in place: after the in-process purchase the
    /// paywall dismisses and the card flips from its Unlock CTA to the live premium content (so the
    /// CTA disappears). Uses the `freeTierSubscription` mock so the purchase completes without a
    /// StoreKit sheet.
    func testStatsRefreshesAfterPurchase() {
        openStats(freeTierSubscription: true)

        // Free state: the Monthly average card is locked.
        let unlock = app.buttons[AccessibilityID.Stats.monthlyUnlock]
        XCTAssertTrue(unlock.waitForExistence(timeout: 5),
                      "Monthly average card should be locked on the free tier")

        // Unlock → paywall → complete the purchase.
        tapButton(AccessibilityID.Stats.monthlyUnlock)
        let paywall = element(AccessibilityID.Paywall.root)
        XCTAssertTrue(paywall.waitForExistence(timeout: 5), "Unlock did not present the paywall")

        tapButton(AccessibilityID.Paywall.subscribe)
        XCTAssertTrue(paywall.waitForNonExistence(timeout: 10), "Paywall did not dismiss after purchase")

        // Stats refreshed in place: the locked card's Unlock CTA is gone (now premium content).
        XCTAssertTrue(unlock.waitForNonExistence(timeout: 5),
                      "Stats did not refresh after purchase — the card is still locked")
    }

    // MARK: - Helpers

    /// The Unlock CTA on each premium Stats card, in on-screen (top → bottom) order.
    private static let lockedCardUnlocks = [
        AccessibilityID.Stats.monthlyUnlock,
        AccessibilityID.Stats.calendarUnlock,
        AccessibilityID.Stats.personalBestsUnlock,
        AccessibilityID.Stats.stepsWaterUnlock,
        AccessibilityID.Stats.tankRecordsUnlock,
    ]

    /// Seeds an active tank, taps the "days active" pill, and asserts the Stats sheet appeared.
    /// Returns the Stats root element so callers can assert its dismissal. Pass
    /// `freeTierSubscription` to wire the in-process purchase mock (for the refresh-after-purchase
    /// flow).
    @discardableResult
    private func openStats(denyPermissions: Bool = false, freeTierSubscription: Bool = false,
                           file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launch(onboardingSeen: true, freeTierSubscription: freeTierSubscription,
               seedActiveTank: true, denyPermissions: denyPermissions)
        let tank = element(AccessibilityID.Tank.root)
        XCTAssertTrue(tank.waitForExistence(timeout: 5), "Active tank did not appear", file: file, line: line)

        tapAny(AccessibilityID.Tank.daysPill)
        let stats = element(AccessibilityID.Stats.root)
        XCTAssertTrue(stats.waitForExistence(timeout: 5),
                      "The Stats pill did not open the Stats sheet", file: file, line: line)
        return stats
    }
}
