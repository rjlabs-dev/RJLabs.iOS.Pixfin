import SharedUI
import XCTest

/// End-to-end tests for the **Progress** tab, second in the tab bar. Each test launches onto an
/// active tank and switches to the tab. The charts are opaque to XCUITest, so assertions ride
/// the SwiftUI chrome: the tab's root anchor, the share button in its navigation bar and whether
/// it has a plan to post, Goals met,
/// the plan's cards, Your companion, Your steps and its week menu, Changes, Activity level and its
/// info sheet, and the Connect-Apple-Health prompt.
final class ProgressUITests: PixfinUITestCase {

    /// The tab opens from the tab bar, and its Share button is in the navigation bar, reachable,
    /// and enabled once the plan it posts has drawn. Share isn't tapped - it presents the system
    /// share sheet, which is fragile to assert/dismiss across iOS versions; what it posts is a
    /// reducer-test concern, so the e2e just confirms the button is there to use. There is no close
    /// button: the tab bar is the way off a tab. `readableSteps` gives the HealthKit mock a week of
    /// steps, so the plan draws.
    func testProgressTabOpensWithShare() {
        openProgress(readableSteps: true)

        let share = app.buttons[AccessibilityID.Progress.share]
        XCTAssertTrue(share.waitForExistence(timeout: 5), "Share button missing from the Progress tab")
        XCTAssertTrue(share.isHittable, "Share button is not reachable")
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: share)
        XCTAssertEqual(XCTWaiter().wait(for: [enabled], timeout: 5), .completed,
                       "Share never enabled over the plan")
    }

    /// The tab opens on Goals met: how many days the reader has walked their plan.
    ///
    /// A count, not just a container: the days-active figure this card replaced shipped for one
    /// commit rendered on no surface at all, and asserting the element alone would pass against an
    /// empty card. `readableSteps` seats a plan six weeks old over the history shaped for it, whose
    /// 43 days hold 31 goals met whatever day the test runs on. The number, not just a digit: a
    /// plan the launch seated today instead - the seed's start not reaching the tab - would read 1.
    func testProgressShowsGoalsMet() {
        openProgress(readableSteps: true)
        let goalsMet = element(AccessibilityID.Progress.goalsMet)
        XCTAssertTrue(goalsMet.waitForExistence(timeout: 5),
                      "The Progress tab does not show Goals met")
        assertLabel(goalsMet, contains: "31")
    }

    /// The tab states the reader's plan: today's goal as a number, today's walk beside it, and Plan
    /// progress read as one element that says how far the plan has come and where it goes. "How we
    /// set it" starts closed and opens onto the study behind the 8,000 a day the plan rises toward,
    /// as on the plan page. `readableSteps` gives the HealthKit mock the history shaped for a plan
    /// six weeks old and seats that plan, so the plan draws rather than the prompt, half the way
    /// from 4,800 a day to 8,000.
    func testProgressShowsThePlan() {
        openProgress(readableSteps: true)

        let goal = element(AccessibilityID.Progress.plan)
        XCTAssertTrue(goal.waitForExistence(timeout: 5), "The Progress tab does not state the plan")
        XCTAssertTrue(goal.label.contains(where: \.isNumber), "The plan's figure carries no number: \(goal.label)")
        XCTAssertTrue(element(AccessibilityID.Progress.planToday).exists, "Today's walk is missing beside the plan")

        // Read as the percentage and then the plan's sentence, which names the 8,000 a day it rises
        // toward whether or not the plan has reached it. The target as the simulator formats it,
        // which is how the app formats it too: a simulator on the Mac's en_LT region writes
        // "8 000", so a literal "8,000" holds only where the region happens to group with commas.
        let planProgress = element(AccessibilityID.Progress.planProgress)
        XCTAssertTrue(planProgress.waitForExistence(timeout: 5), "Plan progress did not draw the plan")
        assertLabel(planProgress, contains: 8_000.formatted())
        assertLabel(planProgress, contains: "50")

        let citation = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "2022")).firstMatch
        XCTAssertFalse(citation.exists, "How we set it should start closed")
        let howWeSetIt = element(AccessibilityID.Progress.planHowWeSetIt)
        scrollIntoView(howWeSetIt)
        howWeSetIt.tap()
        XCTAssertTrue(citation.waitForExistence(timeout: 5), "How we set it should open onto the study behind the target")
    }

    /// Your companion names the running tank's creature, over the ladder of stages its walking has
    /// reached. `readableSteps` gives the HealthKit mock a week of steps, so the ladder draws
    /// rather than the prompt, and seats the 02_Plan screenshot's running tank, whose creature is
    /// Bubbles.
    func testProgressShowsTheCompanion() {
        openProgress(readableSteps: true)

        let companion = element(AccessibilityID.Progress.companion)
        XCTAssertTrue(companion.waitForExistence(timeout: 5), "The Progress tab does not show Your companion")
        assertLabel(companion, contains: "Bubbles")
    }

    /// Your steps states the week in a number - its average a day, or today's steps so far on the
    /// week's first day - beside the menu that chooses the week, and Changes compares the reader's
    /// walking over the periods the history reaches. `readableSteps` gives the HealthKit mock a
    /// history hundreds of days long, so the 7, 30 and 90 days all have days on both sides.
    func testProgressShowsYourStepsAndChanges() {
        openProgress(readableSteps: true)

        let steps = element(AccessibilityID.Progress.steps)
        XCTAssertTrue(steps.waitForExistence(timeout: 5), "The Progress tab does not show Your steps")
        XCTAssertTrue(steps.label.contains(where: \.isNumber), "Your steps carries no number: \(steps.label)")
        XCTAssertTrue(element(AccessibilityID.Progress.stepsWeekPicker).exists, "Your steps has no week menu")

        XCTAssertTrue(element(AccessibilityID.Progress.changes).waitForExistence(timeout: 5),
                      "The Progress tab does not show Changes")
    }

    /// Activity level says where the reader's plan takes them on a scale of steps a day, and its info
    /// button opens a sheet naming the paper the bands come from, which its close button closes.
    /// `readableSteps` gives the HealthKit mock a history hundreds of days long, so the last 30 days
    /// have steps to place. The sheet's source line carries the paper's year in every language, so
    /// the test looks for "2004" rather than for words.
    func testProgressShowsActivityLevel() {
        openProgress(readableSteps: true)

        let headline = element(AccessibilityID.Progress.activityLevel)
        XCTAssertTrue(headline.waitForExistence(timeout: 5), "The Progress tab does not show Activity level")
        XCTAssertFalse(headline.label.isEmpty, "Activity level has no headline")

        let source = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "2004")).firstMatch
        XCTAssertFalse(source.exists, "Activity level's sheet should start closed")
        let info = element(AccessibilityID.Progress.activityLevelInfo)
        scrollIntoView(info)
        info.tap()
        XCTAssertTrue(source.waitForExistence(timeout: 5),
                      "The info button should open the sheet naming the source of the bands")

        element(AccessibilityID.Progress.activityLevelInfoClose).tap()
        XCTAssertTrue(source.waitForNonExistence(timeout: 5), "The sheet's close button should close it")
    }

    /// With HealthKit authorization denied, the tab's steps cards show the "Connect Apple
    /// Health" prompt in place of their charts. (`denyPermissions` makes the in-process
    /// HealthKit mock report unauthorized, so `stepsAccess` resolves to `.denied`.) Every steps
    /// card draws one, so the first is enough. With no plan to post, Share stays disabled.
    func testProgressShowsConnectHealthPromptWhenHealthKitDenied() {
        openProgress(denyPermissions: true)
        let prompt = app.buttons.matching(identifier: AccessibilityID.Progress.connectHealth).firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: 5),
                      "The Progress tab did not show the Connect Apple Health prompt with HealthKit denied")

        let share = app.buttons[AccessibilityID.Progress.share]
        XCTAssertTrue(share.exists, "Share button missing from the Progress tab")
        XCTAssertFalse(share.isEnabled, "Share should have nothing to post without steps")

        // The prompt explains the switch in iOS Settings before going there.
        prompt.tap()
        let guide = element(AccessibilityID.HealthAccessGuide.root)
        XCTAssertTrue(guide.waitForExistence(timeout: 5), "The prompt should put up the Health access guide")
        app.buttons[AccessibilityID.HealthAccessGuide.close].tap()
        XCTAssertTrue(guide.waitForNonExistence(timeout: 5), "The guide's close button should take it down")
    }

    // MARK: - Helpers

    /// Launches onto an active tank, switches to the Progress tab, and asserts it appeared.
    /// Returns the tab's root element.
    @discardableResult
    private func openProgress(denyPermissions: Bool = false, readableSteps: Bool = false,
                              file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        // A seeded tank alone leaves the HealthKit mock at no steps, which reads as no access;
        // `screenshotProgress` gives it the 02_Plan frame's history, seats its own running
        // tank and starts the plan six weeks back.
        launch(onboardingSeen: true, seedActiveTank: true, denyPermissions: denyPermissions,
               screenshotProgress: readableSteps)
        let tank = element(AccessibilityID.Tank.root)
        XCTAssertTrue(tank.waitForExistence(timeout: 5), "Active tank did not appear", file: file, line: line)

        openTab(AccessibilityID.Tab.progress, label: "Progress", fallbackIndex: 1, file: file, line: line)
        let progress = element(AccessibilityID.Progress.root)
        XCTAssertTrue(progress.waitForExistence(timeout: 5),
                      "The tab bar did not open the Progress tab", file: file, line: line)
        return progress
    }
}
