import SharedUI
import XCTest

/// End-to-end tests for the **Stats** sheet - the stats screen reached from the Home tab's
/// Stats pill. Each test seeds an active tank (so the pill exists) and taps through to the
/// sheet. The chart internals + SpriteKit scene are opaque to XCUITest, so assertions ride the
/// SwiftUI chrome: the Stats root anchor, the share/close toolbar buttons, the premium cards
/// and the Connect-Apple-Health prompt.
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

    /// Every premium card is live, and that is the hard paywall's doing: anyone who
    /// can reach this screen at all either pays or is inside their grace, so
    /// `PremiumGate` unlocks the lot. The two cases this replaces drove each card's
    /// Unlock CTA into the paywall and bought from one of them; there is no Unlock
    /// CTA any more, and no paywall inside the app to open.
    ///
    /// Asserted as an absence, because the cards themselves are charts and
    /// heatmaps that XCUITest cannot see: what is checkable is that the locked
    /// placeholder is not what is drawn.
    func testPremiumCardsAreNotLocked() {
        openStats()

        for unlock in Self.retiredCardUnlocks {
            XCTAssertFalse(app.buttons[unlock].exists,
                           "\(unlock) is still drawing a locked placeholder with an Unlock CTA")
        }
    }

    // MARK: - Helpers

    /// The Unlock CTA each premium Stats card used to carry, in on-screen
    /// (top → bottom) order. Kept as the negative assertion above: the ids are
    /// still declared, so a card that started drawing its locked placeholder
    /// again would otherwise be silent.
    private static let retiredCardUnlocks = [
        AccessibilityID.Stats.monthlyUnlock,
        AccessibilityID.Stats.calendarUnlock,
        AccessibilityID.Stats.personalBestsUnlock,
        AccessibilityID.Stats.tankRecordsUnlock,
    ]

    /// Seeds an active tank, taps the Stats pill, and asserts the Stats sheet appeared.
    /// Returns the Stats root element so callers can assert its dismissal.
    @discardableResult
    private func openStats(denyPermissions: Bool = false,
                           file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        launch(onboardingSeen: true, seedActiveTank: true, denyPermissions: denyPermissions)
        let tank = element(AccessibilityID.Tank.root)
        XCTAssertTrue(tank.waitForExistence(timeout: 5), "Active tank did not appear", file: file, line: line)

        tapAny(AccessibilityID.Tank.daysPill)
        let stats = element(AccessibilityID.Stats.root)
        XCTAssertTrue(stats.waitForExistence(timeout: 5),
                      "The Stats pill did not open the Stats sheet", file: file, line: line)
        return stats
    }
}
