import Models
import SharedUI
import XCTest

/// End-to-end tests for the tank-completion payoff - the core loop's reward moment. A freshwater
/// betta (tank #1 unless a test asks for another ordinal) is seeded in one of two shapes, and the
/// DEBUG HealthKit mock delivers the steps that finish it a few seconds after launch, the way a
/// real step delivery fills the bar. So nothing is tapped: each test launches, waits, and asserts
/// what the completion put on screen - the celebration, whose "Start a new tank" CTA opens the
/// next-tank flow and whose Share button offers the matured creature (from the third tank on; on
/// a second tank the diving buddy's offer does, and a first tank has none).
///
/// The two shapes answer different questions. **One step short** (`seedNearCompleteTank`) proves a
/// completion happens: the bar barely moves, and what is under test is everything after it.
/// **Unwalked** (`seedWholeWalkOnOpen`) proves what the user watches on the way there: the whole
/// budget arrives in one tick, the bar travels its entire length across four growth lines -
/// stopping at each while the betta changes there - and the celebration is held until it arrives.
///
/// **Nothing is presented over the celebration, and that is the product rule** - a creature that
/// matures while the user is watching keeps its moment, and the hard paywall arrives at their
/// next launch or the moment they ask for another tank (`PremiumGate`). The 1/3/6/9 guided-offer
/// cadence that used to cover this screen is gone with every other paywall entry point.
///
/// There is deliberately no check on the screen before the step lands. The step is scheduled
/// against the clock from launch, while `launch()` returns whenever the app settles, so how much of
/// that window a test gets to see is not the test's to decide - an assertion pinned inside it would
/// be an assertion about how fast the simulator is.
///
/// The completion *logic* (the full steps bar, the archived `GalleryRecord`) is exercised in
/// ProgressionFeature / TankFeature reducer tests - these drive the real on-screen payoff.
final class TankCompletionUITests: PixfinUITestCase {

    /// How long a test waits for the completion to land. The step arrives about four seconds after
    /// launch, and a cold simulator can spend most of that just launching, so this covers both.
    private static let completionTimeout: TimeInterval = 15

    /// The whole-walk seed's own budget. Its delivery is scheduled six seconds out rather than
    /// four, and the travel it starts is the longest the bar makes: a whole budget at a steady
    /// pace, stopping at four lines while the betta changes at each - about thirteen seconds
    /// before the celebration is allowed on screen, so the last wait in that test can be most of
    /// twenty seconds behind the launch even on a warm simulator.
    private static let wholeWalkTimeout: TimeInterval = 30

    /// The step that fills the bar completes the tank and shows the completion screen + its CTA.
    func testStepDeliveryCompletesTankAndShowsCompletionScreen() {
        completeTank()
        finishFirstTankTalk()
        XCTAssertTrue(app.buttons[AccessibilityID.Tank.startNewTank].waitForExistence(timeout: 5),
                      "Completion screen is missing the Start a new tank CTA")
    }

    /// "Start a new tank" on the completion screen opens the next-tank (theme) flow.
    func testStartNewTankOpensCreateFlow() {
        completeTank()
        finishFirstTankTalk()
        tapButton(AccessibilityID.Tank.startNewTank)
        XCTAssertTrue(app.buttons[AccessibilityID.CreateTank.theme(.freshwater)].waitForExistence(timeout: 5),
                      "Start a new tank did not open the theme picker")
    }

    /// From the third tank on, the completion screen has its Share button, beside "Start a new
    /// tank", and it is reachable. It presents the system share sheet, which is fragile to assert/dismiss across
    /// iOS versions (its presentation is a reducer-test concern), so the e2e only confirms the
    /// button is present and hittable - mirroring the Progress tab's share check.
    func testCompletionShareButtonIsReachable() {
        awaitCompletion(ordinal: 3)
        let share = element(AccessibilityID.Tank.shareCompletion)
        XCTAssertTrue(share.waitForExistence(timeout: 5), "Completion screen is missing the Share button")
        XCTAssertTrue(share.isHittable, "Share button is not reachable")
    }

    /// A second tank's completion screen draws no Share button: the diving buddy offers to share
    /// the moment once it has said the tank's numbers, with a Share button of its own.
    func testSecondCompletionSharesThroughTheDiver() {
        awaitCompletion(ordinal: 2)
        let offer = element(AccessibilityID.Tank.diverShare)
        XCTAssertTrue(waitUntilHittable(offer, timeout: 30), "The diving buddy never offered to share")
        XCTAssertFalse(element(AccessibilityID.Tank.shareCompletion).exists,
                       "A second tank's completion screen must not draw its own Share button")
        XCTAssertTrue(element(AccessibilityID.Tank.diverShareNotNow).exists,
                      "The share offer is missing its Not now")
        XCTAssertFalse(Self.takesTap(app.buttons[AccessibilityID.Tank.startNewTank]),
                       "Start a new tank waits for the buddy's talk to end")
    }


    /// Nothing covers the celebration, on any ordinal. The four cases this replaces
    /// asserted the guided modal at 1, 3, 6 and 9.
    func testCompletionPresentsNoPaywall() {
        for ordinal in [1, 3, 6, 9] {
            awaitCompletion(ordinal: ordinal)
            XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                           "Completion \(ordinal) must not present a paywall")
        }
    }

    /// Where grace ends, as the user meets it: the tank they were running finishes, they tap
    /// "Start a new tank", choose and name the next creature, and the gate is what the name's
    /// confirm gets them, opening on the prices.
    ///
    /// The second tank is the last free one, so its completion is where the free tier meets the
    /// door; the naming confirm of the third is what ends it.
    func testNamingANewTankOnTheFreeTierOpensTheGate() {
        launch(onboardingSeen: true, premium: false,
               seedNearCompleteTank: true, nearCompleteTankOrdinal: 2)
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: Self.completionTimeout),
                      "The completion never landed, so grace was never the thing under test")
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "The celebration keeps its moment - the gate waits for the next tank")

        finishSecondTankTalk()
        tapButton(AccessibilityID.Tank.startNewTank)

        XCTAssertTrue(element(AccessibilityID.CreateTank.themeRoot).waitForExistence(timeout: 5),
                      "Start a new tank opens the new-tank flow, paying or not")
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "The gate waits for the name's confirm")

        nameANewTank()

        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 5),
                      "Confirming a name without a subscription must open the gate")
        let subscribe = app.buttons[AccessibilityID.Paywall.subscribe]
        XCTAssertTrue(waitUntilHittable(subscribe), "The gate opens on the prices")
        XCTAssertTrue(app.buttons[AccessibilityID.Paywall.restore].isHittable,
                      "Restore should be in the prices page's small print")
        XCTAssertFalse(element(AccessibilityID.Tank.root).exists,
                       "No tank starts past the gate without a subscription")
    }

    /// Returning from another tab must leave the completed tank's CTA wired to the flow, and
    /// the flow's door to a visible, interactive cover.
    func testNamingANewTankAfterReturningFromSettingsPresentsInteractiveGate() {
        // The second, last free tank, so the next one's name meets the door.
        launch(onboardingSeen: true, premium: false,
               seedNearCompleteTank: true, nearCompleteTankOrdinal: 2)
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: Self.completionTimeout),
                      "The tank must finish before leaving its celebration")

        openTab(AccessibilityID.Tab.settings, label: "Settings", fallbackIndex: 3)
        openTab(AccessibilityID.Tab.tank, label: "Tank", fallbackIndex: 0)
        finishSecondTankTalk()
        tapButton(AccessibilityID.Tank.startNewTank)

        XCTAssertTrue(element(AccessibilityID.CreateTank.themeRoot).waitForExistence(timeout: 5),
                      "Returning to the completed tank must leave its CTA opening the flow")
        nameANewTank()

        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 5),
                      "The naming confirm's paywall must appear")
        XCTAssertTrue(waitUntilHittable(app.buttons[AccessibilityID.Paywall.subscribe]),
                      "The cover must be interactive")
    }

    /// Walks the new-tank flow from its theme step to the naming step, names the creature and
    /// confirms.
    private func nameANewTank(file: StaticString = #filePath, line: UInt = #line) {
        tapButton(AccessibilityID.CreateTank.theme(.freshwater), file: file, line: line)
        tapButton(AccessibilityID.CreateTank.themeContinue, file: file, line: line)
        tapButton(AccessibilityID.CreateTank.journey("quiet-pond"), file: file, line: line)
        tapButton(AccessibilityID.CreateTank.journeyContinue, file: file, line: line)
        tapButton(AccessibilityID.CreateTank.species("betta"), file: file, line: line)
        tapButton(AccessibilityID.CreateTank.speciesContinue, file: file, line: line)
        let field = app.textFields[AccessibilityID.CreateTank.nameField]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Name field not shown", file: file, line: line)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5),
                      "Naming step did not raise the keyboard", file: file, line: line)
        clearAndType(field, "Pip")
        tapButton(AccessibilityID.CreateTank.nameConfirm, file: file, line: line)
    }

    // MARK: - The whole walk, arriving at once

    /// The app opened after days or weeks away: the tank is a fortnight old with nothing walked
    /// against it, and the entire budget arrives as one observer tick carrying the cumulative
    /// total. That takes the
    /// bar from empty to full in a single travel, across every one of the betta's four growth
    /// lines, and ends on the celebration.
    ///
    /// It is the longest journey the bar can make and the one the pacing rules are hardest on,
    /// which is why it is an e2e rather than only a reducer case: the travel is a SwiftUI
    /// animation over a real screen, and no `TestStore` can say whether the bar was ever drawn
    /// between its two ends.
    ///
    /// **The two middle assertions are the whole test.** Reading a MOVED count off a bar that is
    /// still on screen proves the bar travelled rather than cutting, and that the celebration was
    /// held back for the travel. Before the hold, the delivery archived the tank in the same
    /// instant it landed: the bar went from empty to gone, and there was no moved count to read
    /// because there was no bar left to read it from.
    ///
    /// **The second is the creature, read off the scene's accessibility value.** The scene is
    /// opaque to XCUITest, but its value names the stage the creature is DRAWN at, which the
    /// bar's travel moves one line at a time. So it has to walk through the stages in between
    /// rather than jump: the stage once read the live count, and went from the first stage to
    /// the last the instant the steps landed, with the stage-ups then playing over a creature
    /// that had already changed. Counted rather than matched, so it holds in any language.
    func testWholeWalkFillsTheBarThenLandsOnTheCelebration() {
        launch(onboardingSeen: true, seedWholeWalkOnOpen: true)

        // An all-but-unwalked tank, so the bar is at its start and nothing has been celebrated.
        let bar = element(AccessibilityID.Tank.stepsBar)
        XCTAssertTrue(bar.waitForExistence(timeout: Self.wholeWalkTimeout),
                      "The seeded tank never drew its steps bar")
        let atRest = bar.label
        let caption = element(AccessibilityID.Tank.creatureScene)
        let captionAtRest = caption.value as? String ?? ""
        XCTAssertFalse(element(AccessibilityID.Tank.completedRoot).exists,
                       "A tank with nothing walked against it cannot already be complete")

        // The delivery lands and the bar TRAVELS - still drawn, and showing a count it was not
        // showing a moment ago.
        XCTAssertTrue(waitForMovedLabel(bar, from: atRest, timeout: Self.wholeWalkTimeout),
                      "The bar never showed a moved count while it was still on screen - either "
                      + "it cut straight to full, or the completion was not held for the travel")

        // The creature grows along the way rather than all at once: four stage-ups, each holding
        // the caption for about three seconds. A jump from the first stage to the last is two
        // captions; a walk through the stages is five, and even a poll that started late sees
        // more than two.
        let captions = captionsUntilCompletion(caption, openingOn: captionAtRest,
                                               timeout: Self.wholeWalkTimeout)
        XCTAssertGreaterThan(captions.count, 2,
                             "The caption jumped rather than walking through the stages the bar "
                             + "crossed: \(captions)")

        // ...and the travel ends on the celebration, with the payoff it owes.
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: Self.wholeWalkTimeout),
                      "The filled bar never completed the tank")
        finishFirstTankTalk()
        XCTAssertTrue(app.buttons[AccessibilityID.Tank.startNewTank].waitForExistence(timeout: 5),
                      "Completion screen is missing the Start a new tank CTA")
    }

    /// The same walk, on the free tier: grace carries the user through the tank they were already
    /// running - bar travel, stage-ups and celebration included - and the gate is what they meet
    /// when they name the next one (the naming confirm is the door, not "Start a new tank").
    func testWholeWalkOnTheFreeTierStillCelebratesBeforeTheGate() {
        // The second, last free tank, so the next one's name meets the door.
        launch(onboardingSeen: true, premium: false,
               nearCompleteTankOrdinal: 2, seedWholeWalkOnOpen: true)

        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: Self.wholeWalkTimeout),
                      "Grace must carry an unfinished tank to its celebration")
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "The celebration keeps its moment - the gate waits for the next tank")

        finishSecondTankTalk()
        tapButton(AccessibilityID.Tank.startNewTank)
        XCTAssertTrue(element(AccessibilityID.CreateTank.themeRoot).waitForExistence(timeout: 5),
                      "Start a new tank opens the new-tank flow, paying or not")
        nameANewTank()
        XCTAssertTrue(element(AccessibilityID.Paywall.guided).waitForExistence(timeout: 5),
                      "Naming another tank without a subscription must open the gate")
    }

    // MARK: - Helpers

    /// Waits until `element` is **still on screen** and carrying a label other than `old`.
    ///
    /// Both halves are load-bearing, which is why this is not `assertLabelChanges`: that one
    /// predicates on the label alone and never asks whether the bar is still there, so a bar
    /// that had been replaced by the celebration could satisfy it - precisely the failure this
    /// test exists to catch. Both are answered by one snapshot (`labelIfOnScreen`), so the bar
    /// cannot leave between the two.
    private func waitForMovedLabel(_ element: XCUIElement, from old: String,
                                   timeout: TimeInterval) -> Bool {
        let moved = NSPredicate { object, _ in
            guard let label = (object as? XCUIElement)?.labelIfOnScreen else { return false }
            return label != old
        }
        let expectation = XCTNSPredicateExpectation(predicate: moved, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Every distinct stage `element`'s value names, in order, from `opening` until the completion screen
    /// replaces the active one.
    ///
    /// Polled rather than waited on, because the question is how many values it passed through,
    /// which no single predicate can answer. A value held for seconds cannot be stepped over by a
    /// quarter-second poll.
    ///
    /// **The replacement happens mid-poll, so each read is one snapshot.** This used to ask
    /// `exists` and then read `label`, and the celebration taking the screen between the two
    /// failed the whole test on the second read ("Failed to get matching snapshot") - reading the
    /// label of an element that has left is a test failure, not an empty string. Whether a run
    /// hit it depended only on where the swap fell between two reads, so it passed on one run
    /// and failed on the next. A blank read is still skipped rather than counted, so it can never
    /// pass for a stage.
    private func captionsUntilCompletion(_ element: XCUIElement, openingOn opening: String,
                                         timeout: TimeInterval) -> [String] {
        var seen = [opening]
        let completed = self.element(AccessibilityID.Tank.completedRoot)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline, !completed.exists {
            if let stage = element.valueIfOnScreen, !stage.isEmpty, stage != seen.last {
                seen.append(stage)
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return seen
    }

    /// Launches onto a tank one step short of completion. The seeded step delivery completes it.
    private func launchNearCompleteTank(ordinal: Int, premium: Bool? = nil) {
        launch(onboardingSeen: true, premium: premium,
               seedNearCompleteTank: true, nearCompleteTankOrdinal: ordinal)
    }

    /// Launches onto a near-complete tank and waits for the delivered step to complete it.
    private func awaitCompletion(ordinal: Int, premium: Bool? = nil,
                                 file: StaticString = #filePath, line: UInt = #line) {
        launchNearCompleteTank(ordinal: ordinal, premium: premium)
        XCTAssertTrue(element(AccessibilityID.Tank.completedRoot).waitForExistence(timeout: Self.completionTimeout),
                      "Completion \(ordinal) never landed - check that the seed scheduled the final step",
                      file: file, line: line)
    }

    /// A first tank's "Start a new tank" waits for the diving buddy to talk the completion
    /// through - the congratulation, the numbers, its rating request (a fresh install has never
    /// been asked, so the celebration asks; "Rate Pixfin", its only button, answers it here) and
    /// its line pointing at the button - with no share offer to answer and no Share button at any
    /// point.
    private func finishFirstTankTalk(file: StaticString = #filePath, line: UInt = #line) {
        let startNewTank = app.buttons[AccessibilityID.Tank.startNewTank]
        let rate = app.buttons[AccessibilityID.Tank.diverReviewRate]
        // Whichever comes first: the request (asked once per install, so a talk begun again
        // after it was asked goes straight on) or the button. Both are faded in and disabled
        // while faded, so `enabled` is what says either takes a tap.
        let deadline = Date().addingTimeInterval(40)
        while Date() < deadline, !Self.takesTap(startNewTank) {
            if Self.takesTap(rate) {
                tapCentre(rate)
                break
            }
            _ = startNewTank.waitForExistence(timeout: 0.5)
        }
        XCTAssertTrue(waitUntilTappable(startNewTank, timeout: 40),
                      "Start a new tank never came in after the buddy's last line", file: file, line: line)
        XCTAssertFalse(element(AccessibilityID.Tank.diverShare).exists,
                       "A first tank's completion offers no share", file: file, line: line)
        XCTAssertFalse(element(AccessibilityID.Tank.shareCompletion).exists,
                       "A first tank's completion screen draws no Share button", file: file, line: line)
    }

    /// A second tank's "Start a new tank" waits for the diving buddy to talk the completion
    /// through - the congratulation, the numbers, its offer to share the moment (answered "Not
    /// now" here) and its line pointing at the button - with no Share button on the screen. A
    /// rating request is answered too should one come, though a fresh install is asked on the
    /// first tank.
    private func finishSecondTankTalk(file: StaticString = #filePath, line: UInt = #line) {
        let startNewTank = app.buttons[AccessibilityID.Tank.startNewTank]
        let rate = app.buttons[AccessibilityID.Tank.diverReviewRate]
        let notNow = app.buttons[AccessibilityID.Tank.diverShareNotNow]
        let deadline = Date().addingTimeInterval(40)
        while Date() < deadline, !Self.takesTap(startNewTank) {
            if Self.takesTap(notNow) {
                tapCentre(notNow)
            } else if Self.takesTap(rate) {
                tapCentre(rate)
            }
            _ = startNewTank.waitForExistence(timeout: 0.5)
        }
        XCTAssertTrue(waitUntilTappable(startNewTank, timeout: 40),
                      "Start a new tank never came in after the buddy's last line", file: file, line: line)
        XCTAssertFalse(element(AccessibilityID.Tank.shareCompletion).exists,
                       "A second tank's completion screen draws no Share button", file: file, line: line)
    }

    /// Whether `element` takes a tap right now: there and enabled (`waitUntilTappable` says why
    /// not hittable).
    private static func takesTap(_ element: XCUIElement) -> Bool {
        element.exists && element.isEnabled
    }

    /// Complete the first tank, then exercise the payoff.
    private func completeTank(file: StaticString = #filePath, line: UInt = #line) {
        awaitCompletion(ordinal: 1, file: file, line: line)
    }
}
