# Onboarding and paywall rework

**Temporary working spec.** The onboarding tour and the paywall are being rebuilt from this file, one page per conversation, and the file is deleted when the work is done (the last section says how). README §3.10 and §3.16 describe what is built today and point here; where this file or the code disagrees with them, this file and the code win.

**How to use it.** Start a conversation with *"Build page N from ONBOARDING_PAYWALL_SPEC.md"*. Read §0, then that page's section, and build only that page. Every page has a **Status**: *Built* is the code as it is, *Planned* is what to build, and *Built, changes planned* has both.

**The reference app** is the AI calorie tracker whose onboarding was captured on 2026-09-24 as 30 screenshots and two screen recordings, in `~/Desktop/Cal AI/` while that folder exists. Each page names the reference screen it borrows from.

## 0. How the tour works (read first)

### Why a question tour

Today's four-page tour sells with pictures, and people skim it: a median of 1.3 to 1.7 seconds per pitch page, and most readers through the pitch pages within six seconds of opening the app (README §3.10). The only personal thing it shows is the step plan, and a third of the readers who finish it (22 of 60) have no readable steps, so they reach the price with nothing personal. The creature is chosen on the paywall, next to the price, and named only after paying.

The reference app spends 28 screens and about five minutes before a price, 16 of them asking for an answer. Every question is promised to "your custom plan" and handed back on a results page, proof screens sit between the questions, two questions are really feature tours, a loader of about ten seconds makes the plan look worked out, and two screens make the free trial feel safe before a paywall with one headline and two plans. **Length is not what converts; investment is.** A question cannot be skimmed, an answer that comes back later is the reader's own, and a creature the reader has named is one they do not want to leave behind. Pixfin can do this more honestly than the reference: its plan comes from the reader's real week (README §3.7.3), its reminders are real, and it has a creature to name.

### Rules every page follows

- **Every answer comes back.** If nothing later in the tour, the plan, the reminders or the paywall uses an answer, the question does not ship. The one exception is `source` (§12), which feeds attribution rather than the reader and costs one tap.
- **One question per page, answered by tapping rows.** Continue stays disabled until the page has a valid answer. The payoff pages (`meet`, `how_it_helps`, `different`) break the questions up, so no more than three run back to back.
- **Companion first.** The creature is chosen and named before any question (§2, §3), so every later page can use its name and the questions read as planning walks together rather than a form. It is README §1's moat leading the tour.
- **Only honest numbers and honest proof.** Every number on a page is arithmetic the app really does (README §3.7.3's goal, `StepPace`'s days). No invented social proof, no loader line for work that is not happening, and no fake discount (*Not copied from the reference*, below).
- **A permission page ends in Continue, and Continue presents the system prompt.** No Yes/No, Skip or Not now in front of a system prompt: an in-app skip before the sheet is what App Store Guideline 5.1.1(iv) forbids, and this tour has been rejected under it before. The only Not now in the tour belongs to a recovery state, shown after the system has already answered.
- **Every way off a page leads forward.** A failed request, a denial, a missing answer and a restore all continue the tour or finish it; nothing strands the reader.
- **A missing answer is normal.** Pages ship one at a time, a returning subscriber skips the questions, and the Settings replay runs part of the tour, so every page that reads an answer handles it being absent: a no-name variant for every string that says the name, and a default wherever an answer sets a number.
- **HealthKit numbers never leave the device, and neither does any answer about the reader's body** (the answers table below).
- **The creature's name has no grammatical gender.** A sentence that interpolates it must not end on an adjective or participle agreeing with it, the rule README Stack §3.3 applies to creature names in Italian and French. *"{name} grows up"* is safe everywhere; *"{name} is ready"* is not.
- **New metrics never add a page.** Sleep (v1.1) and mindful minutes (v1.2) ask for their permission inside the app, where each feature first appears.
- **Today's rules carry over** (README §3.10): walk reminders need no Health permission; every string is localized in all nine languages from the start, `NS*UsageDescription` strings included; no ATT; every forward CTA is the accent-tinted glass capsule; nothing carries the attention pulse; Open Health is tinted.

### Page map

|   # | Page                | Headline                                 | Kind                          | Status                           | Reference                     |
| --: | ------------------- | ---------------------------------------- | ----------------------------- | -------------------------------- | ----------------------------- |
|   1 | `concept`           | Walk more                                | picture                       | Built                            | `IMG_0485`                    |
|   2 | `companion`         | Who will you walk with?                  | choice                        | Built                            | none                          |
|   3 | `naming`            | Name your companion                      | input                         | Built                            | none                          |
|   4 | `meet`              | Say hi to {name}                         | payoff                        | Built                            | `IMG_0499`                    |
|   5 | `goal`              | What do you want from walking?           | question, multiple            | Built                            | `IMG_0498`                    |
|   6 | `activity`          | How active are your days?                | question                      | Built                            | `IMG_0487`                    |
|   7 | `obstacles`         | What gets in the way of walking more?    | question, multiple            | Built                            | `IMG_0496`                    |
|   8 | `how_it_helps`      | Here's how {name} helps                  | payoff                        | Built                            | `IMG_0491`                    |
|   9 | `other_apps`        | Have you tried other step or habit apps? | question                      | Built                            | `IMG_0490`                    |
|  10 | `other_apps_reason` | What made you stop?                      | question, after Yes only      | Built                            | none                          |
|  11 | `different`         | Pixfin works differently                 | payoff                        | Built                            | first recording, results page |
|  12 | `source`            | Where did you hear about Pixfin?         | question                      | Built                            | `IMG_0489`                    |
|  13 | `placement`         | Where should {name} live?                | question, multiple            | Built                            | `IMG_0504`, `IMG_0505`        |
|  14 | `health_kit`        | Let {name} see your steps                | permission                    | Built                            | `IMG_0502`, `IMG_0503`        |
|  15 | `walk_time`         | When can you usually walk?               | question and a time           | Built                            | `IMG_0504`                    |
|  16 | `reminders`         | {name} will remind you at 12:30          | permission, after a time only | Built                            | `IMG_0507`                    |
|  17 | `building`          | Building {name}'s plan                   | loader                        | Built                            | first recording, loader       |
|  18 | `plan`              | Your plan: 4,800 steps a day             | payoff                        | Built                            | `IMG_0511`                    |

*Picture* and *payoff* pages show something; *choice*, *input* and *question* pages take an answer; *permission* pages end in a system prompt; the *loader* moves on by itself. After page 18 comes the paywall (*Paywall*, below), whose P1, P2 and P3 are builds 19 to 21.

### Build order

One conversation per build, in this order. It keeps the tour whole after every build, and puts the companion and its name first because nearly every later page says the name.

- **Build 0:** the shell, `OnboardingProfile` and the question-page component (below), with today's four pages moved into the shell. The one build that is not a page. *Built.*
- **Builds 1 to 18:** page N is build N.
- **Builds 19 to 21:** the paywall's P1, P2 and P3. P1 depends on nothing and can move earlier; P2 is best after build 16, when most readers have allowed notifications; P3 needs build 3's name.

### Building a page

1. Build only that page, and add it to `OnboardingFlow` at its place.
2. Write its strings in all nine languages (README Stack §3.3) and give it its accessibility ids.
3. Test it: reducer tests for its answers and branches, a snapshot of the page, and the tour's UI test extended through it.
4. Set its Status here to Built.
5. Fix the README sentences listed under its *README to fix*, a sentence each and no more. README §3.10 and §3.16 are rewritten once, at the end (*When the work is done*).

### The shell (build 0)

**Status:** Built. What later builds need to know is under *As built*, at the end of this section.

The tour stops being a paged `TabView` and becomes a linear stepper: the reference app's chrome over Pixfin's water. Build 0 builds the shell, the answer profile and the question-page component, and moves today's four pages into the shell with their content unchanged.

- **One page at a time, and no swipe.** Only controls move the reader, with a horizontal push transition (a cross-fade under Reduce Motion). The swipe was the pager's way round the Health page, and it cost the `via` property, the `showsPacePage` workaround and a page that had to be kept out of the pager until Health answered (README §3.10). With no swipe, all three retire.
- **A progress bar and a back arrow along the top.** The bar fills by the page's place in this reader's path (`other_apps_reason` counts only after a Yes, `reminders` only after a time), so it never jumps backwards. The back arrow (leading, `chevron.left`) is on every page except `concept` (nothing is behind it), `building` (a loader) and `plan` (behind it is the loader). Going back never undoes a system answer: a permission page shows its answered state.
- **A pinned bottom bar holding the page's one primary control**, below the scrolling content rather than over it, since a clear capsule over live water shows content through it (README §3.8's rule). The control is the accent-tinted glass capsule (README Stack §3.0), reading **"Continue"** on question pages and disabled at 40% opacity until the page has a valid answer.
- **Question pages share one layout and one component** (`OnboardingQuestionScreen`): the title at the top leading edge in `.largeTitle.bold()`, in the content rather than the navigation bar (a large navigation title does not take the over-water colour, README §3.8), a one-line subtitle under it, and the option rows. A row is the new-tank flow's glass row over water: an SF Symbol, a label, an optional one-line caption, and a selection mark (a filled circle for single choice, a check for multiple). Tapping a single-choice row selects it, tapping a multiple-choice row toggles it, and every tap plays a `.selection` haptic. The options are data (an id, a label, a symbol), so a new question is an enum and its strings rather than a new view.
- **One backdrop, owned by the shell.** Still Water until a companion is chosen (§2), then the journey that creature's carousel tank was drawn in, which is also the tank the purchase starts. The chrome's colour follows the water through `sceneOverlayBackdrop(journeyID:)`. Today's pages each draw a journey of their own; in build 0 they take the shell's, which is the one visible change build 0 makes.
- **The flow is declared in one place.** `OnboardingFlow` lists the built pages in order and decides the conditional ones. A page not built yet is not in the list, so every build in between ships a whole tour.
- **Ids.** Analytics names a page in snake_case and accessibility ids use kebab-case, as today (`health_kit`, `onboarding.health-kit.*`). The shell's own ids are `onboarding.back`, `onboarding.continue` and `onboarding.progress`; each page puts `onboarding.<page>` on its root and `onboarding.<page>.option.<option-id>` on its rows.
- **VoiceOver.** Every page's title is a header and takes VoiceOver focus on arrival (`@AccessibilityFocusState`, as today); the progress bar reads *"Step 5 of 18"*; option rows are buttons carrying `.isSelected`.
- **Strings** live in `Sources/Onboarding/Resources/Localizable.xcstrings` under `Onboarding.<Page>.*`, in all nine languages, written with the page that uses them.
- **README to fix:** Stack §2.3 (an `onboardingProfile` row), Stack §3.1.1 (the onboarding row of the backdrop table), Conventions §13.5.2 (the reset list).

**As built** (the decisions this section left open, and where the code is):

- **Where things live.** `OnboardingFlow` (the pages, the path, which pages draw the chrome), `OnboardingShell.swift` (the screen, its column, the top band, the pinned bar, each page's controls, `OnboardingBackdrop`, the push transition), `OnboardingQuestion.swift` (the protocol, `OnboardingSelection`, `OnboardingQuestionScreen` and its row, and `OnboardingFeature.questionAnswered`). A new page is a `Step` case, an entry in `OnboardingFlow.pages`, a case in the shell's `page(for:)` and one in `OnboardingStepControls`.
- **The top chrome is drawn only where the back arrow is.** `concept`, `building` (build 17) and `plan` (build 18) draw neither the arrow nor the progress bar, as the reference's first screen, loader and results page don't. All of them still count in "Step N of M". The band itself (52 pt) is kept on every page, so nothing moves when the chrome appears.
- **`plan` has no back arrow**, and had none as `pace` before it: until the loader shipped, the Health page behind it would only have offered what `pace` offered. (Since build 15 the walk-time page is behind it on a first launch; §15, *As built*, says why the arrow stays off. Since build 17 the loader is, which nobody goes back to.)
- **The Settings replay's path is built**: `concept`, `health_kit`, `plan`. Its close button stays in the sheet's toolbar, above the band.
- **Today's pages keep their buttons and ids**, moved into the pinned bar (`onboarding.concept.next`, `onboarding.health-kit.connect`, `onboarding.pace.done` and the rest). `onboarding.continue` is the question pages' Continue, and `OnboardingForwardButton` is the button every page's bar uses.
- **The shell puts `onboarding.<page>` on every page**, on a container of its own, so a page never sets its root id itself.
- **The profile's answer enums are in `Models`**, on `OnboardingProfile`, with the option ids as raw values in each page's order. A question page conforms its enum to `OnboardingQuestion` in the Onboarding target, keeps its answer in an `OnboardingSelection`, writes the profile on Continue and reports through `questionAnswered`.
- **`answer_count` rides only a multiple-choice question**, as the page examples below have it; on a single-choice page it would always be 1.
- **A pitch page's picture grows from the screen's height, not the page's** (`OnboardingPitchScreen.screenHeight`), so the band and the bar left the iPad sizes as they were.

### The answers: `OnboardingProfile`

One `Codable` struct in `Models`, persisted as `@Shared(.onboardingProfile)`: a `.fileStorage` file in the App Group, declared once because both configurations store it the same way, and never mirrored to CloudKit, since it records one install's tour rather than progress. Build 0 creates it with every field, so each page only fills its own in. A page writes its field when Continue is tapped, and every reader treats `nil` as "not asked". It joins `resetPersistedSharedState()` in build 0 (README Conventions §13.5.2).

| Field                | Written by          | Read by                                                       | Leaves the device                   |
| -------------------- | ------------------- | ------------------------------------------------------------- | ----------------------------------- |
| `companionSpeciesID` | `companion`         | every later page; the paywall (P0's skip, P3, P5)             | Yes, as `chosen_species_id`         |
| `companionJourneyID` | `companion`         | the shell's backdrop; P5                                      | Yes, as `journey_id`                |
| `companionName`      | `naming`            | every later page; P1 to P3; P5                                | Never: it is the reader's own text  |
| `goals`              | `goal`              | `plan`                                                        | Never: a weight goal is health data |
| `activity`           | `activity`          | `plan`; README §3.7.3's starter goal                          | Never: fitness data                 |
| `obstacles`          | `obstacles`         | `how_it_helps`                                                | Yes                                 |
| `triedOtherApps`     | `other_apps`        | `other_apps_reason`; `different`                              | Yes                                 |
| `otherAppsReason`    | `other_apps_reason` | `different`                                                   | Yes                                 |
| `source`             | `source`            | analytics: `onboarding_completed` and every `paywall_*` event | Yes, as `acquisition_source`        |
| `placements`         | `placement`         | P5: the widget how-to after the purchase                      | Yes                                 |
| `walkTime`           | `walk_time`         | `reminders`; `building`; `plan`; P2's hour                    | The option only, never the time     |

**The last column is the analytics rule.** An answer rides an event only where it says Yes. Nothing HealthKit-derived is in the profile at all: the plan's numbers are read, shown and never stored.

### Analytics

- `onboarding_step_viewed { step, direction }` keeps firing on every arrival, with the page id as `step`. `via` stops being sent, since there is no swipe.
- **A question page fires `onboarding_question_answered { question, answer, answer_count }` on Continue**, in place of `onboarding_next_tapped`. `question` is the page id and `answer` the chosen option id; for multiple choice, the ids in option order joined by `,`. For a page whose answers stay on the device, the event carries `question` and `answer_count` only, so drop-off per question can still be read.
- Picture and payoff pages keep `onboarding_next_tapped { step }`; permission pages keep their own ids.
- **Retired ids stay retired.** The old notifications page's six `onboarding_notifications_*` ids and `notifications_granted` are never reused (§16 has its own).
- **How to read the tour.** Arrivals per page against `concept`'s arrivals is the drop-off curve, and trial starts per install (`paywall_purchase_succeeded`) is the only number that says whether the tour works. Completion will fall from today's 34 of 35 (README §3.10); that is the expected price, and worth paying only if trial starts per install rise. At about 25 readers a week nothing can be A/B tested, so compare releases, and cut any page where the curve falls off a cliff.

### Returning subscribers and the Settings replay

- **A returning subscriber gets out in three taps.** A reinstalling subscriber runs the tour like anyone else, and eighteen pages is too many to make them sit through. `concept` carries *"Already subscribed? Restore"*, and swaps it for *"Welcome back. Skip ahead"* when the launch reconcile has already answered premium. Either way the reader goes straight to `health_kit` (skipped as well when steps are readable) and the tour completes: no questions, no companion, no plan, and no paywall, since premium passes the gate. Their tank comes back through CloudKit (README Stack §5.2), or the Tank tab opens on the theme step (README §3.0).
- **Settings → Replay onboarding tour** (README §3.17) runs `concept`, `health_kit` and `plan` only, with a close button. Its job is what it is today: reaching Apple's Health sheet for someone who never saw it (README §3.3), and re-reading the plan. It asks no questions and never overwrites the profile, and pages that say the name use the running tank's `companionName`, or their no-name variant without one.

### Where the tour ends

The last page is `plan`, and every way off every page leads towards it, so the tour always ends there, with or without permissions; the returning subscriber's short path ends after `health_kit`. What happens next is unchanged: README §3.10's *Onboarding completion gate*, the hard paywall, held until StoreKit has answered for the account.

## 1. `concept` - Walk more

- **Status:** Built (build 1). The decisions it left open are under *As built*, at the end of this section.
- **Reference:** `IMG_0485`, a product demo. This page already is one, so it keeps its content.
- **Job:** the hook: a betta grows up on the tank's own steps bar, over Still Water.
- **Screen:** unchanged from README §3.10 (*Page one opens on nobody's water*, *Page 1 grows its creature*): the growing betta, *"Walk more"* over *"With a plan made for you."* The CTA reads **"Get started"** instead of "Next". Under it, a plain text link: **"Already subscribed? Restore"** (the reference's *"Already have an account? Sign in"*).
- **Behaviour:** Get started leads to `companion`, or to the next built page. Restore runs `subscriptionService.restorePurchases()`: a purchase found takes the returning-subscriber path (§0); nothing found shows *"No active purchases to restore."* under the link; a failure shows *"Couldn't restore purchases. Please try again."* A launch reconcile that answers premium while this page is up swaps the link for **"Welcome back. Skip ahead"**, which takes the same path without a restore.
- **Analytics:** today's events stay (`onboarding_creature_tapped`, `onboarding_creature_double_tapped`, `onboarding_creature_grown`, `onboarding_next_tapped { step: concept }`). New: `onboarding_restore_tapped`, `onboarding_restore_resolved { restored }` and `onboarding_skip_ahead_tapped`.
- **Accessibility ids:** `onboarding.concept`, `onboarding.concept.restore`, `onboarding.concept.skip-ahead`.
- **Tests:** the three restore outcomes and the skip-ahead swap, in reducer tests. The growth's tests stay as they are.
- **README to fix:** nothing.

**As built:**

- **The returning subscriber's path is a path**, `OnboardingFlow.returningPages` (`concept`, `health_kit`), chosen by `OnboardingFeature.State.isReturningSubscriber`. Health is its last page, so every way off Health finishes the tour (`State.healthKitEndsTheTour`) and the progress bar reads it as step 2 of 2. Pages added later are not on it unless added to that set, which is what keeps the questions away from somebody who already pays.
- **The path sticks once taken.** Back from Health lands on page one, whose link then reads Skip ahead, and Get started leads to Health again rather than into the questions.
- **The link reads Skip ahead whenever the entitlement slice says premium** (`State.conceptLink`), which covers a launch reconcile that answered before the page appeared as well as during it. It stays Restore, with a spinner, while a restore is out.
- **Neither link is drawn in the Settings replay**: that reader is past the gate, and Settings has Restore Purchases of its own.
- **Get started waits out a restore**, disabled and refused in the reducer, so the answer always finds the reader on page one.
- **A dismissed App Store sign-in sheet says nothing**, the paywall's and Settings' rule. `onboarding_restore_resolved` carries `error_code` on any restore that threw (`cancelled` for the dismissal), so a failure never reads as a reader with nothing to restore.
- **The action word is semibold**, "Already subscribed? **Restore**", interpolated into the line (`Onboarding.Concept.Restore %@`, `Onboarding.Concept.SkipAhead %@`). Over the water the accent colour sinks, so weight is what says the line can be tapped. Both greetings and questions are gender-neutral in every language (no *Bienvenido*, *Bentornato*, *Déjà abonné*).
- **The two messages reuse the paywall's wording** in all nine languages. The message under the link has an id of its own, `onboarding.concept.restore-message`.
- **Get started keeps the id `onboarding.concept.next`**: shipped ids stay frozen.

## 2. `companion` - Who will you walk with?

- **Status:** Built (build 2). Moves the choice here from the paywall's first page (Paywall P0). The decisions it left open are under *As built*, at the end of this section.
- **Reference:** none; the reference app has no creature. The carousel is README §3.16's.
- **Job:** the first real decision, and the one that makes the rest of the tour about someone.
- **Screen:** title **"Who will you walk with?"**, subtitle **"Tap one to make it yours."**, and under them the paywall's carousel of all 32 creatures exactly as README §3.16 documents it: a tank per creature in its own water, name plaques, the morph cycling, the drift, the tap-to-choose ring and check, and the VoiceOver adjustable element. The chosen creature rides the Continue button as its disc (README §3.16, *The chosen creature rides on both of the flow's primary buttons*).
- **Behaviour:** nothing is preselected (README §3.8's rule: a seed is an answer the app supplies on the reader's behalf). Continue is disabled until a tank is chosen, and a tap on another tank changes the choice. From the next page on, the shell's backdrop is the chosen tank's journey, which is also the tank the purchase starts.
- **Writes:** `companionSpeciesID`, and `companionJourneyID` from `CreatureCarouselRoster.journeyID(of:)`.
- **Code:** the carousel lived in the `Paywall` target, which `Onboarding` should not import, so it moved, with its geometry, motion, morph schedule and strings, into a target of its own (`CreatureCarousel`), which both link.
- **The paywall changes in the same build:** a presentation opened by `onboarding_completed` while the profile holds a companion skips P0 and is seeded with the choice (`PaywallFeature.State.chosenSpecies` and `chosenJourneyID`), so `chosen_species_id` rides the funnel from its first event and P5 starts that creature's tank.
- **Analytics:** `onboarding_companion_chosen { chosen_species_id, position }`, once per choice, changes of mind included: the shape of `paywall_creature_chosen`.
- **Accessibility ids:** `onboarding.companion`, plus the carousel's own.
- **Tests:** choosing and changing the choice; Continue disabled until chosen; the paywall skipping P0 with a companion in the profile and showing it without one; the backdrop switching to the chosen journey.
- **History:** the tour had a roster page, `depth`, and dropped it (README §3.10, *Page 3 went as well*). That page was a picture of four creatures nobody could choose; this one is the choice.
- **README to fix:** §3.16's *Choosing a creature on the first page*, which from then on describes the launch and new-tank gates only; Stack §4.1 and §4.4 for the new target.

**As built:**

- **Where things live.** `CreatureCarousel` holds `CreatureCarouselView.swift` (the view, `CreatureCarouselRoster` for a creature's place, water and `Species`, and `CreatureCarouselGeometry`) and `ChosenCreatureLabel.swift` (the chosen creature's disc beside a button's title), with the VoiceOver label and hint in its own catalog (`CreatureCarousel.Accessibility.*`). The paywall's `Paywall*Carousel*` types dropped their prefix for `CreatureCarousel*`, and `PaywallCreatureCarouselTests` is now `CreatureCarouselTests`. The target also depends on `AppDependencies`, for the bundled catalogs the roster resolves from.
- **Each page names its own carousel**: `CreatureCarouselView` takes its accessibility id, `onboarding.companion.carousel` here and `paywall.guided.value.carousel` on P0.
- **The page is the question pages' header over the row** (`OnboardingPageHeader`, lifted out of `OnboardingQuestionScreen`), with the row centred in the room left and run edge to edge. Its tanks are a third of the whole screen's height, safe areas included, as on P0. The subtitle is hidden from VoiceOver, whose hint on the row says how to choose.
- **Continue is the question pages' `onboarding.continue`**, drawing `ChosenCreatureLabel` once a tank is chosen, with the creature's name as its VoiceOver value. `OnboardingForwardButton` takes a label for it.
- **The choice is held in `OnboardingFeature.State.companion` and written on Continue**, as every page writes its answer. The state is read back from the profile, so Back to the page, and a tour run again after a relaunch, find the reader's own choice rather than an empty row.
- **The paywall decides its pages** (`PaywallFeature.State.guidedSteps`): P0 only when `PaywallFeature.tourCompanion` finds no companion, then, since build 19, P1 while the trial is on offer, since build 20 P2 on the same condition, then P3 (P1 and P2, *As built*). It reads the profile only for `onboarding_completed` on the guided flow, and through the carousel, so a stored id the carousel does not draw reads as no choice. A single page - P3 alone, for an account that has used its trial - draws no dots and keeps no room for them.
- **Reading the funnel:** a `paywall_viewed` that already carries `chosen_species_id` is one of these presentations. Since build 19 it opens on the free week, so `paywall_step_viewed { trial_reminder }` follows it when the reader goes on, then `{ plans }` at the prices; the product fetch finding the trial used moves the reader from either trial page to the prices, which reports `{ plans }` alone (P1, *As built*). Neither `paywall_step_viewed { value }` nor `paywall_creature_chosen` ever follows it; the tour's own choice is `onboarding_companion_chosen`.
- **Open: a subscriber who walks the whole tour.** A reader StoreKit already counts as premium who taps Get started rather than Skip ahead chooses a companion, but premium passes the gate, so no paywall opens and nothing starts that creature's tank: they land on the theme step, as they did before this build. Starting the tour's companion's tank at the handover for a premium reader would close it, and belongs with P5.

## 3. `naming` - Name your companion

- **Status:** Built (build 3). The decisions it left open are under *As built*, at the end of this section.
- **Reference:** none.
- **Job:** ownership before the price. A creature the reader has named is theirs, and the name makes every later page personal. This reverses README §3.16's *Choosing, not naming*, which kept naming after the paywall because a name needs the keyboard and the tour was short; the tour is no longer short.
- **Screen:** the chosen creature (its adult sprite in its water, as its carousel tank drew it) above a text field. Title **"Name your companion"**, subtitle **"You can rename it any time until it's fully grown."** The field is the new-tank flow's naming field with every README §3.12 rule: prefilled with `Species.defaultCompanionName`, capped at 32 characters with the "12/32" counter, newlines stripped, Return relabelled Done and dismissing the keyboard, and an over-long paste shortened one turn later. It takes focus on arrival, and the pinned Continue rides above the keyboard.
- **Behaviour:** Continue is disabled while the trimmed name is empty, and writes the trimmed, clamped name.
- **Writes:** `companionName`.
- **Hand-off:** P5 starts the tank under this name instead of `defaultCompanionName`, and the paywall is seeded with it so P1 to P3 can say it.
- **Analytics:** `onboarding_companion_named { renamed }`, where `renamed` is whether the name differs from the species default. The name itself never leaves the device.
- **Accessibility ids:** `onboarding.naming`, `onboarding.naming.field`, `onboarding.naming.counter`.
- **Tests:** the empty-name refusal; the README §3.12 field rules through the shared component; the name reaching the tank the purchase starts.
- **README to fix:** §3.12's *One tank skips the prompt*; §3.16's *Choosing, not naming* and *It carries its species name and its own colouring*.

**As built:**

- **Where things live.** `OnboardingNamingScreen.swift` holds the page and `OnboardingNamingLayout`. The field and its counter are `CompanionNameField` in `SharedUI`, which the new-tank flow's naming step now draws too, so the two cannot drift. The tank is `CreatureCarouselTank` in `CreatureCarousel`: one creature's carousel tank, alone. The reducer half is in `OnboardingFeature`: `companionName` is the feature's first binding, shortened a turn later by `enforceNameLimit`, and Continue keeps `committedCompanionName`.
- **The tank is the carousel's without the row's parts**: no name plaque, ring, check or morph cycle, since the tank the purchase starts is in the creature's own colouring. It carries the chosen-creature disc's white rim instead, because from this page on the backdrop is the companion's own water and nothing else marks where the tank ends.
- **The tank gives way to the keyboard.** With the keyboard down it is the carousel's size, a third of the screen. When the keyboard rises it takes what the header and the field leave, and below 64 pt (a small phone with the keyboard up) it gives its room up, so the field is never what is pushed under the keyboard. Where even that is not enough (the largest text sizes) the page scrolls, anchored to its bottom so the field stays in view. Its side is a whole number of device pixels, the carousel's rule for a particle layer that moves.
- **The shell owns the field's focus**: it raises the keyboard 350 ms after the page arrives, and lowers it the moment the page starts to leave, so Continue or Back tapped with the keyboard up lowers it while the pages slide. Under VoiceOver the keyboard is not raised: the arrival moves VoiceOver to the title, and the field is the next swipe.
- **The field is re-seeded when the companion changes.** The species name is a seed, so it follows the creature: choosing a goldfish after a betta puts "Goldfish" in the field. A name the reader typed stays. A tour relaunched after the naming page opens on the kept name, and one relaunched before it on the species name.
- **Continue on a later visit reports again** (`onboarding_companion_named`), as a question page's does. The field keeps what the reader typed; the profile keeps it trimmed.
- **The placeholder** (*"Your companion's name"*) shows only once the field is cleared, and is the field's label to VoiceOver.
- **The paywall carries the name as `PaywallFeature.State.chosenName`**, read by `tourCompanion` and made into a name again, since the answers are a file. It is dropped if a creature is chosen on the paywall's own carousel, handed back in `Outcome.chosenName`, and `TankNavigationStackFeature.startChosenTank` starts the tank under it, falling back to the species name. Nothing on the paywall draws it yet: that is P3's hero (build 21).
- **Snapshots show the prefill in English in every language.** It is `Species.defaultCompanionName`, resolved in the process language, the eager-string limit README Conventions §13.2 describes. The new-tank naming step's snapshots have the same limit.

## 4. `meet` - Say hi to {name}

- **Status:** Built (build 4). The decisions it left open are under *As built*, at the end of this section.
- **Reference:** `IMG_0499` (*"Thank you for trusting us! Now let's personalize..."*), which does the same job.
- **Job:** the payoff for naming, and the bridge into the questions.
- **Screen:** the creature at its **first growth stage**, swimming in its water on `CreatureShowcaseView` (taps and double taps react as on `concept`). Title **"Say hi to {name}"**, subtitle **"{name} starts out small and grows up as you walk. A few quick questions, and we'll plan your walks together."**, CTA **"Let's go"**. The first stage rather than the adult, because it is what the tank shows on day one; the carousel already showed what it grows into. Several first stages are eggs, larvae or polyps (README §3.7.1), which *"starts out small"* covers.
- **Behaviour:** no answer. Let's go leads to `goal`.
- **No-name variant:** *"Say hi to your companion"*, *"Your companion starts out small..."*.
- **Picture rules:** README §3.10's *What the pitch pages draw* applies (sizing on an iPad, the scene's room, the snapshot seam).
- **Analytics:** `onboarding_next_tapped { step: meet }`; taps as `onboarding_creature_tapped { step: meet, ... }`.
- **Accessibility ids:** `onboarding.meet`.
- **README to fix:** nothing.

**As built:**

- **Where things live.** `OnboardingMeetScreen.swift` holds the page and `OnboardingMeetLayout`. The creature is `OnboardingShowcase.meetCreature(for:)`, drawn through `OnboardingCreatureCanvas`, which page one's growing betta now draws through as well.
- **The page reads the answers, not the held state.** `State.keptCompanion` and `State.keptCompanionName` read back what the companion and naming pages' Continue wrote, so the creature, its name and the water behind it always agree, and the name is the trimmed one rather than the field's text. Later pages that say the name should read `keptCompanionName`. The Settings replay has no page that says it yet; build 14's Health page is the first, and there it needs the running tank's name instead (§0).
- **A pitch page's layout, with the block hugging the creature.** First stages run from the giant squid's paralarva (about 1:4) to the viperfish's hatchling (about 10:1), so the picture is the creature's own size - fitted into 291 x 220 pt on a phone, grown by the pitch pages' `pictureScale` on an iPad with the gap under it - and the creature and the copy sit centred in the page as one block. No lift like page one's.
- **The creature gives way to the copy.** A larger text size, or a 32-character name on the smallest phones, shrinks it to the room the copy leaves; below 120 pt on its longest edge it gives the room up. At accessibility text sizes it is dropped, the pitch rule.
- **It scrolls only when it must**: `ViewThatFits` between the page and the same page in a scroll view, since a scroll view would clip the creature's scene, which draws well past the creature.
- **The scene's room holds a whole flip.** The canvas is the creature, so the room around it (`OnboardingMeetLayout.motionRoom(forCreature:)`) grows to hold a flip's sweep and hop, more for the wide larvae and on an iPad, and is 150 pt below as well as above, for the crab hatchling's downward plume.
- **Let's go takes the shell's `onboarding.continue`**, as the companion and naming pages' Continue does, and sends `nextTapped`. It leads into the questions, which open on `goal`.
- **The strings.** In French, Spanish, Italian and Portuguese an adjective for "small" would agree with the name, so they say it with a phrase that does not: *n’en est qu’au tout début* (fr), *empieza en pequeño* (es), *inizia in piccolo* (it), *ainda está no comecinho* (pt). German's *fängt klein an* does not decline. Japanese and Chinese keep a space beside the name, as the app's other lines carrying a name do. Let's go avoids page one's wording where the language allows (de *Auf geht’s*, against *Los geht’s*).
- **Snapshots** open the page on the jellyfish's polyp under the name "Pip" rather than its species name, which resolves in the process language and would read English in every baseline. Two variants: the 32-character name over the clownfish's thin hatchling, and the no-name copy.

## 5. `goal` - What do you want from walking?

- **Status:** Built (build 5). The decisions it left open are under *As built*, at the end of this section.
- **Reference:** `IMG_0498` (*"What would you like to accomplish?"*).
- **Job:** the reader's reason to walk, in their words, handed back on the plan.
- **Screen:** title **"What do you want from walking?"**, subtitle **"Pick all that apply."** Multiple choice:

| Option    | Label                 | Symbol                  |
| --------- | --------------------- | ----------------------- |
| `energy`  | More energy           | `bolt.fill`             |
| `mood`    | A better mood         | `sun.max.fill`          |
| `weight`  | Lose weight           | `scalemass.fill`        |
| `fitness` | Get fitter            | `figure.walk`           |
| `habit`   | A healthy daily habit | `repeat`                |
| `outside` | More time outside     | `leaf.fill`             |

- **Behaviour:** Continue once at least one is ticked.
- **Writes:** `goals`. **Feeds:** `plan`, which names them (*"For more energy and a better mood"*).
- **Analytics:** `onboarding_question_answered { question: goal, answer_count }`, without the answers: a weight goal is health data and stays on the device.
- **Accessibility ids:** `onboarding.goal`, `onboarding.goal.option.<option>`.
- **README to fix:** nothing.

**As built:**

- **The shape every question page after it takes.** `OnboardingGoalQuestion.swift` conforms `OnboardingProfile.Goal` to `OnboardingQuestion`; the page is `OnboardingQuestionScreen` under the title and `Onboarding.Common.PickAllThatApply`; the answer is `State.goals`, an `OnboardingSelection` seeded from the profile, so Back to the page and a tour relaunched after it find the reader's own ticks; a row sends `goalTapped`, refused off the page; and Continue, refused while nothing is ticked, writes `goals` and reports through `questionAnswered`. A new question is the same five pieces with its own names, plus its `Step` case.
- **The habit row wears `repeat`**, where this section first had `checkmark.circle.fill`. A check in a circle is the mark a multiple-choice page puts at the end of a ticked row, so an unticked habit row would have read as ticked. The marks are named once (`OnboardingQuestionRowMark`), and `OnboardingQuestionTests.tourQuestions` checks every question's symbols against them: each later question page adds itself to that list.
- **"Pick all that apply." is `Onboarding.Common.PickAllThatApply`**, worded in every language to sit under `obstacles` as well, whose rows are obstacles rather than hopes.
- **Six rows run past the pinned bar on most phones**, by estimate: under a two-line title the page wants about 690 pt, and a 6.1-inch phone leaves it about 625, a 5.4-inch one about 595 and an SE about 515. On a 6.1- or 6.3-inch phone the last row peeks above the bar, the new-tank flow's scroll cue (README §3.8); on a 5.4-inch phone or an SE it sits wholly below, so the question screen now flashes its scroll indicator on arrival (`scrollIndicatorsFlash(onAppear:)`), which a page that fits never shows. The row was left at its build-0 height rather than tightened: `obstacles` and `source` have six rows too, so if the flash is not enough, the row is one change for all three.
- **Titles in Japanese and Chinese stay on one line.** A title one character too long for a small phone's line splits a word across two, so those three are nine characters or fewer, where literal ones ran to eleven: the Japanese asks what the reader walks toward (*何を目指して歩く？*), and the Chinese why they want to walk more (*为什么想多走路？*), which is the same question.
- **Snapshots:** the step-by-step test opens the page with nothing ticked over the jellyfish's water, and `goal-answered` ticks two goals over the poison frog's flooded forest, which is bright in Light mode, so the title takes the dark ink there. The fixture question's habit row wears `repeat` as well, so its baseline changes.

## 6. `activity` - How active are your days?

- **Status:** Built (build 6). The decisions it left open are under *As built*, at the end of this section.
- **Reference:** `IMG_0487` (*"How many workouts do you do per week?"*).
- **Job:** where the plan starts when Apple Health cannot say.
- **Screen:** title **"How active are your days?"**, subtitle **"So your plan starts in the right place."** Single choice, each row with a caption:

| Option    | Label            | Caption                         | Symbol               | Starting goal |
| --------- | ---------------- | ------------------------------- | -------------------- | ------------: |
| `sitting` | Mostly sitting   | Desk, car, sofa                 | `chair.fill`         |         3,500 |
| `some`    | Some walking     | A few short walks a day         | `figure.walk`        |         5,000 |
| `on_feet` | On my feet a lot | Errands, kids, a job on my feet | `figure.walk.motion` |         7,500 |
| `very`    | Very active      | Long walks, runs, sport         | `figure.run`         |        10,000 |

- **Writes:** `activity`. **Feeds:** `plan`, and README §3.7.3's starter goal: a week with fewer than three recorded days sets the day's goal from this answer instead of the flat 5,000 (`DailyWalkGoal.starterSteps` becomes a function of it; no answer keeps 5,000). A real week of steps always wins over the answer.
- **Analytics:** `onboarding_question_answered { question: activity }`, without the answer: fitness data stays on the device.
- **Accessibility ids:** `onboarding.activity`, `onboarding.activity.option.<option>`.
- **Tests:** the starting goal for each answer; a week of history overriding it; no answer keeping 5,000.
- **README to fix:** §3.7.3's starter-goal sentence.

**As built:**

- **The goal page's shape, with one answer.** `OnboardingActivityQuestion.swift` conforms `OnboardingProfile.Activity`, with a caption per row; the answer is `State.activity`, seeded from the profile; a row sends `activityTapped`, refused off the page; Continue writes `activity`. A tapped row replaces the one before it, and the chosen row tapped again stays chosen, so the page cannot be un-answered. Continue reports `question` alone: no `answer`, and no `answer_count` on a page taking one answer.
- **Two helpers for every single-choice page after it**, on `OnboardingSelection`: `init(_:)` seeds a page from the profile's optional answer, and `chosenOption` is what its Continue writes (`nil` on a multiple-choice page, which has no one answer).
- **The `some` option is `Activity.someWalking` in Swift.** Its stored value, its analytics answer and its row id are still `some`. A case named `some` is matched by `Optional.some` in a switch over an optional answer, which is every answer given, without a warning, and the starter goal switches over exactly that.
- **The starter goal is `DailyWalkGoal.starterSteps(for:)`**, the table above, 5,000 without an answer. `DailyWalk(dailyCounts:today:calendar:activity:)` passes the answer on. The tank holds the answers read-only (`TankFeature.State.onboardingProfile`, value-backed in its tests) and reads the answer with every walk read. Build 18's plan should read its no-week number through the same function, so the plan before the price and the goal under the bar cannot disagree.
- **No row describes the reader with a gendered word.** Spanish, French, Italian and Portuguese would inflect *sitting* and *active* for the reader, so those rows say what the reader does, from *Me muevo poco* to *Je bouge beaucoup*, and each of those titles asks how much the reader moves (*¿Cuánto te mueves cada día?*). *On my feet a lot* keeps *de pie*, *debout*, *in piedi* and *em pé*, which do not agree. German keeps *Meist im Sitzen* and *Sehr aktiv*, neither of which declines. The Japanese and Chinese titles are nine characters or fewer, the goal page's rule.
- **Snapshots:** the step-by-step test opens the page with nothing chosen over the jellyfish's water, and `activity-answered` chooses *On my feet a lot* over the betta's Quiet Pond, which is pale in Light mode, where the row captions take the dark ink.

## 7. `obstacles` - What gets in the way of walking more?

- **Status:** Built (build 7). The decisions it left open are under *As built*, at the end of this section.
- **Reference:** `IMG_0496` (*"What's stopping you from reaching your goals?"*).
- **Job:** the reader names their own problem, so the next page can answer it.
- **Screen:** title **"What gets in the way of walking more?"**, subtitle **"Pick all that apply."** Multiple choice:

| Option       | Label                       | Symbol                     |
| ------------ | --------------------------- | -------------------------- |
| `forget`     | I forget                    | `bell.slash.fill`          |
| `busy`       | I'm too busy                | `calendar`                 |
| `weather`    | The weather                 | `cloud.rain.fill`          |
| `boring`     | It gets boring              | `zzz`                      |
| `motivation` | I lose motivation           | `battery.25percent`        |
| `start`      | I don't know where to start | `questionmark.circle.fill` |

- **Behaviour:** Continue once at least one is ticked.
- **Writes:** `obstacles`. **Feeds:** `how_it_helps`, one card per answer.
- **Analytics:** `onboarding_question_answered { question: obstacles, answer, answer_count }`; these answers may leave the device.
- **Accessibility ids:** `onboarding.obstacles`, `onboarding.obstacles.option.<option>`.
- **README to fix:** nothing.

**As built:**

- **The goal page's shape, with answers that leave the device.** `OnboardingObstaclesQuestion.swift` conforms `OnboardingProfile.Obstacle`, with `answersLeaveTheDevice` true; the answer is `State.obstacles`, seeded from the profile; a row sends `obstacleTapped`, refused off the page; Continue, refused while nothing is ticked, writes `obstacles`. It reports `answer` as the ticked ids in the page's order, however they were tapped (`forget,weather`), beside `answer_count`.
- **The first question whose answers leave the device** (the companion's species already did, as `chosen_species_id`). Build 12's check of the App Privacy answers in App Store Connect covers these as well.
- **Every row is the reader speaking, and none describes the reader with a word that agrees.** Spanish, French, Italian and Portuguese would inflect *busy*, so that row says there is no time (*No tengo tiempo*, *Je manque de temps*, *Non ho tempo*, *Não tenho tempo*), and the boring row uses a verb or describes the walk (*Me aburre*, *Mi annoio*, *Ça devient ennuyeux*, *Fica chato*). German's *beschäftigt* does not decline.
- **The weather row avoids the word that also means time**, since the row above it says there is none: *El clima*, *O clima* and *Il maltempo*, where *el tiempo*, *o tempo* and *il tempo* would say both.
- **The German asks about *Spazierengehen*.** *Was hält dich davon ab, mehr zu gehen?* reads first as keeping someone from leaving, the reason the German first page counts steps.
- **Titles, measured with the Mac's system font at the page's widths**, so an estimate of the phone's. The English runs to three lines on a 375 pt phone (*What gets in the / way of walking / more?*) and two from a 6.1-inch phone up; it is left as specced. The French asks about *vos freins à la marche*, the coaching word for what holds someone back, which keeps it to two lines where *Qu’est-ce qui vous empêche de marcher plus ?* ran to three. The Japanese and Chinese are nine characters or fewer: the Japanese asks what the hurdle to walking is (*歩くハードルは？*), since *歩く邪魔* reads as something physically in the way, and the Chinese what makes walking more difficult to do (*多走路难在哪里？*). The Traditional Chinese is OpenCC's `s2twp` with nothing to correct. Every row fits two lines on a 375 pt phone.
- **Snapshots:** the step-by-step test opens the page with nothing ticked over the jellyfish's water, and `obstacles-answered` ticks two obstacles, both above the pinned bar on a small phone, over the river dolphin's Night Lilies, where the ticked rows' accent strokes and checks sit on magenta water no other question page's baseline draws.

## 8. `how_it_helps` - Here's how {name} helps

- **Status:** Built (build 8). The decisions it left open are under *As built*, at the end of this section.
- **Reference:** `IMG_0491` (*"Designed to help you stay on track"*), made specific to the reader.
- **Job:** hand each obstacle back with the feature that answers it.
- **Screen:** title **"Here's how {name} helps"**, then one glass card per ticked obstacle, in the obstacle page's order: a symbol, a bold line and one sentence. CTA **"Continue"**.

| Obstacle     | Line                             | Sentence                                                                             |
| ------------ | -------------------------------- | ------------------------------------------------------------------------------------ |
| `forget`     | A nudge at your time             | {name} reminds you when it suits you, and waits on your Home Screen and Apple Watch. |
| `busy`       | A few minutes a day              | Your plan asks for about five minutes more walking than you already do.              |
| `weather`    | Every step counts, indoors too   | Steps around the house or the office grow {name} just the same.                      |
| `boring`     | Something new every few days     | {name} grows into a new stage, and swims somewhere new as you walk.                  |
| `motivation` | No streak to lose                | Miss a day and {name} simply waits. Nothing is lost.                                 |
| `start`      | A plan that starts where you are | Your plan starts from what you already walk, and grows with you.                     |

- **Every sentence is something the app does.** Five minutes is README §3.7.3's 500-step stretch at 100 steps a minute; somewhere new is the journey's scenery shifting with the steps (README §3.8.1); no streak is README §5 principle 1; the reminder is README §3.15's. Do not add a card the app does not keep.
- **Behaviour:** no answer. Skipped when `obstacles` has no answer.
- **No-name variant:** *"Here's how Pixfin helps"*, with *"your companion"* in the sentences.
- **Analytics:** `onboarding_next_tapped { step: how_it_helps }`.
- **Accessibility ids:** `onboarding.how-it-helps`, `onboarding.how-it-helps.card.<obstacle>`.
- **README to fix:** nothing.

**As built:**

- **Where things live.** `OnboardingHowItHelpsScreen.swift` holds the page, its card (`OnboardingHowItHelpsCard`) and what each card says, on `OnboardingProfile.Obstacle` (`helpSymbol`, `helpLine`, `helpSentence(name:)`, `helpCardAccessibilityID`). The page reads `State.keptObstacles`, the answers in the obstacle page's order, and `keptCompanionName`, the meet page's rule: what Continue kept, not the ticks still on the obstacles page.
- **The first page on the path only after an answer.** `OnboardingFlow.path` takes the kept answers (`answers:`, none by default) and asks `OnboardingFlow.isOnPath` of each page, a switch every later page has to answer. The obstacles page's Continue keeps the obstacles before it advances, so this page joins the path as that Continue leads to it: with build 15 the bar reads "Step 7 of 14" while the reader ticks and "Step 8 of 15" here, filling further, never back. Build 10 added `other_apps_reason`'s case (`triedOtherApps` is yes), and build 16 added `reminders`' (`walkTime` has a time) to the same switch. A page whose snapshot keeps no obstacles counts the path without this one.
- **The card symbols are the answer's, never the obstacle's**: `bell.fill` for the struck-through bell, `timer`, `house.fill`, `sparkles`, `heart.fill` and `chart.line.uptrend.xyaxis`. A test holds them distinct and unlike their obstacle's.
- **The card is a question row without its mark**: the rows' clear glass and thin stroke, never the chosen row's accent. Its disc is 40 pt with a 12 pt gap, where a row has 44 and 16, so the longest English lines (*A plan that starts where you are*, 252 pt in the headline font) stay on one line from a 390 pt phone up. One element to VoiceOver, its line and sentence read together; the symbol is decorative.
- **Continue is the shell's `onboarding.continue`, never disabled**, and sends `nextTapped`, the meet page's shape.
- **The strings**, measured with the Mac's system font at the page's widths: every line fits two lines and every sentence four on a 375 pt phone, in every language. The reminder sentence says what it reminds of where the language needs it (*caminar*, *marcher*, *camminare*, *caminhar*, *散歩*, *走走*) and names the time as the reader's choice. The German avoids bare *gehen*, the obstacles page's reason, saying *Schritte* or *länger gehen*. *Every few days* is *tous les deux ou trois jours* and *ogni due o tre giorni*, since the literal forms are calques. Three titles were rewritten to fit one line on a 375 pt phone: the Japanese says the companion cheers the reader on (*%@ が応援します*), where *%@ はこう力になります* broke inside *ます*; the Italian is *Così ti aiuta %@* and the Portuguese *Veja como %@ ajuda*, dropping the *você* that orphaned itself. The no-name title says Pixfin; the four sentences that say the name have no-name forms with *your companion*.
- **Snapshots:** the step-by-step test opens the page on forgetting and the weather under "Pip" over the jellyfish's water; `howItHelps-every-obstacle` keeps all six under the 32-character name over the clownfish's Tropical Reef Swim, bright in Light mode, where the page arrives with its last cards below the pinned bar; `howItHelps-no-name` draws the four no-name sentences.

## 9. `other_apps` - Have you tried other step or habit apps?

- **Status:** Built (build 9). The decisions it left open are under *As built*, at the end of this section.
- **Reference:** `IMG_0490` (*"Have you tried other calorie tracking apps?"*).
- **Job:** find the readers who have quit something before, so `different` can answer why.
- **Screen:** title **"Have you tried other step or habit apps?"**. Single choice:

| Option | Label                  | Symbol               |
| ------ | ---------------------- | -------------------- |
| `yes`  | Yes                    | `hand.thumbsup.fill` |
| `no`   | No, Pixfin is my first | `sparkles`           |

- **Writes:** `triedOtherApps`. **Feeds:** `other_apps_reason` (Yes only) and `different`.
- **Analytics:** `onboarding_question_answered { question: other_apps, answer }`.
- **Accessibility ids:** `onboarding.other-apps`, `onboarding.other-apps.option.<option>`.
- **README to fix:** nothing.

**As built:**

- **The activity page's shape, with an answer that leaves the device.** `OnboardingOtherAppsQuestion.swift` conforms `OnboardingProfile.OtherApps`; the answer is `State.otherApps`, seeded from the profile; a row sends `otherAppsTapped`, refused off the page; Continue, refused while nothing is chosen, writes `triedOtherApps` and reports `question` and `answer` (`yes` or `no`), with no `answer_count` on a page taking one answer.
- **`triedOtherApps` is an enum, `OnboardingProfile.OtherApps` (`yes`, `no`), where build 0 declared a `Bool?`.** Every other answer's stored value is its option id, which is also its analytics answer and the end of its row's id, and a Bool would have spelled this one's two ways. Nothing had written the field, so no stored profile changes. Build 10 put `other_apps_reason` on the path when `triedOtherApps == .yes`, in `OnboardingFlow.isOnPath`: a yes leads there, and a no to `different` (§11, *As built*).
- **No subtitle**, as the reference's page has none: a yes-or-no question needs no instruction. `OnboardingQuestionScreen` draws none when given none.
- **The strings**, measured with the Mac's system font at the page's widths. The English title is two lines on every phone; Spanish, Italian and Portuguese three. German and French keep "step or habit" rather than saying "similar apps", which would lose the reader who used a plain step counter, and so run long: German four lines on every phone, French four on a 375 pt phone and three from a 6.1-inch one up (*Hast du schon eine Schrittzähler- oder Gewohnheits-App genutzt?*, *Avez-vous déjà utilisé une app de marche ou d’habitudes ?*). With two rows under it, the page has the room. The Japanese and Chinese name step apps alone to stay within nine characters (*歩数アプリ経験は？*, *用过计步 App 吗？*), and the Chinese answers yes with the question's verb (*用过*). The no row makes the app first, never the reader, so where "first" agrees it agrees with the word for app (*la primera*, *la première*, *la prima*, *o primeiro*, *meine erste*); it runs to two lines on a 375 pt phone in German, French and Portuguese. The Traditional Chinese is OpenCC's `s2twp` with nothing to correct.
- **Snapshots:** the step-by-step test opens the page with nothing chosen over the jellyfish's water, with obstacles kept, so the bar reads "Step 9 of 15"; `otherApps-answered` chooses the longer row, *No, Pixfin is my first*, over the pond turtle's Petal Raft, pink water no other question page's baseline draws, bright in Light mode. Every baseline drawing the progress bar changes with the longer path: "of 11" on the pages opened without obstacles kept, "of 12" on the how-it-helps page.

## 10. `other_apps_reason` - What made you stop?

- **Status:** Built (build 10). In the reader's path only after Yes on `other_apps`, and the progress bar counts it only then. The decisions it left open are under *As built*, at the end of this section.
- **Reference:** none.
- **Job:** the reason they quit, in their words, so the next page answers exactly that.
- **Screen:** title **"What made you stop?"**, subtitle **"Pick the one that fits best."** Single choice:

| Option    | Label                                | Symbol                       |
| --------- | ------------------------------------ | ---------------------------- |
| `streak`  | I broke my streak and gave up        | `flame.fill`                 |
| `meaning` | The numbers stopped meaning anything | `number`                     |
| `forgot`  | I forgot to open it                  | `bell.slash.fill`            |
| `effort`  | It was too much work                 | `list.bullet.clipboard.fill` |
| `boring`  | It got boring                        | `zzz`                        |

- **Writes:** `otherAppsReason`. **Feeds:** `different`, which leads with the matching row.
- **Analytics:** `onboarding_question_answered { question: other_apps_reason, answer }`.
- **Accessibility ids:** `onboarding.other-apps-reason`, `onboarding.other-apps-reason.option.<option>`.
- **Tests:** the page in the path after Yes and out of it after No, with the progress bar's total following.
- **README to fix:** nothing.

**As built:**

- **The activity page's shape, with an answer that leaves the device.** `OnboardingOtherAppsReasonQuestion.swift` conforms `OnboardingProfile.OtherAppsReason`; the answer is `State.otherAppsReason`, seeded from the profile; a row sends `otherAppsReasonTapped`, refused off the page; Continue, refused while nothing is chosen, writes `otherAppsReason` and reports `question` and `answer`, with no `answer_count`. It leads to `different` (§11).
- **On the path only after a kept yes** (`OnboardingFlow.isOnPath`: `triedOtherApps == .yes`). The other-apps page's Continue keeps its answer before it moves on, so a yes adds this page just ahead of the reader: "Step 9 of 15" while they choose there, "Step 10 of 16" here, and a no leads to `different` at "Step 10 of 15". A reader who comes back with a yes kept reads "Step 9 of 16" there, and still only moves the bar on whichever they answer.
- **A reason kept is not cleared by a later no.** Each page writes only its own field (§0), so a reader who gave a reason, went back and answered no keeps it in the profile, off the path, and finds it chosen again if they answer yes. **So `different` must read the reason only while `triedOtherApps == .yes`**; the field's doc comment on `OnboardingProfile` says so as well.
- **Two symbols are the obstacles page's own**: the forgot and boring rows wear its `bell.slash.fill` and `zzz`, the same meaning in the same picture. `OnboardingQuestionTests` holds both.
- **The strings**, measured with the Mac's system font at the page's widths. Titles run to two lines at most on a 375 pt phone, and subtitles to one everywhere. Rows are two lines at most on a 375 pt phone, and in Japanese and Chinese eleven characters or fewer, so none breaks inside a word: the first Japanese cuts (*連続記録が途切れて、やめてしまった*, *数字に意味を感じなくなった*) split *やめてしまった* across two lines or left a lone *た*. The streak row uses each language's app word for a streak (*Serie*, *racha*, *série*, *serie*, *sequência*, 連続記録, 连续打卡). No row describes the reader with a word that agrees: the Italian boring row says the app bored them (*Alla fine mi annoiava*, where *Mi sono annoiato* would agree), the Spanish says *Me acabé aburriendo*, and the French and Italian past tenses take *avoir* and *avere*. The forgot row names the app or points at it where the language needs an object (*sie zu öffnen*, *abrirla*, *l’ouvrir*, *aprirla*, *abrir o app*). The Traditional Chinese is OpenCC's `s2twp` with one correction: 打開 kept where it gave 開啟.
- **Snapshots:** the step-by-step test opens the page with nothing chosen over the jellyfish's water, with obstacles and a yes kept, so the bar reads "Step 10 of 16"; `otherAppsReason-answered` chooses the streak row, two lines on a small phone in most languages, over the giant salamander's Maple Fall, warm persimmon water no other question page's baseline draws, bright in Light mode. No other baseline changes, since none keeps a yes.
- **UI tests:** the full walk now answers yes and gives a reason, so every test that finishes the tour passes the page. `testOtherAppsReasonPageFollowsOnlyAYes` covers choosing, going back, and a no leading past the page, reading the bar's count from its numbers, which are the same in every language.
- **Open: a reader who still uses another app.** The page asks what made them stop, and somebody who answered yes while still using one has no row for that; *"Pick the one that fits best"* is what they have. If the answers show it, a row for them is the change, and `different` would need a pair for it.

## 11. `different` - Pixfin works differently

- **Status:** Built (build 11). The decisions it left open are under *As built*, at the end of this section.
- **Reference:** the without/with block on the reference's results page (the first screen recording, after the loader).
- **Job:** README §5 principle 1 as a selling point, answering the reader's own reason for quitting.
- **Screen:** title **"Pixfin works differently"**. Two stacked glass cards: **"Most step apps"** with three lines marked `xmark`, and **"Pixfin"** with the three matching lines marked `checkmark`. CTA **"Continue"**. The pairs:

| Reason    | Most step apps                                       | Pixfin                                                           |
| --------- | ---------------------------------------------------- | ---------------------------------------------------------------- |
| `streak`  | A streak that breaks and takes your progress with it | No streaks. Miss a day and lose nothing.                         |
| `meaning` | A number that doesn't mean much                      | Every step grows {name}, so the number means something.          |
| `forgot`  | Easy to forget                                       | A reminder at your time, and {name} on your Home Screen.         |
| `effort`  | One more thing to log                                | Nothing to log: your steps come from Apple Health by themselves. |
| `boring`  | The same screen every day                            | A new growth stage, and a new place to swim, every few days.     |

- **Which three:** the reader's reason leads, emphasised, then the first two other rows in the table's order. Without a reason (No, or the page not built), the first three.
- **The marks are symbols, never colour alone:** `xmark` in secondary, `checkmark` in the accent.
- **No-name variant:** *"your companion"* for {name}.
- **Analytics:** `onboarding_next_tapped { step: different }`.
- **Accessibility ids:** `onboarding.different`.
- **README to fix:** nothing.

**As built:**

- **Where things live.** `OnboardingDifferentScreen.swift` holds the page, its card (`OnboardingDifferentCard`) and what each pair says, on `OnboardingProfile.OtherAppsReason` (`differentRows(leadingWith:)`, `mostAppsLine`, `pixfinLine(name:)`). The page reads `State.keptOtherAppsReason` and `keptCompanionName`, the how-it-helps page's rule: what Continue kept, not what the reason page still has chosen.
- **On every new reader's path**, after a yes and a reason ("Step 11 of 16") and after a no ("Step 10 of 15"); `OnboardingFlow.isOnPath` answers true for it. The Settings replay and a returning subscriber skip it, as they skip every page that hands answers back.
- **The reason counts only while the yes stands** (`State.keptOtherAppsReason`), §10's rule: a reason kept before a no leads nothing, and the page leads with its first three. So does a yes with no reason kept, which the reason page's Continue never leaves.
- **Emphasis is weight, on both cards.** The reason's pair leads each card in the semibold body, the other lines in the regular one; with no reason nothing is set apart. The card titles are a size up, `.title3.bold()`, so an emphasised line never reads as a second title. VoiceOver hears the reason first, since it leads.
- **The marks** are `xmark` in the secondary ink and `checkmark` in the accent, in a column 20 pt wide at the default text size and scaled with it, so the lines on both cards start at one edge. They are hidden from VoiceOver, where each card is one element, its title and lines read together.
- **The card is the how-it-helps card's glass**: clear glass, the thin stroke of a row not chosen, and no mark at its end, since it states something rather than asking.
- **"Pixfin" on the second card is `Text(verbatim:)`**: the app's name in every language, the Website screen's precedent (README §3.17). "Most step apps" is a catalog string.
- **Two card ids beyond the one specced**: `onboarding.different.most-apps` and `onboarding.different.pixfin`, as the how-it-helps page's cards have theirs, so a UI test can read a card's label; the Pixfin card's carries the name.
- **Continue is the shell's `onboarding.continue`, never disabled**, and sends `nextTapped`, the how-it-helps page's shape.
- **The strings**, measured with the Mac's system font at the page's widths. The card titles stay on one line on a 375 pt phone, where a literal "most" ran to two with one word on the second: German says *Die meisten Schrittzähler*, Spanish *La mayoría de apps de pasos*, French *La plupart des podomètres* and Italian *Le solite app contapassi*, the usual step apps; the comment allows that, and never more than "most". The lines run to three at most on a 375 pt phone, four with a 32-character name in Japanese and Portuguese. The titles are two lines in the European languages and one in Japanese (*Pixfin はここが違う*) and Chinese (*Pixfin 与众不同*); Portuguese takes the article (*O Pixfin funciona de outro jeito*), and the Italian says how it works (*funziona diversamente*) rather than using an adjective that would agree with Pixfin. The pairs echo each other where the language allows (*Eine Zahl, die dir wenig sagt* / *darum sagt dir die Zahl etwas*; *Un número que no te dice mucho* / *el número sí te dice algo*; *Noch etwas zum Eintragen* / *Nichts zum Eintragen*). French takes a no-break space before its colon, and German a capital after it, since a whole sentence follows. Japanese sentences wrap at any character, as the tour's other Japanese sentences do; the reminder line says お知らせ, the how-it-helps page's word, where リマインダー put ー at the start of a line on a 375 pt phone. The Traditional Chinese is OpenCC's `s2twp` with two corrections: 主畫面 where it gave 主螢幕, and 游 (swim) where it gave 遊.
- **It scrolls on the smallest phones**: by estimate the second card runs past the pinned bar on an SE-sized phone in every language, and on a 5.4-inch one in German, French and Italian, so the page flashes its scroll indicator on arrival. From a 6.1-inch phone up it fits.
- **Snapshots:** the step-by-step test opens the page after a yes and the streak under "Pip", over the jellyfish's water, the bar at "Step 11 of 16". `different-no-no-name` is a no with no name kept - the first three, none set apart, both name lines in their "your companion" form - over the koi's Dragon Gate, bright in Light mode; `different-effort-long-name` leads with effort under a 32-character name over the piranha's near-black Blackwater Night; `different-boring` leads with boredom over the freshwater crab's near-greyscale Snow Viewing, bright in Light mode. Between them every line the page can say is drawn once. Every baseline drawing the progress bar changes with the longer path: "of 12" on the pages opened without obstacles kept, "of 13" on the how-it-helps and other-apps pages, "of 14" on the reason page.
- **UI tests:** the full walk passes the page after its yes and reason. `testDifferentPageAnswersTheReasonThenMovesOn` covers the name on Pixfin's card, Continue to the source page and the arrow back to the reason page; the other-apps tests follow a no to the page, and back.
- **Open: "No streaks."** The Stats screen's premium Personal bests card shows the longest run of days at 10,000 steps and the current one (README §3.19). Nothing is lost when that run ends, so the page's claim holds as the pair means it, a streak that takes progress with it; the how-it-helps page's *No streak to lose* makes the same one.

## 12. `source` - Where did you hear about Pixfin?

- **Status:** Built (build 12). The decisions it left open are under *As built*, at the end of this section.
- **Reference:** `IMG_0489` (*"Where did you hear about us?"*).
- **Job:** the only per-reader channel data Pixfin can have. There is no IDFA and no attribution SDK (README §4), and person profiles are off (README Stack §11), so nothing else can say whether TikTok, Instagram or a creator brought a paying user. It is the one question that feeds Pixfin rather than the reader, which is why it is a single tap.
- **Screen:** title **"Where did you hear about Pixfin?"**, subtitle **"It helps a small studio know what works."** Single choice, in this fixed order:

| Option      | Label                   | Symbol                 |
| ----------- | ----------------------- | ---------------------- |
| `tiktok`    | TikTok                  | `music.note`           |
| `instagram` | Instagram               | `camera.fill`          |
| `youtube`   | YouTube                 | `play.rectangle.fill`  |
| `app_store` | Searching the App Store | `magnifyingglass`      |
| `friend`    | A friend or family      | `person.2.fill`        |
| `other`     | Somewhere else          | `ellipsis.circle.fill` |

- **Neutral symbols, no brand logos:** the logos are trademarks, and SF Symbols carries none.
- **Writes:** `source`. **Feeds:** analytics only: `acquisition_source` on `onboarding_completed` and on every `paywall_*` event, merged in `PaywallFeature.funnelProperties`.
- **Analytics:** `onboarding_question_answered { question: source, answer }`.
- **Accessibility ids:** `onboarding.source`, `onboarding.source.option.<option>`.
- **README to fix:** Stack §11: `acquisition_source` on the paywall funnel, and a line in its privacy stance on which onboarding answers are sent. Check the App Privacy answers in App Store Connect still describe what is sent.

**As built:**

- **The activity page's shape, with an answer that leaves the device.** `OnboardingSourceQuestion.swift` conforms `OnboardingProfile.Source`; the answer is `State.source`, seeded from the profile; a row sends `sourceTapped`, refused off the page; Continue, refused while nothing is chosen, writes `source` and reports `question` and `answer` (`app_store` for searching the App Store), with no `answer_count`. It leads to `placement` (§13).
- **On every new reader's path** (`OnboardingFlow.isOnPath` answers true): "Step 12 of 16" after a yes and a reason, "Step 11 of 15" after a no. The Settings replay and a returning subscriber skip it, as they skip every question.
- **`acquisition_source` on `onboarding_completed`**, read from the answers, and absent rather than blank where the page never asked. A Settings replay's completion carries its install's answer too: where somebody heard about the app does not change, and `is_replay` already sets the replay apart.
- **And on every `paywall_*` event, whichever gate opened the sheet**: `PaywallFeature.acquisitionSource()`, merged in `funnelProperties`, so the dismissal carries it as well. Read at event time from the answers, `tankContext()`'s shape, since `Shared` is not `Hashable` and the answer cannot move while a sheet is up. On `launch_gate` and `new_tank_gate` as much as the tour's own, so a channel is credited with the readers who buy at a later gate.
- **TikTok, Instagram and YouTube are `Text(verbatim:)`**, the same words in all nine languages, the different page's precedent for Pixfin's name. The other rows, the title and the subtitle are catalog strings.
- **The strings**, measured with the Mac's system font at the page's widths. Titles are two lines in the European languages and one in Japanese and Chinese: the Japanese asks what led the reader to hear of it (*知ったきっかけは？*), nine characters, beside the reason page's *やめたきっかけは？*, and the Chinese keeps the name (*从哪里知道 Pixfin？*). Subtitles are one line on a 375 pt phone in every language, which took shorter phrasings in five: *So weiß ein kleines Studio, was ankommt*, *Así un estudio pequeño ve qué funciona*, *Un petit studio y voit ce qui marche*, *Ajuda um pequeno estúdio a acertar*, and the Japanese survey convention *小さなスタジオの今後の参考になります*. Rows are one line on a 375 pt phone except searching the App Store in Spanish, French and Portuguese, which runs to two; a no-break space between App and Store, in every language, keeps the store's name whole. The friend row uses each language's generic form for a friend (*un amigo*, *un ami ou un proche*, *Freunde oder Familie*). The Traditional Chinese is OpenCC's `s2twp` with nothing to correct; its 瞭解 is Apple Taiwan's own spelling.
- **Snapshots:** the step-by-step test opens the page with nothing chosen over the jellyfish's water, after a yes and the streak, the bar at "Step 12 of 16"; `source-answered` chooses searching the App Store, the page's longest row, over the blacktip reef shark's Sunset Reef, warm gold dusk water no other question page's baseline draws, bright in Light mode. Every baseline drawing the progress bar changes with the longer path: "of 13" on the pages opened without obstacles kept, "of 14" on the how-it-helps and other-apps pages and after a no, "of 15" after a yes.
- **UI tests:** the full walk passes the page choosing TikTok. `testSourcePageTakesOneAnswerThenMovesOn` covers choosing, replacing, Continue to the next page (the placement page since build 13) and the arrows back to the different page; the different page's test follows its Continue here.
- **Open: the App Privacy answers in App Store Connect.** They cannot be read from the repo, so this build did not check them. What leaves the device from the tour is now the companion's species, the obstacles, the other-apps answer and reason, and the source, each as an answer tapped on the app's own rows; the label declares Usage Data → Product Interaction (README Stack §11).

## 13. `placement` - Where should {name} live?

- **Status:** Built (build 13), in place of the `surface` page, whose art it reuses. The decisions it left open are under *As built*, at the end of this section.
- **Reference:** `IMG_0504` and `IMG_0505`, questions that are really feature tours.
- **Job:** turn the widget-and-watch pitch, which people passed in a median 1.7 seconds, into a choice they make, and act on it after the purchase.
- **Screen:** title **"Where should {name} live?"**, subtitle **"Pick all that apply. We'll show you how."** Above the rows, today's `surface` art (README §3.10, *Page 2 finds that betta again* and *Page 2's watch goes under the copy*) redrawn with the chosen creature instead of the betta: the real widget tile (extra-large on an iPad) and the watch under it where it fits, both on day 4 at the creature's second-to-last stage, for the surface page's reason (a full bar is a finished tank). Multiple choice:

| Option        | Label             | Symbol        |
| ------------- | ----------------- | ------------- |
| `home_screen` | On my Home Screen | `apps.iphone` |
| `lock_screen` | On my Lock Screen | `lock.fill`   |
| `watch`       | On my Apple Watch | `applewatch`  |
| `app_only`    | Just in the app   | `iphone`      |

- **Behaviour:** `app_only` is exclusive: ticking it clears the others, and ticking another clears it. The Apple Watch row shows only when a watch is paired. Continue once at least one is ticked.
- **Writes:** `placements`. **Feeds:** P5. When the tank first shows after the purchase, Home Screen or Lock Screen opens Settings' *How to Add Widget* sheet once (README §3.17), showing the steps for what they picked, and Apple Watch adds the step for installing the watch app.
- **Analytics:** `onboarding_question_answered { question: placement, answer, answer_count }`.
- **Accessibility ids:** `onboarding.placement`, `onboarding.placement.option.<option>`.
- **Code:** remove `surface` from `OnboardingFeature.Step`.
- **README to fix:** §3.17's widget how-to.

**As built:**

- **The goal page's shape, with a picture above the rows and answers that leave the device.** `OnboardingPlacementQuestion.swift` conforms `OnboardingProfile.Placement`; the answer is `State.placements`, seeded from the profile; a row sends `placementTapped`, refused off the page and on a row the page is not drawing; Continue, refused until a drawn row is ticked, writes `placements` and reports `question`, `answer` in the page's order (`home_screen,watch`) and `answer_count`. It leads to `health_kit`. On every new reader's path: "Step 13 of 16" after a yes and a reason, "Step 12 of 15" after a no; the Settings replay and a returning subscriber skip it.
- **`app_only` is the first exclusive option, and the rule is general.** `OnboardingQuestion.isExclusive` (false by default) and the tap rule in `OnboardingSelection.tap`: ticking an exclusive option clears the rest, ticking another clears it, and tapped again it comes off like any tick.
- **The Apple Watch row waits for a paired watch, asked once at the meet page's Let's go.** `WatchSyncService.isWatchPaired()` activates the session if nothing has, waits up to two seconds for the activation, then reads `isPaired`; it answers no without WatchConnectivity, on watchOS, and when activation does not finish. Asking at the meet page puts the answer in nine pages early and well clear of launch, where activating the session is what once stalled the app. `State.watchPairing` keeps it asked once, and the replay and a returning subscriber never reach the meet page, so never ask. Until a yes the page draws three rows.
- **The page shows and keeps only the rows it draws** (`State.offeredPlacements`, through the new `OnboardingSelection.restricted(to:)`), so a watch ticked on an earlier run, on a phone whose watch has gone, neither shows, nor enables Continue, nor is kept again.
- **The picture is the widget page's, with the reader's companion** (`OnboardingShowcase.placementSnapshot`): the kept species in the kept journey's water under the kept name, four days into a first tank and a fifth of the way past its last line but one, which is the second-to-last stage on every ladder from three stages to seven. Without a name the tile draws the species' localized name; without a companion, page one's betta, as a fallback, since the tour always keeps one. The tile holds still, as a widget on a home screen does.
- **The layout** (`OnboardingPlacementScreen.swift`): the question pages' header at the top leading edge, then the tile and the rows centred in the room left, scrolling when they outgrow the page, which by estimate is every phone short of the 6.9-inch ones. The rows are `OnboardingQuestionRows`, lifted out of `OnboardingQuestionScreen` so a page can draw its own over a picture. The tile is the extra-large family on an iPad, by the pitch pages' rule.
- **Open: nobody sees the watch.** It is drawn only beside the Apple Watch row and only where the whole page fits around it without scrolling (`ViewThatFits`, as the widget page's watch was). Four rows under the tile outgrow every phone's page, and an iPad cannot pair a watch, so in practice the watch the spec asked for is never on screen. A smaller watch beside the tile, rather than under it, is the likely fix, and belongs with a design pass on the page.
- **The widget page is gone**: `surface` left `Step`, and `onboarding.surface.next`, `Onboarding.Surface.*`, `Onboarding.Common.Next` (the widget page was its last user), `OnboardingPitchArt.showsWatch` and the pitch screen's watch layout went with it. `onboarding_next_tapped { step: surface }` is retired; rows before build 13 carry it.
- **P5, the how-to.** `PaywallFeature` reads `placements` with the tour's companion (`TourCompanion.placements`, kept as `State.tourPlacements`) and hands them back on `Outcome.placements`, from the paywall the tour opens and from no other; not tied to the chosen creature, since the answer is the reader's. `TankNavigationStackFeature` turns them into a `WidgetGuide` (none for `app_only`) and owes it to Tank (`reduce(widgetGuideOwed:)`) whether or not the purchase starts a tank. Tank shows it once, a beat (1.5 s) after the tank can be seen with nothing over it and nothing playing on it (`isWidgetGuideShowable`), asked after every action the way the cheer is, and checked again when the beat ends. Owed in memory only, so a relaunch before it goes up drops it: it belongs to the moment the tank first shows. While it is up it covers the tank, so the cheer waits for it.
- **The sheet moved to `SharedUI`** (`WidgetGuide`, `WidgetGuideSheet`), so Settings and the tank share it, and grew a section per place: the Home Screen's three steps (Settings' old ones), the Lock Screen's three, and one for installing the watch app. Settings opens it on both widget sections and never the watch, since its row reads "How to add a widget". Its title is *"Add a Pixfin widget"*, or *"Take Pixfin with you"* when it explains the watch. It keeps Settings' ids, each section adds `settings.widget-guide-sheet.section.<place>`, and its strings moved from Settings' catalog to SharedUI's as `WidgetGuide.*`.
- **The strings**, measured with the Mac's system font at the page's widths. Titles are one or two lines on a 375 pt phone with a short name in every language; a name at the 32-character cap runs to three or four, as on every page that says the name. The no-name title is two lines, which in Portuguese took the verb first (*Onde vai morar seu companheiro?*). The subtitle is one line in every language, which took shorter phrasings in six: *Wähle beliebig viele. Wir zeigen dir, wie.*, *Puedes elegir varias. Te enseñamos cómo.*, *Plusieurs choix possibles. On vous guide.*, *Puoi sceglierne più di una. Ti guidiamo noi.*, *Escolha quantas quiser. Mostramos como.* and *複数選べます。やり方はご案内します。*. Rows are one line on a 375 pt phone except the German Home Screen and Lock Screen, the Spanish Lock Screen and the Italian Home Screen and Lock Screen, which take two; "Apple Watch" never splits. The Traditional Chinese is OpenCC's `s2twp`, with Apple Taiwan's 主畫面 and 鎖定畫面.
- **Snapshots:** the step-by-step test opens the page with no watch paired and nothing ticked, over the jellyfish's water, the bar at "Step 13 of 16"; `placement-answered-long-name` draws four rows for a paired watch, the Home Screen and the watch ticked under a name at the cap, over the electric eel's River Storm; `placement-app-only-no-name` ticks Just in the app alone with no name kept, over the sea pig's Marine Snow. Every `surface` baseline is retired.
- **UI tests:** the full walk passes the page ticking the Home Screen. `testPlacementPageTakesSeveralAnswersThenMovesOn` covers ticking, unticking, the exclusive row, Continue to Health and the arrows back to the source page; it does not assert the watch row either way, since that depends on the simulator's pairing. The purchase test now waits for the how-to over the tank, checks it explains the Home Screen and nothing else, and closes it.
- **Open: the Lock Screen and watch steps name iOS's controls** (*Customize*, *Available Apps*, *Install*) as they were known when written, and have not been checked on a device running the current iOS.
- **Open: the App Privacy answers.** The places now leave the device too, as tapped answers on the app's own rows, beside §12's list.

## 14. `health_kit` - Let {name} see your steps

- **Status:** Built (build 14): the name in the copy, and every exit leading forward. The decisions it left open are under *As built*, at the end of this section.
- **Reference:** `IMG_0502` and `IMG_0503`, but not the Yes/No question before them (`IMG_0501`), which is the in-app skip §0 rules out.
- **Job:** the one permission the plan cannot do without.
- **Screen:** today's glyph and layout. Title **"Let {name} see your steps"** (was *"Connect Health"*), subtitle **"We'll read your steps from Apple Health to set your step plan and grow {name}. We never share this data."**, CTA **"Continue"**, which presents Apple's sheet. The no-name variant is today's copy. Apple's own purpose string cannot say the name and keeps saying *"your creature"*.
- **Behaviour:** as today (README §3.10, *The Health page says what the steps are for* and *Health is the one page with no in-app skip*), with one change: every way off leads to `walk_time` instead of completing the tour. That covers the sheet resolving either way, the blocked state's Not now, and the error alert's dismissal. The error path completed the tour because today's pace page had nothing to show on a device where Health is restricted; `plan` now always has something to show (`activity`'s plan), and its own Not now leads on. **Except on the returning subscriber's path** (§1, *As built*), where Health is the last page and every way off it still finishes the tour: route the new exits through `State.healthKitEndsTheTour`, as the sheet's answer and Continue already are.
- **Analytics and accessibility ids:** today's, unchanged.
- **Tests:** the new exits; today's tests carry over.
- **README to fix:** nothing outside §3.10.

**As built:**

- **Every way off the page goes through one place**, `OnboardingFeature.leaveHealthKitPage`: Apple's sheet answering either way, Continue on a page already connected, the blocked state's Not now, and OK on the alert a failed request raised. On the returning subscriber's path it finishes the tour (`healthKitEndsTheTour`); everywhere else it read the week and moved on to the pace page when the read landed (`openPacePage`, then `paceLoaded`, which moved the tour from Health to `.pace` by name). **Build 15 changed those two places** (§15, *As built*): a new reader leaves Health for `walk_time` at once, the week is read on the way to the pace page from the page before it, and `paceLoaded` moves the tour only from that page. The Settings replay, whose plan follows Health directly, still reads it from Health.
- **Until build 15, the Not now and the error alert led to the pace page's ask**, which asks for Health once more with a Not now of its own. So the blocked state's Not now met the same question twice in a row, and a failed request's reader - App Review's managed devices among them - reached the paywall one tap later than before, past an Open Health that cannot help where Health is restricted. Build 15 put the walk-time page between them, build 16 the reminders page after a time and build 17 the loader, and build 18's plan will show the activity's plan above the ask.
- **The name is `State.readersCompanionName`**: the kept name on a first launch, and in the Settings replay the running tank's creature's, trimmed, with no name for a finished tank or none (a finished creature has nothing left to grow). `@Shared(.currentTank)` joined the state, read and never written; `AppLaunch.bootstrap()` already reads that slice on every launch, so the tour adds no launch-time work. **The plan page (build 18) should read the same property**, the only other page the replay shares with the tour that says the name. A returning subscriber gets the no-name copy, unless they named a companion before taking their path.
- **Today's copy is the no-name copy, under new keys**, the tour's naming: `Onboarding.HealthKit.Title.NoName` and `Onboarding.HealthKit.Subtitle.NoName` are the old `Title` and `Subtitle` with their translations, and `Onboarding.HealthKit.Title %@` and `Onboarding.HealthKit.Subtitle %@` are the named ones. The two comments that cited the old subtitle key point at the new ones, and the purpose string's comment says why Apple's sheet keeps "your creature".
- **Not now waits out the request and the week's read**, as Continue does: refused in the reducer while `isBusy`, and reported by nothing. It needed no guard while it finished the tour.
- **The page scrolls only when it must** (`ViewThatFits`, the meet page's rule), and its title keeps the forward button's margin, since a 32-character name ran it edge to edge. Every no-name title still fits one line inside that margin, so the permission states' baselines should not move.
- **The strings**, measured with the Mac's system font at the page's widths. With a short name the titles are two lines on a 375 pt phone in the European languages, breaking between words, and one in Japanese (*%@ に歩数を見せよう*) and Chinese (*让 %@ 看你的步数*). The Chinese is six characters, the meet and placement titles' length, so like them it holds one line with a five-letter name ("Sunny", and "Goldie" too); *看看你的步数* broke inside *步数* with "Sunny". The Japanese breaks inside a word with a five-letter name on a 375 pt phone, as the meet and placement titles do, and no shorter wording helped. A name at the cap runs to three to five lines. Each title lets the companion see with a verb that does not agree with the name (*Lass … sehen*, *Deja que … vea*, *Laissez … voir*, *Lascia che … veda*, *Deixe … ver*). The lines under them keep the no-name line's words with the name in place of "your creature", three or four lines with a short name on a 375 pt phone and five at the cap. The Traditional Chinese is OpenCC's `s2twp` with one correction: 計畫 where it gave 計劃, the spelling the rest of the catalog uses.
- **Snapshots:** the step-by-step test opens the page as the tour does, under "Pip" in the jellyfish's water after every answer, the bar at "Step 14 of 16", so its baseline changes. `healthKit-long-name-blocked` puts a name at the cap over the blocked state's bar - the longest copy under the tallest bar, which by estimate scrolls on a 375 pt phone in the longer languages - over the goldfish's Freshwater Drift, bright in Light mode, which no other onboarding baseline draws. The permission states keep the no-name copy over Still Water.
- **UI tests:** `testHealthPageAsksInTheCompanionsName` covers the name and the bar; the denied test now follows the blocked Not now to the pace page and out, and the failed-request test follows OK there too.

## 15. `walk_time` - When can you usually walk?

- **Status:** Built (build 15). The decisions it left open are under *As built*, at the end of this section.
- **Reference:** `IMG_0504`, a question that is really a feature tour, applied to Pixfin's reminders.
- **Job:** a real walk reminder at the reader's own time, and the reason to ask for notifications on the next page.
- **Screen:** title **"When can you usually walk?"**, subtitle **"{name} will nudge you then."** Single choice, each row captioned with its default time in the reader's 12- or 24-hour format:

| Option       | Label                 | Caption     | Symbol           |
| ------------ | --------------------- | ----------- | ---------------- |
| `morning`    | In the morning        | 8:00        | `sunrise.fill`   |
| `lunch`      | On my lunch break     | 12:30       | `fork.knife`     |
| `after_work` | After work            | 17:30       | `briefcase.fill` |
| `evening`    | In the evening        | 19:30       | `moon.fill`      |
| `varies`     | It changes day to day | No reminder | `shuffle`        |

- **Behaviour:** choosing a time row opens a compact time picker under it, set to its default and adjustable (the reminders sheet's picker, README §3.15). `varies` sets no time.
- **Writes:** `walkTime`: the option, and the hour and minute (`nil` for `varies`). **Feeds:** `reminders` (skipped for `varies`), `building`, `plan`, and the trial reminder's hour (Paywall P2).
- **No-name variant:** *"We'll nudge you then."*
- **Analytics:** `onboarding_question_answered { question: walk_time, answer }`, with the option only, never the exact time.
- **Accessibility ids:** `onboarding.walk-time`, `onboarding.walk-time.option.<option>`, `onboarding.walk-time.picker`.
- **README to fix:** nothing.

**As built:**

- **Where things live.** `OnboardingWalkTimeQuestion.swift` conforms `OnboardingProfile.WalkTime.Option` to `OnboardingQuestion` (single choice, answers that leave the device) and holds the rest of the page: the time each row suggests (`WalkTime.suggested`), `timeOfDay` and `at(hour:minute:)`, the line under the title (`OnboardingWalkTimeCopy`), the clock that turns an hour and a minute into a date and back (`OnboardingWalkTimeClock`), and the picker (`OnboardingWalkTimePicker`). The page is the shared `OnboardingQuestionScreen`, and its Continue the shell's.
- **The answer is one value, the option and its time together** (`State.walkTime: OnboardingProfile.WalkTime?`, seeded from the profile), rather than an `OnboardingSelection`: the time belongs to the row it was set on. The rows read it through `walkTimeSelection`, a single-choice selection of the option alone.
- **A tap chooses its row at the time the row suggests** - 8:00, 12:30, 17:30 and 19:30, and none for "It changes day to day" - and another row replaces the answer at its own suggestion. The chosen row tapped again keeps the time the reader set on its picker. A time is not carried from one row to another: 13:15 means something for lunch and nothing for the evening.
- **The picker is drawn in the chosen row's caption place**, not in a row of its own under it: the row stays one object, and nothing below it moves but by the picker's own height. It is the reminders sheet's compact picker (hours and minutes), its label hidden and given back to VoiceOver as the sheet's "Reminder time", with the id `onboarding.walk-time.picker`. Only the chosen row with a time draws one, so the page never shows two. **A control cannot sit inside the row's button**, which would take its taps, so the row lays out a hidden copy where the caption goes and draws the live picker over it, outside the button (`OnboardingQuestionRowDetailSlot`, an anchor preference). The shared question components gained a generic `detail` for it, with inits that leave it out on every other page, and a row's id moved from the row onto its button, since an id on a container is handed down and would replace the picker's own. No other page's ids change.
- **Times in the reader's own clock.** The captions are formatted through the environment's locale, which carries the device's 12- or 24-hour setting ("12:30 PM" in the US, "12:30" in most of the world). The answer keeps an hour and a minute, drawn on a fixed day in a Gregorian calendar in the reader's time zone (`OnboardingWalkTimeClock`), so a night the clocks change can never skip one. "It changes day to day" is captioned "No reminder", from the table.
- **Continue keeps the answer and reads the week.** It writes `walkTime` and moves on through `moveOn`: with the pace page next, the reader's week is read first (`openPacePage`), from what Health said, and the tour moves when `paceLoaded` lands; with nothing readable, nothing is asked of Health. Continue shows its spinner meanwhile, and the rows, the picker, Continue and the back arrow all hold (`isBusy`), in the reducer as well as the view. Build 16 put `reminders` between the two after a time, and `moveOn` reads whether notifications are allowed before moving there (§16, *As built*). Build 17 put the loader before `pace`: after "It changes day to day" Continue opens it at once, with no spinner, and the loader reads the week (§17, *As built*).
- **Health's exits** (§14): every way off Health still goes through `leaveHealthKitPage`. For a new reader it moves to `walk_time` at once, noting what Health said in the same update (`State.noteHealthAnswer`: readable is a connection, anything else once Health has been asked is the blocked state), so the Health page does not swap its buttons before it slides, and a step back finds it answered. The returning subscriber's path still finishes there, and the Settings replay still reads the week from Health. `paceLoaded` moves the tour only from the page before `pace` on the reader's path, so a read landing anywhere else - Health included, for a new reader - leaves the reader where they are.
- **On every new reader's path, whatever Health answered, and on nobody else's**: "Step 15 of 16" after a yes and a reason, "Step 14 of 15" after a no. The Settings replay's reminders are set in the app's own sheet, so its plan follows Health directly (`OnboardingFlow.replayPages`), and a returning subscriber is asked nothing.
- **`pace` keeps no back arrow**, although the walk-time page is behind it now: build 17's loader will be behind it, and an arrow drawn now would be taken away then. (It is, since build 17.)
- **Analytics:** `onboarding_question_answered { question: walk_time, answer }` with the option's stored value (`after_work`), no count and never the time: the selection the event is built from holds the option alone. A refused Continue - nothing chosen, or the week's read still out - reports nothing. Health's own events are unchanged.
- **The strings**, measured with the Mac's system font at the page's widths. The titles are two lines on a 375 pt phone in the European languages, breaking between words, and one in Japanese (*歩ける時間帯は？*) and Chinese (*平时何时能去走走？*). The German, Spanish, French and Portuguese took shorter phrasings to stay on two (*Wann gehst du meist spazieren?*, *¿Cuándo sueles salir a caminar?*, *Quand pouvez-vous marcher ?*, *Quando você costuma caminhar?*); a French *marchez-vous* broke at its hyphen. The line under the title is one line with a short name in every language and two at the 32-character cap, breaking inside *提醒* in Chinese; the no-name line is one. The rows are one line but for the Spanish, French and Portuguese lunch break and the French and Portuguese "It changes day to day", which take two. The nudge is each language's own idiom (*einen Schubs*, *un empujoncito*, *vous fera signe*, *una spintarella*, *vai lembrar você*, *散歩に誘います*, *提醒你去走走*), the Portuguese with *você* as its object, never *te*. The Traditional Chinese is OpenCC's `s2twp`, which needed no correction here.
- **Snapshots:** the step-by-step test opens the page as the tour does, after every answer and Health's yes, under "Pip" in the jellyfish's water with nothing chosen and Continue dimmed, the bar at "Step 15 of 16". `walkTime-time-long-name` chooses lunch with its picker moved to 13:15 under a name at the cap, over the genji firefly's Firefly Dusk; `walkTime-varies-no-name` chooses "It changes day to day" with no name kept and no picker on any row, over the viperfish's Deep Sea Descent. No other onboarding baseline draws either water. English draws every time in the 12-hour clock. Every baseline drawing the progress bar changes with the longer path: "of 14" on the pages opened without obstacles kept, "of 15" on the how-it-helps and other-apps pages and after a no, "of 16" after a yes. Baselines are not recorded here.
- **Tests:** reducer tests for the rows, the picker, the refused and busy controls, Continue's answer, read and report for every option, a Continue with nothing readable, the way back to Health and on again either way, the path and the bar, a relaunched tour and stray controls; Health's rerouted exits and the replay's Continue; the happy path passes the page with its time moved. Flow and question tests follow. The UI tests' walks pass the page, a new test covers it, and the replay's walk checks it is not asked.
- **Not seen on a device yet:** the picker is the system's compact capsule, drawn over the row's clear glass and the water behind it.

## 16. `reminders` - {name} will remind you at 12:30

- **Status:** Built (build 16). In the path only when `walk_time` set a time. The decisions it left open are under *As built*, at the end of this section.
- **Reference:** `IMG_0507`, though its picture is a mock of the system alert, and this page's is not.
- **Job:** ask for notifications at the moment there is a reason, the reminder the reader just chose, and make the trial reminder possible (Paywall P2). It is README §3.15's ask at the point of use, moved to the point the use is chosen.
- **Screen:** title **"{name} will remind you at {time}"**, subtitle **"One nudge a day, with today's step goal. Change it or turn it off any time."** The picture is a mock of the real walk reminder as it lands on the Lock Screen, drawn from README §3.6's real strings: the app icon, *"Time for today's walk"* and the fallback body *"Every step you take grows your companion."* CTA **"Continue"**, which presents the system notification prompt.
- **Behaviour:** granted: `WalkRemindersFeature.schedule` adds an enabled reminder at the chosen time (the one function that queues reminders, README §3.15), then `building`. Denied: `building`, with nothing scheduled. Already allowed (a reinstall): Continue schedules and moves on without a prompt. Already declined before the tour: iOS will not prompt twice, so the page shows README §3.15's denied copy with **Open Settings** (tinted) and **Not now** beside it, both leading on.
- **No-name variant:** *"We'll remind you at {time}"*.
- **Analytics:** new ids, because the old notifications page's are retired and never reused: `onboarding_reminders_prompted`, `onboarding_reminders_resolved { granted }`, `onboarding_reminders_settings_opened` and `onboarding_reminders_skipped`. `onboarding_completed` gains `reminders_granted`.
- **Accessibility ids:** `onboarding.reminders`, `onboarding.reminders.open-settings`, `onboarding.reminders.not-now`.
- **Tests:** the four permission states, and the reminder reaching the schedule only on a grant.
- **History:** the tour had a notifications page and dropped it, because it asked for a push the app had just stopped sending (README §3.10, *There were five screens*). This one asks for the reminder the reader has just set up.
- **README to fix:** §3.6 (a second place asks for notifications) and §3.15 (*That card is now the ONLY place Pixfin asks for notification permission*).

**As built:**

- **Where things live.** `OnboardingRemindersScreen.swift` holds the page and its picture (`OnboardingReminderPreview`); its controls are `OnboardingStepControls.remindersControls`; the reducer's `openRemindersPage`, `leaveRemindersPage` and `setTourReminder` do the rest. Onboarding now links `WalkReminders`, a leaf that presents nothing, for `WalkRemindersFeature.schedule`, the reminder's own strings as `Text` (`notificationTitleText`, `notificationBodyWithoutGoalText`, new) and `notificationSettingsURL` (made public).
- **On the path after a time only.** `OnboardingFlow.isOnPath` asks whether `walkTime` kept a time, so the walk-time page reads "Step 15 of 16" while the reader chooses and this page "Step 16 of 17" after a yes and a reason ("Step 15 of 16" after a no), and "It changes day to day" leads straight to `pace`. It draws the back arrow and the bar. Not on the Settings replay's path, whose reminders are set in the app's sheet, nor on a returning subscriber's.
- **The page arrives knowing what it can offer.** The walk-time page's Continue reads the permission first (`openRemindersPage`), and the tour moves when `remindersLoaded` lands, the pace page's read-before-move, so the page never arrives on a Continue that would ask iOS for a prompt it will not show again. It is read afresh on every way to the page. Continue spins meanwhile, and everything on the page holds while the prompt is up or a read is out (`isBusy`, which counts both), in the reducer as well as the view.
- **The four states.** Never asked: Continue presents Apple's prompt with nothing in front of it. Allowed: Continue sets the reminder with no prompt. Declined before: README §3.15's denied words (`Onboarding.Reminders.Disabled`, the sheet's copy, with お知らせ for the reminders in Japanese as the tour says it), Open Settings tinted and Not now beside it. A request that throws leads on as a no does, with nothing set and no alert: nothing about it is the reader's to fix, and the sheet on the tank asks again.
- **Every way off leads on**, through `leaveRemindersPage`, which sets the reminder on a yes and then moves on (`moveOn`, to `pace` until build 17's loader, and to the loader since). The page's controls keep what they drew until it slides away: `notificationAuthorization` is only what the read found, and the page's answer is kept apart as `remindersGranted`.
- **Open Settings' return is the reader's answer, either way.** It opens Pixfin's notification settings (the sheet's URL) and notes `awaitsNotificationSettings`; the next return to the foreground (`refreshPermissionStatus`) reads the permission after Health's probe, so the pace page reads the week from Health's freshest answer (`notificationSettingsReturned`). Turned on, the reminder is set; left off, the tour leads on all the same. Only a return the page sent the reader on moves them: Apple's own prompt takes the app inactive and back too.
- **The reminder** is enabled, at the kept time, under the tour's own id (`OnboardingFeature.tourReminderID`), so a tour run again moves the reminder it set rather than adding a second, and leaves the reader's own as they were. It goes into the sheet's schedule (`URL.walkReminders`), so the tank's Reminders pill counts it, and is queued through `WalkRemindersFeature.schedule` with the body for the goal the tank last read: none on a first launch, which is the body the picture shows. A failure to queue is left alone, as the tank leaves its own; launch queues the schedule again.
- **The picture is the real reminder, not Apple's prompt**, which would put a fake prompt in front of the real one: the app icon, the reminder's own title and no-goal body from the reminders catalog, and the system's own "now". The icon is a flattened copy of `App/Resources/AppIcon.icon`'s layers (`reminder-app-icon`, 120 px, in the Onboarding catalog), since the package cannot load the app's; redo it if the icon changes. On the question rows' clear glass, held to the default text size and dropped at accessibility sizes. The page scrolls only when it must.
- **Analytics:** the four ids, plus `onboarding_reminders_continued` for Continue with notifications already allowed, where `prompted` would count a prompt nobody saw (the Health page's `continued` is the precedent). `resolved` carries `error_code` on a throw, from the Health page's classifier. The Settings return reports nothing of its own. `onboarding_completed` carries `reminders_granted` only where this run of the tour left the page, and `OnboardingResult` carries it as `remindersGranted`.
- **The strings**, measured with the Mac's system font at the page's widths. With a short name the titles are two lines on a 375 pt phone in every language, and four at the 32-character cap. A no-break space ties the preposition to the time (*at 12:30*, *um 12:30*, *a las 12:30*), so the time never wraps alone. Japanese and Chinese carry a line break of their own (*Pip から / 12:30 にお知らせ*, *12:30， / Pip 会提醒你*), since both can break inside a word. The Spanish is *te avisará* because *te lo recordará* ran to three lines. The subtitle is two or three lines. **Known gap:** the Spanish *a las*, Italian *alle* and Portuguese *às* are the forms for every hour but one, so a time whose hour reads 1 (1:30, or 1:30 PM on a 12-hour clock) comes out as *a las 1:30* where Spanish says *a la 1:30*. The walk-time page suggests no such time, so a reader meets it only by moving the picker there. The Traditional Chinese is OpenCC's `s2twp` with the correction the catalog already keeps: 打開 where it gave 開啟, the sheet's own Open Settings.
- **Snapshots:** the step-by-step test opens the page as the tour does, never asked, under "Pip" at 12:30 in the jellyfish's water, the bar at "Step 16 of 17". `reminders-declined-long-name` draws the declined state under a name at the cap, at 8:00, over the octopus's Moonlit Reef, the one journey no other onboarding baseline draws; `reminders-no-name` draws "We'll remind you at 7:45 PM" over the seahorse's Tropical Reef Swim, bright in Light. No existing baseline changes. Baselines are not recorded here.
- **Tests:** reducer tests for the four states and a throw, the Settings return either way and a return the page did not send, the holds while waiting, the back arrow and the fresh read, stray and stale controls, the tour reminder's placement in a schedule, and the path and the bar; the happy path passes the page through the prompt, seventeen screens now. The Health and walk-time tests that led straight to `pace` choose "It changes day to day". Flow tests follow. UI tests: the walks pass the page (the DEBUG mock reports notifications allowed), `testRemindersPageAsksThenLeadsOn` and `testRemindersDeclinedOffersSettingsWithAWayPast` cover it, the purchase test checks the tank's Reminders pill counts the reminder, and the Health-denied test passes the walk-time page with "It changes day to day".
- **Not seen on a device yet:** Apple's real prompt over the page, and the return from Pixfin's notification settings.

## 17. `building` - Building {name}'s plan

- **Status:** Built (build 17). The decisions it left open are under *As built*, at the end of this section.
- **Reference:** the first screen recording: about ten seconds of *"Applying BMR formula"* and *"Estimating your metabolic age"*. This one does the same job with things the app actually does.
- **Job:** make the plan feel worked out, with every line true. Seeing the work makes people value the result more (Buell and Norton's *labor illusion*).
- **Screen:** a percentage counting from 0 to 100, title **"Building {name}'s plan"**, a progress bar, the current line under it, and a checklist card whose rows tick in order:
  1. *Reading your last 7 days from Apple Health* (only with steps access)
  2. *Finding your usual pace*
  3. *Setting today's step goal*
  4. *Scheduling your {time} reminder* (only when one was scheduled)
  5. *Getting {name}'s tank ready*
- **Behaviour:** the plan's HealthKit read (`StepPace`) really runs here. The loader takes about four seconds; if the read is slower, the last row waits for it. No back arrow, and it moves on to `plan` by itself.
- **No-name variant:** *"Building your plan"*, *"Getting your tank ready"*.
- **VoiceOver:** the title is announced on arrival and *"Your plan is ready"* when the rows are done; the rows are read as a list.
- **Reduce Motion:** the count and the ticks stay, since nothing crosses the screen.
- **Analytics:** `onboarding_step_viewed { step: building }` only.
- **Accessibility ids:** `onboarding.building`.
- **README to fix:** nothing.

**As built:**

- **Where things live.** `OnboardingBuildingScreen.swift` holds the page (`OnboardingBuildingScreen`), its count (`OnboardingBuildingPercent`), the checklist and its rows (`OnboardingBuildingChecklist`, `OnboardingBuildingRow`) and the loader itself (`OnboardingFeature.PlanLoader`: the rows, how far the clock has got, the bar's fill and the timings). The reducer runs it: `openBuildingPage`, `runPlanLoader`, `finishPlanLoaderIfReady` and `holdThePlanLoader`, with `planLoaderAdvanced` and `planLoaderFinished`, and `State.planLoader` and `State.planLoaderRows`. `OnboardingProgressBar` gained a `height` for the page's thicker bar.
- **The clock is the reducer's**, page one's growth rule (`ConceptGrowth`), because the rows and the bar move together and the page has to move on by itself: a hold at 0 for 0.4 s, the rows' 3 s shared out equally, so three rows take as long as five, then a hold at 100% for 0.8 s before the plan, about 4.2 s in all. Each beat ticks the row being worked on and begins the next, sent with that row's linear fill, which the bar and the count follow; the count is `Animatable`, so it counts rather than jumps, the tank's steps bar's way (`AnimatedStepsBarView`). **The bar never reads 100% while a row is working:** the last row fills 85% of its share, and the rest fills as it ticks.
- **The read is the plan's own, started as the page opens** (`loadPace`, the read whose numbers `pace` shows), in the same update that moves onto the page. **The last row, the tank's, waits for it:** a clock through the last row before the read lands leaves the row working and the bar short of full until `paceLoaded` ticks it, and a read that lands first ticks nothing until the clock gets there. With nothing readable nothing is asked of Health, and the read answers at once.
- **The rows are decided as the page opens** (`PlanLoader.rows(stepsReadable:reminderSet:)`), so none appears or goes while the clock counts: the Health row only with steps readable, the reminder row only when the reminders page left notifications allowed with a time kept (`remindersGranted`), and the pace, goal and tank rows always. A reader sees three, four or five. **A return from the Health app with Steps turned on while the loader runs reads the week** (`permissionStatusResolved`'s re-read now covers the loader as well as `pace`), so the plan never says "You're all set" over a week it never looked at, but it adds no Health row.
- **The walk-time and reminders pages open it** (`moveOn`). After "It changes day to day" the walk-time page's Continue no longer spins while the week is read: the loader opens at once and reads it. `openPacePage` is left to the Settings replay, whose plan follows Health directly and draws no loader (`OnboardingFlow.replayPages`); a returning subscriber gets no plan and no loader either.
- **No chrome and no controls.** `OnboardingFlow.showsTopChrome` is false here (the band is kept), the pinned bar is empty, and the reducer ignores a Continue, Next, Not now or back tap arriving on the page, which report nothing. The page still counts: "Step 17 of 18" after a reminders page, "Step 16 of 17" without one, and so every page before it counts one more than it did.
- **The page** is the count (64 pt scaled with the text size, rounded bold, monospaced digits, formatted through the locale, so "64 %" in French and German), the title in `.largeTitle.bold()` with the forward button's margin, an 8 pt bar, the line under it (two lines' room kept always, so the checklist never moves), and the checklist on the question rows' clear glass. It is at most 460 pt wide on an iPad, and scrolls only when it must (`ViewThatFits`). The marks are shapes: an empty circle, a spinner, and a check in the accent.
- **VoiceOver:** the title is a header and takes focus on arrival, the shell's rule; the count, the bar and the line under it are hidden, since the rows say the same in words; each row is one element, its words with "In progress" or "Done" as its value (nothing while waiting), in a container read as a list; and "Your plan is ready" is announced once, when the last row ticks.
- **Reduce Motion** changes nothing on the page: nothing crosses the screen, so the count, the fill and the ticks stay. The shell's push is its cross-fade, as on every page.
- **Analytics:** `onboarding_step_viewed { step: building }` only; the beats and the finish report nothing, and the week never leaves the device. A Health recovery on the page reports `onboarding_health_kit_recovered { step: building }`, as it would on any page.
- **Accessibility ids:** `onboarding.building` (the shell's), and `onboarding.building.row.<row>` on each row (`health`, `pace`, `goal`, `reminder`, `tank`: `AccessibilityID.Onboarding.buildingRow`).
- **The strings**, measured with the Mac's system font at the page's widths. The title is one line in English with a short name and two in the other European languages; a no-break space keeps "Sunny's plan" together in English and "de Pip" in Spanish and Portuguese, and the no-name title's last word with the one before it in French and Italian (*votre plan*, *tuo piano*). The Japanese title carries a line break of its own (*Pip の / プランを作成中*) and the Chinese is one line. At the 32-character cap the titles run to three or four lines. On a 375 pt phone the rows are one or two lines, the cap included, and more no-break spaces keep a last short word from standing alone (*12:30 PM reminder*, *heute festlegen*, *um 12:30 einrichten*, *de hoy*, *de hoje*, *pour Pip*, *tank ready*). The line under the bar is one line with a short name and two at the cap, where Japanese and Chinese break inside a word (*準備*, *鱼缸*), as other titles in the tour do. The Health row says its seven days as an argument, a plural in the European languages. German spaces its ellipsis (*lesen …*) and Chinese uses its own (*……*). The Traditional Chinese is OpenCC's `s2twp` with the catalog's usual correction, 計畫 where it gave 計劃.
- **Snapshots:** the step-by-step test opens the page part of the way through, the Health and pace rows ticked and the goal row worked on at 60%, under "Pip" at 12:30 in the jellyfish's water. `building-finished-long-name` draws every row ticked at 100%, "Your plan is ready" on the line, under a name at the cap with the reminder at 7:45 PM, over the blue tang's Sunset Reef, bright in Light; `building-start-no-name` draws the first frame, at 0% with three rows (no Health, no reminder) and no name, over the arapaima's Blackwater Night. Every baseline drawing the progress bar changes with the longer path. Baselines are not recorded here.
- **Tests:** reducer tests for the clock row by row, a read slower than the clock, the rows for each reader, the bar and the rows' marks, stray controls and beats out of turn, a Health recovery while the loader runs, and the path; every test that led from the walk-time or reminders page to `pace` now walks the loader on a test clock (`walkThePlanLoader`), and the happy path is eighteen screens. Flow tests follow. UI tests wait through the loader (`waitThroughTheLoader`), `testBuildingPageBuildsThePlanThenMovesOn` covers it, the reminders-declined and Health-denied tests check which rows it draws, and the replay's walk checks it is not drawn.
- **Not seen on a device yet:** the fill's pace against the count, the ticks' timing, and VoiceOver's announcement.

## 18. `plan` - Your plan: 4,800 steps a day

- **Status:** Built (build 18), from what was the `pace` page (README §3.10, *Page 4 shows the reader's pace*). The decisions it left open are under *As built*, at the end of this section.
- **Reference:** `IMG_0511` and the end of the first screen recording (*"Goal: maintain your current weight"*).
- **Job:** the thing the reader is about to pay for.
- **Screen (scrolls):**
  1. **The plan**, as today: *"Your plan: 4,800 steps a day"* over *"Just a few minutes more walking than your usual 4,300 steps."*
  2. **Where it goes:** a small line chart of the daily goal week by week, rising about 500 a week from today's goal to a target of 8,000 a day, with the date it gets there: *"8,000 a day by 8 November, if you walk your plan"*. It is honest arithmetic: README §3.7.3's goal is the average of the last seven days plus 500, so a reader who meets it every day lifts it by about 500 a week. A reader already above the target gets *"Keep it there"* instead of a date.
  3. **{name}:** *"{name} grows up in about 8 days"* (`StepPace`'s days, as today) and *"Your first three creatures in about a month"* (the 40,000, 50,000 and 60,000 budgets at the rising plan).
  4. **Your answers:** the goals (*"For more energy and a better mood"*), the reminder (*"A nudge at 12:30"*), and what the plan is based on (*"Based on your last 7 days"* or *"Based on what you told us"*).
  5. **How we set it:** a disclosure, *"Your average over the last 7 days, plus about five minutes of walking. It moves with you."*, which also cites the study behind the target.

  CTA **"Continue"**, which ends the tour (§0, *Where the tour ends*).
- **States** (today's three, extended):
  - **A week of steps:** as above.
  - **Readable, but too little in the week:** the plan from `activity`, with *"Based on what you told us"*, instead of today's *"You're all set"*.
  - **No steps at all:** the plan from `activity`, shown as what they would get, above today's *"Pixfin can't see your steps yet"* ask with Open Health (tinted) and Not now. Still not a lock (README §3.10 says why).
- **The target needs a source.** Pick one destination backed by a real study, cite it in the disclosure, and check the exact figures before shipping; the Lancet Public Health step-count meta-analyses are the usual source.
- **Numbers never leave the device** (today's rule).
- **No-name variant:** *"Your companion grows up in about 8 days"*.
- **Analytics:** today's events, unchanged.
- **Accessibility ids:** `onboarding.plan`, `onboarding.plan.chart`, `onboarding.plan.how-we-set-it`.
- **Tests:** each state; the projected date for a few averages; the *"Keep it there"* case; no `activity` answer falling back to 5,000.
- **Code:** remove `pace` from `OnboardingFeature.Step`.
- **README to fix:** §3.7.3's *It is the plan onboarding and the paywall already showed*, which names the pace page.

**As built:**

- **Where things live.** `OnboardingPlanScreen.swift` holds the page (`OnboardingPlanScreen`), its cards (`OnboardingPlanCard`), its line (`OnboardingPlanChart`) and what it draws: `OnboardingFeature.Plan`, worked out by `State.plan`, with `State.PlanContent` choosing the page's state. The arithmetic is in `Progression`: `WalkPlanProjection` (new) for where the plan goes, and `StepPace.daysToGrowUp(steps:goal:)` (new, and what `StepPace`'s own days now use) for how soon a creature grows up. The controls are `OnboardingStepControls.planControls`. `pace` is gone from `OnboardingFeature.Step` and `openPacePage` is `openPlanPage`; `loadPace`, `paceLoaded`, `stepPace` and the loader's `pace` row keep their names, since they are about the reader's pace. **`pace` in the sections above is this page** as it was before build 18.
- **Three states, each with a plan.** A week of steps: the week's plan, over *"Just a few minutes more walking than your usual 4,300 steps."* Steps readable but too little of a week: the plan from the `activity` answer, over *"A place to start. Once Apple Health has a week of your steps, your plan moves with you."*, where the pace page said *"You're all set"*. No steps: the same plan, the ask under it with Open Health (tinted) and Not now beside it, and no companion card, since without steps nothing grows and a number of days would be a promise the tank cannot keep. A return from the Health app with Steps on reads the week and puts its plan in, as it did.
- **Without a week the plan is the tank's own starting goal** (`DailyWalkGoal.starterSteps(for:)`): 3,500, 5,000, 7,500 or 10,000 by the `activity` answer, and 5,000 with none, so the plan shown before the price and the goal under the bar the next day cannot disagree. The answers card says what the plan is built on: *"Based on your last 7 days"*, *"Based on what you told us"*, or *"Based on a typical day"* for a reader never asked (the Settings replay of an install whose tour did not ask).
- **Where it goes rises 500 a week, and that is the cautious reading.** The goal is the last seven days' average plus 500, so a week walked at the goal asks 500 more the week after. Walked day by day it climbs sooner (nearer 875 a week, since the goal is set again every day over a sliding week), so the day the line names is one a reader walking their plan reaches on or before it, which is what *"by"* promises. The day is today plus `WalkPlanProjection.daysToTarget`, rounded up: 45 days from 4,800, 63 from 3,500, 84 from 2,000. At or past 8,000 the line runs flat for four weeks and the words say *"Your plan already reaches 8,000 steps a day. Keep it there."* The chart has no axes: an accent line over a fading fill, a dashed rule at 8,000 carrying its number, and the plan's number at the start. To VoiceOver it is one element, read as the words under it.
- **The day carries its weekday** (*"8,000 steps a day by Sunday, November 8, if you walk your plan"*), so no language needs an article before it (Italian would need *l'* or *il* by the number), and its day and month are tied with no-break spaces found from the formatter's own fields (`OnboardingPlanScreen.arrivalDay`), so *"8. November"* never wraps apart. Tying the weekday too was tried, and moved the whole date to the next line, leaving the sentence's last word alone on a line.
- **The target and its source, checked.** 8,000 a day is where the benefit levels off in Paluch et al., *Daily steps and all-cause mortality: a meta-analysis of 15 international cohorts*, The Lancet Public Health 2022;7(3):e219-e228: 47,471 adults, whose risk of dying early kept falling with more daily steps until about 6,000 to 8,000 for adults aged 60 and over and 8,000 to 10,000 for younger adults. The figures were checked against the published abstract (on Europe PMC; PubMed served a captcha). "How we set it" gives both ranges and never says 8,000 is enough.
- **The companion's card.** The creature grown up in its own water (`CreatureCarouselTank`, 64 pt), beside *"Pip grows up in about 8 days"* (`StepPace`'s rule, on the budget of the tank the reader starts next, the one `loadPace` projects the week onto) and, on a first run with no tank started, *"Your first three creatures in about 4 weeks"*: 40,000, 50,000 and 60,000 steps walked at the rising plan, in weeks rounded. The spec's *"about a month"* is that line at 4,800 a day. Past two weeks the days give way to the encouragement, which now says the name (*"Every walk counts: the more you walk, the sooner Pip grows up."*), and the first three go with them. The days are a phrase of their own (`Onboarding.Plan.Companion.Days %lld`) put into the line with the name, so the plural follows the number, and the growing up is a verb in every language (*termina de crecer*, *finisce di crescere*, *devient adulte*, *ist … ausgewachsen*), so nothing agrees with the name. **Known gap:** a reinstall whose tanks have not come back from CloudKit counts as a first run, since the counter returns only once the tour is over.
- **In the Settings replay** the page names the running tank's creature and draws it, and counts its days from what that tank has left to walk (`planStepsToGrowUp`: the tank's budget less the steps credited to it). With no tank running it takes the no-name copy and draws no creature, projected onto the next tank. It never names the first three. Its plan reads the persisted answers' `activity`, the answer the tank reads.
- **The answers come back as rows**: the goals in the goal page's order, each with the symbol it was ticked beside, and *"A nudge at 12:30"* when this run's reminders page set a reminder (`remindersGranted`), never for a time kept without one. **Rows rather than the spec's sentence** (*"For more energy and a better mood"*), because joining a list of phrases grammatically takes a string per combination in each of nine languages. With no goals and no reminder the card is the line saying what the plan is built on, alone.
- **"How we set it"** is the system's `DisclosureGroup`, closed on arrival, its state in `State.showsHowWeSetIt` (a binding, so a snapshot can draw it open; it reports nothing): *"Your plan is your average over the last 7 days, plus about five minutes of walking, so it moves with you."*, then the study.
- **The page** scrolls, as the reference's results page does: a phone shows the plan and where it goes, and the scroll indicator flashes on arrival to say there is more. The cards are the tour's clear glass with its thin stroke, at most 560 pt wide on an iPad. The walking glyph above the title goes at accessibility sizes. No back arrow and no progress bar, the shell's rule for this page. **Reduce Motion** stills the companion's tank, as it does the carousel's; nothing else on the page moves.
- **Controls:** Continue (`Onboarding.Common.Continue`; `Onboarding.Common.Done`, the pace page's word, is gone), under the pace page's id; with no steps, Open Health (tinted) and Not now, ids unchanged.
- **Analytics:** the pace page's events, unchanged, naming the page `plan` now: `onboarding_step_viewed`, `onboarding_next_tapped` for Continue, `onboarding_health_kit_settings_opened` and `onboarding_health_kit_skipped` from the ask, and `onboarding_health_kit_recovered`. Rows before build 18 say `pace`. Nothing new leaves the device: the plan, the days, the date and the answers stay on it.
- **Accessibility ids:** `onboarding.plan` (the shell's), `onboarding.plan.chart` and `onboarding.plan.how-we-set-it`, and for the UI tests `onboarding.plan.companion` and `onboarding.plan.reminder`. The pace page's `onboarding.pace.average`, `.done`, `.open-health` and `.not-now` are kept, as shipped ids are, under new names in `AccessibilityID` (`planAverage`, `planContinue`, `planOpenHealth`, `planNotNow`).
- **VoiceOver:** the title is a header and takes focus on arrival, the shell's rule; each card's title is a header; the chart is one element read as the line under it; the companion's card is one element; each answer row is its words, the symbol hidden; and the disclosure says whether it is open itself.
- **The strings**, measured with the Mac's system font at a 375 pt phone's widths. The title is two lines everywhere, and the date line two, every European language but English wrapping just before the tied day and month. The companion's line has 215 pt beside the tank: two lines with a short name and three at the 32-character cap, with a no-break space keeping each number with its word (*8 days*, *8 Tagen*, *8 jours*), so a unit never starts a line alone; the same goes for the first three and "How we set it". Japanese carries line breaks of its own where the narrow card would leave one character on a line (*Pip は約8日で / 大人になります*, the first three, the encouragement after its first sentence, and the usual steps after its 、), and its date line ends on へ (*… までに1日8,000歩へ*) so the longest date keeps to one line; Chinese breaks the date line and *Keep it there* after their first clause. A no-break space keeps *a day* together in *Keep it there* in English, German and Italian, and French takes one before the title's colon, here and in the paywall card's matching title. Spanish writes four-digit numbers ungrouped (*8000*, *10.000*), as the app formats them. The citation keeps the journal's English name everywhere but Simplified Chinese (《柳叶刀·公共卫生》). The one line still left with a lone end is the Japanese encouragement at the name cap (*す。*).
- **Snapshots:** the step-by-step test draws the page as most readers meet it: a week of 4,300 a day under "Pip" in the jellyfish's water, the energy and mood goals and a reminder at 12:30, on Thursday 24 September 2026 (`forcedToday`), so *"by Sunday, November 8"*. `snapshotPlanStates` draws four more: `plan-no-steps` (3,500 a day over the ask, the iPad's words on the iPad, over the rosy bitterling's Snow Viewing), `plan-replay-keep-it-there` (the replay of an install never asked, no tank running, 10,300 a day, over Still Water), `plan-encouragement-long-name` (a name at the cap, 2,000 a day, over the silver arowana's Night Lilies) and `plan-no-week-end` (7,500 a day from the answers, every goal, a reminder at 7:45 PM and "How we set it" open, drawn scrolled to its end through `forcedPlanScrollAnchor`, over the medaka's Maple Fall). Baselines are not recorded here.
- **Tests:** reducer tests for each state, the goal from every `activity` answer and 5,000 without one, a week winning over the answer, the companion's days and the first three (and neither past two weeks), the target day and *Keep it there*, the tied date, the answers handed back with the reminder only when set, the replay's running tank and no tank, and the disclosure reporting nothing; the rename runs through every test that reached `pace`. `WalkPlanProjectionTests` pin the projection (45, 42, 63 and 98 days, the curves, the first three's weeks) and `StepPace.daysToGrowUp`. Flow tests follow. UI tests: the plan page with a week (the chart, the companion's name, the reminder, and "How we set it" opening onto the study), without steps (a plan, the ask, no companion card), and with too little of a week, and every walk that ends on it, under the renamed ids.
- **Not seen on a device yet:** the chart over real water in both appearances, the disclosure's id reaching its row in XCUITest, the scroll-anchor seam in a snapshot, and VoiceOver reading the chart.

## Paywall

Onboarding is the paywall's main road in, and the paywall is the tour's last few pages. They are specced and built the same way, with the same build numbers (§0). README §3.16 documents what is built. The guided presentation shows the pages in this order, skipping any whose condition does not hold:

| Page | Id               | What it is                                                       | Shown when                                                 | Status                                  | Reference  |
| ---- | ---------------- | ---------------------------------------------------------------- | ---------------------------------------------------------- | --------------------------------------- | ---------- |
| P0   | `value`          | The carousel: choose a companion                                 | The launch and new-tank gates, or a tour with no companion | Built                                   | none       |
| P1   | `trial_offer`    | Try Pixfin free for 7 days                                       | `showsTrial`                                               | Built (build 19)                        | `IMG_0512` |
| P2   | `trial_reminder` | We'll remind you before your trial ends, and the reminder itself | `showsTrial`                                               | Built (build 20)                        | `IMG_0513` |
| P3   | `plans`          | The prices, under the named companion                            | Always                                                     | Built (build 21)                        | `IMG_0514` |
| P4   | `recovery`       | The monthly offer after a real cancel                            | A real cancel from yearly                                  | Built                                   | none       |
| P5   | `hand_off`       | The purchase starts the companion's tank                         | A purchase, a restore or a redeemed code                   | Built                                   | none       |

Arrivals after the first page shown report as `paywall_step_viewed { step }` with the ids above, as `plans` does today.

### P0 `value` - the carousel

Built (README §3.16, *The value page opens on a carousel of the whole roster* and *Choosing a creature on the first page*). It shows only when the presentation was opened by the launch or new-tank gate, or by `onboarding_completed` without a companion in the profile; a tour that chose skips it and seeds the paywall with its choice (§2, *As built*).

### P1 `trial_offer` - Try Pixfin free for 7 days

- **Status:** Built (build 19). The decisions it left open are under *As built*, at the end of this section.
- **Job:** take the fear out of the price before the price is shown.
- **Screen:** the companion swimming in its water at its first stage (as on `meet`), title **"Try Pixfin free for 7 days"**, the line **"{name}'s tank starts today, with everything unlocked."**, a check row **"No payment due now"**, and the pinned CTA **"Try it free"**, which moves on to P2. No price on this page.
- **Shown only when `showsTrial`** (README §3.16, *The trial is promised only where it can be started*). The "7" must match the yearly product's introductory offer; if that ever changes length, every trial string changes with it.
- **No-name variant:** *"Your first tank starts today, with everything unlocked."*, over the tour's betta when no companion was chosen.
- **Analytics:** `paywall_step_viewed { step: trial_offer }`.
- **Accessibility ids:** `paywall.trial-offer`, `paywall.trial-offer.continue`.
- **README to fix:** nothing outside §3.16.

**As built:**

- **Where things live.** `PaywallTrialOfferPage.swift` holds the page and `PaywallTrialOfferLayout`, and `PaywallGuidedContent` draws it for `GuidedStep.trialOffer`, whose raw value `trial_offer` is the analytics token. The retired trial timeline's `trial` is not reused. The copy is six keys in the paywall's catalog: `Paywall.TrialOffer.Title`, `.Line %@`, `.Line.FirstTank`, `.Line.NextTank` and `.CTA`, and `Paywall.Trial.NoPaymentDueNow`, named for P2 to share.
- **The page list is worked out, not fixed at presentation.** `State.guidedSteps` is computed now: the carousel when `showsCarousel` (no tour companion), the trial offer while `showsTrial` (and, since build 20, the trial reminder after it, on the same condition), the prices always. The trial offer opens optimistic, as every mention of the trial does, so the product fetch is the moment it can go, and `leaveWithdrawnStep()` moves a reader standing on it on to the next page in that same update: a paged `TabView` left selecting a page it no longer has cannot recover by itself. On the gates the withdrawal goes unseen behind the carousel. On the tour's paywall, where the trial offer is the first page, an account that has used its trial sees it until the fetch lands. A failed fetch keeps it, since a failure is no answer.
- **Try it free sends `nextTapped`**, as the carousel's Continue does. It buys nothing, and leads to P2, which build 20 added to `GuidedStep` between this page and the prices. Nothing here changed with it but the pinned bar, now `PaywallTrialBar`, which P2 shares.
- **The picture is the tank the purchase starts, on its first day.** The companion is at its first growth stage in its carousel tank, in the same water: `CreatureCarouselTank` now takes an inhabitant, so a page can put its own creature in it. It swims and answers a tap and a double tap on `CreatureShowcaseView`, as `meet` draws it, and the taps report nothing. It rests in the water the carousel leaves around its own creature (`CreatureCarouselRoster.creatureInsetFraction`, now public), so the first stage is drawn at the size the carousel draws the grown-up one, the tank's rule that a creature changes form and never size. With no companion it is page one's betta, in its carousel water.
- **The tank is the carousel's size**, `CreatureCarouselGeometry.side`, so a tank tapped on the carousel arrives here at the size it was tapped. It gives way to the copy: `PaywallTrialOfferLayout` measures the copy and gives the tank what is left, no wider than the button's margins and in whole device pixels, since the pager slides it and a particle layer that moves needs a whole-pixel size. Below 120 pt it gives its room up, the size `meet` gives its creature up at, and where the copy alone outgrows the page the page scrolls. The tank and the copy are one block, centred above the pinned bar.
- **Without a name the line says first or next.** *"Your next tank starts today"* is new: a gate's reader has usually raised creatures, and *"first"* would be untrue there. `State.startsFirstTank` decides, read from `lifetimeTanksStarted` at presentation, which is nought on a reinstall until CloudKit brings it back (the gap the tour's plan page shares). The species name never stands in for the name: it is a common noun, which needs an article that agrees with it in five languages (README §3.16, *The words never change*).
- **No disc on Try it free, and no redeem link.** The tank above the button is the creature at its largest. The redeem link stays under Restore, one page on, and on the carousel where there is one.
- **The check row is a bold check mark in the headline's ink**, directly over the button in the pinned bar, where the reference puts its *"No Payment Due Now"*: the accent would sink into the reef backdrop. The bar keeps the 56 pt the pager's dots need, since the prices always follow this page.
- **The strings**, measured with the Mac's system font at a 375 pt phone's widths. The title is at most two lines, one in Chinese; the line is two lines with a short name and three at the 32-character cap; the check row and the button are one line everywhere. No-break spaces keep the number with its unit, and in German and French the whole *7 Tage gratis* and *7 jours gratuits*, so a word never ends the title alone; English, Spanish, Italian and Portuguese tie the line's last two words for the same reason. Japanese breaks the title after *Pixfin を*, and Japanese and Chinese break the line after its first clause, keeping a space beside the name. The name has no gender to agree with: the word for *unlocked* agrees with *everything*, and German and French call it the tank *for* the companion (*für*, *pour*), as the tour's own tank row does, which in French also spares the elision *de* takes before a vowel; Spanish, Italian and Portuguese say *de* / *di*, as that row does. The 7 is in every title; if the yearly plan's introductory offer ever changes length, every trial string changes with it. `s2twp` needed no corrections.
- **The dependency:** `Paywall` now links `CreatureSimulation`, as `Onboarding` does (README Stack §4.4). It brings `CreatureDetail` and `Encyclopedia` along; neither links the paywall, and neither may, since that would be a cycle.
- **Analytics:** `paywall_step_viewed { step: trial_offer }` when the page arrives after the carousel. On the tour's paywall it is the first page, which `paywall_viewed` covers. The benefit rows the prices page reports while it waits off screen stay held until the prices arrive, as they were on the carousel. One reading caution: when the fetch moves an account that has used its trial off this page, the pager's step change reports `paywall_step_viewed { plans }` with nothing tapped, so it counts as a trial offer that went on to the prices. Only the tour's paywall can do that, for an Apple ID that has had a free week before.
- **VoiceOver:** the title is a header and takes focus on arrival, the paywall's rule for each page. The tank is hidden. The check row reads as its words.
- **Snapshots:** four new guided variants. `trialOffer` is the tour's first page, the jellyfish's polyp under "Pip". `trialOfferLongName` has a name at the cap over the viperfish's hatchling, the widest first stage. `trialOfferFirstTank` is a launch gate with nobody chosen: the betta, and *"Your first tank"*. `trialOfferNextTank` is a new-tank gate with the octopus chosen: *"Your next tank"*, in its moonlit reef. `tourPlans` now seats an account that has used its trial, the one way the tour's paywall still opens on the prices alone, so its button reads *Subscribe* rather than *Start my free week* and its baselines change. The creature is drawn at rest (`snapshotCreatureScenesDisabled`, added to the guided suite). Baselines are not recorded here.
- **Tests:** reducer tests cover:
  - the page list with and without the trial (Continue walks value, trial offer, prices, or value, prices)
  - the tour's paywall opening on the trial offer
  - a used trial moving a reader off it with nothing recorded, and leaving a carousel reader where they are
  - a failed fetch keeping it
  - the arrival event with its held rows
  - the step names
  - the first-tank read

  `PaywallTrialOfferLayoutTests` pin the tank:
  - the carousel's size where there is room, shrinking with the copy, and bounded by the width
  - none under 120 pt
  - whole pixels at 2x and 3x
  - the block centred, and the page growing to hold copy that outgrows it

  UI tests:
  - the trial offer between the carousel and the prices, with no price on it, and Try it free buying nothing
  - the tour's gate opening on it in the companion's name
  - every paywall scenario walking through it
- **Not seen on a device yet:** the companion swimming in its tank, and whether a dart or a flip cut off at the tank's rim reads as the tank's wall; a tour reader moved on when StoreKit says the trial is used; VoiceOver's focus on arrival.

### P2 `trial_reminder` - We'll remind you before your trial ends

- **Status:** Built (build 20). The decisions it left open are under *As built*, at the end of this section.
- **Job:** make *"cancel anytime"* believable with a promise the app keeps.
- **Screen:** title **"We'll remind you before your trial ends"**, and a three-row timeline card: **Today**, *"{name}'s tank starts. Everything is unlocked."*; **In 5 days**, *"We send you a reminder."*; **In 7 days**, *"Your trial ends. Cancel any time before then."* Under it a check row **"No payment due now"**, the caption **"As long as notifications are on"** only when they are not, and the pinned CTA **"Continue for free"**, which moves on to P3.
- **The reminder itself (new, and the second kind of push):** scheduled when a yearly purchase that started the free trial succeeds. It fires five days into the trial, two days before the charge, at the hour `walk_time` chose (10:00 without one): *"Your free week ends in 2 days"* over *"Keep walking with {name}, or cancel in Settings before {date}. Nothing is charged until then."* Its identifier prefix is `pixfin.trial-reminder.`, never listed with the walk reminders' prefixes, so a walk-reminder re-schedule cannot remove it. On each launch the pending request is removed if the subscription is no longer in its trial or will not renew (`Product.SubscriptionInfo.RenewalInfo.willAutoRenew`). A tap opens the Settings tab, whose premium card manages the subscription (README §3.17), and reports `push_opened { push_kind: trial_reminder }`.
- **Why this push can keep its promise when the completion push could not** (README §3.6): it is a scheduled local notification. The notification daemon owns it once added, so no background relaunch is involved.
- **Shown only when `showsTrial`.**
- **Analytics:** `paywall_step_viewed { step: trial_reminder }`, and `trial_reminder_scheduled { authorized }` when the purchase schedules it.
- **Accessibility ids:** `paywall.trial-reminder`, `paywall.trial-reminder.continue`.
- **README to fix:** §3.6 (a second kind of push), Stack §9 (`NotificationsService` schedules it), Stack §11 (`push_kind: trial_reminder`, `trial_reminder_scheduled`).

**As built:**

- **Where things live.** `PaywallTrialReminderPage.swift` holds the page and its timeline card (`PaywallTrialTimeline`), and `PaywallGuidedContent` draws it for `GuidedStep.trialReminder`, whose raw value `trial_reminder` is the analytics token. The pinned bar, the check row over the button, is P1's, lifted into `PaywallTrialBar` so the two pages share one; P1 is otherwise unchanged. `TrialReminder.swift` holds the reminder: when it comes, the deadline it names, its words, and its removal at launch. `NotificationsService` gains `scheduleTrialReminder`, `hasPendingTrialReminder` and `cancelTrialReminder`, and `SubscriptionService` gains `freeTrialRenewal()`; each has a do-nothing default, the renewal answering that it cannot tell, for the stubs of the features that never queue one.
- **The page list.** `guidedSteps` puts P2 straight after P1 on P1's condition, so the two trial pages come and go together, and `leaveWithdrawnStep()` moves a reader standing on either to the prices when the fetch finds the trial used. Continue for free sends `nextTapped` and buys nothing.
- **The caption sits under the title, not beside the check row.** It is a condition on the title's promise, and in the pinned bar beside *"No payment due now"* it would read as a condition on the payment. It shows once the guided flow's `.onLoad` hears that notifications were never allowed or were declined (`State.showsNotificationsOffCaption`), and not before that read lands. The read is made once per presentation, so a reader who turns notifications on in Settings while the paywall is up keeps the line until the next one. The standard sheet never asks.
- **The last stop says what is true rather than what this section asked for.** *"Cancel any time before then"* is false for the last day: Apple charges a renewal within the last 24 hours of a period, and only a cancellation at least 24 hours before the end avoids it, as the auto-renewal disclosure under the prices says. The row reads *"Your trial ends. Nothing is charged if you cancel at least a day before."*, and the reminder names that deadline.
- **When the reminder comes.** At the reader's walk time (10:00 without one: never asked, or *"It changes day to day"*), on the latest day that still leaves two days before the free week ends: four to five days in, two to three days before the end, and always at least 23 hours before the deadline it names. *"In 5 days"* on the timeline is the fifth day counted from the purchase, not always the fifth calendar day: an evening walker who bought in the afternoon hears on the fourth, earlier than the page says and never later.
- **The deadline it names** is a day before the end, rounded down to the hour, and written with its weekday, date and time in the reader's language: *"Keep walking with Pip, or cancel in Settings before Sunday, October 11 at 2:00 PM. Nothing is charged until then."* Rounding down only ever makes it earlier, and nothing can be charged before it, which is what the last sentence claims.
- **When it is queued.** On a yearly purchase whose entitlement is the free week (`PaywallFeature.freeWeekEnd`), before the purchase hands back: the presenter takes the paywall down on `.subscribed`, and its effects go with it. Queued whatever the permission, as the walk reminders are, since iOS shows it if notifications are on by then. Nothing is queued for Monthly, Lifetime, a yearly purchase with the week already used, a restore or a redeemed code: the reminder is the promise about the week a purchase starts. A week too short to leave it anywhere but the past queues none either, and StoreKit's sandbox, which runs a week in three minutes, makes every week that short, so neither the sandbox nor TestFlight shows it.
- **Its name** is the tour's for the companion (`Outcome.chosenName`); without one it says *"your companion"*, since a species name would need an article that agrees with it in five languages.
- **Its words are resolved when it is queued**, in the app's language, the walk reminders' rule. It is not re-queued at launch, so a reader who switches the app's language during the week gets it in the old one.
- **Its identifier** is `pixfin.trial-reminder.yearly`, and a new one replaces any already queued. `PushNotificationKind.trialReminder` recognises a tap by the prefix, and a test holds that no two of the app's prefixes overlap.
- **Taken down at launch, and only on a definite no** (`TrialReminder.withdrawIfObsolete`, from `AppLaunch.bootstrap`). `freeTrialRenewal()` reads the yearly product's subscription statuses: `.willRenew` for a verified, unrevoked free-week transaction set to renew; `.wontRenew` when there is none, because the week was cancelled, refunded, is over or has been paid for; `.unknown` when StoreKit cannot tell (offline, or a record that did not verify), which keeps it. StoreKit is asked only when a reminder is queued.
- **A tap opens Settings** (`AppFeature`, `.notificationOpened(.trialReminder)`), whose premium card manages the subscription, and reports `push_opened { push_kind: trial_reminder }` with the creature context every tap carries. On a first visit to Settings the tab's own root reports the screen, as on any tab switch.
- **Analytics:** `paywall_step_viewed { step: trial_reminder }` when the page arrives, the prices page's benefit rows still held. `trial_reminder_scheduled { authorized }` when a purchase queues it, carrying the funnel's properties so it splits the way the purchases do; `authorized` is whether notifications were on at that moment, which says how many free weeks the reminder can reach. The time and the name stay on the device. A request iOS refuses reports nothing and holds nothing up.
- **Accessibility ids:** `paywall.trial-reminder` and `paywall.trial-reminder.continue`, and `paywall.trial-reminder.notifications-off` for the caption, which the UI tests need.
- **VoiceOver:** the title is a header and takes focus on arrival. Each stop on the timeline is one element, its moment and its sentence read together; the discs and the rail are hidden. The check row reads as its words.
- **The layout:** the headline over the timeline card, one block centred above the pinned bar, scrolling only when the largest text sizes outgrow the page. The card is the prices page's glass, at most 460 pt wide on an iPad, with a symbol on each stop (an open lock, the bell, a crown), never colour alone. The discs grow with the text beside them.
- **The strings**, fourteen keys, measured with the Mac's system font at a 375 pt phone's widths. The title is three lines in English, German, Spanish, French and Portuguese, and two in Italian, Japanese and Chinese; a no-break space keeps its last word from standing alone in English, Spanish and Portuguese, and Japanese and Chinese break after the first clause. The caption, each stop's moment, the reminder's sentence and the button are one line everywhere. The first stop's sentence is two lines, three at the 32-character name cap, its second sentence tied whole so it takes a line of its own. The last stop's is two lines in English and Italian and three elsewhere. The name has no gender to agree with: the first stop calls the tank the companion's (*de*, *di*) or the tank *for* it (*für*, *pour*), as P1 does. Each moment ties its number to its unit.
- **Snapshots:** three new guided variants. `trialReminder` is the tour's reader under "Pip" with notifications on, so no caption. `trialReminderLongName` is the tallest the page gets: a name at the cap, and notifications off, so the caption shows. `trialReminderNextTank` is a new-tank gate with the octopus chosen and no name: *"Your next tank starts."* Baselines are not recorded here.
- **Tests:** reducer tests cover:
  - the page list with and without the trial (Continue walks value, trial offer, trial reminder, prices), and a used trial moving a reader off either trial page
  - the arrival event, and the step names
  - the caption's rule, and the guided `.onLoad` reading notifications where the standard sheet does not
  - the reminder queued on a yearly free-week purchase before the hand-back, with the tour's name and walk time, and reporting `authorized: false` with notifications off
  - nothing queued for Monthly, Lifetime, a week already used, a restore or a week too short, and a refused request reporting nothing

  `TrialReminderTests` pin the arithmetic:
  - morning and evening walk times, the boundary minute, and the 10:00 fallback
  - nothing in the past, and the deadline
  - a sweep across start times and walk times in three zones, two of them over clock changes
  - the words, and the removal at launch

  `AppFeatureTests` pin the tap opening Settings, and the prefixes. UI tests:
  - the page between the trial offer and the prices, with no price on it and Continue for free buying nothing
  - the caption with notifications never allowed
  - every paywall scenario walking through it, and the tour's purchase finding the companion's name on it
- **Known gaps:** a reinstall during the week loses the reminder, since queued notifications go with the app, and a restore does not queue another. A time-zone change moves the reminder to the walk time in the new zone, while its words keep the deadline in the old zone's time. A Debug build queues nothing (the mock notification service), so the reminder can only be seen in a Release build over a real week.
- **Not seen on a device yet:** the page over the reef in both appearances, the reminder arriving and its tap landing on Settings, and a cancelled week's reminder taken down at the next launch.

### P3 `plans` - the prices, under the named companion

- **Status:** Built (build 21), over what README §3.16 documents from *Screen architecture* down. The decisions it left open are under *As built*, at the end of this section.
- **The companion leads.** A hero band at the top shows the named companion in its water, with the headline **"Start your free week with {name}"** (without a trial, **"Walk with {name}"**; no-name variant, **"Start your free week"**). A proper name needs no article, which is exactly what ruled out *"Continue with the jellyfish"* (README §3.16, *The words never change*): a species name is a common noun and a pet's name is not. This is the hero the sheet dropped (README §3.16, *The hero block is cut from the standard sheet*), brought back with its cost solved: the band is capped, about 160 pt on a phone, so all three plan rows stay above the pinned bar on an SE-sized phone.
- **One plan line replaces the walking card:** *"4,800 steps a day · {name} grows up in about 8 days"*, from the same `StepPace` read. The card's full version moved to the tour's `plan` page. Without a plan, no line.
- **The yearly card** gains the reference's trial strip across its top, **"7 DAYS FREE"**, while `showsTrial`, and a per-month line under its price (*"$2.50 / month"*), computed from the product's numeric price divided by 12 and formatted through `priceFormatStyle` (README §3.16's rule for composed prices). The billed price stays the larger figure: Apple's subscription guidance wants the billed amount to be the most prominent price, with per-month terms subordinate.
- **Everything else stays:** the three rows and their order, Restore and Redeem, the benefit rows, the disclosure, and the pinned bar with its CTA.
- **Accessibility ids:** `paywall.plans.hero`, `paywall.plans.trial-strip`.
- **README to fix:** nothing outside §3.16.

**As built:**

- **Where things live.** `PaywallPlansHero.swift` holds the band (`PaywallPlansHero`) and its layout (`PaywallPlansHeroLayout`), which `PaywallScreenContent` draws over the plans. `State.plansHeadline` (`PaywallFeature.PlansHeadline`) decides the headline and `State.drawnCompanion` the creature, the trial offer's too now: its stand-in moved to `PaywallFeature.standInSpeciesID`. The yearly row's two composed figures are on `State`, `yearlyPerMonthPrice` (new, through `PaywallFeature.monthlyEquivalent(of:)`) and `yearlyComparisonPrice` (moved from the view, unchanged). The walking card is gone with its file (`PaywallStepPace.swift`), its five `Paywall.Pace.*` strings and `AccessibilityID.Paywall.stepPace`.
- **A band beside the prices' top, not a block above them.** The tank on the leading side and the words beside it, the band as tall as the taller of the two. The tank is 30% of the width in whole device pixels, since the page scrolls it and the pager slides it: 100 pt on a 375 pt phone, 120 on a 440 pt one, 160 at most, which an iPad reaches. It gives its room up at the accessibility text sizes. Measured, the band is about 104 pt on a 375 pt phone in English, Japanese and Chinese with a week of steps, 124 in Spanish and French and 144 in German, Italian and Portuguese, where the plan lines wrap. The spec's "about 160 pt" was for the words under the tank; beside it is cheaper. The gap under it is 20 pt rather than the page's 28, and the page's top margin 16 rather than 24.
- **On both presentations**, since both draw `PaywallScreenContent`: the standard sheet, which no entry point opens, gets the band under its navigation title, and its baselines show the band at full height.
- **The tank is the carousel's**, the creature grown up and still in its own water (`CreatureCarouselTank`), not the trial offer's first stage swimming: the purchase button's disc carries the adult (`ChosenCreatureLabel`), and the top of the page and the button under it should not show two stages of one animal. With nobody chosen it is page one's betta, the trial offer's rule.
- **Four headlines**: *"Start your free week with Pip"*, *"Start your free week"*, *"Walk with Pip"*, and *"Walk with your companion"*, which the spec left open (no trial and no name). The free week follows `showsTrial`, optimistic until StoreKit says the week is used, like every mention of it. The name is only ever the tour's: a creature chosen on the carousel has none, and choosing one drops the tour's. **The headline does not follow the plan picked**: it frames the page, the yearly plan with its week is the one preselected, and a band that re-laid itself out on every tap of a plan row would move the rows under the reader's thumb; the button under the plans says what each plan's tap does.
- **The plan is two lines, not one joined by a dot.** *"Your plan: 4,800 steps a day"*, the plan page's own words, over *"Pip grows up in about 8 days"* (*"Your companion grows up…"* without a name, and *"Every walk counts"* past two weeks, `StepPace`'s rule). Beside the tank the words have 219 to 264 pt, and there the joined line broke the name from its verb in every European language. With no week of steps there are no plan lines, as the spec says. `Paywall.Plans.Hero.Plan %@` carries the walking card's translations, with no-break spaces keeping *a day* together.
- **The strip**, *"7 DAYS FREE"*, is the accent across the yearly card's top while `showsTrial`, whether or not the card is selected, as the saving badge is. It is uppercased by the view, so VoiceOver reads words. **It is drawn over the card's button, not inside it**, with a hidden copy inside holding its room: a button reads its whole label as one element and an identifier inside it is lost, so this is what gives `paywall.plans.trial-strip` an element. It lets taps through, so the whole card still selects the plan, and it sorts before the row for VoiceOver.
- **The yearly caption says how it is billed, trial or not** (*"Billed once a year."*). *"7 DAYS FREE"* over *"7-day free trial."* was the same words twice, one line apart. `Paywall.Plan.Yearly.Caption` now carries what was `.NoTrial`, whose key is gone.
- **The price a month**, *"$2.50 / month"*, is in the footnote size under *"/ year"*: StoreKit's numeric yearly price over twelve, through the product's own `priceFormatStyle`, so it keeps the storefront's conventions and the billed price stays the larger figure. Only once the yearly product has loaded. VoiceOver reads *"$2.50 per month"*.
- **The badge gained a placement, and the struck comparison joined the fit query.** The comparison is `fixedSize` but was outside `ViewThatFits`' query, so on a 375 pt phone the inline arrangement was chosen with the comparison about 25 pt wider than its column, running under the badge: an overlap already there, which the price a month, widening the price column 16 pt, would have spread to the commonest phones. The row now tries inline, then the badge beside the title, then under the caption. By estimate the shorter languages take beside the title on every phone, the four long ones from a 6.3-inch phone up and under the caption below that, and inline is left to the largest phones and the iPad.
- **The fold.** By estimate, on an SE-sized phone in English with a week of steps, the three plan rows end about 50 pt above the pinned bar and Restore just fits under them; Redeem is below the fold. In German, Italian and Portuguese with a week the band grows to 144 pt and the rows, whose captions wrap, to about 370, so the Lifetime row's lower half sits under the bar there. From a 5.4-inch phone up, the rows, Restore and Redeem are above the fold in English, which the UI tests hold on whatever simulator runs them.
- **VoiceOver:** the headline is the prices page's title at last - a header, and on the guided flow it takes the focus on arrival, which nothing on the page did before. The tank is hidden, the two plan lines are one element, the strip reads before its row, and the price a month reads *"per month"*.
- **Analytics:** nothing new. The plan was never reported and still is not; the name is the reader's own text.
- **The strings**, measured with the Mac's system font at the column's widths (219 pt on a 375 pt phone, 264 on a 440 pt one). The headline is two lines with a short name everywhere; a no-break space ties the name to the preposition before it, so it never stands alone on a line. German, French and Italian are nominal (*Deine Gratiswoche mit Pip*, *Votre semaine gratuite avec Pip*, *La tua settimana gratis con Pip*), since their imperatives ran to three lines or left the name alone; Spanish and Portuguese keep the imperative, which fits. Japanese and Chinese break after the name (*Pip と / 無料で始めよう*, *和 Pip 一起 / 开始免费试用*) and say *free trial*, their word for the week elsewhere in the paywall. The no-name headlines are one line or two with no single-word last line. The plan lines are one line each in English, Japanese and Chinese with a short name and two in the long languages; the days keep the plan page's verbs (*termina de crecer*, *devient adulte*, *ist … ausgewachsen*), so nothing agrees with the name, and French ties *8 jours environ*. At the 32-character cap the headline runs to three or four lines and Japanese and Chinese break inside a word, as the tour's titles do. The Traditional Chinese is OpenCC's `s2twp`, with the catalog's usual correction on the plan line, 計畫 where it gives 計劃, carried over with the walking card's translation.
- **Snapshots:** the standard suite now turns the tank's particles off and pins the display scale, as the guided suite does, and every standard baseline changes: the band, the strip, the price a month and the caption. `creatureChosen` draws the jellyfish in the band, `stepPace` the plan lines with no name beside the betta, `stepPaceUnhurried` *"Every walk counts"*. Guided: `plans` is the tour's reader past the trial pages, *"Start your free week with Pip"* over the jellyfish with a week of steps, at the 375 × 812 phone's own size so the fold is drawn; `plansLongName` is the same at the name cap over the viperfish; `tourPlans` now carries the name, so it reads *"Walk with Pip"*. Baselines are not recorded here.
- **Tests:** reducer tests for the four headlines and the free week's optimism, the drawn companion and the betta, a carousel choice dropping the tour's name, and the two composed figures waiting for their products and following the product's own format. `PaywallPlansHeroLayoutTests` pin the tank (its share, its bounds, whole pixels) and the band's height. UI tests: `testThePricesOpenOnTheCompanionOverThePlans` (the band over the plans, the strip on the yearly card, and a tap on the strip picking the yearly plan), and the tour's purchase finding the companion's name in the band.
- **README:** §3.7.3 and Stack §4.1 and §4.4 named the walking card, which is gone; each now names the prices page's plan instead, one phrase apiece. §3.16 waits for the rewrite at the end.
- **Not seen on a device yet:** the band over the reef in both appearances; the strip's corners against the card's glass and stroke, and against the glass's press response, which moves the card and not what is drawn over it (the selection stroke is drawn over it the same way); the tank's water scrolling and sliding with the page; and VoiceOver's focus on arrival and the strip's reading order.

### P4 `recovery`

Built (README §3.16, *Transaction-abandonment recovery*). Unchanged.

### P5 `hand_off` - the purchase starts the companion's tank

Built (README §3.16, *After the purchase, the chosen creature's tank is already running*). Since build 3 the tank starts under the tour's `companionName` rather than `Species.defaultCompanionName` (§3, *As built*), and since build 13 the tank opens the widget how-to for the tour's places once it first shows (§13, *As built*).

### The new-tank gate is the second chance

Grace lets anyone with an unfinished tank past the gate (`TankNavigationStackFeature.State.evaluateHardGate`), and at plan pace a first tank takes about eight days, longer than the free week. So somebody who cancels during their trial finishes raising their creature and meets `new_tank_gate` straight after it grows up: the warmest moment the funnel has (README §3.16). That is Pixfin's honest version of an exit offer, and the place to spend effort on a second chance.

### Not copied from the reference

Its *"We have a gift!"* screen after a cancelled purchase and the *"83% OFF"* behind it (`IMG_0516`, `IMG_0517`, the second screen recording): a struck €34.99 → €22.99 is 34% off, the 83% only works against twelve months of the monthly price, and the fine print then said *"$19.99 per year"* in another currency. Also left out: *"Join over 10 million people"*, the Yes/No question in front of Apple Health, and the App Tracking Transparency prompt the reference shows during its loader.

## When the work is done

1. Check every page's *README to fix* was done.
2. Rewrite README §3.10 as a short description of the finished tour: the page list, the rules that must survive (every answer comes back; a permission page ends in Continue under 5.1.1(iv); HealthKit numbers and body answers stay on the device; the name has no gender; the paywall holds until StoreKit answers), and where the answers go. No per-page detail.
3. Trim README §3.16 the same way: the page order, the trial reminder and the rules, keeping only what the code cannot show.
4. Add the no-exit-discount rule to README §4's *What we DON'T do*. README §3.16's recovery bullet already says §4 rejects discounting, and §4 does not say it yet.
5. Remove the two pointers to this file from README §3.10 and §3.16, and delete this file.
