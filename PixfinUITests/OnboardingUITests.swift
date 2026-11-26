import Models
import SharedUI
import XCTest

/// End-to-end onboarding tests (XCUITest): the first-launch scene, the tour's shell (its back
/// arrow and progress bar, and the companion's disc on the question pages), page one's way out
/// for somebody who already pays, the companion, naming and meet pages, the goal, activity and
/// obstacles questions, the page answering the obstacles, the other-apps question and the
/// question asked after a yes there, the page on how
/// Pixfin works differently, the question asking where the reader heard about Pixfin, the one
/// asking where their companion should live, the Health page, the question asking when the reader
/// can walk, the reminders page after a time, the loader that builds the plan, the plan page after
/// it, the commit page last, and every way the tour completes.
/// (The Settings → Replay entry is covered by `SettingsUITests`.)
///
/// Launch + element plumbing come from `PixfinUITestCase`. Determinism: each UITest run isolates
/// appStorage to a wiped, UITest-only `UserDefaults` suite, so `hasSeenOnboarding` starts `false`
/// and onboarding shows; `launch(onboardingSeen: true)` flips it via the app-side
/// `completeOnboarding` hook. The HealthKit service is mocked in DEBUG, so Apple's sheet
/// resolves without an OS dialog - and with no seed the mock has no steps to give, which is
/// what a reader who declined looks like to the plan page.
final class OnboardingUITests: PixfinUITestCase {

    // MARK: - Tests

    /// Onboarding is presented as the initial scene on a first launch - the standalone shell,
    /// not the Settings replay sheet (so there is no tab bar behind it).
    func testOnboardingShownOnFirstLaunch() {
        launch(onboardingSeen: false)
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Onboarding was not the first scene")
        XCTAssertFalse(app.tabBars.firstMatch.exists, "A tab bar should not be present during first-run onboarding")
        // The close button is replay-only — first-launch onboarding gates app entry, so it must
        // not offer an escape hatch.
        XCTAssertFalse(element(AccessibilityID.Onboarding.close).exists,
                       "First-launch onboarding must not show a close button")
        // Nothing is behind the first page, so it draws neither the back arrow nor the
        // progress bar.
        XCTAssertFalse(backArrow.exists, "The first page must not draw a back arrow")
        XCTAssertFalse(element(AccessibilityID.Onboarding.progress).exists,
                       "The first page must not draw the progress bar")
    }

    /// The shell's top band: the back arrow and the progress bar on the pages between the
    /// first and the plan, and the arrow taking the reader back a page. Only the controls
    /// move the tour - there is no swipe - so this is the one way back.
    func testBackArrowReturnsToThePreviousPage() {
        launch(onboardingSeen: false)
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Onboarding did not appear")
        conceptNext.tap()

        XCTAssertTrue(companionCarousel.waitForExistence(timeout: 5),
                      "Get started did not move on to the companion page")
        XCTAssertTrue(backArrow.waitForExistence(timeout: 5), "The companion page should draw the back arrow")
        XCTAssertTrue(element(AccessibilityID.Onboarding.progress).exists,
                      "The companion page should draw the progress bar")

        backArrow.tap()
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "The back arrow did not return to the first page")
        XCTAssertTrue(backArrow.waitForNonExistence(timeout: 5),
                      "Back on the first page, the arrow should be gone again")
    }

    /// The tour's first decision. Nothing is chosen for the reader, so Continue waits for a
    /// tank to be tapped, and then carries the choice on to the next page, where it is named.
    func testCompanionPageWaitsForAChoiceThenMovesOn() {
        launch(onboardingSeen: false)
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Onboarding did not appear")
        conceptNext.tap()

        XCTAssertTrue(companionCarousel.waitForExistence(timeout: 5), "The companion page did not appear")
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5), "The companion page has no Continue")
        XCTAssertFalse(continueButton.isEnabled, "Nothing is chosen for the reader, so Continue must wait")

        chooseCompanion()
        continueButton.tap()

        XCTAssertTrue(namingField.waitForExistence(timeout: 5),
                      "Continue should move on to naming the companion chosen")
    }

    /// The creature is named before any price. The field opens holding the creature's suggested
    /// name, so Continue is on from the start, with the keyboard up for the reader to keep or type
    /// over it. A blank name cannot be kept, and a name of the reader's own can. The keyboard stays
    /// up the whole time the page is on screen, and Return is Continue.
    func testNamingPageOpensOnTheSuggestionWithTheKeyboardUp() {
        launch(onboardingSeen: false)
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Onboarding did not appear")
        conceptNext.tap()
        chooseCompanion()
        continueButton.tap()

        XCTAssertTrue(namingField.waitForExistence(timeout: 5), "The naming page did not appear")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5),
                      "The naming page should raise the keyboard on arrival")
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5),
                      "The field opens holding the suggested name, so Continue can keep it")
        XCTAssertTrue(element(AccessibilityID.Onboarding.namingCounter).exists,
                      "The counter under the field should say how much of the name is used")

        let suggestion = (namingField.value as? String) ?? ""
        XCTAssertFalse(suggestion.isEmpty, "The field should open holding the suggested name")
        namingField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: suggestion.count))
        XCTAssertTrue(waitUntilEnabled(continueButton, false, timeout: 5), "A blank name cannot be kept")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "The keyboard should stay up")

        namingField.typeText("Pip")
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "A name of the reader's own can be kept")
        XCTAssertTrue(continueButton.isHittable, "Continue should ride above the keyboard")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "The keyboard should stay up")
        namingField.typeText("\n")

        XCTAssertTrue(meetPage.waitForExistence(timeout: 5),
                      "Return should keep the name and move on to meeting the companion")
    }

    /// The companion is greeted by the name the reader has just given it, before the tour asks
    /// anything else. The name is the reader's own text, so this reads the same in every
    /// language. Let's go leads on to the diving buddy's page, and the arrow leads back to the
    /// name.
    func testMeetPageGreetsTheCompanionByName() {
        launch(onboardingSeen: false)
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Onboarding did not appear")
        conceptNext.tap()
        chooseCompanion()
        continueButton.tap()
        nameCompanion("Pip")

        XCTAssertTrue(meetPage.waitForExistence(timeout: 5), "The meet page did not appear")
        let greeting = meetPage.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Pip")).firstMatch
        XCTAssertTrue(greeting.waitForExistence(timeout: 5), "The meet page should greet the companion by its name")
        XCTAssertTrue(backArrow.exists, "The meet page should draw the back arrow")
        XCTAssertTrue(element(AccessibilityID.Onboarding.progress).exists,
                      "The meet page should draw the progress bar")

        backArrow.tap()
        XCTAssertTrue(namingField.waitForExistence(timeout: 5), "The back arrow should return to the name")
        XCTAssertEqual(namingField.value as? String, "Pip", "The name should still be in its field")
        // Gone before the tap, for `meetCompanion`'s reason: its Let's go shares the id.
        XCTAssertTrue(meetPage.waitForNonExistence(timeout: 5), "The meet page did not leave")
        continueButton.tap()

        meetCompanion()
        XCTAssertTrue(diverPage.waitForExistence(timeout: 5),
                      "Let's go should lead on to the diving buddy's page")
    }

    /// The bar under the companion grows it as it is dragged: pressed at its start and drawn to
    /// its end, it reads a first tank's whole budget - the steps at which the companion takes its
    /// last stage, which the bar's value names - and Let's go leads on to the diving buddy's page
    /// after that interaction, whether or not the companion has finished its stage-ups by then.
    ///
    /// **Read through the bar's value, in numbers only**, so it holds in every language and for
    /// whichever creature the carousel gave: the bar, its thumb and the line under it are one
    /// element, whose value is the stage the fill has reached and the steps at it. The budget as
    /// the simulator formats it, which is how the app formats it too, is in it once at rest
    /// ("0 of 40,000") and twice at the end ("40,000 of 40,000").
    func testMeetPageBarGrowsTheCompanion() {
        launch(onboardingSeen: false)
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Onboarding did not appear")
        conceptNext.tap()
        chooseCompanion()
        continueButton.tap()
        nameCompanion("Pip")

        XCTAssertTrue(meetPage.waitForExistence(timeout: 5), "The meet page did not appear")
        XCTAssertTrue(meetGrowthBar.waitForExistence(timeout: 5), "The meet page should draw a bar under the companion")
        let budget = 40_000.formatted()
        let atRest = (meetGrowthBar.value as? String) ?? ""
        XCTAssertEqual(atRest.components(separatedBy: budget).count - 1, 1,
                       "The bar should open empty, out of a first tank's budget: \(atRest)")

        // A touch anywhere on the bar puts the fill under the finger, so the drag need not find
        // the thumb: from the bar's leading edge to its trailing one is empty to full.
        let start = meetGrowthBar.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
        let end = meetGrowthBar.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5))
        start.press(forDuration: 0.2, thenDragTo: end)

        XCTAssertTrue(waitUntilValue(meetGrowthBar, containsTwice: budget, timeout: 5),
                      "Dragged to its end, the bar should read its whole budget, where the companion takes its last stage")

        // Let's go is enabled throughout, the companion's stage-ups still playing or not.
        meetCompanion()
        // And the buddy's Continue on into the questions.
        passDiver()
        waitForGoalPage()
    }

    /// The diving buddy's page, right after the companion is met: the diver waving beside its
    /// greeting, the back arrow and the progress bar drawn, and Continue - its only control -
    /// lit from the start, whatever the diver is still doing. The arrow leads back to the meet
    /// page, and Continue on into the questions, which open on the goal page.
    func testDiverPageIntroducesTheBuddy() {
        launch(onboardingSeen: false)
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Onboarding did not appear")
        conceptNext.tap()
        chooseCompanion()
        continueButton.tap()
        nameCompanion("Pip")
        meetCompanion()

        XCTAssertTrue(diverPage.waitForExistence(timeout: 5), "Let's go should lead on to the diving buddy's page")
        XCTAssertTrue(diverBuddy.waitForExistence(timeout: 5), "The page should draw the diving buddy")
        XCTAssertTrue(backArrow.exists, "The diving buddy's page should draw the back arrow")
        XCTAssertTrue(element(AccessibilityID.Onboarding.progress).exists,
                      "The diving buddy's page should draw the progress bar")
        XCTAssertFalse(companionBadge.exists, "The page asks nothing, so the band draws no disc")
        XCTAssertTrue(meetPage.waitForNonExistence(timeout: 5), "The meet page did not leave")
        XCTAssertTrue(continueButton.isEnabled, "Continue never waits for the diver's entrance")

        backArrow.tap()
        XCTAssertTrue(meetPage.waitForExistence(timeout: 5), "The back arrow should return to the meet page")
        XCTAssertTrue(diverPage.waitForNonExistence(timeout: 5), "The diving buddy's page did not leave")
        continueButton.tap()

        passDiver()
        waitForGoalPage()
    }

    /// The companion the reader named keeps them company on the questions: its disc sits at the
    /// end of the top band on the goal page and the walk-time page, and on no page that shows
    /// something rather than asking - not the meet page before the questions, where the companion
    /// is met at full size, nor the placement page, whose picture is the companion, nor the plan
    /// page, which draws no top band at all. The disc hops as answers change, which only a device
    /// shows; what a UI test can check is where it is drawn. It is hidden while VoiceOver runs, and
    /// in the tree otherwise, which is how a UI test finds it.
    func testQuestionPagesCarryTheCompanionsDisc() {
        launch(onboardingSeen: false)
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Onboarding did not appear")
        conceptNext.tap()
        chooseCompanion()
        continueButton.tap()
        nameCompanion()

        XCTAssertTrue(meetPage.waitForExistence(timeout: 5), "The meet page did not appear")
        XCTAssertFalse(companionBadge.exists, "The meet page shows the companion at full size, so the band draws no disc")

        meetCompanion()
        XCTAssertTrue(diverPage.waitForExistence(timeout: 5), "The diving buddy's page did not appear")
        XCTAssertFalse(companionBadge.exists, "The diving buddy's page asks nothing, so the band draws no disc")
        passDiver()
        waitForGoalPage()
        XCTAssertTrue(companionBadge.waitForExistence(timeout: 5), "The goal page should carry the companion's disc")

        answerGoal()
        answerActivity()
        answerObstacles()
        passHowItHelps()
        answerOtherApps(.yes)
        answerOtherAppsReason()
        passDifferent()
        answerSource()
        waitForPlacementPage()
        XCTAssertTrue(companionBadge.waitForNonExistence(timeout: 5),
                      "The placement page's picture is the companion, so the band draws no disc")
        answerPlacement()

        XCTAssertTrue(healthKitConnect.waitForExistence(timeout: 5), "HealthKit screen not shown")
        healthKitConnect.tap()
        waitForWalkTimePage()
        XCTAssertTrue(companionBadge.waitForExistence(timeout: 5), "The walk-time page should carry the companion's disc")
        answerWalkTime()
        passReminders()
        waitThroughTheLoader()

        XCTAssertTrue(app.buttons[AccessibilityID.Onboarding.planContinue].waitForExistence(timeout: 5),
                      "The loader should lead on to the plan page")
        XCTAssertFalse(companionBadge.exists, "The plan page draws no top band, and so no disc")
    }

    /// The tour's first question. Nothing is ticked for the reader, so Continue waits for a
    /// goal; several may be ticked, and unticking the last takes Continue away again. The
    /// answer is kept, so the back arrow finds the page as the reader left it.
    func testGoalPageTakesSeveralAnswersThenMovesOn() {
        launch(onboardingSeen: false)
        walkToGoalPage()

        XCTAssertFalse(continueButton.isEnabled, "Nothing is ticked for the reader, so Continue must wait")

        let energy = goalRow(.energy)
        energy.tap()
        XCTAssertTrue(waitUntilSelected(energy, timeout: 5), "A tapped goal should read as ticked")
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "A goal ticked should enable Continue")

        energy.tap()
        XCTAssertTrue(waitUntilSelected(energy, false, timeout: 5), "A ticked goal tapped again should untick")
        XCTAssertTrue(waitUntilEnabled(continueButton, false, timeout: 5),
                      "With nothing ticked again, Continue must wait again")

        let mood = goalRow(.mood)
        mood.tap()
        energy.tap()
        XCTAssertTrue(waitUntilSelected(mood, timeout: 5), "Several goals can be ticked at once")
        XCTAssertTrue(waitUntilSelected(energy, timeout: 5), "Several goals can be ticked at once")
        continueButton.tap()

        XCTAssertTrue(activityPage.waitForExistence(timeout: 5),
                      "Continue should keep the goals and move on to the activity question")

        backArrow.tap()
        XCTAssertTrue(goalPage.waitForExistence(timeout: 5), "The back arrow should return to the goal page")
        XCTAssertTrue(waitUntilSelected(mood, timeout: 5), "The goals ticked should still be ticked")
        XCTAssertTrue(waitUntilSelected(energy, timeout: 5), "The goals ticked should still be ticked")
        // Gone before Continue is read: the activity page's Continue takes the same id, and
        // the two cross-fade in the pinned bar while the pages slide.
        XCTAssertTrue(activityPage.waitForNonExistence(timeout: 5), "The activity page did not leave")
        XCTAssertTrue(continueButton.isEnabled, "The goals kept can be kept again")
    }

    /// The tour's second question, which takes one answer. Nothing is chosen for the reader,
    /// so Continue waits for one; another row tapped replaces it, and the chosen row tapped
    /// again stays chosen. The answer is kept, so the back arrow finds the page as the reader
    /// left it.
    func testActivityPageTakesOneAnswerThenMovesOn() {
        launch(onboardingSeen: false)
        walkToActivityPage()

        XCTAssertFalse(continueButton.isEnabled, "Nothing is chosen for the reader, so Continue must wait")

        let sitting = activityRow(.sitting)
        sitting.tap()
        XCTAssertTrue(waitUntilSelected(sitting, timeout: 5), "A tapped answer should read as chosen")
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "An answer chosen should enable Continue")

        let onFeet = activityRow(.onFeet)
        onFeet.tap()
        XCTAssertTrue(waitUntilSelected(onFeet, timeout: 5), "Another answer tapped should be chosen")
        XCTAssertTrue(waitUntilSelected(sitting, false, timeout: 5), "It should replace the answer before it")

        onFeet.tap()
        XCTAssertTrue(waitUntilSelected(onFeet, timeout: 5), "The chosen answer tapped again should stay chosen")
        XCTAssertTrue(continueButton.isEnabled, "A question taking one answer cannot be un-answered")
        continueButton.tap()

        XCTAssertTrue(obstaclesPage.waitForExistence(timeout: 5),
                      "Continue should keep the answer and move on to the obstacles question")

        backArrow.tap()
        XCTAssertTrue(activityPage.waitForExistence(timeout: 5), "The back arrow should return to the activity page")
        XCTAssertTrue(waitUntilSelected(onFeet, timeout: 5), "The answer chosen should still be chosen")
        XCTAssertFalse(sitting.isSelected, "Only the answer kept should be chosen")
        // Gone before Continue is read: the obstacles page's Continue takes the same id, and
        // the two cross-fade in the pinned bar while the pages slide.
        XCTAssertTrue(obstaclesPage.waitForNonExistence(timeout: 5), "The obstacles page did not leave")
        XCTAssertTrue(continueButton.isEnabled, "The answer kept can be kept again")
    }

    /// The tour's third question, which takes several answers. Nothing is ticked for the
    /// reader, so Continue waits for an obstacle; several may be ticked, and unticking the last
    /// takes Continue away again. The answer is kept, so the back arrow finds the page as the
    /// reader left it. Only the rows a small phone shows above the pinned bar are tapped.
    func testObstaclesPageTakesSeveralAnswersThenMovesOn() {
        launch(onboardingSeen: false)
        walkToObstaclesPage()

        XCTAssertFalse(continueButton.isEnabled, "Nothing is ticked for the reader, so Continue must wait")

        let forget = obstaclesRow(.forget)
        forget.tap()
        XCTAssertTrue(waitUntilSelected(forget, timeout: 5), "A tapped obstacle should read as ticked")
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "An obstacle ticked should enable Continue")

        forget.tap()
        XCTAssertTrue(waitUntilSelected(forget, false, timeout: 5), "A ticked obstacle tapped again should untick")
        XCTAssertTrue(waitUntilEnabled(continueButton, false, timeout: 5),
                      "With nothing ticked again, Continue must wait again")

        let weather = obstaclesRow(.weather)
        weather.tap()
        forget.tap()
        XCTAssertTrue(waitUntilSelected(weather, timeout: 5), "Several obstacles can be ticked at once")
        XCTAssertTrue(waitUntilSelected(forget, timeout: 5), "Several obstacles can be ticked at once")
        continueButton.tap()

        XCTAssertTrue(howItHelpsPage.waitForExistence(timeout: 5),
                      "Continue should keep the obstacles and move on to the page answering them")

        backArrow.tap()
        XCTAssertTrue(obstaclesPage.waitForExistence(timeout: 5), "The back arrow should return to the obstacles page")
        XCTAssertTrue(waitUntilSelected(weather, timeout: 5), "The obstacles ticked should still be ticked")
        XCTAssertTrue(waitUntilSelected(forget, timeout: 5), "The obstacles ticked should still be ticked")
        // Gone before Continue is read: the how-it-helps page's Continue takes the same id, and
        // the two cross-fade in the pinned bar while the pages slide.
        XCTAssertTrue(howItHelpsPage.waitForNonExistence(timeout: 5), "The how-it-helps page did not leave")
        XCTAssertTrue(continueButton.isEnabled, "The obstacles kept can be kept again")
    }

    /// The page after the obstacles hands each one back with what Pixfin does about it: a card
    /// for every obstacle ticked and none for the rest, under the name the reader gave their
    /// companion. It asks for nothing, so its Continue never waits, and it leads on to the
    /// other-apps question; the arrow back finds the page answering the same obstacles. Only the
    /// rows a small phone shows above the pinned bar are ticked.
    func testHowItHelpsPageAnswersEachObstacleTicked() {
        launch(onboardingSeen: false)
        walkToObstaclesPage(name: "Pip")

        obstaclesRow(.forget).tap()
        obstaclesRow(.weather).tap()
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "Obstacles ticked should enable Continue")
        continueButton.tap()

        waitForHowItHelpsPage()
        let named = howItHelpsPage.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Pip")).firstMatch
        XCTAssertTrue(named.waitForExistence(timeout: 5), "The page should say the companion's name")
        XCTAssertTrue(howItHelpsCard(.forget).exists, "An obstacle ticked should have its card")
        XCTAssertTrue(howItHelpsCard(.weather).exists, "An obstacle ticked should have its card")
        // The reminder card says the name: the reader's own text, so the same in any language.
        assertLabel(howItHelpsCard(.forget), contains: "Pip")
        for obstacle in [OnboardingProfile.Obstacle.busy, .boring, .motivation, .start] {
            XCTAssertFalse(howItHelpsCard(obstacle).exists, "\(obstacle) was not ticked, so it should have no card")
        }
        XCTAssertTrue(backArrow.exists, "The page should draw the back arrow")
        XCTAssertTrue(element(AccessibilityID.Onboarding.progress).exists, "The page should draw the progress bar")
        XCTAssertTrue(continueButton.isEnabled, "The page asks for nothing, so its Continue never waits")

        continueButton.tap()
        XCTAssertTrue(otherAppsPage.waitForExistence(timeout: 5), "Continue should lead on to the other-apps question")

        backArrow.tap()
        XCTAssertTrue(howItHelpsPage.waitForExistence(timeout: 5), "The back arrow should return to the page")
        XCTAssertTrue(howItHelpsCard(.forget).waitForExistence(timeout: 5), "The page should answer the same obstacles")
        XCTAssertTrue(howItHelpsCard(.weather).exists, "The page should answer the same obstacles")
        XCTAssertTrue(otherAppsPage.waitForNonExistence(timeout: 5), "The other-apps page did not leave")
    }

    /// The tour's fourth question, which takes one answer: whether the reader has tried other
    /// step or habit apps. Nothing is chosen for the reader, so Continue waits for one; the other
    /// row tapped replaces it. The answer is kept, so the back arrow finds the page as the reader
    /// left it. A no leads on to the page on how Pixfin works differently; a yes leads to the
    /// question asked after it, which `testOtherAppsReasonPageFollowsOnlyAYes` covers.
    func testOtherAppsPageTakesOneAnswerThenMovesOn() {
        launch(onboardingSeen: false)
        walkToOtherAppsPage()

        XCTAssertFalse(continueButton.isEnabled, "Nothing is chosen for the reader, so Continue must wait")

        let yes = otherAppsRow(.yes)
        yes.tap()
        XCTAssertTrue(waitUntilSelected(yes, timeout: 5), "A tapped answer should read as chosen")
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "An answer chosen should enable Continue")

        let no = otherAppsRow(.no)
        no.tap()
        XCTAssertTrue(waitUntilSelected(no, timeout: 5), "The other answer tapped should be chosen")
        XCTAssertTrue(waitUntilSelected(yes, false, timeout: 5), "It should replace the answer before it")
        continueButton.tap()

        XCTAssertTrue(differentPage.waitForExistence(timeout: 5),
                      "Continue should keep the answer and move on to the page on how Pixfin works differently")

        backArrow.tap()
        XCTAssertTrue(otherAppsPage.waitForExistence(timeout: 5), "The back arrow should return to the other-apps page")
        XCTAssertTrue(waitUntilSelected(no, timeout: 5), "The answer chosen should still be chosen")
        XCTAssertFalse(yes.isSelected, "Only the answer kept should be chosen")
        // Gone before Continue is read: the different page's Continue takes the same id, and the
        // two cross-fade in the pinned bar while the pages slide.
        XCTAssertTrue(differentPage.waitForNonExistence(timeout: 5), "The different page did not leave")
        XCTAssertTrue(continueButton.isEnabled, "The answer kept can be kept again")
    }

    /// The question asked only after a yes: what made the reader stop using the apps they tried.
    /// Nothing is chosen for the reader, so Continue waits for a reason; another row tapped
    /// replaces it. It leads on to the page answering it, and the arrow back finds the reason
    /// kept and, behind it, the yes. A no instead leads straight on to that page, and the
    /// progress bar counts the question only while the yes stands. Only the rows a small phone
    /// shows above the pinned bar are tapped.
    func testOtherAppsReasonPageFollowsOnlyAYes() {
        launch(onboardingSeen: false)
        walkToOtherAppsPage()
        let progress = element(AccessibilityID.Onboarding.progress)

        answerOtherApps(.yes)
        waitForOtherAppsReasonPage()
        // "Step 11 of 20": the page joins the count with the yes. The numbers are read rather
        // than the words, which follow the simulator's language.
        assertLabel(progress, contains: "20")
        XCTAssertFalse(continueButton.isEnabled, "Nothing is chosen for the reader, so Continue must wait")

        let streak = otherAppsReasonRow(.streak)
        streak.tap()
        XCTAssertTrue(waitUntilSelected(streak, timeout: 5), "A tapped reason should read as chosen")
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "A reason chosen should enable Continue")

        let meaning = otherAppsReasonRow(.meaning)
        meaning.tap()
        XCTAssertTrue(waitUntilSelected(meaning, timeout: 5), "Another reason tapped should be ticked")
        XCTAssertTrue(streak.isSelected, "It should join the reason before it, not replace it")
        streak.tap()
        XCTAssertTrue(waitUntilSelected(streak, false, timeout: 5), "A ticked reason tapped again should come off")
        continueButton.tap()

        XCTAssertTrue(differentPage.waitForExistence(timeout: 5),
                      "Continue should keep the reasons and move on to the page answering them")

        backArrow.tap()
        XCTAssertTrue(otherAppsReasonPage.waitForExistence(timeout: 5),
                      "The back arrow should return to the page asking what made the reader stop")
        XCTAssertTrue(waitUntilSelected(meaning, timeout: 5), "The reason ticked should still be ticked")
        XCTAssertTrue(differentPage.waitForNonExistence(timeout: 5), "The different page did not leave")

        backArrow.tap()
        XCTAssertTrue(otherAppsPage.waitForExistence(timeout: 5), "The back arrow should return to the other-apps page")
        XCTAssertTrue(waitUntilSelected(otherAppsRow(.yes), timeout: 5), "The yes should still be chosen")
        // Gone before Continue is used: the two pages' Continues take the same id, and
        // cross-fade in the pinned bar while the pages slide.
        XCTAssertTrue(otherAppsReasonPage.waitForNonExistence(timeout: 5), "The reason page did not leave")

        // A no takes the page off the reader's path: Continue leads straight on to the different
        // page, and the bar's count loses the page - "Step 11 of 19".
        answerOtherApps(.no)
        XCTAssertTrue(differentPage.waitForExistence(timeout: 5), "A no should lead straight on to the different page")
        XCTAssertFalse(otherAppsReasonPage.exists, "A no must not ask what made the reader stop")
        assertLabel(progress, contains: "19")
        XCTAssertFalse(progress.label.contains("20"), "The bar should no longer count the page asked after a yes")

        backArrow.tap()
        XCTAssertTrue(otherAppsPage.waitForExistence(timeout: 5),
                      "After a no, the arrow back from the different page should lead to the other-apps page")
        XCTAssertFalse(otherAppsReasonPage.exists, "After a no, the page asked after a yes stays off the path")
    }

    /// The page after the questions about other apps answers the reason the reader gave for
    /// stopping: two cards, what most step apps do and what Pixfin does instead, a line on each
    /// led by that reason. The numbers-meant-nothing reason is given here, and its answer says
    /// the companion's name - the reader's own text, so the same in any language. The page asks
    /// for nothing, so its Continue never waits, and it leads on to the question asking where the
    /// reader heard about Pixfin; the arrow back finds the page, and behind it the reason still
    /// chosen. Only a row a small phone shows above the pinned bar is tapped.
    func testDifferentPageAnswersTheReasonThenMovesOn() {
        launch(onboardingSeen: false)
        walkToOtherAppsPage(name: "Pip")
        answerOtherApps(.yes)
        waitForOtherAppsReasonPage()
        let meaning = otherAppsReasonRow(.meaning)
        meaning.tap()
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "A reason chosen should enable Continue")
        continueButton.tap()

        waitForDifferentPage(leaving: otherAppsReasonPage)
        XCTAssertTrue(element(AccessibilityID.Onboarding.differentMostApps).exists,
                      "The page should say what most step apps do")
        // The answer to the numbers says the name: the reader's own text, so the same in any
        // language.
        assertLabel(element(AccessibilityID.Onboarding.differentPixfin), contains: "Pip")
        XCTAssertTrue(backArrow.exists, "The page should draw the back arrow")
        let progress = element(AccessibilityID.Onboarding.progress)
        XCTAssertTrue(progress.exists, "The page should draw the progress bar")
        // "Step 12 of 20": after a yes, the reason page counts as well.
        assertLabel(progress, contains: "20")
        XCTAssertTrue(continueButton.isEnabled, "The page asks for nothing, so its Continue never waits")

        continueButton.tap()
        XCTAssertTrue(sourcePage.waitForExistence(timeout: 5),
                      "Continue should lead on to the question asking where the reader heard about Pixfin")

        backArrow.tap()
        XCTAssertTrue(differentPage.waitForExistence(timeout: 5), "The back arrow should return to the page")
        XCTAssertTrue(sourcePage.waitForNonExistence(timeout: 5), "The source page did not leave")

        backArrow.tap()
        XCTAssertTrue(otherAppsReasonPage.waitForExistence(timeout: 5),
                      "The back arrow should return to the page asking what made the reader stop")
        XCTAssertTrue(waitUntilSelected(meaning, timeout: 5), "The reason chosen should still be chosen")
    }

    /// The question after the page on how Pixfin works differently, which takes one answer: where
    /// the reader heard about Pixfin. Nothing is chosen for the reader, so Continue waits for a
    /// source; another row tapped replaces it. It leads on to the placement page, and the arrow
    /// back finds the page as the reader left it, with the different page behind it. Only rows a
    /// small phone shows above the pinned bar are tapped.
    func testSourcePageTakesOneAnswerThenMovesOn() {
        launch(onboardingSeen: false)
        walkToSourcePage()

        XCTAssertTrue(backArrow.exists, "The page should draw the back arrow")
        let progress = element(AccessibilityID.Onboarding.progress)
        XCTAssertTrue(progress.exists, "The page should draw the progress bar")
        // "Step 13 of 20": after a yes and a reason, every page before it counts.
        assertLabel(progress, contains: "13")
        assertLabel(progress, contains: "20")
        XCTAssertFalse(continueButton.isEnabled, "Nothing is chosen for the reader, so Continue must wait")

        let appStore = sourceRow(.appStore)
        appStore.tap()
        XCTAssertTrue(waitUntilSelected(appStore, timeout: 5), "A tapped source should read as chosen")
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "A source chosen should enable Continue")

        let webSearch = sourceRow(.webSearch)
        webSearch.tap()
        XCTAssertTrue(waitUntilSelected(webSearch, timeout: 5), "Another source tapped should be chosen")
        XCTAssertTrue(waitUntilSelected(appStore, false, timeout: 5), "It should replace the source before it")
        continueButton.tap()

        XCTAssertTrue(placementPage.waitForExistence(timeout: 5),
                      "Continue should keep the source and move on to the placement page")

        backArrow.tap()
        XCTAssertTrue(sourcePage.waitForExistence(timeout: 5), "The back arrow should return to the source page")
        XCTAssertTrue(waitUntilSelected(webSearch, timeout: 5), "The source chosen should still be chosen")
        XCTAssertFalse(appStore.isSelected, "Only the source kept should be chosen")
        XCTAssertTrue(placementPage.waitForNonExistence(timeout: 5), "The placement page did not leave")

        backArrow.tap()
        XCTAssertTrue(differentPage.waitForExistence(timeout: 5),
                      "The back arrow should return to the page on how Pixfin works differently")
    }

    /// The question after the source page: where the reader's companion should live, over that
    /// companion on the home-screen widget. Several answers - nothing is ticked for the reader, so
    /// Continue waits for a place, and a tick comes off when tapped again - and "Just in the app"
    /// stands alone, clearing the rest and cleared by them. It leads on to the Health page, and
    /// the arrow back finds the page as the reader left it, with the source page behind it.
    ///
    /// Whether the page offers the Apple Watch depends on whether the simulator has a watch
    /// paired, so only the rows it draws either way are tapped, scrolled into view first: the
    /// tile above them pushes the last below the pinned bar on the smaller phones.
    func testPlacementPageTakesSeveralAnswersThenMovesOn() {
        launch(onboardingSeen: false)
        walkToPlacementPage(name: "Pip")

        XCTAssertTrue(backArrow.exists, "The page should draw the back arrow")
        let progress = element(AccessibilityID.Onboarding.progress)
        XCTAssertTrue(progress.exists, "The page should draw the progress bar")
        // "Step 14 of 20": after a yes and a reason, every page before it counts.
        assertLabel(progress, contains: "14")
        assertLabel(progress, contains: "20")
        XCTAssertFalse(continueButton.isEnabled, "Nothing is ticked for the reader, so Continue must wait")

        let home = placementRow(.homeScreen)
        scrollIntoView(home)
        home.tap()
        XCTAssertTrue(waitUntilSelected(home, timeout: 5), "A tapped place should read as ticked")
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "A place ticked should enable Continue")

        let lock = placementRow(.lockScreen)
        scrollIntoView(lock)
        lock.tap()
        XCTAssertTrue(waitUntilSelected(lock, timeout: 5), "Another place tapped should be ticked as well")
        XCTAssertTrue(home.isSelected, "The page takes several places, so the first stays ticked")

        lock.tap()
        XCTAssertTrue(waitUntilSelected(lock, false, timeout: 5), "A ticked place tapped again should come off")

        let appOnly = placementRow(.appOnly)
        scrollIntoView(appOnly)
        appOnly.tap()
        XCTAssertTrue(waitUntilSelected(appOnly, timeout: 5), "Just in the app should read as ticked")
        XCTAssertTrue(waitUntilSelected(home, false, timeout: 5), "Just in the app stands alone, clearing the rest")

        scrollIntoView(home)
        home.tap()
        XCTAssertTrue(waitUntilSelected(appOnly, false, timeout: 5), "Another place should clear Just in the app")
        continueButton.tap()

        XCTAssertTrue(healthKitConnect.waitForExistence(timeout: 5),
                      "Continue should keep the place and move on to the Health page")

        backArrow.tap()
        XCTAssertTrue(placementPage.waitForExistence(timeout: 5), "The back arrow should return to the placement page")
        XCTAssertTrue(waitUntilSelected(placementRow(.homeScreen), timeout: 5), "The place kept should still be ticked")

        backArrow.tap()
        XCTAssertTrue(sourcePage.waitForExistence(timeout: 5), "The back arrow should return to the source page")
    }

    /// The Health page asks in the companion's name - "Let Pip see your steps" - which is the
    /// reader's own text, so the same in any language. It is the fourth-to-last step, with the
    /// back arrow still drawn, and its Continue still opens Apple's sheet (mocked in DEBUG; with
    /// no seed it has no steps to give), after which the tour leads on to the question asking when
    /// the reader can walk - not to the plan page, whose week is read on the loader before it.
    func testHealthPageAsksInTheCompanionsName() {
        launch(onboardingSeen: false)
        walkPitchScreens(name: "Pip")

        XCTAssertTrue(healthKitConnect.waitForExistence(timeout: 5), "HealthKit screen not shown")
        let title = healthKitPage.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Pip")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "The Health page should ask in the companion's name")
        XCTAssertTrue(backArrow.exists, "The Health page should draw the back arrow")
        let progress = element(AccessibilityID.Onboarding.progress)
        XCTAssertTrue(progress.exists, "The Health page should draw the progress bar")
        // "Step 15 of 20": after a yes and a reason, every page before it counts.
        assertLabel(progress, contains: "15")
        assertLabel(progress, contains: "20")

        healthKitConnect.tap()
        XCTAssertTrue(walkTimePage.waitForExistence(timeout: 5),
                      "Health answering should lead on to the question asking when the reader can walk")
        XCTAssertFalse(app.buttons[AccessibilityID.Onboarding.planContinue].exists,
                       "The plan page comes after the walk-time page, not straight after Health")
    }

    /// The question after the Health page, which takes one answer and a time: when the reader can
    /// usually walk. Nothing is chosen for the reader, so Continue waits for a row. A time row
    /// chosen draws a time picker in its caption's place, and "It changes day to day" draws none;
    /// another row tapped replaces the answer. The line under the title says the companion's name
    /// - the reader's own text, so the same in any language. The arrow back finds the Health page
    /// answered, and its way on returns to the page with the answer still chosen; Continue after a
    /// time leads on to the weather page, and only past it to the reminders page. Rows below the second are
    /// scrolled into view first, for the smaller phones.
    func testWalkTimePageTakesOneAnswerThenMovesOn() {
        launch(onboardingSeen: false)
        walkToWalkTimePage(name: "Pip")

        XCTAssertTrue(backArrow.exists, "The page should draw the back arrow")
        let progress = element(AccessibilityID.Onboarding.progress)
        XCTAssertTrue(progress.exists, "The page should draw the progress bar")
        // "Step 16 of 20": after a yes and a reason, every page before it counts.
        assertLabel(progress, contains: "16")
        assertLabel(progress, contains: "20")
        let subtitle = walkTimePage.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Pip")).firstMatch
        XCTAssertTrue(subtitle.waitForExistence(timeout: 5), "The page should say the companion's name")
        XCTAssertFalse(continueButton.isEnabled, "Nothing is chosen for the reader, so Continue must wait")
        XCTAssertFalse(walkTimePicker.exists, "With no row chosen, no row draws a picker")

        let lunch = walkTimeRow(.lunch)
        lunch.tap()
        XCTAssertTrue(waitUntilSelected(lunch, timeout: 5), "A tapped row should read as chosen")
        XCTAssertTrue(walkTimePicker.waitForExistence(timeout: 5), "A time row chosen should draw its picker")
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "A row chosen should enable Continue")

        let varies = walkTimeRow(.varies)
        scrollIntoView(varies)
        varies.tap()
        XCTAssertTrue(waitUntilSelected(varies, timeout: 5), "Another row tapped should be chosen")
        XCTAssertTrue(waitUntilSelected(lunch, false, timeout: 5), "It should replace the row before it")
        XCTAssertTrue(walkTimePicker.waitForNonExistence(timeout: 5),
                      "It changes day to day sets no time, so no row draws a picker")

        let evening = walkTimeRow(.evening)
        scrollIntoView(evening)
        evening.tap()
        XCTAssertTrue(waitUntilSelected(evening, timeout: 5), "The evening row tapped should be chosen")
        XCTAssertTrue(walkTimePicker.waitForExistence(timeout: 5), "The evening row should draw its picker")

        // Back to Health, which keeps its answer. Continue returns to the walk-time page.
        backArrow.tap()
        XCTAssertTrue(healthKitPage.waitForExistence(timeout: 5), "The back arrow should return to the Health page")
        XCTAssertTrue(walkTimePage.waitForNonExistence(timeout: 5), "The walk-time page did not leave")
        tapButton(AccessibilityID.Onboarding.healthKitContinue)
        XCTAssertTrue(walkTimePage.waitForExistence(timeout: 5), "Health's way on should return to the walk-time page")
        XCTAssertTrue(waitUntilSelected(walkTimeRow(.evening), timeout: 5), "The row chosen should still be chosen")

        continueButton.tap()
        waitForWeatherPage()
        XCTAssertFalse(remindersPage.exists, "The weather page comes between the walk-time and reminders pages")
    }

    /// The page after the walk-time page: "Pip will know when it's dry" - the name the reader's
    /// own text, so the same in any language - over the companion's tank with a sky above it.
    /// Never asked, its one control is Continue, which presents the system location prompt (mocked
    /// in DEBUG, which grants without a dialog) with nothing in front of it, and the tour leads on
    /// to the reminders page. It counts as "Step 17 of 21", with the back arrow drawn.
    func testWeatherPageAsksThenLeadsOn() {
        launch(onboardingSeen: false)
        walkToWalkTimePage(name: "Pip")
        answerWalkTime(passingWeather: false)
        waitForWeatherPage()

        let title = weatherPage.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Pip")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "The page should say the companion's name")
        XCTAssertTrue(backArrow.exists, "The page should draw the back arrow")
        let progress = element(AccessibilityID.Onboarding.progress)
        XCTAssertTrue(progress.exists, "The page should draw the progress bar")
        assertLabel(progress, contains: "17")
        assertLabel(progress, contains: "21")
        XCTAssertFalse(app.buttons[AccessibilityID.Onboarding.weatherNotNow].exists,
                       "Nothing may stand in front of the location prompt, Not now included")
        XCTAssertFalse(app.buttons[AccessibilityID.Onboarding.weatherOpenSettings].exists,
                       "Open Settings is for a declined permission, not one that can still be asked")

        continueButton.tap()
        waitForRemindersPage()
    }

    /// Location declined, and iOS will not show its prompt a second time, so the page offers
    /// Pixfin's page in Settings in place of Continue, with Not now beside it, which leads on.
    /// (Open Settings isn't tapped: it would background the app to Settings.) `denyPermissions`
    /// makes the mocks report location declined, and Health and notifications too.
    func testWeatherDeclinedOffersSettingsWithAWayPast() {
        launch(onboardingSeen: false, denyPermissions: true)
        walkPitchScreens()
        tapButton(AccessibilityID.Onboarding.healthKitContinue)
        answerWalkTime(passingWeather: false)
        waitForWeatherPage()

        XCTAssertTrue(app.buttons[AccessibilityID.Onboarding.weatherOpenSettings].waitForExistence(timeout: 5),
                      "Declined location should be offered Pixfin's page in Settings")
        XCTAssertFalse(continueButton.exists,
                       "A Continue would ask iOS for a prompt it will not show again")

        tapButton(AccessibilityID.Onboarding.weatherNotNow)
        waitForRemindersPage()
        XCTAssertTrue(element(AccessibilityID.Onboarding.root).exists, "Not now on the weather page must not end the tour")
    }

    /// The page after a time: "Pip will remind you at 12:30 PM" - the name the reader's own text,
    /// so the same in any language - over the reminder as it lands on the Lock Screen. Never asked,
    /// its one control is Continue, which presents Apple's prompt (mocked in DEBUG, which grants
    /// without a dialog) with nothing in front of it, and the tour leads on through the loader to
    /// the plan page. The time kept puts the page on the path, so it counts as "Step 18 of 21",
    /// with the back arrow drawn: back is the weather page, location allowed, whose Continue
    /// returns.
    func testRemindersPageAsksThenLeadsOn() {
        launch(onboardingSeen: false, notificationsNotDetermined: true)
        walkToWalkTimePage(name: "Pip")
        answerWalkTime()
        waitForRemindersPage()

        let title = remindersPage.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Pip")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "The page should say who will remind the reader")
        XCTAssertTrue(backArrow.exists, "The page should draw the back arrow")
        let progress = element(AccessibilityID.Onboarding.progress)
        XCTAssertTrue(progress.exists, "The page should draw the progress bar")
        assertLabel(progress, contains: "18")
        assertLabel(progress, contains: "21")
        XCTAssertFalse(app.buttons[AccessibilityID.Onboarding.remindersNotNow].exists,
                       "Nothing may stand in front of Apple's prompt, Not now included")
        XCTAssertFalse(app.buttons[AccessibilityID.Onboarding.remindersOpenSettings].exists,
                       "Open Settings is for a declined permission, not one that can still be asked")

        backArrow.tap()
        waitForWeatherPage(after: remindersPage)
        continueButton.tap()
        waitForRemindersPage()

        continueButton.tap()
        waitThroughTheLoader()
        XCTAssertTrue(app.buttons[AccessibilityID.Onboarding.planContinue].waitForExistence(timeout: 5),
                      "Apple's prompt answering should lead on through the loader to the plan page")
        XCTAssertFalse(backArrow.exists, "The plan page must not draw a back arrow")
    }

    /// Notifications declined before the page, and iOS will not show its prompt a second time,
    /// so the page offers Pixfin's notification settings in place of Continue, with Not now beside
    /// it, which leads on through the loader - with no reminder row, since none was set - to the
    /// plan page. (Open Settings isn't tapped: it would background the app to Settings.)
    /// `denyPermissions` makes the mocks report notifications declined, and Health too, which the
    /// Health page's Continue advances from that state.
    func testRemindersDeclinedOffersSettingsWithAWayPast() {
        launch(onboardingSeen: false, denyPermissions: true)
        walkPitchScreens()
        tapButton(AccessibilityID.Onboarding.healthKitContinue)
        answerWalkTime()
        waitForRemindersPage()

        XCTAssertTrue(app.buttons[AccessibilityID.Onboarding.remindersOpenSettings].waitForExistence(timeout: 5),
                      "Declined notifications should be offered Pixfin's notification settings")
        XCTAssertFalse(continueButton.exists,
                       "A Continue would ask iOS for a prompt it will not show again")

        tapButton(AccessibilityID.Onboarding.remindersNotNow)
        XCTAssertTrue(buildingPage.waitForExistence(timeout: 5), "Not now should lead on to the loader")
        XCTAssertFalse(buildingRow("reminder").exists, "No reminder was set, so the loader has no reminder row")
        XCTAssertFalse(buildingRow("health").exists, "Nothing is readable, so the loader reads nothing from Health")
        waitThroughTheLoader()
        XCTAssertTrue(app.buttons[AccessibilityID.Onboarding.planContinue].waitForExistence(timeout: 5),
                      "The loader should lead on to the plan page")
        tapButton(AccessibilityID.Onboarding.planContinue)
        passCommit()
        assertOnboardingDismissed()
    }

    /// First-launch onboarding run to the end. HealthKit offers no in-app skip on its
    /// pre-request screen (App Store Guideline 5.1.1(iv) — the user must always reach the
    /// system sheet). The plan page's Continue leads to the commit page even without readable
    /// steps. Let's go completes the tour after the hold.
    func testOnboardingWithoutReadableSteps() {
        launch(onboardingSeen: false, premium: false)
        completeByProceeding()
        assertOnboardingDismissed()
        assertTourHandsOverToTheTank()
    }

    /// The tour's last page for a new reader: the companion grown up in its tank, and a button the
    /// reader holds for its tricks. A tap is a press let go at once, which completes nothing - the
    /// ring runs back as soon as the finger lifts - so Let's go stays away; held for the five
    /// seconds a hold takes, it is complete, Let's go takes the button's place, and it finishes the
    /// tour into that very tank.
    func testCommitPageCompletesTheHoldThenLetsGo() {
        launch(onboardingSeen: false, premium: false)
        walkToTheCommitPage(name: "Pip")

        XCTAssertTrue(commitPage.waitForExistence(timeout: 5), "The plan should lead on to the commit page")
        XCTAssertTrue(commitHold.waitForExistence(timeout: 5), "The commit page should draw its hold button")
        // The name is the reader's own text, so the same in any language.
        assertLabel(commitHold, contains: "Pip")

        commitHold.press(forDuration: 0.4)
        XCTAssertFalse(continueButton.waitForExistence(timeout: 2),
                       "A short press completes nothing: the ring runs back, and Let's go must not appear")
        XCTAssertTrue(commitHold.exists, "The hold button should stay until the hold is complete")

        commitHold.press(forDuration: Self.commitHoldSeconds)
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5), "A full hold should complete, and draw Let's go")
        // It leaves on the swap's transition, so it is waited out rather than caught mid-way.
        XCTAssertTrue(commitHold.waitForNonExistence(timeout: 2), "Let's go should take the hold button's place")
        XCTAssertTrue(element(AccessibilityID.Onboarding.root).exists, "Completing the hold must not end the tour by itself")

        tapButton(AccessibilityID.Onboarding.continueButton)
        assertTourHandsOverToTheTank()
    }

    /// The sheet resolving does not end the tour: past the walk-time and reminders pages and the
    /// loader, it lands on the plan page. Without readable steps, the plan uses the reader's
    /// answers and Continue leads to the commit page.
    func testPlanPageWithoutStepsShowsAPlanAndContinues() {
        launch(onboardingSeen: false, premium: false)
        walkPitchScreens()

        XCTAssertTrue(healthKitConnect.waitForExistence(timeout: 5), "HealthKit screen not shown")
        healthKitConnect.tap()
        answerWalkTime()
        passReminders()
        waitThroughTheLoader()

        XCTAssertTrue(app.buttons[AccessibilityID.Onboarding.planContinue].waitForExistence(timeout: 5),
                      "The plan should offer Continue without readable steps")
        XCTAssertFalse(app.buttons[AccessibilityID.Onboarding.planOpenHealth].exists,
                       "The plan should not send readers to Health")
        XCTAssertFalse(app.buttons[AccessibilityID.Onboarding.planNotNow].exists,
                       "Continue should be the plan's forward action")
        XCTAssertTrue(element(AccessibilityID.Onboarding.root).exists,
                      "The tour must not end on the sheet any more - the plan page is next")
        XCTAssertTrue(element(AccessibilityID.Onboarding.planChart).exists,
                      "Every reader gets a plan, and where it goes")
        XCTAssertFalse(element(AccessibilityID.Onboarding.planAverage).exists,
                       "No week came back, so there are no usual steps to quote")
        XCTAssertFalse(element(AccessibilityID.Onboarding.planCompanion).exists,
                       "Without steps nothing grows, so the page names no days for the companion")
        // No back arrow: behind it is the loader.
        XCTAssertFalse(backArrow.exists, "The plan page must not draw a back arrow")

        tapButton(AccessibilityID.Onboarding.planContinue)
        passCommit()

        assertOnboardingDismissed()
        assertTourHandsOverToTheTank()
    }

    /// The page the tour builds toward: a week of steps comes back, and the reader sees a daily
    /// plan set from their own week, where it goes, how soon walking it grows up the companion -
    /// in its name, the reader's own text, so the same in any language - and their answers
    /// handed back, the reminder the reminders page set among them, on the screen before the
    /// paywall. "How we set it" opens to show the study the plan's target comes from, whose year
    /// is the same in any language. `screenshotProgress` gives the HealthKit mock readable steps
    /// and a varied week, so the Health page opens already connected. The week is read on the
    /// loader, on the way to the plan page.
    func testPlanPageShowsTheReadersWeek() {
        launch(onboardingSeen: false, screenshotProgress: true)
        walkPitchScreens(name: "Pip")

        tapButton(AccessibilityID.Onboarding.healthKitContinue)
        answerWalkTime()
        passReminders()
        waitThroughTheLoader()

        XCTAssertTrue(element(AccessibilityID.Onboarding.planAverage).waitForExistence(timeout: 5),
                      "A week of steps should put the reader's usual steps under the plan")
        XCTAssertFalse(app.buttons[AccessibilityID.Onboarding.planOpenHealth].exists,
                       "Steps came back, so the page has nothing to ask for")
        XCTAssertTrue(element(AccessibilityID.Onboarding.planChart).exists, "The plan should show where it goes")
        assertLabel(element(AccessibilityID.Onboarding.planCompanion), contains: "Pip")
        // The answers card is below a phone's fold.
        let reminderRow = element(AccessibilityID.Onboarding.planReminder)
        scrollIntoView(reminderRow)
        XCTAssertTrue(reminderRow.exists, "The reminder the reminders page set should be handed back")

        let citation = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "2022")).firstMatch
        XCTAssertFalse(citation.exists, "How we set it should start closed")
        tapAny(AccessibilityID.Onboarding.planHowWeSetIt)
        XCTAssertTrue(citation.waitForExistence(timeout: 5), "How we set it should open onto the study behind the target")

        tapButton(AccessibilityID.Onboarding.planContinue)
        passCommit()
        assertOnboardingDismissed()
    }

    /// The page after the last question builds the reader's plan: a count and a bar over a
    /// checklist of what the app does on the way to it - the week read from Health, the usual
    /// pace, today's goal, the reminder the reminders page set and the companion's tank - each
    /// ticking in turn. The tank row says the companion's name, the reader's own text, so the same
    /// in any language. It draws no controls, no back arrow and not the tour's progress bar, and
    /// moves on to the plan by itself. `screenshotProgress` gives the HealthKit mock readable
    /// steps and a week, so the Health row is among the rows.
    func testBuildingPageBuildsThePlanThenMovesOn() {
        launch(onboardingSeen: false, screenshotProgress: true)
        walkPitchScreens(name: "Pip")
        tapButton(AccessibilityID.Onboarding.healthKitContinue)
        answerWalkTime()
        passReminders()

        XCTAssertTrue(buildingPage.waitForExistence(timeout: 5), "The reminders page should lead on to the loader")
        XCTAssertTrue(remindersPage.waitForNonExistence(timeout: 5), "The reminders page did not leave")

        for row in ["health", "pace", "goal", "reminder", "tank"] {
            XCTAssertTrue(buildingRow(row).exists, "The loader should draw its \(row) row")
        }
        assertLabel(buildingRow("tank"), contains: "Pip")
        XCTAssertFalse(backArrow.exists, "The loader must not draw a back arrow")
        XCTAssertFalse(element(AccessibilityID.Onboarding.progress).exists,
                       "The loader must not draw the tour's progress bar")
        XCTAssertFalse(continueButton.exists, "The loader draws no controls")

        XCTAssertTrue(buildingPage.waitForNonExistence(timeout: 10), "The loader should move on by itself")
        XCTAssertTrue(element(AccessibilityID.Onboarding.planAverage).waitForExistence(timeout: 5),
                      "The loader should lead on to the reader's plan")
        tapButton(AccessibilityID.Onboarding.planContinue)
        passCommit()
        assertOnboardingDismissed()
    }

    /// The tour no longer ends on the paywall: a reader who does not pay goes from its last page
    /// straight to the tank of the companion the tour chose, under the name it gave - the first
    /// tank is free - rather than to the new-tank flow asking the question again. It waits for
    /// the launch restore, which has no iCloud to ask in a DEBUG build and so answers at once.
    /// Pixfin says hello and its tap tip; on the next look at the tank it offers its voice, and on
    /// the look after that it offers the how-to for the place they picked, and nothing slides up
    /// until they answer "Show me how".
    /// The Reminders pill counts the reminder set during the tour.
    func testFreeOnboardingStartsTheCompanionsTank() {
        launch(onboardingSeen: false, freeTierSubscription: true)
        completeByProceeding(name: "Pip")
        assertTourHandsOverToTheTank()
        XCTAssertFalse(element(AccessibilityID.CreateTank.themeRoot).exists,
                       "The new-tank flow must not ask for a companion the tour already chose")
        assertLabel(element(AccessibilityID.Tank.creatureScene), contains: "Pip")

        waitForTapTipAndVoiceOffer()
        let guide = element(AccessibilityID.Settings.widgetGuideSheet)
        let showMeHow = app.buttons[AccessibilityID.Tank.diverWidgetGuideShow]
        XCTAssertTrue(showMeHow.waitForExistence(timeout: 20),
                      "On the look after its voice offer Pixfin should offer the how-to for the place the tour asked about")
        XCTAssertFalse(guide.exists, "The how-to must wait for the reader's answer")
        XCTAssertTrue(waitUntilTappable(showMeHow), "Show me how should come in")
        tapCentre(showMeHow)
        XCTAssertTrue(guide.waitForExistence(timeout: 5), "Show me how should put the how-to up")
        XCTAssertTrue(element(AccessibilityID.Settings.widgetGuideSection(WidgetGuide.Place.homeScreen.accessibilityName)).exists,
                      "The how-to should explain the Home Screen the reader ticked")
        // With tabs, a place that is in the guide but not selected has no section on screen
        // either, so it is the missing tabs that say no other place is in it.
        XCTAssertFalse(element(AccessibilityID.Settings.widgetGuideTabs).exists,
                       "The how-to should explain only the places the reader ticked: one, so no tabs")
        XCTAssertFalse(element(AccessibilityID.Settings.widgetGuideSection(WidgetGuide.Place.lockScreen.accessibilityName)).exists,
                       "The how-to should explain only the places the reader ticked")
        tapButton(AccessibilityID.Settings.widgetGuideClose)
        XCTAssertTrue(guide.waitForNonExistence(timeout: 5), "Close should take the how-to down")
        XCTAssertTrue(element(AccessibilityID.Tank.root).exists, "Under the how-to is the companion's tank")

        openTab(AccessibilityID.Tab.settings, label: "Settings", fallbackIndex: 3)
        assertLabel(app.buttons[AccessibilityID.Settings.walkRemindersRow], contains: "1")
    }

    /// A reader StoreKit already counts as premium who walks the whole tour - Get started rather
    /// than Skip ahead - meets no gate, so no purchase starts the companion the tour chose. It is
    /// started all the same, as a purchase at the gate would have started it: the tank of that
    /// companion, under the name the tour gave it, and never the new-tank flow asking for it
    /// again. It waits for the launch restore, which has no iCloud to ask in a DEBUG build and so
    /// answers at once. Pixfin offers the how-to the placement page promised on the look after its
    /// hello, tap tip and voice offer.
    func testPremiumOnboardingStartsTheCompanionsTank() {
        launch(onboardingSeen: false, premium: true)
        completeByProceeding(name: "Pip")
        assertOnboardingDismissed()
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "Existing premium users must go straight to the app")

        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 5),
                      "The tank of the companion the tour chose should be running")
        XCTAssertFalse(element(AccessibilityID.CreateTank.themeRoot).exists,
                       "The new-tank flow must not ask for a companion the tour already chose")
        assertLabel(element(AccessibilityID.Tank.creatureScene), contains: "Pip")

        waitForTapTipAndVoiceOffer()
        let guide = element(AccessibilityID.Settings.widgetGuideSheet)
        let showMeHow = app.buttons[AccessibilityID.Tank.diverWidgetGuideShow]
        XCTAssertTrue(showMeHow.waitForExistence(timeout: 20),
                      "On the look after its voice offer Pixfin should offer the how-to for the place the tour asked about")
        XCTAssertTrue(waitUntilTappable(showMeHow), "Show me how should come in")
        tapCentre(showMeHow)
        XCTAssertTrue(guide.waitForExistence(timeout: 5), "Show me how should put the how-to up")
        XCTAssertTrue(element(AccessibilityID.Settings.widgetGuideSection(WidgetGuide.Place.homeScreen.accessibilityName)).exists,
                      "The how-to should explain the Home Screen the reader ticked")
    }

    /// A subscriber's returning launch, which is the only returning launch that
    /// reaches the app - `launch` defaults to one for that reason.
    func testReturningLaunchDoesNotPresentTheGate() {
        launch(onboardingSeen: true)
        assertAppReachable()
        XCTAssertFalse(element(AccessibilityID.Onboarding.root).exists)
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "A returning launch must not repeat the initial guided paywall")
    }

    /// The Settings replay never re-runs the fresh-install handover, whatever tier
    /// it is run on.
    func testCompletingSettingsReplayDoesNotPresentPaywall() {
        launch(onboardingSeen: true)
        openTab(AccessibilityID.Tab.settings, label: "Settings")
        tapButton(AccessibilityID.Settings.replayOnboardingRow)
        completeReplayByProceeding()

        XCTAssertTrue(element(AccessibilityID.Onboarding.root).waitForNonExistence(timeout: 5))
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "Completing the Settings replay must not repeat the fresh-install offer")
        openTab(AccessibilityID.Tab.tank, label: "Tank")
        assertAppReachable()
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists)
    }

    /// After Health access was denied, Continue advances directly in Pixfin. The mock reports
    /// that access was already decided and no steps are readable.
    func testHealthDeniedContinuesInPixfin() {
        launch(onboardingSeen: false, denyPermissions: true)
        walkPitchScreens()

        let healthKitContinue = app.buttons[AccessibilityID.Onboarding.healthKitContinue]
        XCTAssertTrue(healthKitContinue.waitForExistence(timeout: 5),
                      "Previously denied Health should offer Continue")
        XCTAssertFalse(healthKitConnect.exists, "Continue should not request permission again")
        XCTAssertFalse(app.buttons[AccessibilityID.Onboarding.healthKitOpenHealth].exists)
        XCTAssertFalse(app.buttons[AccessibilityID.Onboarding.healthKitSkip].exists)

        healthKitContinue.tap()
        XCTAssertTrue(walkTimePage.waitForExistence(timeout: 5),
                      "Continue should lead directly to the walk-time page")
        XCTAssertTrue(element(AccessibilityID.Onboarding.root).exists,
                      "Continue on the Health page should keep first-run onboarding open")
        answerWalkTime(.varies)
        XCTAssertTrue(buildingPage.waitForExistence(timeout: 5),
                      "After \"It changes day to day\" the walk-time page should lead straight on to the loader")
        XCTAssertFalse(remindersPage.exists, "It changes day to day sets no time, so there is no reminder to ask about")
        XCTAssertFalse(buildingRow("reminder").exists, "No reminder was set, so the loader has no reminder row")
        waitThroughTheLoader()
        XCTAssertTrue(app.buttons[AccessibilityID.Onboarding.planContinue].waitForExistence(timeout: 5),
                      "The loader should lead on to the plan page")

        tapButton(AccessibilityID.Onboarding.planContinue)
        passCommit()
        assertOnboardingDismissed()
    }

    /// A Health request that **throws** must not strand the user: the tour still moves on.
    ///
    /// This is the regression for the trap App Review found. It belongs at this layer rather
    /// than in `TestStore` because the defect was navigational, not logical - the reducer test
    /// that covered this branch asserted the step did *not* change and looked entirely correct
    /// while doing it. Only driving the real screen shows that the user has nowhere to go: the
    /// Health step deliberately has no skip affordance, so a failure that left the step alone
    /// meant tapping Continue forever. A reviewer did exactly that, six times, and never
    /// reached the app.
    ///
    /// This covers a failure during the first request. `testHealthDeniedContinuesInPixfin`
    /// covers access that had already been decided.
    func testHealthRequestFailureDoesNotTrapTheUser() {
        launch(onboardingSeen: false, healthRequestFails: true)
        walkPitchScreens()

        // The pre-request screen looks exactly as it always does - the failure is only
        // observable after the tap, which is why nothing here is conditional on the flag.
        XCTAssertTrue(healthKitConnect.waitForExistence(timeout: 5), "HealthKit screen not shown")
        healthKitConnect.tap()

        // The alert explains the failure while the user is still on the screen they tapped.
        // Asserting the Health CTA is *still* there is the half that matters: an earlier cut
        // moved on immediately, so this alert rendered over the screen that used to follow
        // and the backdrop and page dots changed behind the modal.
        let alertOK = app.alerts.buttons.firstMatch
        XCTAssertTrue(alertOK.waitForExistence(timeout: 5), "A failed Health request should explain itself in an alert")
        XCTAssertTrue(healthKitConnect.exists, "The alert must be read against the Health screen, not a screen the flow already moved to")

        // Dismissing is what moves them on - and it has to, because this step has no skip.
        // It leads on as every way off the Health page does, to the walk-time page, which needs
        // nothing from Health, and past it, the reminders page and the loader to the plan page.
        // Continue moves forward even on a device where Health access is restricted.
        alertOK.tap()
        XCTAssertTrue(walkTimePage.waitForExistence(timeout: 5),
                      "Dismissing the alert should lead on to the walk-time page")
        answerWalkTime()
        passReminders()
        waitThroughTheLoader()
        XCTAssertTrue(app.buttons[AccessibilityID.Onboarding.planContinue].waitForExistence(timeout: 5),
                      "The loader should lead on to the plan page")
        tapButton(AccessibilityID.Onboarding.planContinue)
        passCommit()
        assertOnboardingDismissed()
    }

    /// Replaying the tour when Health is already granted: the permission screen confirms
    /// access and offers a forward button instead of the request CTA. `seedNearCompleteTank`
    /// seeds the HealthKit step mock (one step short of a 40,000-step tank, so the Health
    /// probe finds steps and reads connected), landing the screen in the "already granted"
    /// state. The mock's steps all sit on today, so the week before it holds nothing - the
    /// plan page shows the plan the reader's answers set rather than their week's.
    func testPermissionsAlreadyGrantedShowContinue() {
        launch(onboardingSeen: false, seedNearCompleteTank: true)
        walkPitchScreens()

        // Continue uses the existing HealthKit connection. The walk-time page
        // follows it, then the reminders page, where the notifications mock reports them already
        // allowed, then the loader and the plan page, and that page's Continue ends the tour.
        let healthKitContinue = app.buttons[AccessibilityID.Onboarding.healthKitContinue]
        XCTAssertTrue(healthKitContinue.waitForExistence(timeout: 5),
                      "HealthKit screen should confirm the connection with a forward button")
        XCTAssertFalse(healthKitConnect.exists,
                       "The Connect CTA must not show when Health is already connected")
        healthKitContinue.tap()
        answerWalkTime()
        passReminders()
        waitThroughTheLoader()

        XCTAssertTrue(element(AccessibilityID.Onboarding.planChart).waitForExistence(timeout: 5),
                      "Too little of a week still gets a plan, from the reader's answers")
        XCTAssertFalse(element(AccessibilityID.Onboarding.planAverage).exists,
                       "No week to read, so there are no usual steps to quote")
        tapButton(AccessibilityID.Onboarding.planContinue)
        passCommit()
        assertOnboardingDismissed()
    }

    // MARK: - Page one's way out for somebody who already pays

    /// Once StoreKit has said the reader pays, page one offers the way out without asking it
    /// again. `premium` seeds a lifetime entitlement at launch, which is what the launch
    /// reconcile leaves behind for a subscriber whose purchases have synced.
    func testSkipAheadTakesASubscriberThroughHealthIntoTheApp() {
        launch(onboardingSeen: false, premium: true)
        let skipAhead = app.buttons[AccessibilityID.Onboarding.conceptSkipAhead]
        XCTAssertTrue(skipAhead.waitForExistence(timeout: 5),
                      "Page one should offer Skip ahead to a reader StoreKit already says pays")
        skipAhead.tap()

        XCTAssertTrue(healthKitConnect.waitForExistence(timeout: 5), "Skip ahead should lead straight to Health")
        healthKitConnect.tap()

        assertOnboardingDismissed()
        assertAppReachable()
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "A subscriber who skipped ahead must not meet the gate")
    }

    // MARK: - Element shortcuts

    private var conceptNext: XCUIElement { app.buttons[AccessibilityID.Onboarding.conceptNext] }
    private var healthKitConnect: XCUIElement { app.buttons[AccessibilityID.Onboarding.healthKitConnect] }
    private var backArrow: XCUIElement { app.buttons[AccessibilityID.Onboarding.back] }
    /// The companion page's carousel. Type-agnostic: it is one adjustable element, not a button.
    private var companionCarousel: XCUIElement { element(AccessibilityID.Onboarding.companionCarousel) }
    /// The shell's Continue, under the companion page and the naming page alike, and the meet
    /// page's and the commit page's Let's go.
    private var continueButton: XCUIElement { app.buttons[AccessibilityID.Onboarding.continueButton] }
    /// The commit page's hold button. One element with the button trait, held rather than tapped.
    private var commitHold: XCUIElement { app.buttons[AccessibilityID.Onboarding.commitHold] }
    private var namingField: XCUIElement { app.textFields[AccessibilityID.Onboarding.namingField] }
    /// The meet page's root, which the shell puts on it. Type-agnostic: it is a container.
    private var meetPage: XCUIElement { element(AccessibilityID.Onboarding.page("meet")) }
    /// The meet page's bar. Type-agnostic: it is one adjustable element, its thumb and the line
    /// under it part of it.
    private var meetGrowthBar: XCUIElement { element(AccessibilityID.Onboarding.meetGrowthBar) }
    /// The diving buddy's page's root, which the shell puts on it. Type-agnostic: it is a container.
    private var diverPage: XCUIElement { element(AccessibilityID.Onboarding.page("diver")) }
    /// The diving buddy with its line on its page. Type-agnostic: it is a container.
    private var diverBuddy: XCUIElement { element(AccessibilityID.Onboarding.diver) }
    /// The goal page's root, which the shell puts on it. Type-agnostic: it is a container.
    private var goalPage: XCUIElement { element(AccessibilityID.Onboarding.page("goal")) }
    /// The companion's disc at the end of the top band, on the question pages. Type-agnostic: it
    /// is one element with no label, not a button or an image.
    private var companionBadge: XCUIElement { element(AccessibilityID.Onboarding.companionBadge) }

    /// A row on the goal page. Its id takes the option's raw value, hyphenated.
    private func goalRow(_ goal: OnboardingProfile.Goal) -> XCUIElement {
        app.buttons[AccessibilityID.Onboarding.option(
            page: "goal",
            option: goal.rawValue.replacingOccurrences(of: "_", with: "-")
        )]
    }

    /// The activity page's root, which the shell puts on it. Type-agnostic: it is a container.
    private var activityPage: XCUIElement { element(AccessibilityID.Onboarding.page("activity")) }

    /// A row on the activity page. Its id takes the option's raw value, hyphenated.
    private func activityRow(_ activity: OnboardingProfile.Activity) -> XCUIElement {
        app.buttons[AccessibilityID.Onboarding.option(
            page: "activity",
            option: activity.rawValue.replacingOccurrences(of: "_", with: "-")
        )]
    }

    /// The obstacles page's root, which the shell puts on it. Type-agnostic: it is a container.
    private var obstaclesPage: XCUIElement { element(AccessibilityID.Onboarding.page("obstacles")) }

    /// A row on the obstacles page. Its id takes the option's raw value, hyphenated.
    private func obstaclesRow(_ obstacle: OnboardingProfile.Obstacle) -> XCUIElement {
        app.buttons[AccessibilityID.Onboarding.option(
            page: "obstacles",
            option: obstacle.rawValue.replacingOccurrences(of: "_", with: "-")
        )]
    }

    /// The how-it-helps page's root, which the shell puts on it. Type-agnostic: it is a
    /// container.
    private var howItHelpsPage: XCUIElement { element(AccessibilityID.Onboarding.page("how-it-helps")) }

    /// A card on the how-it-helps page, by the obstacle it answers. Type-agnostic: a card is
    /// one element, its line and sentence read together, and not a button.
    private func howItHelpsCard(_ obstacle: OnboardingProfile.Obstacle) -> XCUIElement {
        element(AccessibilityID.Onboarding.howItHelpsCard(obstacle.rawValue.replacingOccurrences(of: "_", with: "-")))
    }

    /// The other-apps page's root, which the shell puts on it. Type-agnostic: it is a container.
    private var otherAppsPage: XCUIElement { element(AccessibilityID.Onboarding.page("other-apps")) }

    /// A row on the other-apps page. Its id takes the option's raw value, hyphenated.
    private func otherAppsRow(_ answer: OnboardingProfile.OtherApps) -> XCUIElement {
        app.buttons[AccessibilityID.Onboarding.option(
            page: "other-apps",
            option: answer.rawValue.replacingOccurrences(of: "_", with: "-")
        )]
    }

    /// The other-apps-reason page's root, which the shell puts on it. Type-agnostic: it is a
    /// container.
    private var otherAppsReasonPage: XCUIElement { element(AccessibilityID.Onboarding.page("other-apps-reason")) }

    /// A row on the other-apps-reason page. Its id takes the option's raw value, hyphenated.
    private func otherAppsReasonRow(_ reason: OnboardingProfile.OtherAppsReason) -> XCUIElement {
        app.buttons[AccessibilityID.Onboarding.option(
            page: "other-apps-reason",
            option: reason.rawValue.replacingOccurrences(of: "_", with: "-")
        )]
    }

    /// The different page's root, which the shell puts on it. Type-agnostic: it is a container.
    private var differentPage: XCUIElement { element(AccessibilityID.Onboarding.page("different")) }

    /// The source page's root, which the shell puts on it. Type-agnostic: it is a container.
    private var sourcePage: XCUIElement { element(AccessibilityID.Onboarding.page("source")) }

    /// The placement page's root, which the shell puts on it. Type-agnostic: it is a container.
    private var placementPage: XCUIElement { element(AccessibilityID.Onboarding.page("placement")) }

    /// The Health page's root, which the shell puts on it. Type-agnostic: it is a container.
    private var healthKitPage: XCUIElement { element(AccessibilityID.Onboarding.page("health-kit")) }

    /// The walk-time page's root, which the shell puts on it. Type-agnostic: it is a container.
    private var walkTimePage: XCUIElement { element(AccessibilityID.Onboarding.page("walk-time")) }

    /// The reminders page's root, which the shell puts on it. Type-agnostic: it is a container.
    private var weatherPage: XCUIElement { element(AccessibilityID.Onboarding.page("weather")) }
    private var remindersPage: XCUIElement { element(AccessibilityID.Onboarding.page("reminders")) }

    /// The loader's root, which the shell puts on it. Type-agnostic: it is a container.
    private var buildingPage: XCUIElement { element(AccessibilityID.Onboarding.page("building")) }


    /// The commit page's root, which the shell puts on it. Type-agnostic: it is a container.
    private var commitPage: XCUIElement { element(AccessibilityID.Onboarding.page("commit")) }

    /// A row on the loader's checklist, by the row's name (`health`, `pace`, `goal`, `reminder`,
    /// `tank`). Type-agnostic: a row is one element, its words and whether it is done read
    /// together.
    private func buildingRow(_ row: String) -> XCUIElement {
        element(AccessibilityID.Onboarding.buildingRow(row))
    }

    /// The walk-time page's time picker, drawn on the chosen row when it has a time. Type-agnostic:
    /// a compact date picker is its own kind of element.
    private var walkTimePicker: XCUIElement { element(AccessibilityID.Onboarding.walkTimePicker) }

    /// A row on the walk-time page. Its id takes the option's raw value, hyphenated.
    private func walkTimeRow(_ option: OnboardingProfile.WalkTime.Option) -> XCUIElement {
        app.buttons[AccessibilityID.Onboarding.option(
            page: "walk-time",
            option: option.rawValue.replacingOccurrences(of: "_", with: "-")
        )]
    }

    /// A row on the placement page. Its id takes the place's raw value, hyphenated.
    private func placementRow(_ placement: OnboardingProfile.Placement) -> XCUIElement {
        app.buttons[AccessibilityID.Onboarding.option(
            page: "placement",
            option: placement.rawValue.replacingOccurrences(of: "_", with: "-")
        )]
    }

    /// A row on the source page. Its id takes the source's raw value, hyphenated.
    private func sourceRow(_ source: OnboardingProfile.Source) -> XCUIElement {
        app.buttons[AccessibilityID.Onboarding.option(
            page: "source",
            option: source.rawValue.replacingOccurrences(of: "_", with: "-")
        )]
    }

    // MARK: - Flow helpers

    /// Advances through the pages before Health - the first page, the companion page with a
    /// creature chosen, the naming page, the meet page, the goal page with a goal ticked, the
    /// activity page with an answer chosen, the obstacles page with an obstacle ticked, the page
    /// answering it, the other-apps page answering yes, the question asked after a yes with a
    /// reason chosen, the page answering that, the source page with a source chosen and the
    /// placement page with the Home Screen ticked - leaving the HealthKit screen showing. The
    /// creature is named "Pip" unless `name` gives it another.
    private func walkPitchScreens(name: String = "Pip") {
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Onboarding did not appear")
        conceptNext.tap()
        chooseCompanion()
        continueButton.tap()
        nameCompanion(name)
        meetCompanion()
        passDiver()
        answerGoal()
        answerActivity()
        answerObstacles()
        passHowItHelps()
        answerOtherApps(.yes)
        answerOtherAppsReason()
        passDifferent()
        answerSource()
        answerPlacement()
    }

    /// Advances to the goal page, with a companion chosen and named "Pip"
    /// unless `name` gives it another, past the diving buddy's page, and waits for that page to
    /// have gone.
    private func walkToGoalPage(name: String = "Pip", file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "Onboarding did not appear", file: file, line: line)
        conceptNext.tap()
        chooseCompanion(file: file, line: line)
        continueButton.tap()
        nameCompanion(name, file: file, line: line)
        meetCompanion(file: file, line: line)
        passDiver(file: file, line: line)
        waitForGoalPage(file: file, line: line)
    }

    /// Waits for the goal page, and for the diving buddy's page before it to have gone.
    ///
    /// **The page before must have gone before anything is asked of Continue**, for
    /// `meetCompanion`'s reason: the diving buddy's Continue and this page's take the same id,
    /// and cross-fade in the pinned bar while the pages slide.
    private func waitForGoalPage(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(goalPage.waitForExistence(timeout: 5), "The goal page did not appear", file: file, line: line)
        XCTAssertTrue(diverPage.waitForNonExistence(timeout: 5), "The diving buddy's page did not leave",
                      file: file, line: line)
    }

    /// Passes the diving buddy's page with its Continue, once the meet page has gone, for
    /// `meetCompanion`'s reason: their forward buttons take the same id and cross-fade in the
    /// pinned bar while the pages slide.
    private func passDiver(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(diverPage.waitForExistence(timeout: 5), "The diving buddy's page did not appear",
                      file: file, line: line)
        XCTAssertTrue(meetPage.waitForNonExistence(timeout: 5), "The page before the diving buddy's did not leave",
                      file: file, line: line)
        XCTAssertTrue(diverBuddy.waitForExistence(timeout: 5), "The page should draw the diving buddy",
                      file: file, line: line)
        continueButton.tap()
    }

    /// Passes the goal page with one goal ticked.
    private func answerGoal(file: StaticString = #filePath, line: UInt = #line) {
        waitForGoalPage(file: file, line: line)
        goalRow(.energy).tap()
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "A goal ticked should enable Continue",
                      file: file, line: line)
        continueButton.tap()
    }

    /// Advances to the activity page, past the goal page with a goal ticked, and waits for the
    /// goal page to have gone. The companion is named "Pip" unless `name` gives it another.
    private func walkToActivityPage(name: String = "Pip", file: StaticString = #filePath, line: UInt = #line) {
        walkToGoalPage(name: name, file: file, line: line)
        answerGoal(file: file, line: line)
        waitForActivityPage(file: file, line: line)
    }

    /// Waits for the activity page, and for the goal page to have gone - for `waitForGoalPage`'s
    /// reason: the two pages' Continues take the same id, and cross-fade in the pinned bar
    /// while the pages slide.
    private func waitForActivityPage(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(activityPage.waitForExistence(timeout: 5), "The activity page did not appear",
                      file: file, line: line)
        XCTAssertTrue(goalPage.waitForNonExistence(timeout: 5), "The goal page did not leave",
                      file: file, line: line)
    }

    /// Passes the activity page with one answer chosen.
    private func answerActivity(file: StaticString = #filePath, line: UInt = #line) {
        waitForActivityPage(file: file, line: line)
        activityRow(.someWalking).tap()
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "An answer chosen should enable Continue",
                      file: file, line: line)
        continueButton.tap()
    }

    /// Advances to the obstacles page, past the activity page with an answer chosen, and waits
    /// for the activity page to have gone. The companion is named "Pip" unless `name`
    /// gives it another.
    private func walkToObstaclesPage(name: String = "Pip", file: StaticString = #filePath, line: UInt = #line) {
        walkToActivityPage(name: name, file: file, line: line)
        answerActivity(file: file, line: line)
        waitForObstaclesPage(file: file, line: line)
    }

    /// Waits for the obstacles page, and for the activity page to have gone - for
    /// `waitForGoalPage`'s reason: the two pages' Continues take the same id, and cross-fade in
    /// the pinned bar while the pages slide.
    private func waitForObstaclesPage(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(obstaclesPage.waitForExistence(timeout: 5), "The obstacles page did not appear",
                      file: file, line: line)
        XCTAssertTrue(activityPage.waitForNonExistence(timeout: 5), "The activity page did not leave",
                      file: file, line: line)
    }

    /// Passes the obstacles page with one obstacle ticked.
    private func answerObstacles(file: StaticString = #filePath, line: UInt = #line) {
        waitForObstaclesPage(file: file, line: line)
        obstaclesRow(.busy).tap()
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "An obstacle ticked should enable Continue",
                      file: file, line: line)
        continueButton.tap()
    }

    /// Waits for the how-it-helps page, and for the obstacles page to have gone - for
    /// `waitForGoalPage`'s reason: the two pages' Continues take the same id, and cross-fade in
    /// the pinned bar while the pages slide.
    private func waitForHowItHelpsPage(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(howItHelpsPage.waitForExistence(timeout: 5), "The how-it-helps page did not appear",
                      file: file, line: line)
        XCTAssertTrue(obstaclesPage.waitForNonExistence(timeout: 5), "The obstacles page did not leave",
                      file: file, line: line)
    }

    /// Passes the how-it-helps page with its Continue, which never waits: the page asks for
    /// nothing.
    private func passHowItHelps(file: StaticString = #filePath, line: UInt = #line) {
        waitForHowItHelpsPage(file: file, line: line)
        continueButton.tap()
    }

    /// Advances to the other-apps page, past the obstacles page with an obstacle ticked and the
    /// page answering it, and waits for that page to have gone. The companion is named
    /// "Pip" unless `name` gives it another.
    private func walkToOtherAppsPage(name: String = "Pip", file: StaticString = #filePath, line: UInt = #line) {
        walkToObstaclesPage(name: name, file: file, line: line)
        answerObstacles(file: file, line: line)
        passHowItHelps(file: file, line: line)
        waitForOtherAppsPage(file: file, line: line)
    }

    /// Waits for the other-apps page, and for the how-it-helps page to have gone - for
    /// `waitForGoalPage`'s reason: the two pages' Continues take the same id, and cross-fade in
    /// the pinned bar while the pages slide.
    private func waitForOtherAppsPage(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(otherAppsPage.waitForExistence(timeout: 5), "The other-apps page did not appear",
                      file: file, line: line)
        XCTAssertTrue(howItHelpsPage.waitForNonExistence(timeout: 5), "The how-it-helps page did not leave",
                      file: file, line: line)
    }

    /// Passes the other-apps page with `answer`: a yes leads on to the question asking what made
    /// the reader stop, and a no past it, to the page on how Pixfin works differently.
    private func answerOtherApps(
        _ answer: OnboardingProfile.OtherApps,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        waitForOtherAppsPage(file: file, line: line)
        otherAppsRow(answer).tap()
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "An answer chosen should enable Continue",
                      file: file, line: line)
        continueButton.tap()
    }

    /// Waits for the other-apps-reason page, and for the other-apps page to have gone - for
    /// `waitForGoalPage`'s reason: the two pages' Continues take the same id, and cross-fade in
    /// the pinned bar while the pages slide.
    private func waitForOtherAppsReasonPage(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(otherAppsReasonPage.waitForExistence(timeout: 5), "The other-apps-reason page did not appear",
                      file: file, line: line)
        XCTAssertTrue(otherAppsPage.waitForNonExistence(timeout: 5), "The other-apps page did not leave",
                      file: file, line: line)
    }

    /// Passes the other-apps-reason page with one reason chosen: the first row, which a small
    /// phone shows above the pinned bar.
    private func answerOtherAppsReason(file: StaticString = #filePath, line: UInt = #line) {
        waitForOtherAppsReasonPage(file: file, line: line)
        otherAppsReasonRow(.streak).tap()
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "A reason chosen should enable Continue",
                      file: file, line: line)
        continueButton.tap()
    }

    /// Waits for the different page, and for the page before it to have gone - the reason page
    /// after a yes, the other-apps page after a no - for `waitForGoalPage`'s reason: the two
    /// pages' Continues take the same id, and cross-fade in the pinned bar while the pages slide.
    private func waitForDifferentPage(
        leaving previous: XCUIElement,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(differentPage.waitForExistence(timeout: 5), "The different page did not appear",
                      file: file, line: line)
        XCTAssertTrue(previous.waitForNonExistence(timeout: 5), "The page before it did not leave",
                      file: file, line: line)
    }

    /// Passes the different page, reached after a yes and a reason, with its Continue, which never
    /// waits: the page asks for nothing.
    private func passDifferent(file: StaticString = #filePath, line: UInt = #line) {
        waitForDifferentPage(leaving: otherAppsReasonPage, file: file, line: line)
        continueButton.tap()
    }

    /// Advances to the source page, past the other-apps page answering yes, the question asked
    /// after it with a reason chosen and the page answering that, and waits for that page to have
    /// gone. The companion is named "Pip" unless `name` gives it another.
    private func walkToSourcePage(name: String = "Pip", file: StaticString = #filePath, line: UInt = #line) {
        walkToOtherAppsPage(name: name, file: file, line: line)
        answerOtherApps(.yes, file: file, line: line)
        answerOtherAppsReason(file: file, line: line)
        passDifferent(file: file, line: line)
        waitForSourcePage(file: file, line: line)
    }

    /// Waits for the source page, and for the different page to have gone - for
    /// `waitForGoalPage`'s reason: the two pages' Continues take the same id, and cross-fade in
    /// the pinned bar while the pages slide.
    private func waitForSourcePage(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(sourcePage.waitForExistence(timeout: 5), "The source page did not appear",
                      file: file, line: line)
        XCTAssertTrue(differentPage.waitForNonExistence(timeout: 5), "The different page did not leave",
                      file: file, line: line)
    }

    /// Passes the source page with one source chosen: the first row, which a small phone shows
    /// above the pinned bar.
    private func answerSource(file: StaticString = #filePath, line: UInt = #line) {
        waitForSourcePage(file: file, line: line)
        sourceRow(.appStore).tap()
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "A source chosen should enable Continue",
                      file: file, line: line)
        continueButton.tap()
    }

    /// Advances to the placement page, past the source page with a source chosen, and waits for
    /// that page to have gone. The companion is named "Pip" unless `name` gives it another.
    private func walkToPlacementPage(name: String = "Pip", file: StaticString = #filePath, line: UInt = #line) {
        walkToSourcePage(name: name, file: file, line: line)
        answerSource(file: file, line: line)
        waitForPlacementPage(file: file, line: line)
    }

    /// Waits for the placement page, and for the source page to have gone - for
    /// `waitForGoalPage`'s reason: the two pages' Continues take the same id, and cross-fade in
    /// the pinned bar while the pages slide.
    private func waitForPlacementPage(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(placementPage.waitForExistence(timeout: 5), "The placement page did not appear",
                      file: file, line: line)
        XCTAssertTrue(sourcePage.waitForNonExistence(timeout: 5), "The source page did not leave",
                      file: file, line: line)
    }

    /// Passes the placement page with the Home Screen ticked: its first row, which every phone
    /// shows above the pinned bar, under the tile.
    private func answerPlacement(file: StaticString = #filePath, line: UInt = #line) {
        waitForPlacementPage(file: file, line: line)
        let home = placementRow(.homeScreen)
        scrollIntoView(home)
        home.tap()
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "A place ticked should enable Continue",
                      file: file, line: line)
        continueButton.tap()
    }

    /// Advances to the walk-time page, past the Health page with its Connect - Apple's sheet is
    /// mocked in DEBUG, and with no seed it has no steps to give - and waits for the Health page
    /// to have gone. The companion is named "Pip" unless `name` gives it another.
    private func walkToWalkTimePage(name: String = "Pip", file: StaticString = #filePath, line: UInt = #line) {
        walkPitchScreens(name: name)
        XCTAssertTrue(healthKitConnect.waitForExistence(timeout: 5), "HealthKit screen not shown",
                      file: file, line: line)
        healthKitConnect.tap()
        waitForWalkTimePage(file: file, line: line)
    }

    /// Waits for the walk-time page, and for the page it came from - the Health page, unless
    /// `after` names another - to have gone.
    private func waitForWalkTimePage(
        after previous: XCUIElement? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(walkTimePage.waitForExistence(timeout: 5), "The walk-time page did not appear",
                      file: file, line: line)
        XCTAssertTrue((previous ?? healthKitPage).waitForNonExistence(timeout: 5), "The page before did not leave",
                      file: file, line: line)
    }

    /// Waits for the reminders page, and for the weather page before it to have gone - for
    /// `waitForGoalPage`'s reason: the two pages' Continues take the same id, and cross-fade in
    /// the pinned bar while the pages slide.
    private func waitForRemindersPage(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(remindersPage.waitForExistence(timeout: 5), "The reminders page did not appear",
                      file: file, line: line)
        XCTAssertTrue(weatherPage.waitForNonExistence(timeout: 5), "The weather page did not leave",
                      file: file, line: line)
    }

    /// Waits for the weather page, and for the walk-time page - or, in the Settings replay, the
    /// Health page - to have gone, for the same reason.
    private func waitForWeatherPage(
        after previous: XCUIElement? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(weatherPage.waitForExistence(timeout: 5), "The weather page did not appear",
                      file: file, line: line)
        XCTAssertTrue((previous ?? walkTimePage).waitForNonExistence(timeout: 5), "The page before did not leave",
                      file: file, line: line)
    }

    /// Passes the weather page by whichever control it draws: its Continue, which presents the
    /// location prompt - the DEBUG location mock grants it with no dialog - or, with location
    /// declined (`denyPermissions`), Not now beside Open Settings.
    private func passWeather(
        after previous: XCUIElement? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        waitForWeatherPage(after: previous, file: file, line: line)
        let notNow = app.buttons[AccessibilityID.Onboarding.weatherNotNow]
        if notNow.waitForExistence(timeout: 1) {
            notNow.tap()
        } else {
            continueButton.tap()
        }
    }

    /// Passes the reminders page with its Continue. The DEBUG notifications mock reports
    /// notifications already allowed unless a launch flag says otherwise, so Continue sets the
    /// reminder and leads on to the loader with no prompt.
    private func passReminders(file: StaticString = #filePath, line: UInt = #line) {
        waitForRemindersPage(file: file, line: line)
        continueButton.tap()
    }

    /// Waits out the loader, which takes no taps and moves on to the plan by itself in about four
    /// seconds: its page, and then its page gone. Ten seconds for the second, for a slow
    /// simulator.
    private func waitThroughTheLoader(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(buildingPage.waitForExistence(timeout: 5), "The loader did not appear",
                      file: file, line: line)
        XCTAssertTrue(buildingPage.waitForNonExistence(timeout: 10), "The loader did not move on by itself",
                      file: file, line: line)
    }

    /// Passes the walk-time page with `option` chosen, at the time its row suggests: the lunch
    /// row by default, which every phone shows above the pinned bar - and then the weather page
    /// after it, unless `passingWeather` is false. A time leads on from there to the reminders
    /// page, and "It changes day to day" to the loader.
    private func answerWalkTime(
        _ option: OnboardingProfile.WalkTime.Option = .lunch,
        passingWeather: Bool = true,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        waitForWalkTimePage(file: file, line: line)
        let row = walkTimeRow(option)
        scrollIntoView(row)
        row.tap()
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "A row chosen should enable Continue",
                      file: file, line: line)
        continueButton.tap()
        if passingWeather { passWeather(file: file, line: line) }
    }

    /// Passes the meet page with its Let's go.
    ///
    /// **It waits for the naming page to have gone first.** The meet page's Let's go takes the
    /// same id as the naming page's Continue, and the two cross-fade in the pinned bar while
    /// the pages slide, so a tap in that moment would find two buttons. The naming page leaves
    /// with the same move, so once its field has gone, one button is left.
    private func meetCompanion(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(meetPage.waitForExistence(timeout: 5), "The meet page did not appear",
                      file: file, line: line)
        XCTAssertTrue(namingField.waitForNonExistence(timeout: 5), "The naming page did not leave",
                      file: file, line: line)
        continueButton.tap()
    }

    /// Passes the naming page: types `name` into its field over the suggested name it opens
    /// holding, and keeps it.
    private func nameCompanion(_ name: String = "Pip", file: StaticString = #filePath, line: UInt = #line) {
        // Both pages use the same Continue identifier during the transition.
        XCTAssertTrue(companionCarousel.waitForNonExistence(timeout: 5), "The companion page did not leave",
                      file: file, line: line)
        XCTAssertTrue(waitUntilHittable(namingField), "The companion name field could not be tapped",
                      file: file, line: line)
        namingField.tap()
        clearAndType(namingField, name)
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "The name should be one Continue can keep",
                      file: file, line: line)
        continueButton.tap()
    }

    /// Chooses whichever creature's tank is under the tap on the companion page, and waits for
    /// Continue to come on. The row drifts, so which creature that is depends on the moment;
    /// what matters here is that one is chosen.
    ///
    /// **A tap can land in the water between two tanks**, which chooses nothing - but any tap
    /// on the row stops it for good. So a second tap a quarter of the way along, a hundred
    /// points or so from the first on a phone, lands on a tank: the gaps are 8 pt wide and a
    /// tank's width apart.
    private func chooseCompanion(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(companionCarousel.waitForExistence(timeout: 5), "The companion page did not appear",
                      file: file, line: line)
        companionCarousel.tap()
        if !waitUntilEnabled(continueButton, timeout: 2) {
            companionCarousel.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).tap()
        }
        XCTAssertTrue(waitUntilEnabled(continueButton, timeout: 5), "Choosing a tank should enable Continue",
                      file: file, line: line)
    }

    /// Waits until `element` is enabled - or, with `enabled` false, disabled.
    private func waitUntilEnabled(_ element: XCUIElement, _ enabled: Bool = true, timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "isEnabled == %@", NSNumber(value: enabled))
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Waits until `element`'s accessibility value is `expected`.
    private func waitUntilValue(_ element: XCUIElement, is expected: String, timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "value == %@", expected)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Waits until `element`'s accessibility value holds `text` at least twice. A regular
    /// expression rather than a count, so the predicate stays a format string the element is
    /// read through, as every other wait here is.
    private func waitUntilValue(_ element: XCUIElement, containsTwice text: String, timeout: TimeInterval) -> Bool {
        let once = NSRegularExpression.escapedPattern(for: text)
        let predicate = NSPredicate(format: "value MATCHES %@", "(?s).*\(once).*\(once).*")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Waits until `element` is selected - or, with `selected` false, not. A question page's
    /// rows carry the selected trait when chosen, which is what VoiceOver says and what this
    /// reads.
    private func waitUntilSelected(_ element: XCUIElement, _ selected: Bool = true, timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "isSelected == %@", NSNumber(value: selected))
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// From the first onboarding screen, proceeds through HealthKit via "Continue" - its
    /// pre-request screen has no in-app skip (the system sheet always shows, mocked in
    /// DEBUG) - then past the walk-time page with the lunch row chosen, the reminders page, where
    /// the mock reports notifications allowed, so Continue sets the reminder, the loader, which
    /// moves on by itself, and the plan page. Continue leads to the commit page, whose Let's go
    /// ends the tour after its hold is complete.
    private func completeByProceeding(name: String = "Pip") {
        walkToTheCommitPage(name: name)
        passCommit()
    }

    /// From the first onboarding screen to the commit page, the way `completeByProceeding` goes.
    private func walkToTheCommitPage(name: String = "Pip") {
        walkPitchScreens(name: name)
        XCTAssertTrue(healthKitConnect.waitForExistence(timeout: 5), "HealthKit screen not shown")
        healthKitConnect.tap()
        answerWalkTime()
        passReminders()
        waitThroughTheLoader()
        tapButton(AccessibilityID.Onboarding.planContinue)
    }

    /// How long the tests hold the commit page's button: past the seven seconds a hold takes to
    /// complete, with room for a slow simulator.
    private static let commitHoldSeconds: TimeInterval = 8

    /// The commit page, where the plan's Continue leads a new reader: there, with no
    /// back arrow and no progress bar, and no Let's go until its hold is complete. Holding its
    /// button completes the hold, Let's go takes the button's place, and Let's go finishes the
    /// tour, as the new reader's last page. The page asks for no rating.
    private func passCommit(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(commitPage.waitForExistence(timeout: 5),
                      "The plan should lead on to the commit page", file: file, line: line)
        XCTAssertFalse(backArrow.exists, "The commit page must not draw a back arrow", file: file, line: line)
        XCTAssertFalse(element(AccessibilityID.Onboarding.progress).exists,
                       "The commit page must not draw the progress bar", file: file, line: line)
        XCTAssertTrue(commitHold.waitForExistence(timeout: 5),
                      "The commit page should draw its hold button", file: file, line: line)
        XCTAssertFalse(continueButton.exists, "Let's go must wait for a complete hold", file: file, line: line)

        commitHold.press(forDuration: Self.commitHoldSeconds)
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5),
                      "Holding the button should complete the hold, and draw Let's go", file: file, line: line)
        XCTAssertTrue(commitHold.waitForNonExistence(timeout: 2),
                      "Let's go should take the hold button's place", file: file, line: line)
        tapButton(AccessibilityID.Onboarding.continueButton, file: file, line: line)
    }

    /// The Settings replay's own path: the first page, then Health, then the plan page. It
    /// has no companion page and asks no questions - the replay is there to reach Health and
    /// re-read the plan - so the first page's Next leads straight to the Health page, and the
    /// Health page straight to the plan, with no question about when the reader can walk. Nor
    /// does it reach the commit page's tricks, so the plan is its last page and Continue
    /// closes it.
    private func completeReplayByProceeding() {
        XCTAssertTrue(conceptNext.waitForExistence(timeout: 5), "The replay did not appear")
        conceptNext.tap()
        XCTAssertTrue(healthKitConnect.waitForExistence(timeout: 5),
                      "The replay's first page should lead straight to the Health page")
        XCTAssertFalse(placementPage.exists,
                       "The replay should not ask where the companion should live")
        XCTAssertFalse(companionCarousel.exists, "The replay should not ask for a companion")
        XCTAssertFalse(namingField.exists, "The replay should not ask for a name")
        XCTAssertFalse(meetPage.exists, "The replay has no companion to meet")
        XCTAssertFalse(goalPage.exists, "The replay asks no questions")
        healthKitConnect.tap()
        // The weather page follows Health in the replay too: the only way back to its prompt.
        passWeather(after: healthKitPage)
        XCTAssertTrue(app.buttons[AccessibilityID.Onboarding.planContinue].waitForExistence(timeout: 5),
                      "The replay's plan should follow the weather page")
        XCTAssertFalse(walkTimePage.exists, "The replay should not ask when the reader can walk")
        XCTAssertFalse(remindersPage.exists, "The replay should not set a reminder")
        XCTAssertFalse(buildingPage.exists, "The replay's plan should not be built again")
        tapButton(AccessibilityID.Onboarding.planContinue)
    }

    // MARK: - Assertions

    /// The tour's end hands over to the tank of the companion it chose, whatever the reader pays:
    /// no paywall in between.
    /// Waits for Pixfin's tap tip, the last line of its first hello, then looks away from the
    /// tank and back: an owed widget offer waits for the look after the tip.
    private func waitForTapTipAndVoiceOffer(file: StaticString = #filePath, line: UInt = #line) {
        let tip = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND value CONTAINS %@",
            AccessibilityID.Tank.diverVisit,
            "Tap me any time"
        )).firstMatch
        XCTAssertTrue(tip.waitForExistence(timeout: 30),
                      "After its first hello Pixfin should say a tap on it says more", file: file, line: line)
        XCTAssertFalse(app.buttons[AccessibilityID.Tank.diverWidgetGuideShow].exists,
                       "The widget offer must not follow the tip on the same look", file: file, line: line)
        openTab(AccessibilityID.Tab.progress, label: "Progress", fallbackIndex: 1, file: file, line: line)
        openTab(AccessibilityID.Tab.tank, label: "Tank", fallbackIndex: 0, file: file, line: line)
        declineVoiceOfferThenLookAgain(file: file, line: line)
    }

    /// The tour's steps after the tip: on the next look Pixfin offers to read its lines aloud. "Not now" keeps
    /// the run quiet; Pixfin then says Settings keeps the switch, shows that a tap on the
    /// companion opens its details, and the widget offer waits for the look after that.
    private func declineVoiceOfferThenLookAgain(file: StaticString = #filePath, line: UInt = #line) {
        let notNow = app.buttons[AccessibilityID.Tank.diverVoiceNotNow]
        XCTAssertTrue(notNow.waitForExistence(timeout: 20),
                      "On the look after its tap tip Pixfin should offer to read its lines aloud", file: file, line: line)
        XCTAssertTrue(app.buttons[AccessibilityID.Tank.diverVoiceTurnOn].exists,
                      "The voice offer should offer to turn the voice on", file: file, line: line)
        XCTAssertFalse(app.buttons[AccessibilityID.Tank.diverWidgetGuideShow].exists,
                       "The widget offer must wait for the voice offer", file: file, line: line)
        // The answers fade in after the line, and a faded one is there but takes no tap.
        XCTAssertTrue(waitUntilTappable(notNow),
                      "The voice offer's Not now should come in", file: file, line: line)
        tapCentre(notNow)
        let settingsLine = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND value CONTAINS %@",
            AccessibilityID.Tank.diverVisit,
            "in Settings"
        )).firstMatch
        XCTAssertTrue(settingsLine.waitForExistence(timeout: 5),
                      "After Not now Pixfin should say Settings keeps the voice switch", file: file, line: line)
        XCTAssertFalse(app.buttons[AccessibilityID.Tank.diverWidgetGuideShow].exists,
                       "The widget offer must not follow the voice offer on the same look", file: file, line: line)
        // Then, in the same visit, the tour's next step: Pixfin says a tap on the companion opens
        // its details and acts it out, says and shows the double tap and the long press, then the
        // camera, and says where the memories are kept. Looking away before it has played would
        // leave it owed.
        func pixfinSays(_ words: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(
                format: "identifier == %@ AND value CONTAINS %@",
                AccessibilityID.Tank.diverVisit,
                words
            )).firstMatch
        }
        XCTAssertTrue(pixfinSays("once to open the details").waitForExistence(timeout: 15),
                      "After the voice answer Pixfin should show that a tap opens the details", file: file, line: line)
        XCTAssertTrue(pixfinSays("twice for a trick").waitForExistence(timeout: 25),
                      "After the tap Pixfin should say the double tap is next", file: file, line: line)
        // Bubbles, or ink for the giant squid, the tour's companion here.
        let longPressLine = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND (value CONTAINS %@ OR value CONTAINS %@)",
            AccessibilityID.Tank.diverVisit,
            "for bubbles",
            "for ink"
        )).firstMatch
        XCTAssertTrue(longPressLine.waitForExistence(timeout: 15),
                      "After the double tap Pixfin should say the long press is next", file: file, line: line)
        XCTAssertTrue(pixfinSays("Tap the camera").waitForExistence(timeout: 20),
                      "After the long press Pixfin should say the camera is next", file: file, line: line)
        // Home from the pretend memory, Pixfin says where the memories are kept, and the visit
        // ends with that line.
        let galleryLine = pixfinSays("memories in the Gallery")
        XCTAssertTrue(galleryLine.waitForExistence(timeout: 25),
                      "After the camera Pixfin should say the memories are in the Gallery", file: file, line: line)
        XCTAssertTrue(galleryLine.waitForNonExistence(timeout: 20),
                      "Pixfin should finish the demo and end its visit", file: file, line: line)
        openTab(AccessibilityID.Tab.progress, label: "Progress", fallbackIndex: 1, file: file, line: line)
        openTab(AccessibilityID.Tab.tank, label: "Tank", fallbackIndex: 0, file: file, line: line)
    }

    private func assertTourHandsOverToTheTank(file: StaticString = #filePath, line: UInt = #line) {
        assertOnboardingDismissed(file: file, line: line)
        // Ten seconds: the tank waits for the launch restore before it starts.
        XCTAssertTrue(element(AccessibilityID.Tank.root).waitForExistence(timeout: 10),
                      "The tour should hand over to the companion's tank", file: file, line: line)
        XCTAssertFalse(element(AccessibilityID.Paywall.guided).exists,
                       "The tour must not end on the paywall", file: file, line: line)
    }

    private func assertOnboardingDismissed(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            element(AccessibilityID.Onboarding.root).waitForNonExistence(timeout: 5),
            "Onboarding did not dismiss after completion", file: file, line: line
        )
    }

    /// The app itself is on screen with nothing covering it. These launches all reach a clean
    /// slate, so the Tank tab is rooted on the new-tank flow's theme step rather than on a tank -
    /// that step's anchor is what "the gate is not up" looks like now the entry CTA is gone.
    /// Queried with `element` rather than `app.buttons`: the anchor sits on a `ScrollView`.
    private func assertAppReachable(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            element(AccessibilityID.CreateTank.themeRoot).waitForExistence(timeout: 5),
            "The app was not reachable - the new-tank flow's theme step never appeared",
            file: file, line: line
        )
    }
}
