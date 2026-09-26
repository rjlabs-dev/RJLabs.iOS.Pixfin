# Onboarding additions

**Temporary working spec.** Five additions to the onboarding tour and the paywall, taken from a second reference onboarding and built one page per conversation. The file is deleted when the work is done (the last section says how). README §3.10 and §3.16 describe what is built today and point here; where this file or the code disagrees with them, this file and the code win.

**How to use it.** Start a conversation with *"Build page N from ONBOARDING_ADDITIONS_SPEC.md"*. Read §0, then that page's section, and build only that page. Every page has a **Status**: *Planned* is what to build, *Built* is the code as it is, with an *As built* note at the end of its section, and *Blocked* waits on the condition it names.

**The reference app** is Brainrot, a screen-time app with a brain mascot, whose onboarding was captured on 2026-09-25 as one screen recording, `~/Desktop/ScreenRecording_09-25-2026 2.MP4`, while that file exists: about 35 screens and 2:35 of onboarding, then a hard paywall and an exit offer. Each page names the moment it borrows from as a timestamp in that recording. README §3.10's *reference app* is a different one, the calorie tracker the question tour follows, so this file calls this one Brainrot.

## 0. Read first

### Why these five

- **Pixfin has no ratings.** On 2026-09-26 the App Store showed 0 ratings in the US, GB and DE storefronts and one 5-star rating in LT, so the listing shows no stars at all.
- **Today's only rating prompt reaches almost nobody.** It fires when a first tank completes after at least 3 active days (`TankFeature.archiveCompletedTank`). Of 84 people who installed between 1 July and 26 September (the dev's own devices and App Review passes filtered out), 71 finished onboarding and 7 ever completed a first tank. Under 3.0.0's hard paywall a new reader gets a tank only by subscribing, and there has been no real purchase yet. It is unmeasured too: `tank_review_prompt_requested` is declared in `AnalyticsModels.swift` and nothing sends it.
- **Brainrot asks before the price.** Its rating moment comes after its emotional payoff and before its paywall, so everyone who enjoyed the flow is asked while nobody has seen a price yet. The page itself asks for nothing: Apple's dialog does (page 1).
- **Pictures get skimmed; things you do do not.** People spent about a second on each of the old tour's pitch pages (`OnboardingPitchArt.swift`). Brainrot's two best moments are things the reader does: a slider that visibly changes the mascot (page 2), and a button held down to commit just before the price (page 3).
- **3.0.0 has not shipped** (the App Store is on 2.3.0), so all of this can go out with the question tour instead of changing a tour already live.

### Rules every page follows

README §3.10's *Rules that must survive* all still hold. On top of them:

- **Real proof only, and no rating numbers anywhere.** No star average, ratings count, user count, subscriber count or logo, on any page or on the paywall: none of them would be true, and a number bundled at release goes stale and stops being true. Brainrot shows 650K users on one screen and 250K on the next. The one kind of social proof allowed is a real App Store review quoted verbatim, and only once there are some (page 5).
- **Apple's rating dialog only, asked when a page arrives, never from a control.** App Store Guideline 5.6.1 disallows custom review prompts, so the ask is `ReviewPromptService.requestReview()` (`AppStore.requestReview(in:)`). The system may show nothing: it shows the dialog at most three times per app in 365 days, the user can turn in-app rating requests off, TestFlight ignores the call, and a development build always shows it with a Submit that posts nothing. So no page depends on it appearing and no copy says "tap a star". No *"Do you like Pixfin?"* gate that sends only the yeses to Apple, no reward for a rating, and no Continue that waits for one.
- **Apple's design guidelines advise against asking during onboarding**, because people have not formed an opinion yet. This file asks anyway, as Brainrot does: it is advice rather than an App Review rule, and with no ratings the listing needs them. The cost to know about: someone who rates and then meets a paywall with no close button may come back with a 1-star review.
- **Nothing is a lock.** A hold, a drag or a dialog never stands between the reader and the next page without another way through: VoiceOver, Switch Control, Voice Control and a keyboard can do everything a finger can.
- **The two new pages are for new readers only.** `rating` and `commit` are on the new reader's path. The Settings replay (`OnboardingFlow.replayPages`) and the returning subscriber (`OnboardingFlow.returningPages`) never meet them, which those two sets already guarantee.
- **The path's last page finishes the tour.** The plan page's Continue and Not now finish it today because the plan is last. From page 1 on, a forward control finishes the tour when `OnboardingFlow.page(after:on:)` is `nil` and moves on otherwise, so the replay still ends on the plan and the new reader's path ends on its last built page.
- **Haptics come from the existing pair** (README §3.7.1): `stageAdvanced()` is the `.heavy` stage hit, `dailyWalkMet()` the `.success` payoff alone, `celebrate()` both. No new pattern.
- **Strings in all nine languages**, written straight into the catalogs, with a separate review pass (README Stack §3.3).
  - A name is never followed by an adjective or participle that agrees with it (README §3.10).
  - A possessive with a name follows the paywall's P1 line, `Paywall.TrialOffer.Line %@`: *das Becken für %@*, *l'aquarium pour %@*, *l'acquario di %@*.
  - The reader's gender is unknown as well. An adjective describing the reader (*ready*, *made for walkers*) takes a construction that does not agree with anyone in French, Spanish, Italian and Portuguese.

### Page map

| Page | What                                           | Where in the tour                     | Status  | Brainrot     |
| ---: | ---------------------------------------------- | ------------------------------------- | ------- | ------------ |
|    1 | `rating` - Pixfin is made for walkers like you | new page 19, after `plan`             | Built   | 2:06 to 2:15 |
|    2 | `meet` - drag to see {name} grow up            | page 4, changed                       | Built   | 0:15 to 0:19 |
|    3 | `commit` - hold to fill {name}'s tank          | new page 20, after `rating`           | Built   | 2:23 to 2:35 |
|    4 | The companion on the question pages            | the shell's top band on pages 5 to 15 | Built   | 0:27 to 0:51 |
|    5 | Real App Store reviews on the prices           | the paywall's P3                      | Blocked | 2:40         |

With pages 1 and 3 built, the new reader's path ends `building`, `plan`, `rating`, `commit`, and then the hard paywall opens on P1.

### Build order

One conversation per page, in the table's order. Page 1 comes first: it is the one asked for, and it makes the path's last page finish the tour, which page 3 relies on. Pages 2 and 4 depend on nothing. Page 5 waits for its condition.

### Building a page

1. Build only that page.
2. Write its strings in all nine languages and give it its accessibility ids.
3. Test it: reducer tests for every branch, flow tests where the path changes, the snapshot test code (baselines are recorded by hand, so no `__Snapshots__` file is created, moved or deleted), and the UI tests extended through it.
4. Set its Status here to Built and add an *As built* note: where things live, and the decisions its section left open.
5. Fix the README sentences under its *README to fix*, a sentence each. README §3.10 and §3.16 are tidied once, at the end.

### Where things live

- **The tour:** `OnboardingFlow.swift` (the pages in order, each reader's path, `isOnPath`, `showsTopChrome`), `OnboardingFeature.swift` (`Step`, the actions, `moveOn`, `CancelID`, `analyticsName`, the analytics map, and `OnboardingFeature.event`, which stamps `is_replay` on every event), `OnboardingShell.swift` (`page(for:)`, `OnboardingStepControls`, `OnboardingTopBar`, `OnboardingForwardButton`).
- **A new page** is a `Step` case declared in tour order (after `plan`), an entry in `OnboardingFlow.pages`, and a case in `isOnPath`, `showsTopChrome`, `analyticsName`, the shell's `page(for:)` and `OnboardingStepControls`. The shell puts `onboarding.<page>` on the page's root itself. `OnboardingFeatureSnapshotTests.snapshot(step:language:)` runs over `Step.allCases`, so a new case gets its snapshot test for free.
- **Creatures without a tank:** `CreatureShowcaseView` (`CreatureSimulation`) swims a creature, plays the tank's reactions on taps, and plays its stage-up when handed a later stage. `OnboardingShowcase` (`OnboardingPitchArt.swift`) builds the tour's creatures, and `OnboardingFeature.ConceptGrowth` is page one's growth clock. `CreatureCarouselTank` (`CreatureCarousel`) is the tank the carousel, P1 and the plan page draw.
- **The rating dialog:** `ReviewPromptService` (`AppDependencies`), with `InertReviewPromptService` and `UnimplementedReviewPromptService` in `AppTesting`. UI-test dependency swaps live in `AppLaunch.prepareUITestDependencies`.
- **Ids and strings:** analytics ids in `Sources/Analytics/AnalyticsModels.swift`, accessibility ids in `Sources/SharedUI/AccessibilityID.swift`, strings in `Sources/Onboarding/Resources/Localizable.xcstrings` under `Onboarding.<Page>.*`.
- **Tests:** `Tests/OnboardingTests/` (the feature, flow, layout and snapshot suites) and `PixfinUITests/OnboardingUITests.swift`.

### New analytics

| Event                          | Page | Properties                                                           | When                                                                        |
| ------------------------------ | ---: | -------------------------------------------------------------------- | --------------------------------------------------------------------------- |
| `onboarding_review_requested`  |    1 | `is_replay` only                                                     | The rating dialog was asked for, a second after `rating` arrived            |
| `tank_review_prompt_requested` |    1 | `tank_id`, `tank_ordinal`                                            | The tank's completion prompt was asked for (declared, never sent until now) |
| `onboarding_growth_dragged`    |    2 | `step`, `species_id`                                                 | The meet page's bar was first dragged in a visit                            |
| `onboarding_creature_grown`    |    2 | `step: meet`, `species_id`, `creature_stage`, `creature_stage_index` | The dragged companion reached its last stage (page one's existing event)    |
| `onboarding_commit_started`    |    3 | `is_replay` only                                                     | The first press on the hold button                                          |
| `onboarding_commit_completed`  |    3 | `attempts`                                                           | The tank is full                                                            |
| `paywall_reviews_viewed`       |    5 | `review_count` and the funnel's                                      | The reviews first scrolled half into view in a presentation                 |

None of these is on the background allowlist (`AnalyticsEventId.isDeliverableInBackground`): each records something a person did on screen.

### Not copied from Brainrot

- **The fear sequence** (1:08 to 1:39): *"OOF, I have some bad news"*, *"31 years of your life rotting on this phone"*, a grid of dots for the reader's life, then *"18 years back"*. It is the engine of Brainrot's flow and it runs on guilt, which README §5 principle 1 rules out. Pixfin's honest version is the plan page: where the plan goes, and how soon the companion grows up.
- **Invented proof:** 650K and then 250K users, *"10,000+ Reviews"*, *"Join 2890 recent happy subscribers"*, stock-photo avatars, and university logos under *"built based on research"*.
- **The exit offer** (from 2:54): *"ONE TIME OFFER 80% OFF FOREVER"*, where €34.99 struck to €22.99 is 34% off, and *"I'd rather pay full price"*, which asks €34.99 a year where the main paywall said €44.99. README §4 rejects exit discounts.
- **€0.86/week as the headline price**, with the billed €44.99 small beside it: Apple wants the billed amount to be the most prominent (README §3.16).
- **The App Tracking Transparency prompt** (2:18): Pixfin does not track.
- **The attention profile** (*"The Nighttime Scroller"*, 1:02): a label with made-up gauges under it. The plan page hands back real answers and a real week instead.

## 1. `rating` - Pixfin is made for walkers like you

- **Status:** Built.
- **Reference:** 2:06 to 2:15. *"Brainrot was made for people like you."*: the mascot holding up a glowing gold star, three avatars, *"4.7 ★ · 650K+ Brainrot users"* in laurels, and a 5-star testimonial sliding up from below. About a second after the page lands, Apple's dialog opens over it by itself (*"Enjoying Brainrot? Tap a star to rate it on the App Store."*). The reader taps five stars, Submit, then OK, and is back on the page with its Continue. The page has no back arrow, and Continue works whether the dialog appeared or not.
- **Job:** ask everyone who enjoyed the tour for an App Store rating, through Apple's dialog, before anyone has seen a price. The page asks for nothing: it sets the mood, and the dialog asks.
- **Where:** tour page 19, straight after `plan`, which is the tour's payoff and Pixfin's *"18 years back"*. New readers only (§0). No top chrome (`showsTopChrome` false): no back arrow and no progress bar, like the plan page before it. It still counts in "Step N of M".
- **Screen:**
  - **The companion grown up**, swimming in its water on `CreatureShowcaseView`: the kept companion (`State.keptCompanion`) at its last stage (`growthStages.last`), since the plan page has just said how soon it grows up. P1, two pages on, shows it on its first day. Taps and double taps react as on the meet page and report as `onboarding_creature_tapped { step: rating }` through `pitchCreatureTouched`.
  - **It cheers once as the page lands**: the loop-the-loop (`Reaction.loop`), the tank's cheer for a met daily goal (README §3.7.3). `CreatureShowcaseView` plays reactions only on taps today, so give it a way to be handed one: a value such as `cue: CreatureShowcaseView.Cue?` (an id and a `Reaction`) that plays once each time its id changes, through the same `CreatureReactionAnimation` a tap uses.
  - **A gold star** just above the creature's trailing shoulder, the page's only hint of what comes next: `star.fill` in a new colorset, `Onboarding.Rating.Star`, with Light and Dark variants and no colour literal in code. It pops in with a spring as the page lands, then catches the light every few seconds. Decorative, hidden from VoiceOver.
  - **Title:** *"Pixfin is made for walkers like you"*, a header that takes VoiceOver focus on arrival (the shell's rule).
  - **Line:** *"It's made by an indie developer, and ratings are how other walkers find it."* It is true, and the paywall's *"Support an indie developer"* row already says so.
  - **Nothing else:** no star average, no ratings or user count, no avatars and no testimonial (§0). Once page 5 has real reviews, one could sit here too; decide then.
  - **Laid out like the meet page:** the picture above a centred title and line, as one block centred on the page. `OnboardingMeetLayout`'s rules apply: the creature gives way to the copy, and is dropped at accessibility text sizes.
  - **Reduce Motion:** no cheer, and the star is simply there.
- **The dialog:**
  - **Asked a second after the page arrives.** The move onto `rating`, from the plan's Continue or its Not now, starts `.run { try await clock.sleep(for: .seconds(1)); await reviewPromptService.requestReview(); await send(.reviewPromptRequested) }`, cancellable under a new `CancelID.reviewPrompt`. That is how the move onto the loader starts its read (`openBuildingPage`). It starts from the reducer's move, not from `stepAppeared`, which is the funnel's signal and documented as doing nothing else. A second covers the push (0.35 s) and the star's arrival, so the page registers before the dialog covers it, which is Brainrot's timing.
  - **Once per run.** `.reviewPromptRequested` sets `State.reviewPromptRequested`, and a move onto the page with it set starts nothing.
  - **Leaving first cancels it.** Continue inside the second cancels the request: no dialog, and nothing reported.
  - **"Requested", never "shown".** Apple says nothing either way, and a backgrounded app has no active scene for `ReviewPromptServiceImpl` to present in. The real result is the ratings count in App Store Connect, week by week, before and after the release.
  - **UI tests:** a development build shows the dialog every time, over the app and over the taps XCUITest makes. So `AppLaunch.prepareUITestDependencies` swaps in a no-op under `uiTestRun`: a DEBUG `MockReviewPromptService` beside the service in `AppDependencies`, since `InertReviewPromptService` is in `AppTesting`, which the app does not link. A normal development run keeps the real dialog.
- **Controls:** Continue (`Onboarding.Common.Continue`, `AccessibilityID.Onboarding.continueButton`), always enabled. It finishes the tour while `rating` is the path's last page, and leads on to `commit` once page 3 is built.
- **The plan stops being last.** The plan's Continue (`continueTapped`) and its Not now (`skipTapped`, beside Open Health when no steps came back) move on to `rating` when the reader's path has a page after the plan. They finish the tour when it does not, which is the Settings replay. `rating`'s Continue follows the same rule. The comments calling the plan the tour's last page (in `OnboardingFlow`, `OnboardingFeature` and `OnboardingPlanScreen`) change with it.
- **The tank's prompt stays, and is counted.** `TankFeature.archiveCompletedTank` keeps asking when a first tank completes after at least 3 active days, its condition unchanged. It is now the second ask, and the one a subscriber meets when their creature grows up, which is where written reviews come from. Its effect sends an action once `requestReview()` returns, tracked as `tank_review_prompt_requested { tank_id, tank_ordinal }`.
- **Analytics:**
  - `onboarding_step_viewed { step: rating }`, the shell's.
  - `onboarding_review_requested` on `.reviewPromptRequested`.
  - `onboarding_next_tapped { step: plan }` when the plan's Continue now moves on. It reports nothing today, because it could only finish.
  - On `rating`'s Continue: `onboarding_next_tapped { step: rating }` when it moves on, and nothing of its own when it finishes, since `onboarding_completed` says so.
  - `onboarding_creature_tapped { step: rating }` for touches. The plan's Not now keeps `onboarding_health_kit_skipped`.
- **Accessibility ids:** `onboarding.rating` (the shell's) and `onboarding.continue`.
- **Strings:** `Onboarding.Rating.Title` and `Onboarding.Rating.Line`. Neither says the name, so there is no no-name variant. *Made* agrees with Pixfin, never with the creature, and *walkers* takes the neutral construction (§0).
- **Tests:**
  - Flow: `rating` follows `plan` on a new reader's path, is on neither the replay's path nor the returning subscriber's, and draws no top chrome.
  - Reducer: the plan's Continue and Not now move on to `rating` for a new reader and finish the replay. Arriving asks for the rating after a second on the test clock and reports it, exactly once. Continue inside the second cancels it (`UnimplementedReviewPromptService` proves nothing was asked). `rating`'s Continue finishes the tour. The analytics above, `onboarding_next_tapped { step: plan }` included.
  - Tank: a first tank completed after 3 active days reports `tank_review_prompt_requested`, and other completions report nothing.
  - Snapshots: `snapshotRatingStates` draws the page with a companion (the jellyfish grown up under "Pip", as the meet page's snapshots use it). The step test draws it without one.
  - UI tests: every walk that taps the plan's Continue or Not now and expects the tour to end now passes through `onboarding.rating` first, through a `passRating()` helper (the page is there, with no back arrow and no progress bar, then Continue). `completeReplayByProceeding` still ends on the plan.
- **README to fix:**
  - §3.10: the pages table (row 19); *The shell* (no back arrow on `rating` either); *Rules that must survive* (one bullet: Apple's dialog only, a second after the page arrives, never from a control, and the page works without it); *Analytics* (`onboarding_review_requested`).
  - §3.7.1 step 6: the tour asks first and this is the second ask, and the retired completion-paywall clause goes.
  - Stack §15: the tour first in the review timing.
  - Stack §10.1: the rating dialog is a no-op under `uiTestRun`.
- **As built:**
  - **Where things live.** The page is `OnboardingRatingScreen.swift`, the screen and its star (`OnboardingRatingStar`). Its creature is `OnboardingShowcase.ratingCreature(for:)`. The flow change is `OnboardingFeature.finishOrMoveOn`, which the plan's Continue and Not now and the rating page's Continue call, and the ask is `openRatingPage`, `reviewPromptDelay` (1 s), `CancelID.reviewPrompt` and `State.reviewPromptRequested`. The DEBUG no-op is `MockReviewPromptService` in `ReviewPromptService.swift`, and the tests count asks with `RecordingReviewPromptService` in `AppTesting`. The tank's action is `TankFeature.Action.reviewPromptRequested(tankID:tankOrdinal:)`.
  - **The rating page's Continue is `nextTapped`**, as on every page that asks for nothing. `continueTapped` and `skipTapped` there do nothing.
  - **The cue** is `CreatureShowcaseView.Cue` (an `Int` id and a `Reaction`). It plays once on every creature the showcase draws, per id (`CreatureShowcaseScene.cueToQueue`), after the frame that has laid the creatures out and placed them, so a freshly built creature never loops from the scene's middle. A creature already reacting or growing drops it, as it drops a tap.
  - **The cheer and the star's pop are the view's, not the reducer's.** Both wait `OnboardingScreenContent.moveDuration` (0.35 s, the shell's move animation, now a named constant), so they play on a page that has landed; the reducer only owns the dialog's second.
  - **The star:** 40 pt (grown with the picture on an iPad), centred just above the top trailing corner of the creature's frame (`Metrics.starShift`), with a soft halo in its own gold. It pops on a spring and glints by keyframes: 3 s rest, a 0.25 s swell to 1.12x and brighter, 0.6 s back. `Onboarding.Rating.Star` is Onboarding's own colorset: Light `#F5A300`, Dark `#FFC933`. No creature, no star.
  - **Strings:** every title is at most two lines on a 375 pt phone and one line in Japanese and Chinese, measured with the Mac's system font. German, Japanese and Chinese leave Pixfin out of the title to fit and name it in the line instead. The neutral constructions: *für alle, die gern zu Fuß gehen*, *vous qui marchez*, *quien camina*, *chi cammina*, *quem caminha*; the only participle is French *fait*, agreeing with Pixfin. The separate review pass checked each language's word for ratings against its own App Store (*Bewertungen*, *valoraciones*, *notes*, *valutazioni*, *avaliações*, 評価, 评分, 評分) and found one fault: the Chinese line said "this app", so the Chinese page never named Pixfin. It names Pixfin now, and both keys' comments say so.
  - **Tests:** `planControlsOpenTheRatingPage`, `leavingTheRatingPageEarlyAsksNothing`, `theRatingPageAsksOncePerRun`, `ratingContinueFinishesTheTour` and their neighbours in `OnboardingFeatureTests`; `ratingFollowsThePlanForNewReadersOnly` in `OnboardingFlowTests`; `CreatureShowcaseCueTests`; `completionAsksForARatingOnlyOnAFirstTank` in `TankFeatureTests`; `snapshotRatingStates` and `RatingVariant`; `passRating()` in `OnboardingUITests`. The cheer, the star's motion and the dialog itself are render-side and verified on device.

## 2. `meet` - drag to see {name} grow up

- **Status:** Built.
- **Reference:** 0:15 to 0:19, *"See for yourself!"*: a slider whose thumb is the mascot's face. Dragging it from green through orange to red melts the brain, stage by stage, into a puddle. After a few pages of narration it is the first thing the reader does rather than reads.
- **Job:** make *"it grows up as you walk"* something the reader does with their own named companion, on the page before the questions, where a picture alone gets about a second.
- **What changes:** the meet page (tour page 4, `OnboardingMeetScreen`) keeps its title, line, creature and Let's go, and gains a bar to drag under the creature.
- **Screen:**
  - **The tank's own steps bar** (`StepsBarView` through `AnimatedStepsBarView`, as page one draws it), for the reader's first tank: `stepBudget` is `ProgressionBudgets.stepsBudget(forTankOrdinal: 1)` (40,000) and `segmentsPerBar` is the companion's `stageCount - 1`, the tank's own `growthSegmentsPerBar`. It opens empty, at 0 steps.
  - **A thumb** at the fill's leading edge: a 36 pt circle with the companion's hero art (a small circle takes the hero, README §3.14) on the tour's clear glass, as Brainrot's thumb is its mascot's face. Dragging it sets the fill continuously, and the count reads the steps at the fill (*"20,000 / 40,000"*).
  - **One line under the bar.** Before the first drag it reads *"Drag to see {name} grow up"* (no-name *"Drag to see your companion grow up"*). After it, it names the stage the creature is drawn at (`Text(LocalizedStringKey(stage.nameKey), bundle: .sharedUI)`, the name the tank's day line uses: *Polyp*, *Ephyra*, *Medusa*), so the reader meets the real biology on the way.
  - **The creature is drawn at the stage the fill has reached**, the tank's rule: `species.growthStage(at: ProgressionBudgets.stepsSegment(stepDelta:tankOrdinal:segmentsPerBar:))`, as `OnboardingShowcase.growthStages` reads it for page one.
- **Behaviour:**
  - **Every stage forward plays the stage-up, one at a time.** The creature chases the fill a stage at a time. When a drag crosses a line, the next stage plays the tank's stage-up, holds for `ConceptGrowth.stageUpHold`, and only then does the stage after it start, until the creature matches the fill. A fast swipe to the end plays every stage in turn: the tank's own rule that the bar stops at every stage it bought (README §3.7). The fill follows the finger; only the creature waits.
  - **Going back swaps without the flourish.** Dragging back below a line draws the earlier stage at once. `CreatureShowcaseView` plays the stage-up on any stage change today (`CreatureShowcaseScene.configure` hands every change to `grow`), so it needs the direction: a stage earlier in `species.growthStages` swaps its texture with no glow ring and no bubbles. Page one and P1 only ever go forward, so nothing else changes.
  - **Optional, and nothing is kept.** Releasing leaves the fill where it is, Let's go stays enabled throughout, and the tank still starts at 0 steps.
  - **An invitation.** Until the first drag, the thumb nudges forward and back about 8 pt every few seconds, and it stops for good at the first drag. Under Reduce Motion it stays still, and the line under the bar does the inviting.
  - **Haptics:** `stageAdvanced()` with each stage-up the page plays, the hit the reader will feel when a real one lands. Nothing going back and nothing extra at the last stage. If a full swipe feels heavy on a device, drop the haptic rather than invent a lighter one.
  - **Where the state lives.** The finger's position is the view's. The view sends an action when a drag starts and whenever the growth segment under the finger changes (at most `stageCount - 1` per sweep), never per frame. The reducer holds the target stage and the drawn stage and walks one toward the other on its clock, as `ConceptGrowth` does for page one, cancelled when the page is left.
  - **At accessibility text sizes**, where the page drops its creature, the bar goes with it.
- **VoiceOver:** the bar is one adjustable element, labelled *"{name}'s growth"* (no-name *"Your companion's growth"*), its value *"Juvenile, 20,000 of 40,000 steps"*. Swiping up or down moves the fill one stage (`accessibilityAdjustableAction`), and the stage-up plays as it would from a drag. The thumb is part of that element, not a second one.
- **Analytics:**
  - `onboarding_growth_dragged { step: meet, species_id }` on the first drag in a visit to the page.
  - `onboarding_creature_grown { step: meet, species_id, creature_stage, creature_stage_index }` when the drawn companion reaches its last stage. It is page one's existing event with this page's `step`, and its doc comment gains a sentence.
  - Read both against the meet page's arrivals: who tried it, and who saw the companion grow up.
- **Accessibility ids:** `onboarding.meet.growth-bar` on the adjustable bar. UI tests drag its thumb with `press(forDuration:thenDragTo:)`.
- **Strings:** `Onboarding.Meet.Drag %@` and `Onboarding.Meet.Drag.NoName`, and the VoiceOver label in both forms. *Grow up* is a verb in every language, so nothing agrees with the name. The stage names are the growth-stage catalog's, so none are new.
- **Layout:** the bar, its count and its line add about 70 pt under the creature. `OnboardingMeetLayout` re-measures: the creature gives way first, as it already does for a long name, and `OnboardingMeetLayoutTests` pins the new sizes. If the smallest phone still runs out of room, shorten the subtitle's second sentence before shrinking the bar.
- **Tests:**
  - Reducer: a segment change sets the target; the drawn stage walks one stage per hold toward it, and back at once; the haptic plays per forward stage; `onboarding_growth_dragged` fires once per visit and `onboarding_creature_grown` once at the last stage; the adjustable action moves one stage; leaving the page cancels the walk.
  - Showcase: the scene tells a stage forward from a stage back (`CreatureShowcaseScene.stageChanges`, or whatever replaces it).
  - Layout: `OnboardingMeetLayoutTests` with the bar.
  - Snapshots: `snapshotMeetStates` gains the bar at rest, half way and full. Snapshots draw the creature at rest, so each shows its stage.
  - UI test: drag the thumb to the end, the line names the last stage, and Let's go still leads to `goal`.
- **README to fix:** §3.10's pages table, row 4 (*"...at its first growth stage, with a bar the reader drags to grow it up"*); §3.7.2's *Onboarding's first page plays it too* (the meet page plays it as the reader drags, and a drag back swaps without it).
- **As built:**
  - **Where things live.** The bar is `OnboardingMeetGrowthBar.swift`: the view, `Ladder` (the steps at each line, the segment at a fill, the thumb's place on the track), `Nudge` and `Metrics`. The growth is `OnboardingFeature.MeetGrowth`, beside `ConceptGrowth`, with four actions (`meetGrowthDragBegan`, `meetGrowthSegmentReached`, `meetGrowthAdjusted`, `meetGrowthStageUpFinished`), `meetGrowthChange(for:in:)`, which the reducer applies and the analytics map reads so the two cannot disagree, `playMeetStageUp()` and `CancelID.meetGrowth`. The page is `OnboardingMeetScreen`, laid out by `OnboardingMeetLayout` with the bar as an optional middle subview. In `SharedUI`, `StepsBarView` gained a defaulted `trackSpacing` and reports its track through `StepsBarTrackAnchorKey`; the tank passes neither. In `CreatureSimulation`, `CreatureShowcaseScene.stageChanges` returns a `StageStep`, and `swapBack(creatureAt:to:)` is the swap.
  - **The creature's canvas holds its whole ladder** (`OnboardingMeetLayout.creatureSize(forSprites:)`: as wide as the widest stage and as tall as the tallest, each fitted into the creature box). A canvas hugging the stage drawn would change size at every stage, which moves the bar under the finger and makes the scene rebuild rather than play the stage-up. Each stage fitted into the ladder's box comes out exactly its own size, so the first stage looks as it did, with more water around it for a ladder that grows taller or wider.
  - **Too little room for both is a fallback page, not a hidden bar.** A layout cannot take away a view it places, so the page is a `ViewThatFits` of three: the creature over the bar, the creature alone (the page as it was), and that page scrolling. Over the bar the creature never gives its room up; below its smallest size the layout reports the page it needs, which passes the page over. Measured on a 375 x 667 phone with CoreText: with a short name every language leaves the creature 210 to 231 pt, against a box 220 pt tall, so nothing was shortened; a name near the 32-character cap drops the bar there, and on a 375 x 812 phone keeps it.
  - **The drag.** A touch anywhere on the bar - the count and the line included - puts the fill under the finger (`DragGesture(minimumDistance: 0)`), so the thumb does not have to be found. The thumb's centre travels between points half its width in from each end of the track, so it never covers the bar's icon or runs past its count, and the fill's leading edge stays under it. The bar is drawn above the creature's scene (`zIndex`), which reaches down over it. Its track sits 14 pt under the label row rather than the tank's 4, so the 36 pt thumb clears the count.
  - **The line under the bar** lays out the invitation and every stage's name in one place, all but one hidden, so the bar is as tall as the tallest from the start and nothing moves when the line changes. The stage's name is semibold in the headline's ink; the invitation is the secondary ink.
  - **One visit's growth.** `State.move(to:_:)` starts the growth afresh on every arrival at the page, as the view's fill starts afresh with the page, rather than on the way out, so the page slides away looking as it was left. Let's go and the back arrow cancel the walk. So `onboarding_growth_dragged` and `onboarding_creature_grown { step: meet }` are each once a visit (`hasDragged`, `hasGrownUp`), and the nudge stops for good within a visit.
  - **VoiceOver's swipe goes through the reducer** (`meetGrowthAdjusted`) and the fill follows the reducer's target to that stage's line, so the reducer test covers it. It counts as the first drag. The bar's value names the stage the fill has reached, which the creature may still be growing toward, so the value's stage and steps always agree.
  - **The haptic is its own effect**, apart from the hold the walk cancels, so a drag back never cuts off the one already felt.
  - **A swap back mid-stage-up** removes the flourish's action, and with it its pending swap to the later stage, and fades its ring in 0.15 s; its bubbles keep rising.
  - **Strings:** the four the section named, and a fifth for the VoiceOver value, `Onboarding.Meet.Growth.Value %@ %@ %@` ("Juvenile, 20,000 of 40,000 steps"), worded as the tank reads today's walk. French names the label "%@ grandit", since "de" would change before a vowel. The separate review pass checked each language's word for dragging against Apple's own iPhone User Guide (*ziehen*, *arrastrar*, *faire glisser*, *trascinare*, *arrastar*, ドラッグ, 拖移) and found one fault: Simplified Chinese said 拖动, which Apple's zh-CN guides never use. Both Simplified lines say 拖移 now, as Traditional already did, and the key's comment says so.
  - **Tests:** `meetGrowthWalksAStageAtATime`, `meetGrowthGoesBackAtOnce`, `meetGrowthReportsGrowingUpOnce`, `meetGrowthStartsAfreshEachVisit`, `meetGrowthAdjustsAStageAtATime`, `meetGrowthAdjustStopsAtTheLastStage`, `leavingTheMeetPageStopsTheWalk` and `meetGrowthIgnoresStaleActions` in `OnboardingFeatureTests`; `OnboardingMeetGrowthBarTests` for the ladder and the thumb; `stageMovedBackIsASwap` and `unknownStageReadsForward` in `CreatureStageTransitionAnimationTests`; the ladder and the bar in `OnboardingMeetLayoutTests`; `MeetVariant.halfway` and `.grownUp` in `snapshotMeetStates`; `testMeetPageBarGrowsTheCompanion`. The UI test reads the bar through its value in numbers only - a first tank's budget once at rest and twice at the end - since the line is part of the one element and a stage's name would tie the test to a language and a creature. The stage-ups, the swap back, the nudge and the haptic's weight on a full swipe are render-side and verified on device.

## 3. `commit` - Ready to walk with {name}?

- **Status:** Built.
- **Reference:** 2:23 to 2:35. *"Ready to take control? Hold the button to help the brain ascend!"*: a round button at the bottom. While it is held, stones stack on the meditating mascot's head, the grey scene turns into blue water with ripples, and a ring fills around the button. Then *"Let's go! You're committed and ready to go! The first step is often the hardest."* with Continue, straight into the paywall.
- **Job:** one small act of commitment just before the price, whose result is what the paywall offers. P1 opens on the companion's tank on its first day, which is the tank the reader has just filled.
- **Where:** tour page 20, after `rating`, and the new reader's last page. No top chrome.
- **Screen:**
  - **Title:** *"Ready to walk with {name}?"* (no-name *"Ready to start walking?"*). **Line:** *"Hold to fill {name}'s tank."* (no-name *"Hold to fill your first tank."*).
  - **The tank P1 draws:** `CreatureCarouselTank` for the kept companion, at P1's size (at most a third of the screen's height), with the companion at its first stage where P1 rests it, so the tank the reader fills is the one the paywall opens on. Onboarding does not link `Paywall`, so lift P1's tank-size rule (`PaywallTrialOfferLayout`) and creature frame (`PaywallTrialOfferPage.creatureFrame`) into `CreatureCarousel`, which both link, and have P1 read them from there.
  - **Empty to start:** the tank's shape and edge as clear glass over the tour's water, with no water inside and no creature.
  - **Filling:** while the reader holds, the tank's water rises from its floor (its `TankBackgroundView`, masked from the bottom up to the fill). The companion fades in once the water passes its resting centre, then swims. Releasing drains the water at twice the speed it rose, and holding again rises from wherever it got to.
  - **Full:** `dailyWalkMet()` (the `.success` payoff alone). The title becomes *"Let's go!"*, the line *"Your first walk with {name} starts today."* (no-name *"Your first walk starts today."*), and the control becomes Let's go.
  - **Reduce Motion:** the water rises and drains flat, with no wave on its surface, and the tank's particles are still (its own `reduceMotion`).
- **Controls, in the pinned bar:**
  - **Until full:** a round hold button, a 64 pt glass circle, accent-tinted, with a `drop.fill` glyph and a ring around it that fills as the water rises. Filling takes **2 seconds** of holding. It is the tour's one forward control that is not a capsule, because it is held rather than tapped. It is tinted like the rest and carries no attention pulse, since the filling ring is progress rather than a cue.
  - **Once full:** Let's go (`OnboardingForwardButton`, tinted, `onboarding.continue`), which finishes the tour, and the hard paywall opens on P1. No auto-advance: the step into the paywall is the reader's.
- **Nothing is a lock.** VoiceOver, Switch Control, Voice Control and a keyboard use the hold button's default action, which fills the tank at once, animating the rise over about half a second. Label *"Fill {name}'s tank"* (no-name *"Fill your first tank"*), hint *"Fills the tank"*. A backgrounded app counts as a release.
- **Where the state lives.** The water's level is the view's, an animation. The reducer learns three things (the press began, the press ended, the tank is full), counts the presses, plays the haptic once when full, and refuses Let's go before then. Snapshots pin the level with a `forcedFillFraction` seam (0, 0.5 and 1), as the plan page pins its day.
- **Analytics:**
  - `onboarding_step_viewed { step: commit }`, the shell's.
  - `onboarding_commit_started` on the first press.
  - `onboarding_commit_completed { attempts }` when full. `attempts` counts the presses, the one that filled it included, and is 0 through the accessibility action.
  - Let's go reports nothing of its own: it finishes the tour, and `onboarding_completed` says so.
  - Many starts and few completions would mean the hold is too long.
- **Accessibility ids:** `onboarding.commit` (the shell's), `onboarding.commit.hold`, and `onboarding.continue` once full.
- **Strings:** `Onboarding.Commit.Title %@` and `.NoName`, `Onboarding.Commit.Line %@` and `.NoName`, `Onboarding.Commit.Done.Title`, `Onboarding.Commit.Done.Line %@` and `.NoName`, `Onboarding.Commit.Hold.Label %@` and `.NoName`, `Onboarding.Commit.Hold.Hint`, `Onboarding.Commit.LetsGo`.
  - *{name}'s tank* takes P1's construction in each language (§0).
  - *Ready* describes the reader. In French, Spanish, Italian and Portuguese use a question that does not agree with anyone (a *shall we* or *let's* form), never *prêt*, *listo*, *pronto* on its own.
- **Tests:**
  - Reducer: the press began, ended and filled; presses counted; Let's go refused before full; the haptic once; the default action fills; the analytics.
  - Flow: `commit` follows `rating`, is last on the new reader's path, is on neither shorter path, and draws no top chrome.
  - Snapshots: through `forcedFillFraction` at 0, 0.5 and 1, and the no-name copy.
  - UI tests: `press(forDuration: 2.5)` on `onboarding.commit.hold`, then Let's go, and the gate opens on P1 (`assertHardGatePresented`). Every walk that ends at the gate now reaches it through `rating` and `commit`.
- **README to fix:** §3.10's pages table (row 20), *The shell* (no back arrow on `commit`), *Rules that must survive*'s forward-control bullet (the hold button is the one round forward control), and *Analytics* (the two commit events).
- **As built:**
  - **Where things live.** The page is `OnboardingCommitScreen.swift`: the water (`OnboardingCommitWater`), the page (`OnboardingCommitScreen`), and the pinned bar's `OnboardingCommitControls` and `OnboardingCommitHoldButton`. The shell holds the water (`OnboardingScreenContent.commitWater`), since the tank on the page and the ring in the bar both read it, and pins it through `forcedFillFraction`. The reducer's part is `OnboardingFeature.CommitHold` (`presses`, `isHolding`, `isFull`) and three actions, `commitHoldBegan`, `commitHoldEnded` and `commitFilled`; Let's go is `nextTapped`. The tank is `CreatureCarouselTank` with a new `fill:` (`CreatureCarouselTankFill`: a level, and the wave's height and phase), cut off by `CreatureCarouselWaterShape`, with clear glass where the water has not reached. P1's layout moved into `CreatureCarousel` as `CreatureCarouselTankLayout` (with `Metrics`) and its creature frame as `CreatureCarouselRoster.creatureFrame`; P1 and the trial-reminder page read both from there, and `PaywallTrialOfferLayoutTests` became `CreatureCarouselTankLayoutTests`.
  - **The water is a line through time, not an animation**: the level when it last changed course, the moment it did, and which way it is moving since. So the tank and the ring read one level on every frame, and a release drains from wherever the water got to, which an animation cannot say. Holding fills an empty tank in 2 s, releasing drains a full one in 1 s, and the default action rises to the top in 0.5 s from wherever the water is. The hold button waits out the time to rest (`.task(id: water)`) and settles the water there: at the top, which reports `commitFilled`, or at the floor. A wait acts only for the water it was started for, so a stale one cannot fill the tank under a press that has just begun.
  - **The press** is a `DragGesture(minimumDistance: 0)` updating a `@GestureState`, which the system resets however a touch ends, so no release is lost. A press while the water is already rising is ignored, and only a hold lets go: a rise under the default action runs on to the top. Any scene phase but active counts as a release, `inactive` included (Control Center, a call), not only the background.
  - **Nothing on the page moves as it fills.** The bar keeps the hold button's 84 pt height for Let's go too, and the copy is laid out at the taller of its two states from the start, so the tank, whose size is the room the copy leaves, keeps its size. The tank's clip is always applied, a whole square when full, so its water and creature scenes are never rebuilt as it fills.
  - **The companion** is drawn at its first stage in the carousel's creature frame, the middle of the tank, and fades in over 15% of the tank's height once the water passes the middle. Its taps are not reported, as on P1. The wave stands 2.5% of the tank's side at its crest, runs across in 1.6 s with 1.25 waves on the surface, and dies down within 8% of the floor and the brim, so an empty tank draws no water and a full one is exactly P1's. Under Reduce Motion the surface is flat and the swap to Let's go is a plain cross-fade.
  - **VoiceOver:** the hold button is one element with the button trait. At full, focus moves to the title, which now says "Let's go!", since the button it was on is gone.
  - **Analytics.** `onboarding_commit_started` is the first press, read pre-base (`presses == 0`). `attempts` counts presses as each begins, so the pre-base count at `commitFilled` already holds the press that filled it. A press reported twice is one press (`isHolding`), and a second fill plays and reports nothing.
  - **Strings:** the eleven the section named, with P1's construction for the tank (*das Becken für*, *el acuario de*, *l'aquarium pour*, *l'acquario di*, *o aquário de*, の水槽, 的鱼缸). The titles are questions that agree with no one: *Gehen wir mit … los?*, *¿Salimos a caminar con …?*, *On part marcher avec … ?*, *Camminiamo con …?*, *Vamos caminhar com …?*. Measured with the Mac's system font on a 375 pt phone, every title is at most two lines with a name of up to eleven letters, and one line when the tank is full. Three first drafts ran to three lines and were shortened: German *Bereit, mit … loszugehen?*, Italian *Andiamo a camminare con …?* and Chinese 准备好和 … 一起走路了吗？, which now asks *want to* (要和 … 一起走路吗？) rather than *ready to*. No separate review pass has been run on these strings yet.
  - **Tests:** `holdingFillsTheTank`, `letsGoWaitsForAFullTank`, `theDefaultActionFillsTheTank`, `aFullTankFillsOnce`, `aPressReportedTwiceCountsOnce`, `commitActionsOffThePageDoNothing`, `strayControlsOnTheCommitPageDoNothing` and `ratingContinueLeadsToTheCommitPage` in `OnboardingFeatureTests`, whose walks now end through `rating` and `commit`; `commitFollowsTheRatingPageAndEndsThePath` in `OnboardingFlowTests`; `OnboardingCommitWaterTests` for the water and the companion's fade; `CreatureCarouselTankFillTests` for the part-full tank; `snapshotCommitStates` and `CommitVariant` (empty, half, full and no-name; every step baseline with a progress bar changes too, since the path is one page longer); `testCommitPageFillsTheTankThenLetsGo` and `passCommit()` in `OnboardingUITests`. The rise and drain, the wave, the ring, the companion's fade and the haptic are render-side, for a device to verify.

## 4. The companion on the question pages

- **Status:** Built.
- **Reference:** 0:27 to 0:51. On Brainrot's question pages the mascot sits at the right end of the top bar holding a notepad, taking notes, and changes pose as some answers come in.
- **Job:** keep the named companion in sight while the reader answers, so the questions read as planning walks with {name}, which is README §3.10's stated aim, and give each answer a small response.
- **Where:** the trailing end of the shell's top band (`OnboardingTopBar`), right of the progress bar, on the question pages: `goal`, `activity`, `obstacles`, `other_apps`, `other_apps_reason`, `source` and `walk_time`. Not on `placement`, whose picture already is the companion, nor on any picture, payoff, permission or loader page. Declared per page in `OnboardingFlow` (`showsCompanionBadge(on:)`, say), a switch like `showsTopChrome`, so a page added later has to say which it is.
- **Screen:** a 40 pt disc with the companion's hero art (a small circle takes the hero, README §3.14) on the tour's clear glass with its thin stroke, centred on the back arrow's line. The progress bar gives up the room. With no kept companion there is no disc.
- **Reacting:** every tap that changes an answer bumps a counter in state (`companionNudge`), and the disc hops, keyed to that counter: up to 1.15 times its size with a few degrees of tilt and back, a spring of about a third of a second.
  - A tap that changes nothing, such as a single-choice row that is already chosen, does not count. The walk-time picker counts once per time it settles on.
  - Reduce Motion: no hop.
  - No haptic: the rows' own `.selection` already plays.
- **Not a control:** it takes no taps and is hidden from VoiceOver. The page titles already say the name where it matters.
- **Analytics:** none.
- **Accessibility ids:** `onboarding.companion-badge`, so UI tests can check where it shows.
- **Tests:**
  - Flow: which pages show it.
  - Reducer: the counter moves on real changes only.
  - Snapshots: the question pages' step snapshots gain the disc, since the shell draws it. `OnboardingQuestionScreenSnapshotTests` draws the screen alone and does not change.
  - UI test: the disc is on `goal`, and not on `meet` or `plan`.
- **README to fix:** §3.10's *The shell* (the companion's disc at the end of the top band on the question pages).
- **As built:**
  - **Where things live.** The disc is `OnboardingCompanionBadge.swift`: `OnboardingCompanionDisc`, the hero on the tour's clear glass with its stroke, which the meet page's thumb now draws too, so the two are one object at 36 and 40 pt; and `OnboardingCompanionBadge`, the band's disc and its hop. The band draws it through `OnboardingTopBar.Model.badge` (`OnboardingTopBar.Badge`: the species, the count and Reduce Motion), which the shell builds from `State.badgeCompanion`. The pages are `OnboardingFlow.showsCompanionBadge(on:)`. The count is `State.companionNudge`, moved by `State.changeAnswer(_:_:)`, which every question's rows and the walk-time picker go through.
  - **The disc's room is kept on every page with the chrome**, not only where the disc is: a departure from Brainrot, and from *the progress bar gives up the room* read literally. Shortened only on the question pages, the bar's fill would step back on the way into one, by 12 to 30 pt on a 375 pt phone (how-it-helps to other-apps, different to source, Health to walk time, the track 275 pt without the room and 219 pt with it), where the tour's rule is that the bar never goes back. Kept everywhere, the bar is one length through the whole tour, and near the band's middle where the disc is not: 80 pt before it, 76 pt after. To go back to Brainrot's bar, draw the room only when there is a badge.
  - **The count moves only where the disc is drawn**: `changeAnswer` bumps it on a page `showsCompanionBadge` holds, so the placement page's rows, which go through it too, move nothing. A single-choice row tapped again and the picker settling on the time it already holds are no change.
  - **The hop** is a keyframe animator keyed to the count, so nothing plays on arrival: 0.1 s up to 1.15x, then a spring back (duration 0.25, bounce 0.35), with a 6° tilt that leans the other way at every other answer, so a run of taps reads as nodding. Nothing under Reduce Motion. The disc fades in and out with the page move.
  - **VoiceOver.** *Hidden from VoiceOver* and *UI tests can check where it shows* pull against each other, since an element hidden from assistive technologies leaves the tree XCUITest reads as well. So the disc is one element with no label, hidden while VoiceOver runs (`accessibilityHidden(voiceOverEnabled)`), and telling Switch Control, Voice Control and Full Keyboard Access it takes no action (`accessibilityRespondsToUserInteraction(false)`). XCUITest runs with VoiceOver off and finds it by `onboarding.companion-badge`.
  - **Tests:** `companionBadge` and `companionBadgeSitsInTheChrome` in `OnboardingFlowTests`; `discIsTheKeptCompanionOnTheQuestionPages` and `discCountRunsOnAcrossTheQuestions` in `OnboardingFeatureTests`, whose question-page tests now assert the count at every answer that changes and its absence at one that does not; `testQuestionPagesCarryTheCompanionsDisc` in `OnboardingUITests`, the disc on the goal and walk-time pages and not on the meet, placement or plan pages. Snapshots need no new code, since the question pages' step and variant snapshots open on a kept companion, but every baseline with the chrome changes, `OnboardingQuestionScreenSnapshotTests` included, since the bar is shorter by the disc's room. The hop, the fade and the VoiceOver hiding are render-side and verified on device.

## 5. Real App Store reviews on the prices page (P3)

- **Status:** Blocked until Pixfin has at least three written App Store reviews worth quoting: real, from the last six months, four or five stars, and about the app rather than its price. Page 1 is what should produce them.
- **Reference:** 2:40, *"Choose your Brainrot Plan"*: three 5-star testimonial cards directly under the two plan cards, each a first name and the review, then *"Join 2890 recent happy subscribers"*, which is not copied (§0).
- **Job:** the honest version of that wall, where the reader weighs the price.
- **Where:** P3 (`PaywallScreenContent`, in both presentations), after the Restore and Redeem block and before the benefit rows. Restore and Redeem stay directly under the prices (README §3.16).
- **Screen:** up to three cards on the plan rows' glass, each with that review's own stars (drawn from its rating, never an average), the quote, and the reviewer's App Store nickname with the month it was written. No avatars, since App Store reviews have none and Brainrot's are stock photos, and no heading that makes a claim.
- **Data:** bundled, verbatim, and refreshed by hand each release, in `Sources/Paywall/Resources/PaywallReviews.json` (`id`, `quote`, `nickname`, `stars`, `storefront`, `language`, `date`), decoded into a `PaywallReview` model. No network and no remote config (README Stack §14).
- **Rules:**
  - Quoted verbatim, and shortened only at a sentence boundary, with an ellipsis.
  - Never translated. A reader sees reviews in their own language first, then English originals, at most three in all.
  - A review comes out when its author changes it or asks.
  - Nothing is added: no *verified*, no count, no average.
- **Sourcing:** App Store Connect's Ratings and Reviews, or Apple's public feed, one storefront at a time: `https://itunes.apple.com/<cc>/rss/customerreviews/page=1/id=6778206531/sortby=mostrecent/json`.
- **Analytics:** `paywall_reviews_viewed { review_count }` the first time the section is half in view in a presentation (`onScrollVisibilityChange`, as `paywall_benefit_viewed` does), carrying the funnel's properties (`PaywallFeature.funnelProperties`).
- **Accessibility ids:** `paywall.reviews`, and `paywall.review.<id>` on each card.
- **VoiceOver:** each card is one element: *"5 stars. {quote}. {nickname}, {month}"*.
- **Tests:** decoding the bundle; choosing by language (the reader's first, then English, at most three); no section when there are no reviews; snapshots with fixture reviews; the event once per presentation.
- **README to fix:** §3.16's P3 description; §3.10's *Only honest numbers and honest proof* (a real review, quoted verbatim, is the proof allowed).

## When the work is done

1. Check that every page's *README to fix* was done.
2. Tidy README §3.10 as a short description, with no per-page detail: the pages table ends `plan`, `rating`, `commit`; the rules gain the rating dialog's rule and *real proof only*; the analytics paragraph lists the new events; the meet page's bar and the question pages' disc get a line each; and one sentence credits Brainrot as the second reference.
3. Tidy README §3.16 for the reviews, once page 5 is built.
4. Remove the two pointers to this file from README §3.10 and §3.16, and delete this file. If page 5 is still blocked when pages 1 to 4 are built, do steps 1 and 2, and leave this file holding only page 5 and these steps.
