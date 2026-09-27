# Progress tab

**Temporary working spec.** The Stats pill and its sheet are being replaced by a Progress tab, built from this file one part per conversation, and the file is deleted when the work is done (the last section says how). README §3.19 describes what is built today and points here; where this file or the code disagrees with it, this file and the code win.

**How to use it.** Start a conversation with *"Build part N from PROGRESS_TAB_SPEC.md"*. Read §0, then that part's section, and build only that part. Every part has a **Status**: *Planned* is what to build, and *Built* is the code as it is, with an *As built* note at the end of its section. When every part is built, one more conversation, *"Finish PROGRESS_TAB_SPEC.md"*, does the last section.

**The reference app** is the AI calorie tracker whose onboarding README §3.10's tour follows. Its Progress tab was captured on 2026-09-25 as eight screenshots in `~/Desktop/Progress/`, while that folder exists. Each part names the screenshot it borrows from.

| Screenshot               | What it shows                                                                              |
| ------------------------ | ------------------------------------------------------------------------------------------ |
| `IMG_0522`               | The top of the tab: *Day Streak*, *Badges Earned*, *Current Weight* and *Weight Progress*  |
| `IMG_0523`               | *Weight Changes*, *Progress Photos*, and *Daily Average Calories* begins                   |
| `IMG_0524`               | *Daily Average Calories* by macro, with a picker of four weeks; *Weekly Energy*            |
| `IMG_0525`               | *Weekly Energy*'s chart; *Expenditure Changes*                                             |
| `IMG_0526`               | *Your BMI*: the number, a label, a four-colour scale with a marker, and a legend           |
| `IMG_0527` to `IMG_0529` | *Milestones*: the streak, *"0/36 badges"* and a grid of badges, reached from the top cards |

## 0. Read first

### Why a Progress tab

- **The plan has nowhere to live after the tour.** Onboarding's plan page (README §3.10) promises *"Your plan: 4,800 steps a day"*, *"8,000 steps a day by Sunday, November 8, if you walk your plan"* and *"Pip grows up in about 8 days"*. Nothing in the app comes back to it: today's walk on the tank (README §3.7.3) is about today, and the Stats sheet knows nothing of a plan. The reference app's Progress tab is its onboarding goal kept alive: *"Start: 94 kg"*, *"Goal: 80 kg"*, *"At your goal by Apr 9, 2027"*, *"0% of goal"*, and the chart under them.
- **The way in is an unlabelled circle.** Over the 60 days to 2026-09-26, with App Review, the developer's own city, TestFlight and simulators left out, 24 of the 79 people who opened a tank ever opened Stats from its pill, 44 times in all. (Tank views make a poor denominator for those taps: before 2.2.0 they include background launches nobody saw.) README §3.15 has found three times already that an unlabelled control is one nobody uses. A tab carries its name and is on every screen.
- **3.0.0 has not shipped** (the App Store is on 2.3.0), so the tab goes out with the plan it tracks.

### Decided

Settled before this file was written. A part's conversation does not reopen them.

- **A fourth tab, second in the bar:** Tank · Progress · Gallery · Settings. The Stats pill and the Stats sheet go.
- **No streaks, anywhere.** The tour promises *"No streaks. Miss a day and lose nothing."* (`Onboarding.Different.Streak.Pixfin`) and *"No streak to lose"* (`Onboarding.HowItHelps.Motivation.Line`). The tab counts goals met, which only goes up, and Personal bests loses its streak rows.
- **No milestones or badges.**
- **Activity level** stands in for the reference's BMI card, with gentler band names on neutral colours, and leads with where the plan takes the reader rather than where they are (part 7).
- **The plan's start is stored as a date, never as a number** (part 2).
- **One Health read feeds every card** (part 2).
- **No locks.** Under the hard paywall everyone who can open the tab has premium (README §3.16), so every card draws for everyone.
- **A plain background**, not a water scene: charts need a steady ground, and Settings has none either (README Stack §3.1.1).
- **No range selector on the plan chart** (part 3). Its line starts where the plan did, so for months every range would draw the same line. Revisit once plans are that old.
- **The Monthly average card goes** (part 6). Changes and the plan chart say what it said, in terms of the plan.

### Rules every part follows

- **Only honest numbers.** Every number is arithmetic the app already does (`DailyWalkGoal`, `StepPace`, `WalkPlanProjection`, `ProgressionBudgets`) or names its source on screen, as the plan page cites the study behind 8,000.
- **Never punish** (README §5 principle 1). Nothing counts down, nothing is marked missed, and no card uses red. A day short of its goal shows how far it got. A drop is stated plainly, in secondary ink.
- **One plan.** The goal on any day is worked out in one place, in `Progression`, for the plan page, the paywall, the tank and this tab alike. A sentence two screens both say is one string in `SharedUI`: the rule `StepPace` already keeps between the plan page and the paywall's prices.
- **Health numbers never leave the device.** No step count, average, goal, percentage, band or number of goals met rides an analytics event, not even bucketed (README Stack §11). A share card is the reader's own choice to post, as today.
- **Strings in all nine languages**, written straight into the catalogs, with a separate review pass (README Stack §3.3).
  - No em dash in any of them; the Chinese and Japanese double dash and German's spaced dash are the only carve-outs.
  - A count sits inside its sentence as `%lld`, never in a caption under a big number (README §3.9, *Both captions agree with the number above them*).
  - Nothing after the creature's name agrees with it, and nothing agrees with the reader's gender (README §3.10).
- **Accessibility** (Conventions §6.8, §6.9): card titles are headers; a chart is one element whose label says in words what it shows; decorative art is hidden; Reduce Motion stills every chart animation; text wraps before it scales.
- **Tests with every part** (Conventions §13): reducer tests for every branch, tests for every pure function, the snapshot test code (baselines are recorded by hand, so no `__Snapshots__` file is created, moved or deleted), and the UI tests wherever a path changes.
- **New files.** A Swift file in an SPM target needs nothing else. A file in `PixfinUITests`, an Xcode target, is a project change the user makes in Xcode, so extend the UI-test files that exist.

### The finished tab

Top to bottom, with the part that builds each card:

|   # | Card              | Borrowed from                                                   | Part |
| --: | ----------------- | --------------------------------------------------------------- | ---: |
|   1 | Goals met         | `IMG_0522`, *Day Streak*                                        |    4 |
|   2 | Your plan         | `IMG_0522`, *Current Weight*                                    |    3 |
|   3 | Plan progress     | `IMG_0522`, *Weight Progress*                                   |    3 |
|   4 | Your companion    | `IMG_0523`, *Progress Photos*                                   |    5 |
|   5 | Your steps        | `IMG_0524`, *Daily Average Calories* and *Weekly Energy*        |    6 |
|   6 | Changes           | `IMG_0523`, *Weight Changes*; `IMG_0525`, *Expenditure Changes* |    6 |
|   7 | Activity level    | `IMG_0526`, *Your BMI*                                          |    7 |
|   8 | Activity calendar | today's Stats card                                              |    1 |
|   9 | Personal bests    | today's Stats card, without its streak                          |    1 |
|  10 | Tank records      | today's Stats card                                              |    1 |

Share stays in the navigation bar; part 8 changes what it posts.

### Build order

| Part | What                                                             | Needs   | Status  |
| ---: | ---------------------------------------------------------------- | ------- | ------- |
|    1 | The tab: Stats becomes Progress, and the pill goes               | nothing | Built   |
|    2 | The plan's history: its start, the goal on any day, and one read | 1       | Built   |
|    3 | Your plan and Plan progress                                      | 2       | Built   |
|    4 | Goals met                                                        | 2       | Built   |
|    5 | Your companion                                                   | 1       | Built   |
|    6 | Your steps and Changes                                           | 2       | Built   |
|    7 | Activity level                                                   | 2       | Built   |
|    8 | The share card                                                   | 3, 4, 6 | Built   |
|    9 | Screenshots and the listing                                      | 3 to 8  | Built   |

One conversation per part, in this order. The tab ships whole after every part: part 1 moves today's cards into it, and each later part adds a card or replaces one.

### Building a part

1. Build only that part.
2. Write its strings in all nine languages and give it its accessibility ids.
3. Write its tests (*Rules*, above).
4. Set its Status here to *Built* and add an *As built* note: where things live, and the decisions its section left open.
5. Fix the README sentences under its *README to fix*, a sentence each. README §3.19 is rewritten once, at the end.

### Where things live today

- **The Stats screen:** `Sources/Stats/StatsFeature.swift` holds the reducer (its four Health reads, the connect prompt's impression count, the share and the analytics) and the views: `StatsView` → `StatsContent` (the `NavigationStack` and toolbar) → `StatsScreenContent` (the card stack, and the snapshot unit), with `StatChartSection`, `ConnectAppleHealthPrompt`, `LockedStatCard` and `statCardSurface()`. Beside it are `ActivityCalendarView.swift`, `PersonalBestsView.swift`, `TankRecordsView.swift` and `Resources/Localizable.xcstrings` (`Stats.*`). Tests: `Tests/StatsTests/` and `PixfinUITests/StatsUITests.swift`.
- **The tabs:** `Sources/AppRoot/AppFeature.swift`: `Tab`, `loadedTabs`, `tabAppeared` (a switch in the reducer and another in the analytics closure), `reprobePermissions()`, `scenePhaseChanged`, the `cloudSync(.delegate(.launchRestoreFinished))` case, and `AppView`'s `TabView`. Tab labels are `AppRoot.Tab.*` in `Sources/AppRoot/Resources/Localizable.xcstrings`. The CloudKit restore is `Sources/AppRoot/CloudSyncFeature.swift`.
- **The pill:** in `TankFeature`, `State.stats`, `Action.stats`, `statsPillTapped` with its analytics (`tankPillStatsTapped`), the sheet in the view, the foreground forward to `refreshStepsAccess` (`statsRefresh`), `stats == nil` in `isStepsConnectPromptInFront` and `isTankUncovered`, and `onStatsTap` on both tank screens; `onStatsTap` in `Sources/Tank/Views/QuickStatPillsView.swift`; the `Tank.Pill.Stats` string.
- **The plan:** `Sources/Progression/`: `StepPace.swift`, `DailyWalk.swift` (`DailyWalkGoal`, `DailyWalk`, `DailyWalkProjection`), `WalkPlanProjection.swift` and `ProgressionBudgets.swift`. The plan page is `Sources/Onboarding/OnboardingPlanScreen.swift`, with `OnboardingPlanChart`, `arrivalDay(_:locale:calendar:)`, `targetLine`, `howWeSetIt` and the `Onboarding.Plan.*` strings. Today's walk on the tank is `Sources/Tank/Views/DailyWalkView.swift`, with the status text; its ring is `SharedUI.DailyWalkRing` since part 4.
- **Shared pieces:** in `Sources/SharedUI/`, `BarChartView.swift`; `AccessibilityID.swift` (`Tab`, `Stats`, `Tank.daysPill`); `SharingService.swift` and `StatsSummaryCard.swift` (`.statsSummary`); `UITestLaunchArgument.swift` (`screenshotStats`).
- **Health:** `Sources/AppDependencies/HealthKitService.swift`: `dailySteps(from:to:)`, `monthlyAverageSteps(from:to:)`, and the DEBUG mock with its curated history (`statsStepsSeries`). Its stubs are in `Sources/AppTesting/InertServices.swift` and `UnimplementedServices.swift`, and a few test files stub it themselves.
- **Persisted slices:** `Sources/AppDependencies/SharedKeys.swift`. The UI-test reset (`resetPersistedSharedState()`) and the screenshot seeds are in `Sources/Root/AppLaunch.swift`.
- **Analytics:** `Sources/Analytics/AnalyticsModels.swift`.
- **UI tests:** `PixfinUITests/`: `PixfinUITestCase.openTab` (tabs by position when the label is not found), `StatsUITests.swift`, `ScreenshotUITests.swift`.

### Analytics

| Event                                 | Part | Properties           | When                                            |
| ------------------------------------- | ---: | -------------------- | ----------------------------------------------- |
| `$screen: progress`                   |    1 | the SDK's            | The tab loads, and every return to it           |
| `progress_viewed`                     |    1 | `is_premium`         | Beside every `$screen: progress`                |
| `progress_share_tapped`               |    1 | `is_premium`         | Share in the navigation bar                     |
| `progress_connect_health_viewed`      |    1 | `is_premium`         | The connect prompt is on screen, once per visit |
| `progress_connect_health_tapped`      |    1 | `is_premium`         | The connect prompt's Open Health                |
| `progress_steps_week_changed`         |    6 | `weeks_ago` (0 to 3) | Your steps' week picker                         |
| `progress_activity_level_info_opened` |    7 | none                 | Activity level's info button                    |

- **Retired, and never reused:** `stats_viewed`, `stats_share_tapped`, `stats_connect_health_viewed`, `stats_connect_health_tapped`, `tank_pill_days_tapped` (the Swift case `tankPillStatsTapped`) and the `stats` screen. List them where `AnalyticsModels.swift` lists the other retired ids.
- **New ids rather than renamed ones.** README keeps a wire id when what it counts is unchanged (the walk reminders kept `water_reminders_*`). This is not that: a tab is visited far more often than a sheet behind a pill, so the two histories must not be read as one.
- **None goes on the background allowlist** (`AnalyticsEventId.isDeliverableInBackground`). Each records something done on screen.
- **How to read it:** the share of people with a `tank_viewed` who also have a `progress_viewed` is the tab's reach, against the pill's 24 of 79 in the 60 days before it (*Why a Progress tab*). `progress_viewed` per active day (a day with a `tank_viewed`) is how often they come back to it.

### Not copied from the reference

- **The day streak** (`IMG_0522`) and every streak badge. Goals met counts instead (part 4).
- **Badges and the Milestones screen** (`IMG_0527` to `IMG_0529`).
- **Progress photos** (`IMG_0523`), which ask the reader to upload a picture. The companion's growth record takes its own (part 5): the tour's *"Nothing to log"*, kept.
- **Weight, BMI, calories, macros, burned against consumed, and "Next weigh-in".** Pixfin reads steps and nothing else. Activity level (part 7) keeps the BMI card's place on a scale, with gentler names.
- **The 90D · 6M · 1Y · ALL selector** on the goal chart (*Decided*).
- **Changes coloured as verdicts.** A drop is stated in secondary ink, never red.
- **The floating "+" button**, the reference's way to log a meal. There is nothing to log.

## 1. The tab: Stats becomes Progress

- **Status:** Built.
- **Reference:** `IMG_0522`'s tab bar: Home · Progress · Groups · Profile.
- **Job:** move today's Stats screen into a Progress tab, second in the tab bar, and take the Stats pill off the tank. The cards stay as they are today, minus the locks and the streak; later parts replace them.

**The target**

- Rename `Stats` to `Progress`: `Sources/Progress/`, its library product, and the test target `ProgressTests` in `Tests/ProgressTests/`, with its entry in `Tests/AllTests.xctestplan` (Conventions §13.4). Move the test sources across and leave `Tests/StatsTests/__Snapshots__/` where it is: the renamed suites record fresh baselines by hand, and the old folder is the user's to delete.
- `StatsFeature` becomes `ProgressFeature`, `StatsView` becomes `ProgressTabView`, and `StatsContent` and `StatsScreenContent` become `ProgressContent` and `ProgressScreenContent`.
- **No type may be called `ProgressView`.** The cards' loading overlays call SwiftUI's `ProgressView()`, and a type of that name in the module would shadow it.
- Rename the catalog's keys from `Stats.*` to `Progress.*` with a script that moves each entry whole, translations included. `Progress.Title` gets new text in all nine languages.
- In `Package.swift`, `Tank` stops depending on the target, and `AppRoot` and its tests start. `Progress` gains `Progression`, which part 2 needs.

**The tab**

- `AppFeature.Tab.progress`, after `.tank`; `State.progress: ProgressFeature.State`, scoped like `settings`; and a fourth `tabItem` in `AppView`: `AppRoot.Tab.Progress`, the `chart.bar` symbol (the retiring pill's glyph, which the tab bar fills as it does `fish` and `gearshape`), and `AccessibilityID.Tab.progress`.
- **Announcing.** A first visit is announced by the tab's own `.onLoad` (`$screen: progress` and `progress_viewed`), and `loadedTabs` keeps `tabAppeared` quiet for it, as it does for Gallery and Settings. On every later visit `AppFeature`'s analytics closure announces `$screen: progress`, and the reducer sends `.progress(.tabReappeared)`, which reports `progress_viewed` and nothing else: Settings' pattern (`SettingsFeature.tabReappeared`). Both `tabAppeared` switches gain `.progress`. Stats' `screenReappeared` goes, since nothing is presented over the tab any more.
- **Reloading.** A tab's `.onLoad` runs once per process, so `tabReappeared` reloads. It redraws in place: the loading states are for the first load, and a return keeps what is drawn until the new numbers land.
- **The connect prompt** is counted once per visit rather than once per presentation of the sheet: `connectPromptReported` resets on every `tabReappeared`.
- **The foreground.** `AppFeature.reprobePermissions()` sends `.progress(.refreshStepsAccess)` beside HealthSync and Settings, so a return from the Health app and the onboarding replay closing both reach the tab; until now only a presented sheet was reached, through `TankFeature`'s foreground handler. A return also reloads the tab when steps are readable, since the reader has probably walked while away.
- **Chrome.** A `NavigationStack` with a large *"Progress"* title and Share in the navigation bar. The close button, `closeTapped` and `Delegate.dismissed` go (Conventions §6.7: a tab root has no close).
- **iPad.** The card column is capped at about 720 pt and centred: the sheet was a form sheet, and a tab root spans the whole display.
- **The card stack stays as it is, with two changes:**
  - **No locks.** `LockedStatCard`, `unlocksPremium` and the `premiumGrace` slice it reads go from the feature, so every card draws. `entitlement` stays, for `is_premium`.
  - **No streak.** Personal bests loses its longest-streak and current-run rows and their footnote: `StreakRecord`, `streak(_:threshold:now:)`, `stepsStreakThreshold`, `MetricBests.streak` and the `Stats.PersonalBests.Streak*` strings. Best day, week and month stay.
- **The Days active header stays** until part 4 replaces it.

**The Tank**

- Delete `State.stats`, `Action.stats`, `statsPillTapped` and `tankPillStatsTapped`, the `.ifLet` and the sheet, `statsRefresh` in the foreground handler, `stats == nil` in `isStepsConnectPromptInFront` and `isTankUncovered`, `onStatsTap` on both screens, the `Tank.Pill.Stats` string and `AccessibilityID.Tank.daysPill`.
- The pill rows become Reminders · Sound · Share on a running tank and Sound · Share on a completed one. At 148 pt, or 134 with no reminder on, the running row fits inside the 168 pt half-row of the narrowest phone, so the single-row header comes back on every phone at the default text size (README §3.15's arithmetic). The two-row grid stays as the floor for large Dynamic Type.

**Tests**

- `AppFeature`: a first visit to the tab is quiet in `tabAppeared`; a later one announces `$screen: progress` and sends `tabReappeared`; `reprobePermissions` reaches the tab.
- `ProgressFeature`: the renamed suites; `progress_viewed` on load and on a return; a return reloading in place; the connect prompt counted once per visit; the share. The streak's tests go.
- `TankFeature`: the pill's tests go.
- UI tests. `PixfinUITestCase.openTab`'s positions move up one: Progress is 1, Gallery 2 and Settings 3. Change the calls that pass them (the 05_Gallery frame in `ScreenshotUITests`, `GalleryUITests`, `WhatsNewUITests`) and the order in `openTab`'s doc comment. Rewrite `StatsUITests.swift` in place (renaming the file is an Xcode change the user makes) so it opens the tab and checks that Share is there, that the days-active figure carries a digit, and that the connect prompt shows with Health denied; `testPremiumCardsAreNotLocked` goes with the locks. `ScreenshotUITests.testScreenshot06Stats` opens the tab instead of the pill; its name and frame change in part 9.

**Ids and strings**

- `AccessibilityID.Tab.progress` (`tab.progress`). `AccessibilityID.Stats` becomes `AccessibilityID.Progress`, with `progress.*` values; `close` and the four `*Unlock` ids go.
- `AppRoot.Tab.Progress` and `Progress.Title`. Look at the tab bar in German and Italian: Italian's three labels are already the widest in the catalogs (README Stack §3.3), and a fourth narrows every slot.

**README to fix**

- §3.0: the tab table, the paragraph's *3-tab bottom bar*, and *Why 3 tabs and not 4*, which this reverses.
- §3.15: the pill rows, the Stats pill bullet, the widths and the completed screen's row.
- §3.3: the Stats re-probe now goes through `AppFeature.reprobePermissions`.
- §3.7.3: *That is the difference from the Stats screen's streak card* (there is no streak card now).
- §3.19: the surface (a tab, not a sheet), the subscription gating, and card 4's streak.
- Stack §2.2 (the feature tree), §4.1 and §4.4 (the target), and §11 (the retired ids, and the Stats connect prompt's paragraph).

**As built**

- **Where things live.** `Sources/Progress/ProgressFeature.swift` holds the reducer and the views (`ProgressTabView` → `ProgressContent` → `ProgressScreenContent`, then `StatChartSection`, `StatBar`, `ConnectAppleHealthPrompt`, `statCardSurface()`); beside it `ActivityCalendarView.swift`, `PersonalBestsView.swift` (`PersonalBest`, `MetricBests` without a streak), `TankRecordsView.swift` and `Resources/Localizable.xcstrings`. Tests are `Tests/ProgressTests/ProgressFeatureTests.swift` and `ProgressFeatureSnapshotTests.swift`. The UI tests are the class `ProgressUITests`, in `PixfinUITests/ProgressUITests.swift` (renamed from `StatsUITests.swift` during part 3).
- **A return reads in place.** `load(_:inPlace:)` is the one load. The first load and `.reload` set every loading flag and put the calendar on this month; a return (`tabReappeared`, or `refreshStepsAccess` while steps are readable) sets none, keeps the calendar's month and moves only the window and `calendarToday`. What a return reads goes by `stepsAccess` (`refreshOnReturn`): `.unknown` nothing, `.denied` one probe (a flip reloads fully), `.unavailable` a full `.reload`, `.granted` every card in place.
- **The foreground reaches the tab whichever tab is showing**, so a readable tab behind another one reads its cards too, and reads again when the reader switches to it. Part 2's eight-day return read makes that cheap.
- **The connect prompt** is counted at the return itself when it is already up: `tabReappeared` clears the count, and the prompt is in front of someone again that moment.
- **Share carries the records for both tiers.** With `unlocksPremium` gone there was nothing to gate them on, and part 8 replaces the card.
- **Strings.** `Stats.PersonalBests.DayCount` became `Progress.TankRecords.DayCount`, since only tank records draw it now. `Stats.Premium.*` (with the already-unused `CTA`), the streak's three strings (`Streak`, `StreakFootnote.Steps`, `Current`) and `Tank.Pill.Stats` are gone. The tab and the title are *Progress* · *Fortschritt* · *Progreso* · *Progrès* · *Progressi* · *Progresso* · 進捗 · 进度 · 進度. At the tab bar's 10 pt semibold the widest labels are German *Einstellungen* (68 pt) and Italian *Impostazioni* (64 pt), measured with the Mac's system font, so four slots on a 375 pt phone should hold every language; tab-bar labels do not grow with Dynamic Type. Not yet seen on a device.
- **`Delegate` went with `dismissed`**, its only case.
- **Tests.** The snapshot variant `monthlyUnlocked` is `allCardsFilled`, and every variant pins the calendar's month and today and a value-backed roster, since every card draws in every variant now. Two Tank tests that used the Stats sheet as a sheet over the tank use the walk-reminders sheet. Tank's pill-row tests pin the three-pill widths, and a new one pins that a name over about 177 pt on a 375 pt phone steps the header down to the grid: with three pills the name's term of `HalvedPillRow.idealWidth` binds again.
- **Kept for part 9:** `UITestLaunchArgument.screenshotStats` and the `06_Stats` frame, which now opens the tab (`fallbackIndex: 1`).
- **Baselines to record:** `Tests/ProgressTests/__Snapshots__/ProgressFeatureSnapshotTests/`, new, and the Tank suites whose pill row lost a pill. `Tests/StatsTests/__Snapshots__/` is orphaned.

## 2. The plan's history

- **Status:** Built.
- **Reference:** none.
- **Job:** give the tab what it needs to talk about the plan over time, drawing nothing new: the day the plan started, the goal on any day, and one Health read that every card slices.

**The day the plan started**

- `@Shared(.planStartedOn) var planStartedOn: DayKey?` in `SharedKeys.swift`: `.fileStorage` in DEBUG and `.cloudKitMirroredFileStorage(recordName: "planStartedOn")` in RELEASE, like `lifetimeTanksStarted`. `nil` until set.
- **Set once.** `AppFeature`, on `cloudSync(.delegate(.launchRestoreFinished))`, seats today's `DayKey` if the slice is still `nil`, and nothing ever overwrites it. Waiting for the restore is what gives a reinstall its old start back instead of today, and the Settings replay never touches it.
  - A new reader: the tour ends, the app screen mounts, the restore answers, and the day they saw their plan is seated.
  - An existing reader: seated on the first launch of 3.0.0, the day they first had a plan.
- `CloudSyncFeature` restores it like the other single-value slices: fetched when empty, before `launchRestoreFinished`, whose doc lists the slices.
- `resetPersistedSharedState()` resets it (Conventions §13.5.2).
- **A date, never the number.** README §3.10 says the plan's numbers are read, shown and dropped. The start's goal is worked out again from Health for that day, by the arithmetic that set it. The cost: steps a Watch syncs late can move it a little.

**The goal on any day** (in `Progression`, pure)

- A type built from a daily series (oldest first, one entry per day) and the reader's `activity` answer, for example `WalkPlanHistory`:
  - `goal(on:)`: `DailyWalkGoal.steps(history:activity:)` over the seven days before that day. That is exactly how the tank sets today's goal (`DailyWalk.init(dailyCounts:today:calendar:activity:)`), so the tank and the tab can never show two goals for today.
  - `steps(on:)`, and `isGoalMet(on:)`: steps at or over that day's goal. Today counts from the moment it is met.
  - `goalsMet(from:through:)`, which part 4 draws.
  - An average over a window in `StepPace.averageSteps`'s reading (days with steps, at least three, rounded to the nearest hundred), for parts 6 and 7.
- `activity` comes from `@Shared(.onboardingProfile)`, read-only here.

**One read**

- Stats' four reads become one `dailySteps(from:to:)` over the ten years `allTimeWindow` already covers, kept in state, and every card slices it:
  - Weekly activity: the last seven days, as today.
  - Monthly average: worked out from the series under `monthlyAverageSteps`'s contract (a month's total over its days elapsed in the window). `monthlyAverageSteps` then has no caller, so it comes out of `HealthKitService`, the DEBUG mock, the `AppTesting` stubs and the test files that stub it.
  - Activity calendar: a month sliced from the series, so moving between months loads nothing (`calendarEffect` and `isLoadingCalendar` go).
  - Personal bests: from the series, as today.
- **Fresh without reading ten years again.** The first load reads everything. A return to the tab or to the foreground reads the last eight days again (the week today's goal is set from, and today) and merges them in, because only recent days change (a Watch syncing late). So does a step delivery (`healthSync(.delegate(.stepsUpdated))`) while the tab is selected and the app is in front. A reload that finds the day has changed reads everything again.
- **Nothing on screen changes in this part.** The snapshot test code changes with the state; the pictures should not.

**Tests**

- The history type: the goal on a day matches `DailyWalk`'s for the same data; the starter goal while fewer than three days have steps; goals met across a range, today included once met; the average.
- The merge, and the first load, a return, a step delivery and a new day; the monthly averages from the series against `monthlyAverageSteps`'s old answers for the same data.
- `AppFeature` seats the start after the restore, never before it and never twice; `CloudSyncFeature` restores it when empty and leaves it alone when not.

**README to fix**

- Stack §2.3 and §5.2.1: the `planStartedOn` slice, mirrored.
- §3.10, *HealthKit numbers ... stay on the device*: the day the plan started is stored, never its number.
- §3.19's data sources: one read.
- Conventions §13.5.2: the reset list.

**As built**

- **Where things live.** The slice is `@Shared(.planStartedOn)` in `SharedKeys.swift`. `AppFeature.seatPlanStartIfNeeded` seats it on `cloudSync(.delegate(.launchRestoreFinished))`, and `CloudSyncFeature` restores it (`restoredPlanStartedOn`), after the three older slices and before the answer. The history type is `Sources/Progression/WalkPlanHistory.swift`: `steps(on:)`, `goal(on:)`, `isGoalMet(on:)`, `goalsMet(from:through:)` and `averageSteps(from:through:)`, all over inclusive `DayKey` ranges. `DayKey` gained `Comparable` and `start(in:)` in `Models` for them.
- **The tab doesn't read `planStartedOn` yet.** Nothing draws it in this part; part 3 adds `@SharedReader(.planStartedOn)` to `ProgressFeature.State` with the first card that does.
- **The state.** `stepHistory` is the one read, and `today` is the one stored "today": `windowStart`, `windowEnd`, `weekSteps`, `monthlySteps`, `calendarSteps` and `stepsBests` are computed slices, and `planHistory` builds a `WalkPlanHistory` from the history and `@SharedReader(.onboardingProfile)`. `isLoadingSteps` is the one loading flag, so every steps card waits on it, on a locked store too, where the monthly chart, the calendar and the bests used to draw empty.
- **Which read.** `readSteps` reads everything while `isLoadingSteps` (the first load, a reload) or when `stepHistory.last?.day != today`; otherwise the last eight days, `recentWindow`, which is `DailyWalk.window(endingAt:calendar:)`. `merge(_:into:)` keeps the history before the recent read's first day and puts the read after it. Both reads share one cancel id, and a recent read only starts once a whole one has landed, so it never cancels one.
- **A new day, in place.** A return moves `today` at once, so until the whole read lands the week reads today as 0 and the calendar's today cell is blank. An empty history draws no week at all, and no months.
- **Step deliveries.** `AppFeature` sends `.progress(.stepsDelivered)` beside the tank's forward when `selectedTab == .progress` and `isInFront` (`hasBeenActive && !backgroundedSinceActive`). The tab reads only when `.granted` and not loading, with no steps check first.
- **Cost, for parts 4 and 6.** `goal(on:)` counts back seven days with the calendar, so `goalsMet` over a year-old plan is a few thousand date sums; cache it if a card draws it every render. `planHistory` rebuilds its dictionary on each access.
- **Tests.** `DayKeyTests`, `WalkPlanHistoryTests`, `ProgressFeatureTests` (now exhaustive wherever the check and the read follow each other), and new cases in `AppFeatureTests` and `CloudSyncFeatureTests`. `monthlyAverageSteps` went from `HealthKitService`, its mock, `SampleStatsHealthKitService` and every stub.
- **Baselines to record:** the snapshot variants now cut every card from one series, so `stepsLoaded` draws its week on the calendar, the monthly chart and the bests as well, and `allCardsFilled` is 400 days. Part 1's Progress baselines were never recorded, so nothing recorded changes.

## 3. Your plan and Plan progress

- **Status:** Built.
- **Reference:** `IMG_0522`'s *Current Weight* and *Weight Progress*.
- **Job:** the plan page's promise, kept: where the plan started, where it is today, where it goes and when it gets there.

**Your plan**

```
Your plan                                 ( about 25 min left )
5,300 steps a day
[===========-------------------------------------------------]
Start: 4,800                                      Target: 8,000
8,000 steps a day by Sunday, November 22, if you walk your plan.
(i) How we set it
```

- **The number** is today's goal (`goal(on: today)`), the one under the tank's steps bar.
- **The pill** is today's walk in the tank's words: *"about 25 min left"* until the goal is met, then *"Goal met"* with the check. Lift the status text and its strings out of `DailyWalkView` into `SharedUI`, so the tank and the card say it one way.
- **The bar** runs from the goal on the plan's first day to 8,000 (`WalkPlanProjection.targetSteps`), filled to today's goal, and never below the start.
- **The sentence** is the plan page's, counted from today: `WalkPlanProjection.daysToTarget(fromGoal:)` for today's goal. It moves as the reader walks, which is what the reference's *"At your goal by"* does. Lift `arrivalDay(_:locale:calendar:)` and the `Onboarding.Plan.Where.Date` and `Onboarding.Plan.Where.Reached` strings into `SharedUI`, so the plan page and the card share one formatter and one string. At 8,000 or more, it is the plan page's *"Your plan already reaches 8,000 steps a day. Keep it there."*
- **How we set it** is the plan page's disclosure, lifted with its strings (`Onboarding.Plan.HowWeSetIt*`).
- **Until the plan's start is known** (the first seconds of a first launch, before the restore answers), the bar waits; the number and the sentence don't need it.
- **Without steps** the card shows `ConnectAppleHealthPrompt` in place of its numbers, as every steps card does today.

**Plan progress**

- **Title** *"Plan progress"*, with the reference's pill: a flag and *"35% of the way"*.
- **The line:** the goal on each day from the plan's first day to today, solid; from today, the plan page's dashed rise (`WalkPlanProjection.curve(startingAt:)` for today's goal) to the day it reaches 8,000, and none once it has. The 8,000 rule is dashed and labelled. The start and today are points, the start labelled with its number.
- **The dashed rise always starts from today**, never from what the tour first promised, so the chart never draws a gap for being behind. It only shows where walking the plan from here leads.
- **Quiet axes**, like the plan page's chart: the numbers on the line itself, and dates only at the start, today and the arrival.
- **The percentage** is how far today's goal has come from the start's goal toward 8,000: (today − start) ÷ (8,000 − start), in whole percent, never below 0% or above 100%. No pill when the plan started at 8,000 or more.
- **Day one** is a single point, the dashed rise and *"0% of the way"*: the reference's own day one (`IMG_0522`: flat at 94 kg, *"0% of goal"*).
- **VoiceOver** reads the card as one element: the percentage, then the plan's sentence.

**Ids, strings, analytics**

- `progress.plan`, `progress.plan.today`, `progress.plan.how-we-set-it` and `progress.plan-progress`.
- The cards' own strings under `Progress.Plan.*` and `Progress.PlanProgress.*`; the lifted ones in `SharedUI`, carrying every translation.
- No new events.

**Tests**

- The percentage: day one, mid-plan, at 8,000, a start already past it, and a goal that fell below its start (0%).
- The cards' numbers from a seeded series and start, and the snapshot code for mid-plan, day one, at 8,000 and without steps.
- The plan page draws the same sentence and disclosure after the lift.

**README to fix**

- §3.10's plan page: its *Where it goes* sentence and its disclosure are shared with the tab.
- §3.7.3, *It is the plan onboarding and the paywall already showed*: the Progress tab keeps it.
- §3.19: the two cards.

**As built**

- **Where things live.** `Sources/Progress/ProgressPlan.swift` is the model the two cards draw: `walk` (today's steps against today's goal), `start` (the first day and its goal, `nil` until seated), `daysToTarget`, `todayIndex`, `walked` (one point a day from the start, `day` counted from it) and `rise` (the plan page's curve from today's goal, moved to `todayIndex`), with `percentOfTheWay`, `barFraction` and `arrivalIndex`. `Sources/Progress/PlanCardsView.swift` holds `YourPlanCard`, `PlanProgressCard`, `PlanProgressChart`, `PlanPill` and `PlanBar`. The state gained `@SharedReader(.planStartedOn)`, `showsHowWeSetIt` (a binding, not tracked, as on the plan page), and the computed `plan` and `planCards` (`ProgressFeature.PlanCards`: `.connectPrompt`, `.waiting`, `.plan`). `ProgressScreenContent.body` works the plan out once and hands it to both cards. `statCardSurface()` is internal now, for the new file.
- **In `Progression`.** `WalkPlanProjection.percentOfTheWay(fromGoal:toGoal:)`, rounded down so 100% means arrived, held between 0 and 100, and `nil` for a start at 8,000 or more; `fractionOfTheWay(fromGoal:toGoal:)`, the bar's unrounded share, `1` for such a start. `WalkPlanHistory.goals(from:through:)` is the line: `goal(on:)` for every day of a range in one pass, the week sliding a day at a time, so a year-old plan costs a few hundred date sums rather than a few thousand.
- **The lift.** `Sources/SharedUI/WalkPlanWords.swift`: `WalkPlanWords.targetLine(target:daysToTarget:from:locale:calendar:timeZone:)`, `arrival(daysToTarget:from:calendar:)` and `arrivalDay(_:locale:calendar:)`, and `WalkPlanHowWeSetIt`, whose `Ink` is `.overWater` on the plan page and `.plain` on the card. `Sources/SharedUI/DailyWalkStatusText.swift` is the time left and "Goal met", which the tank and the pill both draw. Both files are `#if os(iOS)`. SharedUI links no `Progression`, so the callers pass the numbers in (`WalkPlanProjection.targetSteps`, `StepPace.windowDays`, `DailyWalk.minutesLeft`). The strings were renamed as they moved, every translation whole, and their comments now name both screens: `Onboarding.Plan.Where.Date` and `.Reached` became `WalkPlan.Target.Date` and `.Reached`, `Onboarding.Plan.HowWeSetIt*` became `WalkPlan.HowWeSetIt*`, and `Tank.Walk.GoalMet` and `.TimeLeft` became `DailyWalk.GoalMet` and `.TimeLeft`. The plan page and the tank draw exactly what they drew.
- **Titles inside the cards**, as in the reference and this section's sketch: Your plan's is a small grey label over its big number (*Current Weight*), Plan progress's a card title (*Weight Progress*). The cards below keep their section titles above the card, so the tab mixes the two until their parts replace them; the calendar, the bests and the records are the ones left to settle when the work is done.
- **Your plan.** The number is drawn large inside its phrase (`Progress.Plan.Goal %@`), so the words keep their own order in every language. *Start* and *Target* are a pair of labels with the numbers in bold, and the two read as the ends of one course (Partenza / Traguardo, Início / Chegada, スタート / ゴール) with the target's word never the one "Goal met" uses on the same card; German's *Endziel* against *Ziel erreicht* is the nearest, and its *End-* is what marks the plan's destination. Plan progress's pill states a position rather than an achievement, so day one's 0% reads as a starting point (*0 % des Weges*, *0%地点*). A start at 8,000 or more draws a full bar under "Start: 10,300 · Target: 8,000".
- **Plan progress.** The x axis is days from the plan's first day, not dates, so DST never moves a point; the dates at the start, today and the arrival are `AxisValueLabel`s with `.greedy(priority:)`, today's kept first, then the start's, then the arrival's, which the sentence names anyway, and the first runs right from its point and the last left. The start's number sits below its point, above it for a start over the rule; the rule's label moves under the rule when the line ends on or over it with no rise left.
- **Waiting.** While the read is on its way (or before it is asked for), Your plan's numbers are redacted under a spinner and Plan progress draws a first day's chart, dimmed, under one. With the read in but the start not yet seated, Your plan draws its number, pill and sentence over an empty track with no *Start* label, and Plan progress waits as it does for the read.
- **VoiceOver.** Your plan is a container read title, goal, pill, then the bar's two labels, the sentence and *How we set it* (sort priorities). Plan progress is one header element, its title, the percentage and the plan's sentence; `progress.plan-progress` is on it only once the plan draws, never on the prompt, whose button keeps its own id. `progress.plan` is on the goal rather than the card, which holds two controls an id on it would land on.
- **Tests.** `WalkPlanProjectionTests` (the percentage and the fraction), `WalkPlanHistoryTests` (goals over a range against `goal(on:)`), `WalkPlanWordsTests` in `SharedUITests` (the arrival day, `arrivalDay`'s test moved from `OnboardingFeatureTests`, and the moved strings in all nine languages), `OnboardingFeatureTests.planTargetDayIsTheSharedSentences`, the plan tests in `ProgressFeatureTests` (a seeded series, day one, at 8,000, a start past it, a goal below its start, a start not yet known, a start after today, what the cards draw, *How we set it* untracked), and `ProgressUITests.testProgressShowsThePlan`.
- **Catalog.** Progress's `Day`, `Floor`, `Plan`, `Steps` and `Target` are the chart's plottable labels, seeded empty so the next build does not add them.
- **Baselines to record:** every Progress variant now draws the two cards: `stepsLoaded` and `reduceMotionOn` on the plan's first day, `stepsAllZero` before its start is seated, `allCardsFilled` mid-plan (its `longHistory` reshaped for a plan six weeks old, its peak moved to four months back), and the new `planAtTarget` at 8,000 with *How we set it* open. The Onboarding plan page and the Tank baselines should not change.
- **For part 4.** `goalsMet(from:through:)` still asks `isGoalMet(on:)` day by day; `goals(from:through:)` beside `steps(on:)` counts it in one pass. `DailyWalkRing` is still private to `DailyWalkView.swift`.
- **For part 9.** The `06_Stats` frame now draws the two cards over the curated week, whose goal today is 9,200 and whose plan starts the day of the capture: a plan already past 8,000, "Start: 9,200 · Target: 8,000" over a full bar and no pill on Plan progress. Reshaping that history and seeding the start six weeks back is part 9's. `ProgressUITests.testProgressShowsThePlan` launches with `screenshotStats` (`openProgress(readableSteps:)`) because a seeded tank alone leaves the HealthKit mock at no steps, which reads as no access; if part 9 renames the flag, rename it there too.

## 4. Goals met

- **Status:** Built.
- **Reference:** `IMG_0522`'s *Day Streak*: the flame, the count and the week's dots.
- **Job:** count every day the reader walked their plan and show this week, with nothing to lose.

- **At the top of the tab**, full width, in place of the Days active header. Days active stays on the Gallery's header (README §3.9).
- **The count:** *"12 goals met"*, the number inside a plural string (`Progress.GoalsMet %lld`), from `goalsMet(from: planStartedOn, through: today)`. Before the first one it reads *"Walk your plan today and it counts here."* rather than a zero.
- **The line under it:** *"Every day you walk your plan counts, and none are ever lost."*, the tour's promise said once more.
- **This week:** seven columns in the locale's week, each a weekday initial over a ring. The ring is the tank's today's-walk ring (`DailyWalkRing`, lifted into `SharedUI`): partial for a day short of its goal, the check for a met one, today as far as it has got, and an empty track for the days to come and for days before the plan started. No red, no cross, and nothing called missed.
- **The Activity calendar** marks the days a goal was met, from the plan's first day on.
- **VoiceOver:** the count, then each day in words: *"Monday, goal met"*, *"Tuesday, 60 percent of the goal"*, *"Friday, still to come"*.
- **Ids:** `progress.goals-met`; the days-active id goes.
- **Tests:** the count over a week and over months; today counting once met; days before the start; a week that starts on Monday and one that starts on Sunday; the snapshot code. `ProgressUITests.swift`'s days-active test asserts the goals-met card instead.
- **README to fix:** §3.19's card 0; §3.9's mention of *the Stats screen's copy of the days-active count*.

**As built**

- **Where things live.** `Sources/Progress/ProgressGoalsMet.swift` is the model: `count`, and `week`, seven `Day`s (`.met`, `.partway(Double)`, `.toCome`, `.beforePlan`, and `isToday`), from `week(of:calendar:)`, which counts back from today to the calendar's `firstWeekday`; `placeholder(today:calendar:)` is its waiting shape. `Sources/Progress/GoalsMetCard.swift` draws it. The state gained `goalsMet` (`nil` until the plan's first day is known) and `calendarGoalsMet`, each also a method taking a `WalkPlanHistory`, and so did `plan`: `ProgressScreenContent.body` builds the history once and draws Goals met, the two plan cards and the calendar's checks from it. The calendar's are `ProgressFeature.goalsMet(inMonthStarting:of:from:through:)`. `@Shared(.daysActive)`, the header, `Progress.DaysActive %lld` and `AccessibilityID.Progress.daysActive` are gone from the tab.
- **In `Progression`.** `WalkPlanHistory.daysMeetingGoal(from:through:)` is one pass over `goals(from:through:)`, and `goalsMet(from:through:)` counts it.
- **The ring** is `SharedUI.DailyWalkRing(fraction:isMet:ground:diameter:)`: `Ground.overWater(isBright:)` for the tank, `.plain` (a `secondarySystemFill` track) for the card, 28 pt there, its stroke thickening with its size. **One change reaches the tank**: the arc's sliver floor now applies only above nothing walked, as the steps bar's does, so the tank's ring at 0 steps is an empty track where it drew a sliver. The week needs empty tracks, and a sliver at 0 claims steps nobody took. The tank's baselines draw 2,900 and 5,200 steps, so none changes.
- **The card's states** follow `planCards`: the Connect prompt alone, with no title over it (the count is the card's heading, and there is none to state); and while the read or the plan's first day is on its way, the placeholder week of empty tracks, redacted and dimmed under a spinner. `progress.goals-met` is on the heading, and only while the card draws the reader's goals.
- **Its look.** The count is `.title` bold, as the days-active figure was; the sentence before the first is `.title3` semibold. No icon: the reference's flame is its streak, and the rings carry the colour. Initials are `veryShortStandaloneWeekdaySymbols` in the environment's locale, today's bold. The week follows the process calendar's first weekday, so snapshot baselines start on the recording machine's, as the activity calendar's do.
- **The days.** A past day with no steps is `.partway(0)`: an empty track, read as "0% of the goal". A day before the plan that met its own goal is drawn and read as before the plan, and not counted. VoiceOver reads each day as one element (`Progress.GoalsMet.Day.*`, today's name through `.Today`), the percentage rounded down so a day a few steps short is never all of the way.
- **The calendar** checks met days from the plan's first day on, beside the day's number (`GoalMetMark`), names the check in its legend once one is on show, and says "Goal met" in the cell's label: `DailyWalk.GoalMet`, through `DailyWalkStatusText.goalMetText` and `goalMetWords`, one string for the tank, Your plan's pill and the calendar.
- **Strings.** `Progress.GoalsMet %lld` (Japanese and Chinese put the words first: 目標達成 12日, 目标达成 12 天), `.None`, `.Line`, and the five `.Day.*` lines. "Walk your plan" takes the plan page's words in every language (*deinem Plan folgen*, *seguir tu plan*, プランどおりに歩く, 按计划走 / 照計畫走). German's line keeps its spaced dash. A separate review pass found nothing to change.
- **Tests.** `ProgressGoalsMetTests`, new (weeks from Monday and from Sunday, one across a month's end, every status, today once met, a plan started today or after it, a plan weeks old, the placeholder); `WalkPlanHistoryTests.goalsMetOverAWeekAndOverMonths` (the one pass against `isGoalMet(on:)` over a week, three months and 120 days, and a count that only goes up); the Goals met and calendar tests in `ProgressFeatureTests`; `DailyWalkRingTests` in `SharedUITests`; and `ProgressUITests.testProgressShowsGoalsMet` in place of the days-active test, on the curated week whose today is met.
- **Baselines to record:** every Progress variant opens on Goals met. `stepsLoaded` has none yet (the sentence); `reduceMotionOn` now meets today's goal, so it carries the singular; `allCardsFilled` has eleven, with May's met days checked on the calendar; `planAtTarget` twelve; `stepsAllZero` and `loading` wait; `connectPrompt` draws one prompt more.
- **For parts 6 and 8.** The ring's green is `Color.green`, for Your steps' met bars. The share card's count and week are `ProgressGoalsMet`'s.
- **README.** Besides §3.19's card 0 and §3.9's two mentions, the sentences this made false: §3.0's tab table, §3.7.1's lifetime counters and §3.15's pill captions.

## 5. Your companion

- **Status:** Built.
- **Reference:** `IMG_0523`'s *Progress Photos*: *"Want to add a photo to track your progress?"*
- **Job:** show what the walking bought: the running tank's creature at every stage it has reached, and the day it got there.

- **The card:** the creature's name, with its species and today's stage under it, then its ladder as a row of stage sprites. A reached stage is in colour with its day under it (*"Sep 20"*); today's stage is marked; the next one is faded, with *"by Thursday"* under it when `DailyWalkProjection` names a day; later stages are faded with nothing under them. A ladder too long for the width scrolls sideways (the snowflake moray and the giant salamander have seven stages). The sprites wear the creature's colour morph (`Species.uiImage(_:variant:)` with `.stage`).
- **The days** are a pure function in `Progression`. Stage one is the tank's first day. Each later stage is the first day on which the tank's steps since `startedAt` reached that stage's line, taking the lines the bar crosses (`ProgressionBudgets` and `growthSegmentsPerBar`).
- **The read:** add `dailySteps(since:to:)` to `HealthKitService` (live, the DEBUG mock and the `AppTesting` stubs): buckets are calendar days, anchored at the start of the tank's first day, but only samples from `startedAt` on are counted, so the first day holds only what the tank saw. The tab reads it again whenever it reloads, and reads `@Shared(.currentTank)` and `@Shared(.currentLifetimeSteps)` for the projection.
- **A completed tank**, waiting for *"Start a new tank"*: every stage dated, and *"{name} grew up in 6 days"*, the completed screen's own number of days.
- **No tank** (the Home tab is on the theme step): no card.
- **Not tappable.** The tank is one tab away, and this card is a record.
- **The name is the reader's own text,** so nothing after it may agree with it (§0), which rules out anything like *"is all grown up"* in the gendered languages.
- **Ids:** `progress.companion`.
- **Tests:** the stage days (a line crossed mid-day, two stages on one day, a count that came back down, a completed tank); the read's partial first day in the mock; the snapshot code for a running tank, a completed one and a creature wearing a morph.
- **README to fix:** §3.19; §6's backlog item 11, the *Growth-record timeline*, which this ships.

**As built**

- **Where things live.** `Sources/Progression/StageDays.swift` is the pure function: `days`, one `DayKey?` a stage, and `currentIndex`. `Sources/Progress/ProgressCompanion.swift` is the card's model: `stages`, each `.reached(DayKey?)`, `.next(daysFromToday:)` or `.later` with `isCurrent`, and `daysToGrowUp` for a completed tank. `Sources/Progress/CompanionCard.swift` draws it, after Plan progress. The state gained `@SharedReader(.currentTank)`, `@SharedReader(.currentLifetimeSteps) lifetimeSteps`, `companionSteps` (the days and the tank they were read for), `companion` / `companion(from:)` and `companionCards`; the action `companionStepsLoaded(tankID:_:)`.
- **The read.** Live, `dailySteps(since:to:)` is one `HKStatisticsCollectionQuery` sharing `dailyStepCounts(samplesFrom:firstDay:to:)` with `dailySteps(from:to:)`, on `cumulativeSteps(since:)`'s predicate, so the days add up to the tank's count. The protocol has a default worked out from `dailySteps(from:to:)` and two `cumulativeSteps(since:)`, so the test files' own stubs needed nothing; the `AppTesting` stubs implement it. The DEBUG mock's one total is already the tank's, so it cuts nothing; its curated history cuts the first day to the share of it after the start (`statsStepsSeries(since:to:calendar:)`).
- **A second read, beside the one.** `readSteps` is `readHistory` merged with `readCompanion` (its own cancel id), so the tank's days are read whole whenever the tab reads its steps: a load, a return, a reload, a delivery in front. `companionWindow(for:now:)` runs from `startedAt` to the start of the day after today, or after the day a completed tank completed. A failed read of them is classified as a failed history read is, in the same `case`: a denial puts the prompt up, a locked store waits.
- **Today's stage is the tank's live count's**, and the days only date it: `StageDays` stops at that stage, so the card is never a stage ahead of the tank or behind it; a stage the count has reached and the days have not is dated today. A completed tank reaches every stage its bar reaches, any the days cannot date go on its completion day, and days after it date nothing. Samples gone from Health leave the stages above them undated, as the creature follows them down.
- **The completed screen's own number of days**: the archived record's `daysToComplete` when the gallery holds it, else `TankDayCounter`, which moved from `Tank` to `Models` so both screens count with one function.
- **The captions are the card's own strings** (`Progress.Companion.Next.*`), in sentence case, rather than a lift of the tank's `Tank.Walk.When.*`: those are shaped for a slot inside a sentence (Japanese 今日のうちに, 明日には), and a label under a picture is not that sentence.
- **The ladder.** 44 pt discs on a 2 pt line, in the tint as far as today's stage and `systemFill` beyond. `ViewThatFits` spreads columns of at least 48 pt, whose ideal width is that minimum so a long caption wraps rather than scrolling the row; past that it scrolls at 64 pt columns, opened on today's stage: six stages fit a 375 pt phone, seven scroll. A reached stage in colour, the rest at 0.3, today's ringed in the accent with its date in semibold. VoiceOver reads a stage a line (`Progress.Companion.Stage.*`).
- **Its states.** The header (the name, with `progress.companion`, and species · today's stage) always draws. Without steps the Connect prompt is under it. While the history, or the tank's own days, are on their way - and for days read for a tank started since - the ladder waits, dimmed under a spinner, with a blank line for every caption so the card keeps its height; no day is drawn there, since the next stage's would come from a walk not yet read. No tank, no card.
- **Strings.** Twelve keys: `Progress.Companion.Title`, `.SpeciesStage`, `.GrewUp` with `.GrewUp.Days` (a plural, the preposition inside it), `.Next.Today`, `.Next.Tomorrow`, `.Next.Weekday`, and `.Stage.Reached`, `.Current`, `.Next`, `.NextBy`, `.Later`, whose participles agree with a noun the string supplies (*etapa alcanzada*, *stade atteint*, *fase raggiunta*), never with the stage or the creature. The separate review pass changed one thing: Italian's two dated VoiceOver lines read *raggiunta il giorno 8 settembre*, since *il* before a bare day number is wrong on the 1st, 8th and 11th (*l'8 settembre*). It also measured the captions: Portuguese *Até segunda-feira* is about 94 pt at the caption's size, twice a six-stage column, so captions wrap to three lines before they shrink; Japanese *木曜日までに* can leave *に* on a line of its own, which stays (*まで* alone means "until"); and the piranha's Japanese line reads *ピラニア・ナッテリー・幼体*, the species' own *・* beside the separator, as `Species.NameWithScientific` already does.
- **Tests.** `StageDaysTests` (ProgressionTests), `DailyStepsSinceTests` (AppDependenciesTests: the mock's cut first day and the protocol default's), the Your companion section of `ProgressFeatureTests` (the reads on a load, a return and a delivery, the window, both failures, what the card draws, a seeded tank, a projection too far out, a completed tank with and without its record, days of another tank), and `ProgressUITests.testProgressShowsTheCompanion`.
- **Baselines to record:** every Progress variant but `stepsAllZero` now draws the card. `stepsLoaded`: a first goldfish, the hatchling ringed on May 18 and the fry *Today*; `reduceMotionOn`: a marble betta, the juvenile reached today and the sub-adult *By Thursday*; `allCardsFilled`: a third clownfish on its sub-adult, grown up *Tomorrow*; `planAtTarget`: a completed angelfish, every stage dated, *"Seraph grew up in 7 days."*, and its record now in Tank records; `connectPrompt` the header over the prompt; `loading` the waiting ladder.
- **For part 8.** The share card's companion at today's stage is `ProgressCompanion.currentStage`, drawn in its `variantID`.
- **For part 9.** `screenshotStats`' goldfish (tank #15, 9,500 steps, started six days back) is still a hatchling by its count, so against the curated history the card shows the hatchling on its first day and the fry *Tomorrow*; reshaping that history is what gives it dated stages.

## 6. Your steps and Changes

- **Status:** Built.
- **Reference:** `IMG_0524`'s *Daily Average Calories* and *Weekly Energy*; `IMG_0523`'s *Weight Changes* and `IMG_0525`'s *Expenditure Changes*.
- **Job:** replace Weekly activity and Monthly average with the week's walking against its goals, and with how the reader's walking has changed.

**Your steps**

- **The number:** the week's daily average, in `StepPace`'s reading: the week's days with steps, leaving out today while it is still going. On the week's first day it is today's steps so far, and says so.
- **The bars:** the week in the locale's order, each day's steps with that day's goal as a short tick, from the plan's first day on. A met day takes the green of the tank's ring, and the others a neutral tint.
- **The week picker:** *This week* · *Last week* · *2 weeks ago* · *3 weeks ago*, the reference's segmented control.
- `BarChartView` gains an optional goal per item and a met style; the Gallery's per-tank breakdown passes neither.
- The *Total ÷ 7 days = Avg* line goes.

**Changes**

- **Rows:** 7 days · 30 days · 90 days · Since your plan started. Each row has a small decorative line of the period, the average a day over those whole days against the same number of days before them, the difference (*"+640 a day"*), and an arrow with *Up*, *Down* or *No change*.
- **The averages** are `StepPace`'s (days with steps, rounded to the nearest hundred). A period with fewer than three days with steps hides its row, and the card hides when no row is left.
- **Since your plan started:** the last seven whole days against the seven days before the plan's first day, which is the week the plan was set from. Shown once the plan is seven days old.
- **Colour:** *Up* in the ring's green; *Down* and *No change* in secondary ink.

**What goes**

- The Monthly average card, its `Progress.Monthly.*` strings (`Stats.Monthly.*` before part 1's rename), and part 2's monthly working.
- The Weekly activity card and its strings.

**Ids and analytics**

- `progress.steps`, `progress.steps.week-picker` and `progress.changes`.
- `progress_steps_week_changed { weeks_ago }`.

**Tests**

- The week in both week orders; the averages, with today left out; each change row, a hidden row, and the since-start row appearing on day seven; the week picker's analytics; the snapshot code.

**README to fix**

- §3.19: the two cards take the place of Weekly activity and Monthly average, and *Rendering* gains `BarChartView`'s goal tick.
- §4's premium list: *monthly averages* is no longer one of the advanced stats.

**As built**

- **Where things live.** `Sources/Progress/ProgressSteps.swift` is Your steps' model: `days`, seven `Day`s (`steps`, `goal`, `isToday`, `isToCome`, `isMet`), and `headline` (`.dailyAverage`, `.todaySoFar`, `.noSteps`), with `weeksShown` (4) and `clamped(weeksAgo:)`. `Sources/Progress/ProgressChanges.swift` is Changes': `rows`, each a `Row` (`period` `.days(n)` or `.sincePlanStarted`, `recentAverage`, `earlierAverage`, `difference`, `direction`). `Sources/Progress/StepsCardsView.swift` draws both: `YourStepsCard`, `ChangesCard`, `ChangeGlyph` and `ChangeCurve`. The state gained `stepsWeeksAgo` and `steps` / `changes` (each also a method taking a `WalkPlanHistory`, drawn from the body's one build); the action `stepsWeekPicked(Int)`. `Models` gained `DayKey.adding(days:in:)`, and `Progression` `StepPace.averageSteps(dailyCounts:atLeast:)`, the same reading with a lower floor.
- **The week is picked from a menu, not four segments.** Measured with the Mac's system font at 13 pt semibold, English "2 weeks ago" is 78 pt and Italian "Questa settimana" 111 pt, against about 60 pt a segment in the 311 pt card of a 375 pt phone: only Japanese and Chinese fit. A stock `Picker` in `.menu` style sits at the card's top right, where the plan cards put their pills, and names the week on show. It is bound with `$store.stepsWeeksAgo.sending(\.stepsWeekPicked)`, so the action carries the week and the analytics closure, which runs before the reducer, can report where it lands and stay quiet on a pick of the week already on show. A first load puts it back on this week, as the calendar goes back to this month; a return keeps it.
- **The number.** `StepPace`'s reading of the week's finished days with steps, from the first one on (`atLeast: 1`): an average of the days walked is what they were, where the floor of three exists for setting a plan. Until one of this week's finished days has steps - on its first day, always - it is today's steps so far, which is the spec's first-day rule carried to a week whose earlier days recorded nothing. A past week with no steps says "No steps recorded". The number sits large inside its phrase, "steps a day on average", worded so it cannot be read as Your plan's goal above it.
- **The bars.** `BarChartItem` gained `goal` (drawn as a `RectangleMark` tick, 80% of the band wide and 2 pt tall, primary at 60%) and `isMet`; `BarChartView` gained `Coloring`: `.tint`, the default, draws exactly as before, which is the Gallery's breakdown, and `.goals` draws a met bar in `Color.green` and the rest in `Color.secondary` at 40%, at half the band's width so the tick reads across. A bar short of its goal carries its value over the tick rather than into it (`labelSitsOnBar`). The chart asks for 40 pt columns, since at the default 48 seven days scrolled in the narrowest card, as the old weekly chart did by 25 pt. Days to come have no bar and no tick, and a day before the plan a grey bar with no tick.
- **VoiceOver.** The chart is one element: "Steps each day", then its days in words, joined by `Progress.YourSteps.Day.Join` and leaving out the days to come ("Monday, 7,910 steps, goal met. Tuesday, today, 4,300 of 6,700 steps"). Each row of Changes is one element ("7 days, Up, +600 a day"), carried by the row's middle cell, since a `Grid` row cannot be combined.
- **Changes.** A `Grid` of the little line, the period over its change, and the direction, so the lines and the arrows align down the card; at the accessibility text sizes each row stacks instead. The period and its change stack even at the default size: "Since your plan started" beside a change and a direction fits the narrowest phone only in Japanese and Chinese. The line is decoration, an eased curve between two levels by direction, never the period's own days, which could zigzag against the words. The change is always signed: "+0 a day" beside No change, where a bare "0 a day" could read as no walking. The since-start row needs `today` at least seven days past the plan's first day. The card is drawn only over the plan and with a row: not while the tab waits, and not with the prompt up, which Your steps carries.
- **What went.** The Weekly activity and Monthly average cards, `StatChartSection`, `StatBar` (Personal bests and Tank records use `DayKey.start(in:)` for its date helper), `monthlyAverages(of:through:)`, `MonthAverage` in `Models`, and six strings: `Progress.Weekly.Title`, `Progress.Monthly.Avg`, `.Empty` and `.Title`, `Progress.SummaryLine` and `Progress.DateRange`. `Progress.Steps.Title` stays, since Personal bests and the calendar name the measure with it.
- **Kept for part 8.** `weekSteps`, `windowStart` and `windowEnd` are the share card's rolling seven days now, and go with it. `ProgressChanges.sincePlanStarted` is the row the card's *"+1,200 steps a day since I started"* reads.
- **Strings.** Twenty-two keys: `Progress.YourSteps.Title`, `.Average`, `.TodaySoFar`, `.NoSteps`, `.Week`, `.Week.This`, `.Week.Last`, `.Week.Ago` (a plural), `.Chart`, `.Day.Met`, `.Day.OfGoal`, `.Day.Steps` and `.Day.Join`, and `Progress.Changes.Title`, `.Line`, `.Days` (a plural), `.SincePlanStarted`, `.PerDay`, `.Up`, `.Down`, `.NoChange` and `.Row`. A day to come and today's name reuse `Progress.GoalsMet.Day.ToCome` and `.Today`. The titles are *Your steps* · *Deine Schritte* · *Tus pasos* · *Vos pas* · *I tuoi passi* · *Seus passos* · あなたの歩数 · 你的步数 · 你的步數, and *Changes* · *Entwicklung* · *Evolución* · *Évolution* · *Andamento* · *Evolução* · 変化 · 变化 · 變化. The separate review pass changed twelve values in seven of the nine catalogs. Japanese *今日はここまで* is the stock "that's all for today", so today's steps so far read as a finished day: now *今日はこれまでに*. *1日+600歩* parsed as "one day plus 600 steps": now *1日あたり*. The chart's VoiceOver name read as a negation in French (*Pas de…*) and as "everyday steps" in Spanish, Italian and Portuguese. Spanish says *media*, as the plan's *How we set it* does, rather than *promedio*. The Japanese partway day names its goal (*目標…歩中…歩*, the tank's own pattern), and Changes' line drops a literary 日々 and a chatty 日子.
- **Tests.** `ProgressStepsTests` and `ProgressChangesTests`, new in ProgressTests; `BarChartItemTests` in SharedUITests; `DayKeyTests.addingCountsCalendarDays`; `StepPaceTests.averageStepsWithALowerFloor`; in `ProgressFeatureTests` the week menu's four tests, `changesFromTheOneRead`, and `everyCardSlicesTheOneRead` on the new cards, with the monthly tests gone; and `ProgressUITests.testProgressShowsYourStepsAndChanges`.
- **Baselines to record:** every Progress variant draws Your steps where Weekly activity and Monthly average were. `allCardsFilled` draws Changes with all four rows (7 days down 400 a day, 30 days up 1,800, 90 days up 600, since the plan started up 1,800 from 4,500), and `planAtTarget` shows last week, every day under its tick, with a row of no change (7 days) and since the plan started up 2,400; the rest have too little history for Changes. The Gallery's breakdown baselines should not change.
- **For part 7.** The last 30 whole days' average is `WalkPlanHistory.averageSteps(from:through:)` from `today.adding(days: -30, in:)` through yesterday, as Changes' 30-day row reads it.
- **For part 9.** With the plan started on the day of the capture, the `06_Stats` frame's Your steps carries a tick on today alone, and Changes has its 7, 30 and 90-day rows from the curated history; seeding the start six weeks back gives it goals through the week and a since-start row.

## 7. Activity level

- **Status:** Built.
- **Reference:** `IMG_0526`, *Your BMI*: the number, *"Your weight is Overweight"*, a four-colour scale with a marker, and a legend.
- **Job:** place the reader's walking on a scale people know, leading with where the plan takes them rather than where they are.

- **The bands** are Tudor-Locke and Bassett's (*How many steps/day are enough?*, Sports Medicine, 2004): under 5,000 · 5,000 to 7,499 · 7,500 to 9,999 · 10,000 to 12,499 · 12,500 and over.
- **The names are Pixfin's**, gentler than the paper's *sedentary*, *low active*, *somewhat active*, *active* and *highly active*: *Getting started* · *Light activity* · *Moderate activity* · *High activity* · *Very high activity*.
  - **Each name describes the activity, not the reader.** The reader's gender is unknown, and an adjective about them would have to agree with it (§0): *moderate activity* translates without agreeing with anyone, and *moderately active* does not.
- **The reader's number** is the last 30 whole days' average, in `StepPace`'s reading. With fewer than three days with steps, no card.
- **The headline leads with the plan:** *"Your plan takes you to moderate activity"* when the plan's band is higher than the reader's, and *"Your plan keeps you at high activity"* when it is not. The plan's band is 8,000's, or today's goal's when that is higher.
- **The second line is where they are:** *"Your last 30 days: 5,200 steps a day, light activity."*
- **The scale:** five equal segments in one hue that deepens from left to right, from five new colorsets (`Progress.Band.1` to `Progress.Band.5`, with Light and Dark variants, in an asset catalog in the target's `Resources`; no colour literal in code), with a *You* marker and a *Your plan* marker. A legend names each band and its range.
- **The info button** (`info.circle`) opens a short sheet: the bands and their ranges, the source, and that the names are Pixfin's.
- **Never on an event.** The band is a Health-derived measurement of the reader.
- **Ids and analytics:** `progress.activity-level` and `progress.activity-level.info`; `progress_activity_level_info_opened`.
- **Tests:** every band's edges (4,999 and 5,000, 7,499 and 7,500, and so on); both headlines; a plan goal over 8,000; too few days; the snapshot code in both appearances.
- **README to fix:** §3.19.

**As built**

- **Where things live.** `Sources/Progress/ProgressActivityLevel.swift` is the model: `Band` (the paper's `thresholds`, `lowerBound`, `upperBound`, `openBandSpan` and `init(steps:)`), `Headline`, `ScalePoint`, `yourSteps` and `planSteps` with their bands, `init?(history:today:)`, and the scale's arithmetic, `scalePoint(of:)`, `scalePosition(of:)` and `offset(of:width:spacing:)`. `Sources/Progress/ActivityLevelCard.swift` draws it: `ActivityLevelCard`, `ActivityLevelScale`, `ScaleMarkerLayout`, `ScalePointer`, `ActivityLevelLegend` with `ActivityLevelBandRow` (on the card and on the sheet), the band's `color`, `name` and `range`, and `ActivityLevelInfoSheet`. The colorsets are the target's first asset catalog, `Sources/Progress/Resources/Assets.xcassets`. The state gained `showsActivityLevelInfo` and `activityLevel` / `activityLevel(from:)`, drawn from the body's one build of the history after Changes; the action `activityLevelInfoTapped`; `ProgressContent` presents the sheet.
- **A third headline, "You're ahead of your plan".** When the reader's band is above the plan's (a slower week under a month walked high, since the goal is set from the week), both of this section's headlines are false. *"Keeps you at"* the reader's band names a band the plan's own number, on Your plan above, is not in, and *"keeps you at"* the plan's band names one the reader is not in. So the card says they are ahead of it, and both pointers always draw where their numbers are.
- **The plan's band is never below moderate**, since 8,000 is moderate activity, so the headlines need sentences for moderate, high and very high only: seven in all. `ProgressActivityLevelTests.planBandIsModerateAtLeast` pins `Band(steps: 8,000)`, so a change to the target fails there first.
- **The scale.** Five segments 3 pt apart and 10 pt tall, the outer ends rounded. The pointers sit outside the bar, You above it in the primary ink and Your plan below in the secondary, so neither ever covers the other and neither needs a halo on a deep segment. Each label is held inside the scale's width near an end (`ScaleMarkerLayout`), and a pointer at an end sits on the rounded cap. Offsets are counted on the segments, so a band's first step points at its segment's start, never into a gap. The last band's segment spans 2,500 like the three below it, and a number past 15,000 sits at the end.
- **The colours** are one blue (OKLCH hue 256), pale to deep in both appearances, the direction the activity calendar's shades run: Light #B4D2FA, #88B5F2, #5C98E8, #357BD5, #1C5FB0; Dark #CDE0F9, #9FC5F9, #73ABF7, #4992F2, #1478E9. The palest is 1.39:1 against a light card, faint but visible, and the deepest dark one 3.29:1; no text sits on a segment. Not yet seen on a device.
- **The legend** is an adaptive grid of columns at least 120 pt wide: two on a phone, all five across an iPad's column, and one at the accessibility text sizes. The sheet draws the same rows, one a line, at body size.
- **The info button** is a 44 pt square around the glyph, pulled into the card's padding so the header is no taller than its title. The sheet is store-less, like the widget how-to Settings presents, at the medium and large detents, and explains both pointers as well as the bands and the paper.
- **Strings.** Thirty-one keys: the title, the info button's label, seven headlines, a line and a name for each band (`Progress.ActivityLevel.Recent.*`, `.Band.*`), three ranges, the two pointers, the scale read aloud, and the sheet's six. Every headline and line is a sentence of its own, so each language declines the band as it needs (German *zu moderater Aktivität*). German's first band is *Einstieg*, since *Erste Schritte* would echo *Schritte am Tag* in its line; the Chinese bands are the 活跃 series in 「」 within sentences, and the titles 活动水平 and 活動程度. The separate review pass changed 27 values in six catalogs. The first band became *Punto de partida*, *Point de départ*, *Punto di partenza* and *Ponto de partida*, since each "first steps" idiom echoed the word for steps in its line (French *pas par jour, premiers pas*, where *pas* is also the negation). Very high became 极为活跃 / 極為活躍, since 非常 did not read as above 高度. The Japanese headlines reach and keep のレベル, and the Japanese plan line reads *1日%@歩と今日の目標のうち*. French keeps with *vous maintenez une activité* (*maintenir en activité* is keeping someone in work) and cites *une synthèse*, since *une revue* is first a journal.
- **Ids.** `progress.activity-level` is on the headline and `progress.activity-level.info` on the button, and there is one the section did not name: `progress.activity-level.info.close`, on the sheet's close button, which the UI test closes it with.
- **Tests.** `ProgressActivityLevelTests`, new: every band's edges and ranges, the plan's band never below moderate, the three headlines, a plan goal over 8,000, too few days, empty days left out, the same 30 days as Changes' row, and the scale's points, positions and offsets. In `ProgressFeatureTests` the card from the one read, the three days, the info button and its event, and the card in `everyCardSlicesTheOneRead`. The snapshot variants' docs name what the card draws, and a new variant, `aheadOfThePlan`, pins the third headline and the You pointer at the scale's right end. `ProgressUITests.testProgressShowsActivityLevel` opens the sheet and closes it.
- **Baselines to record:** `stepsLoaded` and `reduceMotionOn` (6,200 a day) and `allCardsFilled` (6,600) now draw the card taking the reader to moderate activity, and `planAtTarget` keeping them there (8,200 against a goal of 9,500). The new `aheadOfThePlan` is nine baselines: 15,200 a day at the scale's right end against a plan of 11,500. `stepsAllZero`, `connectPrompt` and `loading` draw no card.
- **For part 9.** The curated history puts the last 30 days at 9,100 a day and today's goal at 9,200, so the `06_Stats` frame draws *"Your plan keeps you at moderate activity"*, both pointers in moderate. Reshaping it changes that too.

## 8. The share card

- **Status:** Built.
- **Reference:** none; it replaces the Stats card.
- **Job:** make Share post the plan's progress.

- `ShareContent.statsSummary` becomes `.progressSummary(ProgressShareData)`, and `StatsSummaryCard` becomes `ProgressSummaryCard`, drawn at 1080 × 1350 like the other cards (README §3.9). Every number on it is passed in from what the tab draws, so the card cannot drift from the screen.
- **The card:** *"My plan: 5,300 steps a day"*; *"+1,200 steps a day since I started"* when Changes has a since-start row and it is up (no line otherwise: a card someone posts never states a drop); the plan's bar from start to 8,000; *"12 goals met"* with this week's rings; the companion at today's stage when a tank is running; and the wordmark.
- **The caption** names the plan and carries `#Pixfin`, as the other captions do; `Share.Caption.Stats` retires.
- **The tier split goes.** Everyone has premium, so the old all-time records section is not carried over.
- **Analytics:** `progress_share_tapped`, from part 1.
- **Tests:** the payload in reducer tests; the card's snapshot code in both appearances, with and without the since-start line and a companion.
- **README to fix:** §3.19's share bullet.

**As built**

- **Where things live.** `ProgressShareData` is in `Sources/SharedUI/SharingService.swift`, beside the other payloads: `goal`, `rise`, `bar` (`Bar`: `start`, `target`, `fraction`), `goalsMet` (`GoalsMet`: `count`, and `week` of `Day`s with `fraction`, `isMet`, `isToday`) and `companion` (`Companion`: `name`, `species`, `stageIndex`, `variantID`). The card is `Sources/SharedUI/ProgressSummaryCard.swift`, iOS only because the ring and the plan's words are; `renderImage` answers `nil` for it on watchOS, which shares nothing. The packing is `Sources/Progress/ProgressShare.swift`: `ProgressFeature.shareData(plan:goalsMet:changes:companion:)`, pure, and on the state `canShare` and `shareData(from:)`, which the reducer calls with one build of the history.
- **The words are the tab's, lifted.** The card says four things the tab says, so they moved into SharedUI with every translation whole, per *One plan*: `Progress.Plan.Goal` became `WalkPlan.DailyGoal`, `Progress.Plan.Start` and `.Target` became `WalkPlan.Bar.Start` and `.Target`, and `Progress.GoalsMet` became `WalkPlan.GoalsMet`, each drawn through a `WalkPlanWords` function (`dailyGoal`, `barStart`, `barTarget`, `goalsMet`) that takes the number already styled. The tab draws exactly what it drew. The ring's reading moved onto the model too, `ProgressGoalsMet.Day.fraction` and `.isMet`, so Goals met and the card fill a day's ring one way.
- **Never a drop, never a zero.** `rise` is Changes' since-start difference only when above zero, and `goalsMet` only once one is met: a zero was the spec's one open case, and it takes the rise's rule, so a plan's first days post the goal and its bar alone. The card also draws the rise only above zero, since it is the one surface posted in the reader's name. The bar needs the plan's first day, as the tab's does.
- **Share is disabled without a plan to post** (`canShare`, which is `planCards == .plan`): with the Connect prompt up there is no plan, and during the first read the numbers would be a starter goal. The reducer refuses a tap that lands anyway and reports nothing, where the old card posted an empty week.
- **The creature is Your companion's**, whenever the tab draws that card: a tank grown up and waiting for "Start a new tank" posts the grown creature. The name under it, not the stage: the sprite is the stage, and a stage name next to a name is where agreement creeps in.
- **Its look.** The tab's plain ground, not the tank's water: the creature cards carry their type in two bands with the creature between, and this one has type most of the way down, a bar and a row of rings. A wash of the tint at the top and a glow behind the creature, in SF Rounded like the other cards: "MY PLAN" over the goal (36 pt inside 19 pt words), the rise behind Changes' green arrow with its words in the primary ink, the bar, "12 goals met" over the week's rings at 24 pt, then the creature in the height left, its name, and the wordmark. It takes the feed and story formats like the creature cards, and follows the app's appearance.
- **Strings.** Three new SharedUI keys in all nine languages: `Share.ProgressSummary.MyPlan` (first person, since the reader posts it), `Share.ProgressSummary.Rise %@` (the number unsigned, the "+" in the string so a language can say "more" in words instead: アップ, 多走) and `Share.Caption.Plan %@` ("My plan: 5,300 steps a day 🐠 #Pixfin", the goal formatted before it goes in, since an integer specifier carries no digit grouping). `Share.Caption.Stats`, `Share.Stats.AllTime` and `Share.Stats.DateRange` are gone. A separate review pass changed four values, all in the rise line: German *seit dem Start meines Plans*, the Changes row's own words, since *seit meinem Start* wants a complement; Japanese *プランを始めてから、1日の歩数が…歩アップ*, since *始めてから1日* first reads as "one day after I started"; and 我 in both Chinese lines, so the line is the reader's own result rather than a health tip. It also noticed that "+1,200 steps a day" under the goal can be read as the goal rising, which is true either way: the goal is the week's average plus 500, so above its 1,000 floor it has risen by exactly the rise.
- **What went.** `StatsShareData`, `ShareStatRecord`, `StatsSummaryCard.swift`, `ProgressFeature.shareRecords`, the state's `weekSteps`, `windowStart` and `windowEnd`, `weekWindow(through:)` and `days(from:to:of:)`.
- **Tests.** `ProgressShareTests`, new (the goal and bar, no bar before the start, a start past 8,000, the rise up, down, unmoved and too early, Goals met before and after the first, the creature at today's stage, grown up and absent); the Share section of `ProgressFeatureTests` (the payload for both tiers, a plan's first day with no tank, a tap with no plan to post, `canShare` over every answer about steps), whose tests that read `weekSteps` read Your steps' today instead; `ShareCaptionTests` (the plan caption, and the card among the renders of both formats); `WalkPlanWordsTests` (the lifted keys and the card's own in all nine languages); and `ProgressUITests`, where Share is enabled over the plan and disabled with Health denied.
- **Baselines to record:** `Tests/SharedUITests/__Snapshots__/ShareCardSnapshotTests/`, the new `progressSummary` test's `plan-full`, `plan-withoutRise`, `plan-withoutCompanion` and `plan-firstDay`, in both formats: 72 images. The old `statsSummary` ones are orphaned. The Progress tab's baselines should not change: its strings moved, their words did not.

## 9. Screenshots and the listing

- **Status:** Built.
- **Reference:** none.
- **Job:** the App Store frame, the store copy and the landing pages follow the tab.

- **The frame:** `06_Stats` becomes `06_Progress`. `testScreenshot06Progress` opens the tab (`openTab(AccessibilityID.Tab.progress, label: "Progress", fallbackIndex: 1)`) and captures `06_Progress`.
- **Its caption:** the `06_Stats` key in `marketing/screenshots/src/captions.json` becomes `06_Progress`, with new copy about the plan in all nine locales (today's reads *"your week at a glance 📊"* over *"Your habits,\nvisualized"*).
- **The landing pages:** rename the frame's `id` and `img` in the web repo's `tools/pixfin/content.json`, rebuild the pages with `node tools/pixfin/build-pages.mjs`, and commit that before `fastlane web_screenshots` runs (README Part IV §1).
- **The seed:** `UITestLaunchArgument.screenshotStats` becomes `screenshotProgress` (`uitest-screenshot-progress`), along with the mock's raw key in `MockHealthKitService.usesCuratedHistory` and the onboarding UI tests that use it for readable steps. It also seeds `planStartedOn` six weeks back.
- **The curated history** (`statsStepsSeries`) is reshaped for the tab: walking that rises over those six weeks, so the plan started near 4,800 and today's goal sits near 6,400, about halfway; this week mostly met; and a companion partway up its ladder, with dated stages. Its twelve-day streak goes. The hero frames read the same history, so check that today's walk still reads as met in `01_Hero` and `04_FloodedForest` (README Part IV §1).
- **Store copy:** the description's *"Advanced stats - monthly trends, activity calendar, personal bests and more"* names the Progress tab instead, in all nine locales. The rest of the listing still describes 2.3.0 (water logging, *"FREE FOREVER - NO CATCH"*, a subtitle that sips water); rewriting it for 3.0.0 is a job of its own, not this part's.
- **In-app What's New:** the 3.0.0 release (README §3.22) needs a Progress tab entry when it is written; `Changelog.swift` has no 3.0.0 release yet.
- **README to fix:** Part IV §1: the frame's name, what it shows, and its seed.

**As built**

- **Where things live.** The flag is `UITestLaunchArgument.screenshotProgress` (`uitest-screenshot-progress`), read by raw key in `MockHealthKitService.usesCuratedHistory`; the frame is `ScreenshotUITests.testScreenshot06Progress`, which also waits for `progress.plan-progress`, so a tab still on its read or on the Connect prompt fails rather than captures. The seed is the `06_Progress` block of `AppLaunch.seedScreenshotStateIfRequested`, whose `makeTank` gained `at:` for a time of day. The history is `MockHealthKitService.CuratedHistory` and `curatedStepsSeries(from:to:calendar:now:)` / `(since:to:calendar:now:)`, renamed from `statsStepsSeries` and given a `now` for tests; `curatedSteps(since:)` and `curatedPlanStart()` are public, for the seed.
- **The history.** 4,300 steps a day before the plan, rising from its first day so the week before today averages 5,900. Two short days in every seven (`weekShape`), keyed on days ago, so today is always met and the last week is five met and two partway (three and six days ago) whatever day the lane runs; a scatter that sums to zero over each block of seven days counted back from yesterday, which the plan's first week and the week before today both are, so the two goals land exactly on 4,800 and 6,400; and five outings, all more than seven weeks back, so none moves the plan. What the tab draws: 31 goals met of 43 days, 50% of the way with 8,000 in 23 days, a plan line flat at 4,800 for its first week and then only rising, today 6,968 against 6,400, Changes up 300, 900, 400 and 1,600 a day since the plan started, Activity level's last 30 days at 5,500 (*"Your plan takes you to moderate activity"*), and a best day of 14,163, the outing 58 days back. The twelve-day streak and the 21,400 peak are gone.
- **The companion.** A goldfish on tank #15 started at 07:30 six days back, so its first day is a fixed share whenever the capture runs, with a live count of the history's steps since then (40,346 in UTC): hatchling six days ago, fry four, juvenile yesterday, the sub-adult *Tomorrow*. Still "Goldie", the name `ProgressUITests` looks for.
- **The copy.** The caption is *"a plan made for you 📈"* over *"A little more,\nevery week"*: the label is the tour's own line (`Onboarding.Concept.Subtitle`) in every language, and the headline states no number. The store's premium line names the tab by its label in each language (*The Progress tab - a plan made for you, goals met, activity calendar, personal bests and more*), with Italian's *sezione* rather than a guess at Apple's word for a tab: Apple's Italian says *pannello* only for Safari's tabs, and the app's own catalog already uses *scheda* for a card. A separate review pass changed the landing card's body in eight languages - the Chinese *这一周* read as this calendar week, where the goal comes from the last seven days (*最近一周*); the Japanese now says the goal comes from the last week's steps, in the app's words (*直近1週間の歩数をもとに*); in Spanish, French, Italian and Portuguese the rising clause attached to the week rather than the goal; German lost two of its three *nach* to *Schritt für Schritt* - and put the zh-Hans store line in 「」, the quotes the rest of that description uses.
- **The landing pages went further than `id` and `img`.** A tour card's title is its caption's headline, so it follows the new one, and its body named water, so it says what the frame shows now; the premium list's line follows the store's. The Chinese and Japanese titles have no space where the headline breaks, unlike the other cards'. The zh-hant premium list also had the converter's two known errors (*裡山*, *遊過*), which the store copy has right; they are fixed. `content.json` and the nine pages are rebuilt and **not committed**: they reference `06_progress.webp`, which does not exist until `fastlane web_screenshots` renders it and deletes `06_stats.webp`, and that lane stops if the committed pages still name the old file.
- **What's New.** `Changelog.swift` still has no 3.0.0 release, so the Progress tab's entry waits in a comment at the top of `Changelog.releases`, where the release will be written.
- **Tests.** `CuratedHistoryTests` in ProgressTests, new: every number above against the tab's own models, the week from every weekday in both week orders, and today's walk under a tank for the hero frames. `DailyStepsSinceTests` calls the renamed series; `UITestLaunchArgumentTests` lists the new flag; `ProgressUITests` now reads "31" on Goals met and "50" on Plan progress, so a plan the launch seated today instead of six weeks back fails there; the two onboarding tests launch with the renamed flag.
- **Nothing to record.** No snapshot suite reads the curated history. The decks are re-captured with `fastlane screenshots` (or `test:06`), then `store_screenshots`, `web_screenshots` and `metadata`, whose stages remove the retired `06_Stats` frame. `tools/screenshots-studio`, gitignored, still carries the old caption on its 06 slides.

## When the work is done

1. Check that every part's *README to fix* was done.
2. Sweep README for the Stats screen, sheet and pill that the parts' own fixes did not reach (§3.3, §3.7, §3.7.1, §3.9, §4 and §6, and Stack §3.1.1, §6, §8 and §11), and name the Progress tab instead, a phrase at a time.
3. Rewrite README §3.19 as *Progress tab*, briefly: the cards in order; the rules that must survive (no streaks, only honest numbers, nothing red, the plan's start stored as a date and never a number, one read, Health numbers never on an event); and what was not copied. Keep only what the code cannot show.
4. Remove the pointer to this file from README §3.19, and delete this file.
