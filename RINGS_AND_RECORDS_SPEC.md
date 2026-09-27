# Today's ring and new records

**Temporary working spec.** Today's walk is going onto the widget, the lock screen, the watch face and the watch glance, personal bests learn to say *New*, and the Progress tab learns how far down anyone scrolls. It is built from this file one part per conversation, and the file is deleted when the work is done (the last section says how). README §3.7.3 describes what is built today and points here; where this file or the code disagrees with README, this file and the code win.

**How to use it.** Start a conversation with *"Build part N from RINGS_AND_RECORDS_SPEC.md"*. Read §0, then that part's section, and build only that part. Every part has a **Status**: *Planned* is what to build, and *Built* is the code as it is, with an *As built* note at the end of its section. When every part is built, one more conversation, *"Finish RINGS_AND_RECORDS_SPEC.md"*, does the last section.

**The source** is Tim Gabe's YouTube video *I Studied 500+ Gamified Apps (Here's What Actually Works)* (`youtube.com/watch?v=LXX_qOA5D8E`, 12:33), reviewed against 3.0.0 on 2026-09-27. It names seven patterns. Pixfin follows five, skips one on purpose (2) and misses one (6); this work closes that gap and two smaller ones (3 and 7).

|   # | The video's pattern                                                   | Pixfin 3.0.0                                                          | Here   |
| --: | --------------------------------------------------------------------- | --------------------------------------------------------------------- | ------ |
|   1 | Points, badges and leaderboards are the scoreboard, not the game      | None of the three                                                     | -      |
|   2 | Small winnable competitions, and kudos (Strava)                       | No social, on purpose; the plan is sized from the reader's own week   | -      |
|   3 | Past a right-sized set, more gamification lowers engagement           | Probably fine, but the Progress tab's ten cards are unmeasured        | part 7 |
|   4 | Streaks turn from motivation into obligation                          | No streaks anywhere                                                   | -      |
|   5 | Surprise rewards: anticipation, a one-at-a-time reveal, a celebration | No randomness, on purpose; the stage-by-stage reveal is already built | -      |
|   6 | Completion drive: a ring you can close (Apple's rings)                | In the app, yes; on the widget and the watch, no                      | 1 to 5 |
|   7 | Competence over badges: flag a personal record when it is set         | Records are listed and never flagged                                  | part 6 |

## 0. Read first

### Why

- **The only ring on the wrist cannot be closed today.** The watch glance, the circular complication and the lock-screen circular widget all draw the tank: `ProgressionBudgets.stepsFraction` of a 40,000 to 60,000 step budget, which takes 8 to 12 days to close at 5,000 steps a day and moves an eighth or less on a normal one. It looks exactly like an Activity ring. Apple's rings work because they close today, on the thing you glance at, and Pixfin's loop that does close today, today's walk (README §3.7.3), exists only inside the app. The video calls completion drive its most important pattern, and README §5 principle 3 says the widget is the product.
- **A record is never flagged when it falls.** The Personal bests card lists best day, week and month with their dates. The video's Peloton example is the flag: a personal record marked at the moment it is set, which tells the reader they got better at walking itself, not at opening the app.
- **Ten cards arrived at once, and nothing says which anyone reaches.** The S-curve study the video shows on screen (Frontiers, 2025) is about exercise adherence specifically: engagement rises with gamification up to a right-sized set and falls past it, and its advice is to avoid bloat and let people streamline the secondary parts. The Progress tab went from a sheet behind a pill to ten cards in one release.
- **3.0.0 has not shipped** (the App Store is on 2.3.0), so all of it goes out with the daily goal it builds on.

### Found needing no change

So that no part reopens them:

- **No streaks.** Onboarding already sells it: *"No streaks. Miss a day and lose nothing."* (`Onboarding.Different.Streak.Pixfin`), and Personal bests lost its streak rows in 3.0.0.
- **No points, badges, leaderboards, packs or random rewards.** The EU Digital Fairness Act text the video shows at 06:45 lists loot boxes right beside streaks, and README §4 already rules out a rarity economy.
- **No social layer.** README §6 backlog item 1 has the counter-signal from the calm cohort; the video does not change it.
- **Days active counts days somebody walked**, not days the app was opened: `TankFeature.State.recordActivityToday` runs on a tank's start and on step deliveries to a running tank.
- **The reveal is built.** A delivery closing several stages plays a climb, a stage-up, a climb, a stage-up (README §3.7): one reward split into several reveals, which is the video's point about pack opening without the randomness.

**Don't quote the video's numbers**, in copy or in README. It is a design agency's lead-generation video: the Apple sleep figure compares people who usually close their rings with people who rarely do, so it is a correlation; its figure of 160,000 people does not match the article it shows, which says over 140,000; the competence meta-analysis studied students; the Habitica figure comes from one study of that one app. The patterns agree with established motivation research, so the direction holds.

### Decided

Settled before this file was written. A part's conversation does not reopen them.

- **A ring is today's walk, and a bar is the tank, on every surface that has one.** The phone already draws them that way: the tank's green bar, and under it the 16 pt `DailyWalkRing` beside *"Today 2,900 / 4,800"*. Every circular gauge that currently draws the tank draws today's walk instead, and the tank keeps its bar wherever one fits.
- **With no walk to draw, a surface draws what it draws now.** Today's walk exists only for a running tank that has had a walk read (README §3.7.3). A completed tank, no tank, no step access, and a fresh install before its first read all keep their current layout, the tank's gauge included. Every state is then true: an empty ring for somebody whose steps Pixfin cannot read would claim nothing was walked.
- **At midnight, no steps yet against the last goal read.** A snapshot carries the day its walk is for, and any later day draws it with no steps and the goal it had. The walk reminders state the goal the same way (README §3.15); the phone's next read corrects a goal that moved with the week.
- **The phone is the only reader.** The widget renders the snapshot the app writes, and the watch has no HealthKit entitlement and does not gain one (README Stack §2.4, ITMS-90683). So a ring is only as fresh as the phone's last step delivery, exactly as the tank bar is now, and a phone that stops delivering (the app force-quit, Background App Refresh off) leaves the ring where the last delivery put it, empty after midnight, until the app is opened.
- **One sentence for today's walk.** *"Today 2,900 / 4,800"* is one string in `SharedUI` for the tank, the widget, the lock screen, the complications and the glance.
- **No push and no ring-close notification.** README §3.6 has why a promise the app cannot keep is worse than none. The wrist buzzes only when the watch app is open as a delivery closes the ring (part 4).
- **Personal bests say *New*** (part 6), and the completed tank does not say *fastest tank yet* (*Not in this spec*).
- **One new analytics event**, for depth (part 7). The ring and *New* add none (*Analytics*).
- **No new mechanics.** No streak freezes, points, badges, packs, random rewards or kudos.

### Rules every part follows

- **Only honest numbers.** Every number is arithmetic the app already does (`DailyWalk`, `DailyWalkGoal`, `ProgressionBudgets`, `ProgressFeature.metricBests(from:)`). An illustrative fixture (a showcase, onboarding's placement page) is fine where the surface already draws an illustrative tank.
- **Never punish** (README §5 principle 1). No red, nothing marked missed, nothing counting down. A day short of its goal shows how far it got.
- **Health numbers stay on the device.** Today's steps and goal go to the App Group file and, over WatchConnectivity, to the paired watch, as the per-tank count already does. Never CloudKit, never an analytics event, not even bucketed (README Stack §11).
- **Strings in all nine languages**, written straight into the catalogs, with a separate review pass (README Stack §3.3). No em dash in any of them; the Chinese and Japanese double dash and German's spaced dash are the only carve-outs. Nothing after the creature's name agrees with it (README §3.10).
- **Fixed canvases.** The widget, the complications and the glance cannot grow, so check German, Italian and Spanish first (README Stack §3.3 names them), let text scale before it clips, and never truncate the creature's name (`TankWidgetView.nameLineLimit` has why).
- **Accessibility** (Conventions §6.8, §6.9). A gauge's label says in words what it shows; a ring with the same words beside it is hidden from VoiceOver; today's count reads *"Today, 2,900 of 4,800 steps"*, as the tank's does.
- **Tests with every part** (Conventions §13): reducer tests for every branch, tests for every pure function, and the snapshot test code. Baselines are recorded by hand, so no `__Snapshots__` file is created, moved or deleted. The glance surfaces' suites run in nine languages, so give existing variants the new states before adding variants; a state that only needs one look gets an English-only test in one theme, as the widget's longest-name test does.
- **New files.** A Swift file in an SPM target needs nothing else. A file in `PixfinUITests`, an Xcode target, is a project change the user makes in Xcode, so extend the UI-test files that exist.

### Build order

| Part | What                               | Needs   | Status  |
| ---: | ---------------------------------- | ------- | ------- |
|    1 | Today's walk reaches the snapshot  | nothing | Built   |
|    2 | The home-screen widget             | 1       | Built   |
|    3 | The lock screen and the watch face | 1       | Built   |
|    4 | The watch glance                   | 1       | Built   |
|    5 | The App Store frames               | 2, 3, 4 | Built   |
|    6 | New personal bests                 | nothing | Built   |
|    7 | How far down the Progress tab      | nothing | Built   |

One conversation per part, in this order; 6 and 7 can go at any point. The app ships whole after every part: part 1 changes nothing on screen, and each later part changes one set of surfaces.

### Building a part

1. Build only that part.
2. Write its strings in all nine languages.
3. Write its tests (*Rules*, above).
4. Set its Status here to *Built* and add an *As built* note: where things live, and the decisions its section left open.
5. Fix the README sentences under its *README to fix*, a sentence each. README §3.7.3 loses its pointer at the end.

### Where things live today

- **The snapshot:** `Sources/Models/WatchTankSnapshot.swift`: `dailyWalk`, `make(tank:currentLifetimeSteps:dailyWalk:creaturesRaised:daysActive:now:calendar:)`, `tankStepDelta`, and a hand-written `Codable` whose test proves retired keys still decode. `Sources/Progression/WatchTankSnapshot+Creature.swift` has `creature` and `stageIndex`. The stores are `WidgetSnapshotStore` and `WatchSnapshotStore` in `AppDependencies`. Tests: `Tests/ModelsTests/WatchTankSnapshotTests.swift`.
- **The fan-out:** `Sources/AppRoot/WatchSyncFeature.swift`: `beginSync` observes `currentTank`, `galleryRecords`, `daysActive`, `currentLifetimeSteps` and `dailyWalk`; `State.makeSnapshot(now:)`; `distribute(_:)`, which writes the widget's file, reloads WidgetKit and pushes the snapshot over WCSession. Tests: `Tests/AppRootTests/WatchSyncFeatureTests.swift`.
- **Today's walk:** `Sources/Models/DailyWalk.swift` (`DailyWalk`, its readings and `carried(to:)`) and `Sources/Progression/DailyWalk.swift` (`DailyWalkGoal`, the read from Health, `DailyWalkProjection`). In `Sources/Tank/TankFeature.swift`: `State.dailyWalk`, the `@Shared(.dailyWalk)` slice; `hasStepsAccessAnswer`; the `@Shared` `dailyWalkGoal` and `dailyWalkCheeredDay`; `readDailyWalk(state:)`, which reads for a running tank on every step delivery, foreground or not (its `phase` is the tank's, not the app's); `.dailyWalkLoaded`, which also re-queues the walk reminders when the goal moves; `State.reduce(canReadSteps:)`, where HealthSync's answers arrive; `cheerDailyWalkIfDue`; and the mount under the steps bar with its `walk.day == DayKey(now)` guard. The view is `Sources/Tank/Views/DailyWalkView.swift`, its sentence `DailyWalkWords` in SharedUI (`DailyWalk.Today %@ %@` and `DailyWalk.Today.Accessibility %@ %@`).
- **Shared pieces:** `Sources/SharedUI/DailyWalkRing.swift` (`#if os(iOS)`) and `DailyWalkStatusText.swift` (on both platforms since part 3), with `DailyWalk.GoalMet` and `DailyWalk.TimeLeft %@` in SharedUI's catalog, which ships to the watch too. `DailyWalkWords.swift` also holds `dailyWalkAccessibility(_:)`, today's walk as one VoiceOver element. `Sources/SharedUI/TankAccessoryViews.swift` is the three accessory families (part 3). Keys are in `Sources/AppDependencies/SharedKeys.swift` (`dailyWalk`, `dailyWalkGoal`, `dailyWalkCheeredDay`: declared once, device-local, never mirrored). The UI-test reset is `resetPersistedSharedState()` in `Sources/Root/AppLaunch.swift`. Tests: `Tests/ProgressionTests/DailyWalkTests.swift`, `Tests/TankTests/TankFeatureTests.swift`.
- **The widget:** `Sources/Widgets/TankWidgetView.swift`: seven families, the three accessory ones drawn by SharedUI's `TankAccessory`; `Metrics`; `miniBar`, `labelledBar`; white text over `ThemeBackdrop`. `TankWidgetProvider.swift`: `snapshot(from:at:)` re-projects through `make`, and the timeline is now and the next local midnight. `TankWidgetShowcase.swift` mounts the view outside WidgetKit. Strings `Widget.*`; `Widget.Description` already promises *"Your aquarium and today's progress at a glance."* Tests: `Tests/WidgetsTests/TankWidgetProviderTests.swift` and `TankWidgetSnapshotTests.swift` (variants `empty`, `early`, `midGrowth`, `completed`, in nine languages, over the families pinned against `TankWidget.supportedFamilies`).
- **The complications:** `Sources/WatchComplications/TankComplicationView.swift` (circular, rectangular, inline, drawn by SharedUI's `TankAccessory`) and `TankComplicationProvider.swift` (`entry(from:at:)`, the same two-entry timeline). Strings `Complication.*`; `Complication.Description` says *"Today's walk and your tank's progress."* Tests: `Tests/WatchComplicationsTests/`.
- **The watch app:** `Sources/WatchUI/Views/TankGlancePage.swift`: the sprite, the name, `TankAccessory.Ring` (today's walk, or the tank without one), the tank's bar under it while there is a walk, and the *Day N · Stage* caption, all drawn from `store.glance` (since part 4). `Sources/WatchUI/WatchAppFeature.swift`: `glanceNow` and `glance`, the phone's snapshot carried onto the wrist's own clock; `Milestone` and `milestone(adopting:)`, and the haptics on `.watchEvent(.snapshotReceived)`. `TankGlanceShowcase.swift` mounts the page from a snapshot, and reads no clock. `Sources/AppDependencies/HapticsService.swift`: `dailyWalkMet()` plays `.success` on watchOS. Tests: `Tests/WatchUITests/WatchAppFeatureTests.swift` and `WatchPagesSnapshotTests.swift`.
- **The showcases:** `GlanceShowcaseFixture` in `Sources/GlanceShowcase/GlanceShowcaseView.swift` feeds the `07_WidgetAndWatch` frame and, through `WatchShowcaseView.swift`, the watch deck. `OnboardingShowcase.placementSnapshot` and `PlacementTank` in `Sources/Onboarding/OnboardingPitchArt.swift` feed onboarding's placement page.
- **Progress:** `Sources/Progress/ProgressFeature.swift`: `ProgressContent` (the `ScrollView`), `ProgressScreenContent` (the card stack, and the snapshot unit), `stepsBests` → `metricBests(from:today:calendar:)` → `bestDay`, `bestWeek` (a rolling seven days, dated by its first day) and `bestMonth`, each keeping the earliest of equal records, and which of them are new (part 6). `connectPromptReported` and `tabReappeared` are the once-per-visit bookkeeping to copy. `Sources/Progress/PersonalBestsView.swift`: `PersonalBest`, `MetricBests` and the rows. Tests: `Tests/ProgressTests/`.
- **The pattern to copy for depth:** `PaywallFeature`'s `benefitViewed`: `.onScrollVisibilityChange(threshold: 0.5)` on each row, the `viewedBenefits` set, `benefitRowsAreFronted` and `deferredBenefits`, and `paywall_benefit_viewed { benefit, position }` from the analytics closure.
- **Analytics:** `Sources/Analytics/AnalyticsModels.swift`.

### Analytics

| Event                  | Part | Properties                                | When                                                   |
| ---------------------- | ---: | ----------------------------------------- | ------------------------------------------------------ |
| `progress_card_viewed` |    7 | `progress_card`, `position`, `is_premium` | A card is half on screen for the first time in a visit |

- **`progress_card`, not `card`.** `card` named the Stats cards on the retired `stats_unlock_tapped`, and a property name is global: reusing it for another vocabulary mixes two in one breakdown.
- **Not on the background allowlist** (`AnalyticsEventId.isDeliverableInBackground`): it records something seen on screen.
- **Nothing for the ring or for *New*.** A property saying whether a ring was closed, or whether a record fell, is a Health measurement in one bit. `tank_daily_walk_met` is the precedent the other way, and it counts the cheer on screen, not the steps.
- **Reading the ring without one:** `tank_daily_walk_met` per active day (a day with a `tank_viewed`) on devices whose `widget_active` lists a family, against devices that never report one, and `widget_opened` per active day. Both self-select (whoever places a widget may walk more anyway) and today's walk itself is new in 3.0.0, so there is no before; read them for direction, not effect.
- **Reading depth:** per card, `progress_card_viewed` over `progress_viewed` in the same period is the share of visits that reached it, since each card reports at most once a visit. Read it by `progress_card`, never by raw `position` across releases (the paywall's rule): three cards are conditional, so positions move.

### Not in this spec

- **"Your fastest tank yet" on the completed tank.** The review proposed it and it is dropped: budgets rise from 40,000 to 50,000 to 60,000 steps over the first three tanks (README §3.7.1), so the first tank holds *Fastest* almost by construction and the flag would fire on the wrong tanks. The Tank records card carries the same bias (and *Biggest tank* reads raw steps, which tie once every tank is 60,000); it is left as it is here.
- **"Your best day yet" on the tank.** The tank reads eight days of steps, a record needs the Progress tab's ten years, and storing a record's number to compare against is the kind of Health number README §3.19 keeps out of storage.
- **Concentric rings on the wrist.** Two green rings would not read as two things; a ring for today and a bar for the tank is the phone's own grammar.
- **A HealthKit read on the watch or in the widget** (*Decided*).
- **The store listing's water copy.** A job of its own, flagged separately on 2026-09-27; part 5 touches only the widget-and-watch frames.
- **Changing the Progress tab's cards.** Part 7 measures; whether anything moves or goes is decided on its numbers, later.

## 1. Today's walk reaches the snapshot

- **Status:** Built.
- **Job:** carry today's walk from the tank to every glance surface. Nothing on screen changes.

**The type moves to `Models`**

- `DailyWalk`'s stored core (`day`, `steps`, `goal`) and its pure readings (`isMet`, `stepsLeft`, `fraction`, `minutesLeft`) move to `Sources/Models/DailyWalk.swift`, gaining `Codable`. The reading from Health, `init(dailyCounts:today:calendar:activity:)`, and `window(endingAt:calendar:)` stay in `Progression` as an extension, since they need `DailyWalkGoal` and `StepPace`. The tests of the pure readings move with it into `ModelsTests`.
- New on `DailyWalk`: `carried(to day: DayKey) -> DailyWalk?`. Itself on its own day; no steps and the same goal on a later day; `nil` on an earlier one, which a clock set back can produce.

**The slice**

- `@Shared(.dailyWalk) var dailyWalk: DailyWalk?` in `SharedKeys.swift`: `.fileStorage` in the App Group (`dailyWalk.json`), declared once for both configurations beside `dailyWalkGoal`, never CloudKit-mirrored, since a walk is read from the steps of the device that shows it.
- `TankFeature.State.dailyWalk` becomes this slice, and the tank is its only writer:
  - `.dailyWalkLoaded` writes it, and only when the read differs from what it holds: every write is a file save and a snapshot push.
  - `reduce(canReadSteps: false)` clears it, so no surface draws a walk that can no longer move. A read that cannot open a locked store never arrives here as `false` (HealthSync keeps its last answer, README §3.3), so a locked phone keeps its ring.
  - Nothing else clears it. The snapshot drops it for a finished tank or no tank (below), and a new tank's first read replaces it.
- The tank still draws it only on its own day. The one visible difference: a relaunch draws the walk read earlier that day at once, where it drew nothing until the first read landed.
- `dailyWalkGoal` stays: the walk reminders read it, and launch re-queues them from it.
- `resetPersistedSharedState()` resets it (Conventions §13.5.2).

**The snapshot**

- `WatchTankSnapshot.dailyWalk: DailyWalk?`, decoded with `decodeIfPresent` and encoded with `encodeIfPresent`: a file an older build wrote reads with no walk, and an older watch build ignores a key it does not know.
- `make(...)` takes `dailyWalk:` and projects it: dropped with no tank or a completed one, otherwise carried to the day of `now` (`carried(to:)`). Both providers already re-project the stored snapshot through `make` for every timeline entry, so their next-midnight entry draws no steps yet against the last goal once they pass the stored walk through.
- `WatchSyncFeature` observes `$dailyWalk` beside the other four slices and hands it to `make`. A step delivery now distributes twice, the count and then the walk; the WCSession context keeps only the latest and WidgetKit coalesces reloads, which the feature's own comment already relies on.

**One sentence**

- `Tank.Walk.Today %@ %@` and `Tank.Walk.Today.Accessibility %@ %@` move to SharedUI's catalog as `DailyWalk.Today %@ %@` and `DailyWalk.Today.Accessibility %@ %@`, every translation and comment with them (moved whole by a script that keeps the file's JSON style). `DailyWalkView` reads them there.

**Tests**

- `DailyWalk`: `carried(to:)` on its own day, a later day, across a month's end and an earlier day; a `Codable` round trip.
- `WatchTankSnapshot`: `make` drops the walk with no tank and with a completed one, carries it on its day and empties it on the next; a snapshot without the key decodes with none; the key is written only when there is a walk.
- `TankFeature`: a read writes the slice; the same read again writes nothing; `canReadSteps: false` clears it; the existing walk and cheer tests, moved onto the slice.
- `WatchSyncFeature`: a walk change distributes a snapshot carrying it.
- The two providers: the midnight entry carries no steps yet, with the goal.

**README to fix**

- Features §3.7.3, *When it reads* and *The goal is persisted*: the walk is persisted too, device-local, and a relaunch draws it at once.
- Stack §2.3's slices, and Stack §2.5: the snapshot carries today's walk.
- Conventions §13.5.2: the reset list.

**As built**

- **Where it lives.** `Sources/Models/DailyWalk.swift`: the walk, its readings, `stepsPerMinute` (moved off `DailyWalkGoal`, where only `minutesLeft` read it) and `carried(to:)`. `Sources/Progression/DailyWalk.swift` keeps its name and holds `DailyWalkGoal`, `extension DailyWalk` (the read from Health and `window(endingAt:calendar:)`) and `DailyWalkProjection`. The slice is `.dailyWalk`, a `FileStorageKey<DailyWalk?>` on `dailyWalk.json`. `TankFeature.State.dailyWalk` and `WatchSyncFeature.State.dailyWalk` are both injectable through their `init`s, which is how the tests value-back them. The sentence is `DailyWalkWords.today(_:)` and `.todayAccessibility(_:)` in `Sources/SharedUI/DailyWalkWords.swift`, taking a `DailyWalk` and not gated to iOS, so parts 3 and 4 can call it on the watch.
- **`make`'s `dailyWalk:` is required; the memberwise `init`'s defaults to `nil`.** A caller that forgot to pass the stored walk through `make` would draw no walk, silently; fixtures built with the `init` compile unchanged. `GlanceShowcaseFixture` and `OnboardingShowcase.placementSnapshot` pass `nil` until part 2 gives them a walk.
- **The cheer waits for HealthSync's answer** (`hasStepsAccessAnswer`, now in `cheerDailyWalkIfDue`). Before this part no walk existed until a read, and a read waited for the answer, so the guard keeps the cheer where it was: a relaunch draws the kept walk at once, and cheers it only once steps are known to be readable.
- **Strings.** `DailyWalk.Today %@ %@`'s comment now tells translators the widget and the watch say it too, on canvases that cannot grow; its translations moved unchanged. The Onboarding meet page's comment that cited the old key cites the new one.
- **Two distributions per step delivery**, as the section said, with no debounce.
- **Baselines** are unchanged: the tank draws the same words from the new key.

## 2. The home-screen widget

- **Status:** Built.
- **Job:** the four system families draw today's walk under the tank's bar, as the tank screen does. `Widget.Description` becomes true.

**The families**, white over `ThemeBackdrop` as now:

- **Small:** the bar row becomes a ring and the bar: a `DailyWalkRing` of about 14 pt ahead of the tank's `miniBar`. Its `.overWater(isBright: false)` ground gives the white 0.25 track `miniBar` already uses. No text: the small tile has no room for a second number.
- **Medium, large, extra-large:** a row under the tank's labelled bar: the ring, *"Today 2,900 / 4,800"*, and *"about 20 min left"* or *"Goal met"* (`DailyWalkStatusText`). The status goes under the count, or off, where it does not fit (`ViewThatFits`, as `DailyWalkView` does it). Extra-large at its expanded sizes.
- **Numbers in full** (*"2,900"*, as the tank draws them), not compact like the bar's *"48K/60K"*: today's are four digits, and the bar's label is where the room ran out.
- **With no walk**, the current layout exactly.
- **VoiceOver:** the row is one element: *"Today, 2,900 of 4,800 steps, about 20 minutes left"*.

**The showcases**

- `GlanceShowcaseFixture` gains a walk about three quarters of the way to its goal, for its own day: an open loop, which is what completion drive is about, not a closed one. It feeds the `07_WidgetAndWatch` frame and the watch deck.
- `OnboardingShowcase.placementSnapshot` gains the same illustrative walk. The placement page already draws an illustrative tank, and somebody choosing where their companion lives should see the ring they will get.

**Tests**

- Snapshot code: `early` gains a walk partway and `midGrowth` a met one, so every running variant draws the row without a new variant in the nine-language matrix; one English-only test, one theme, for a running tank with no walk.
- Baselines to record: the system families' running variants, in every language.

**README to fix**

- Features §3.1: what the widget renders.
- Stack §7: the timeline re-projects today's walk at midnight, beside the day counter.

**As built**

- **Where it lives.** All in `Sources/Widgets/TankWidgetView.swift`. `Metrics.walk` is the snapshot's own walk, drawn as it is: the provider has already carried it onto the entry's day, so the view adds no day check of its own. `tankProgress(_:style:showsWalkStatus:)` is the bar with today's walk under it, drawn by medium, large and extra-large; the row is `walkRow`, built from `walkRing`, `walkCount` and `walkStatus`. `BarStyle` carries the walk's sizes beside the bar's: a 14 pt ring in the 16 pt icon column and a 22 pt one in the 26 pt column, today's count in `.caption` and `.body` set semibold, the time left in `.caption2` and `.subheadline`. The small family's ring shares the bar's row, ahead of `miniBar`.
- **Where the time left goes.** Only the medium family can lose it: `ViewThatFits(in: .vertical)` over two whole columns, the second without the time left, each measured at the column's width so a name on two lines is known before anything is placed. Large and extra-large have the room, so their row only chooses between beside and under (`ViewThatFits(in: .horizontal)`, under last, so it is the fallback). Both lines scale to 0.7 before they clip (`walkMinimumScale`), what a five-digit French count needs on the SE's medium tile. Estimated with WidgetKit's 16 pt margin, a two-line English name drops it on the SE's tile alone (about 118 pt wanted, 116 there); the matrix, at no margin, never drops it.
- **VoiceOver.** One element, `dailyWalkAccessibility(_:)`: `DailyWalkWords.todayAccessibility` as its label and the new `DailyWalkStatusText.spokenText(isMet:minutesLeft:)` as its value, so the time left is read even where it is not drawn - the small tile and the medium's fallback. `spokenText`, `goalMetText` and the format they share are `nonisolated`, since they only build a `Text`.
- **The showcases' walk** is `TankWidgetShowcase.illustrativeWalk(on:)`: 4,800 of 6,400 steps, the goal of the deck's curated week, on the day it is drawn. `GlanceShowcaseFixture` and `OnboardingShowcase.placementSnapshot` hand it to `make`, and `OnboardingTests` now links `Widgets` to check it.
- **Strings.** None new: the row says SharedUI's `DailyWalk.Today %@ %@`, `DailyWalk.TimeLeft %@` and `DailyWalk.GoalMet`, and the last two's comments now name the widget and its fixed canvas. `Widget.Description` was already true.
- **Tests.** `early` carries 2,900 of 4,800 and `midGrowth` a met 6,200 of 5,500; `longName`, in German, now carries 1,200 of 12,500, the longest time left (over an hour) beside the longest name. New: `noWalk` (English, light, all seven families) and `mediumDropsTheTimeLeftFirst` (the SE's medium tile at WidgetKit's margin, an unnamed blacktip reef shark), through two new `assertWidget` parameters, `size` and `contentMargin`, which default to what the committed baselines were recorded at. `TankWidgetShowcaseTests` pins the showcases' walk as an open ring, and `OnboardingPitchArtTests` checks the placement tank carries it for its day.
- **Baselines to record:** the four system families' `early` and `midGrowth` in every language, and their `longName`; the new `noWalk` and `mediumDropsTheTimeLeftFirst`; and onboarding's placement-page baselines, whose tile now draws the row. The accessory families' baselines do not change.

## 3. The lock screen and the watch face

- **Status:** Built.
- **Job:** the three accessory families draw today's walk, the same on the lock screen (`TankWidgetView`'s accessory families) and on the watch face (`TankComplicationView`), which already mirror each other.

- **Circular:** the gauge is today's walk (`fraction`), labelled `figure.walk`, or `checkmark` once met. With no walk it draws the tank's gauge, as now (*Decided*).
- **Rectangular:** the name and *Day N*, and the tank's bar, as now; a third row, *"Today 2,900 / 4,800"* or *"Goal met"*, only with a walk. The canvas carried two bars before water went, so three rows fit; check the longest languages.
- **Inline:** with a walk, today's count against the goal beside `figure.walk`; the tank's percent otherwise, as now. It is a single short line, so cut the words before the numbers if a language does not fit.
- **The system's tint.** Accessory families render tinted or vibrant, so everything stays a gauge, a bar or text; there is no `DailyWalkRing` here.
- **Strings:** part 1's SharedUI sentence. `Complication.Description` names today's walk as well as the tank's progress, in nine languages.

**Tests**

- Both snapshot suites: the variants gain walks as part 2's did, and the circular family's fallback to the tank is covered once.
- Baselines to record: the accessory families' running variants, both suites.

**README to fix**

- Features §3.4: the complications' list (*"circular (steps ring) ... inline (how far the tank has been walked, as a percent)"*).
- Features §3.1: the lock-screen families.

**As built**

- **Where it lives.** One implementation for both surfaces, `Sources/SharedUI/TankAccessoryViews.swift`: `TankAccessory.Ring`, `.Rectangular` and `.Inline`, with the glyphs in `TankAccessory.Symbol` (`figure.walk`, then `checkmark` once met). `TankWidgetView` and `TankComplicationView` each keep only their "Day N" string, their empty state and the tank's fraction, so the Lock Screen and the watch face cannot drift; the watch's name gained the Lock Screen's 0.6 scale floor on the way (it had none, and truncated at full size). The pure choices are `Ring.face(walk:tankFraction:)` and `Rectangular.line(for:)`. Part 4's ring is `TankAccessory.Ring` as it stands.
- **Moved so the watch can say it.** `DailyWalkStatusText` is no longer `#if os(iOS)`, for "Goal met" and the spoken time left; the widget's private `dailyWalkAccessibility(_:)` is now public in `DailyWalkWords.swift`, used by the widget's system families and all three accessory views.
- **The rectangular's third line** is text alone from the leading edge, `.caption` semibold in primary ink: indented under the bar it would read as the bar's caption. *"Goal met"* replaces the count once met, with no glyph. Alone under the tank's bar it could be taken for the tank's goal; the line starting at the edge is what keeps them apart, so check it on a device, and if it reads that way the fix is a *"Today's goal met"* key (this one sits beside today's count elsewhere). Three rows take about 60 pt of the 40 mm watch's 69 (Apple's HIG gives the rectangular complication as 162 x 69 pt there, text at 16.5 pt; the iPhone SE's Lock Screen is 153 x 68 pt).
- **The inline** chooses with `ViewThatFits(in: .horizontal)` between *"Today 2,900 / 4,800"* and the new `DailyWalk.Today.Short %@ %@` (*"%1$@ / %2$@"* in all nine), and its glyph follows the ring's, a check once met, where the section named only `figure.walk`. The sentence goes on each line's `Text` as well as on the whole, since an inline family may drop modifiers on anything but its text and image.
- **VoiceOver.** The ring and today's line are one element each: today's sentence, with the time left or *"Goal met"* as the value. The tank's bar, and the ring when it is the tank, read *"Tank, 30%"*, from the new VoiceOver-only `TankAccessory.Tank.Accessibility`, the complication's display name in every language. *"Steps"* was tried first and the review caught it: read right before *"Today, 2,900 of 4,800 steps"*, the tank's percent was heard as today's.
- **Measured** with CoreText, SF Pro for the Lock Screen and SF Compact Rounded at the 40 mm watch's complication sizes. Today's line fits whole in every language at four digits but French on the watch (0.93); French at five digits needs 0.84 on the watch and 0.94 on the SE, inside the 0.7 floor. **Left to the end:** the name's 0.6 floor does not hold the two longest species names left as their defaults. German *"Pfauen-Fangschreckenkrebs"* beside *"Tag 1"* needs a little under 0.6 on the largest Lock Screen (the recorded German `longName` baseline shows it ellipsed), about 0.56 on the 40 mm watch and 0.5 on the SE; Portuguese *"Tubarão-de-pontas-negras"* about 0.54 on the SE. Below 0.6 the name falls under about 10 pt. Either accept it, lower the floor, or drop *"Day N"* when the name cannot fit beside it; this part kept the Lock Screen's floor.
- **Strings.** New: `DailyWalk.Today.Short %@ %@` and `TankAccessory.Tank.Accessibility`. `Complication.Description` now reads *"Today's walk and your tank's progress."*, in all nine languages. The comments of `DailyWalk.GoalMet` (standing alone on the accessory families, and spoken there), `DailyWalk.TimeLeft %@` (spoken, never drawn, there) and `DailyWalk.Today %@ %@` say so; their translations are unchanged. A separate review pass found every value right. Its one outside note, for whoever wants it: `Widget.Description` says *Aquarium* in German and 水族箱 in Chinese where the rest of the app says *Becken* and 鱼缸 / 魚缸.
- **Tests.** `TankAccessoryViewsTests`: the ring's face with a walk under way, met, at no steps and with none; the third line; the glyphs; VoiceOver's word for the tank resolving in all nine. `WalkPlanWordsTests` resolves the short form in all nine. The complication suite's `active` variant carries 2,900 of 4,800, and new English tests, both families, cover a met goal (`goalMet`) and the fallback to the tank (`noWalk`). The widget suite's variants already carried walks; new is `inlineKeepsItsWordWhereItFits`, English at the common iPhone's 234 pt inline, where the matrix's 172 pt shows whichever form fits. Part 2's unrecorded `noWalk` covers the Lock Screen's fallback.
- **Baselines to record:** the complication suite's `active` in every language, and its `goalMet` and `noWalk`; the widget suite's circular, rectangular and inline `early` and `midGrowth` in every language, their German `longName`, and `inline-roomy`. The `empty` and `completed` variants do not change.

## 4. The watch glance

- **Status:** Built.
- **Job:** the glance's ring becomes today's walk, the tank takes a bar, and the wrist buzzes when a delivery closes the ring while the app is open.

- **The ring:** the same `.accessoryCircularCapacity` gauge, now today's walk, labelled `figure.walk` or `checkmark` once met. With no walk it is the tank, as now (*Decided*).
- **The tank:** a thin green bar, a linear `ProgressView` as the rectangular complication draws it, only while the ring is today's walk (otherwise the ring already is the tank). Fit the smallest watch watchOS 26 runs on (40 mm), not only the 45 mm canvas the snapshot suite renders (`TankGlanceShowcase.canvas`).
- **Midnight:** the glance re-projects its snapshot onto its own clock through `WatchTankSnapshot.make`, as the complication's timeline does, when the app becomes active and at the next local midnight while it is open. The reducer owns the clock (`@Dependency(\.date.now)`); the view stays a function of state.
- **The buzz:** `Milestone.dailyWalkMet`, from `milestone(adopting:)`, when the same tank's walk on the same day goes from short of its goal to met. `tankCompleted` and `stageAdvanced` outrank it: one buzz a delivery, and the heavier event wins. It plays `hapticsService.dailyWalkMet()`, whose watchOS comment changes. Foreground only, like the other two, since watchOS plays nothing for an app that is not open and there is no push behind it (*Decided*).
- **Stale comments:** the snapshot handler's line about the phone's milestone notification, and the glance and widget comments that still say a stage is *floored by the stage the tank has reached* (the floor went, README §3.7.1).
- **VoiceOver:** the ring reads today's sentence; the bar reads the tank's progress in words.

**Tests**

- `WatchAppFeatureTests`: the buzz on a walk that closes; none on one already met, across a new day or on a new tank; the order under stage and completion; the re-projection on becoming active and at midnight.
- `WatchPagesSnapshotTests`: `GlanceVariant` gains the walk states as part 2's variants did.

**README to fix**

- Features §3.4: the glance and its haptics.
- Features §3.7.3: where today's walk shows.

**As built**

- **Where it lives.** `Sources/WatchUI/WatchAppFeature.swift`: `State.glanceNow`, the wrist's clock at day resolution (`nil` until the app is first active); `State.glance` and `projected(_:)`, the snapshot re-projected through `WatchTankSnapshot.make` onto `glanceNow`, keeping the phone's `generatedAt`; `isFrontmost`; `ScenePhase`, a mirror of SwiftUI's as `AppFeature.ScenePhase` is, sent by `WatchAppView`'s `onChange(of: scenePhase, initial: true)` as `.scenePhaseChanged`; `.dayChanged` and `dayTick()`, the phone tank's midnight tick copied (it re-reads the clock after sleeping, and reports only a changed day). `Milestone.dailyWalkMet`, and `DailyWalk.closesRing(openIn:)` beside it. `TankGlancePage` draws `store.glance`: `TankAccessory.Ring`, then, only with a walk, `tankBar`, a 96 pt `ProgressView` tinted green, 4 pt over its caption so the bar and the day read as the tank. SharedUI gains `tankProgressAccessibility(_:)` ("Tank, 50%"), which the rectangular accessory's bar now uses too.
- **The phone's snapshot is kept as it came, and the glance is derived from it**, where the section said the glance "re-projects its snapshot". Two reasons: `adopt` keeps the newer delivery by the phone's `generatedAt`, and carrying a walk onto an earlier day drops it, so a projection stored in place would lose a walk the phone read just after its midnight while the wrist's clock was just short of its own, and keep it lost overnight. So `.scenePhaseChanged(.active)` and `.dayChanged` only move `glanceNow`, and a delivery adopted while the app is open is drawn on the clock the glance already holds.
- **The clock runs while the app is in front, wrist lowered included.** It is read on becoming active, as the section says; the tick armed then keeps running through `.inactive`, since a lowered wrist keeps the glance on the display, dimmed, and stops only in the background (`isFrontmost`, which also keeps a tick that lands after the cancel from re-arming).
- **The buzz compares the rings as drawn**, both walks carried onto the glance's clock. So a ring carried onto today, at midnight or on opening, starts empty, and the first delivery that shows today's goal met buzzes even when the goal was met while the app was away: the phone's cheer on the first look that day. *Across a new day*, the section's no-buzz case, is a glance still on yesterday's clock (a delivery that lands before the app reads it again) or with no clock yet. A ring with no walk before it closes nothing.
- **On the wrist the goal-met buzz is the completion buzz.** `dailyWalkMet()` and `celebrate()` both play `.success` on watchOS, as they did before this part: the Taptic engine has no weight axis for the `.heavy` hit the phone adds to completion. They never land together, one buzz a delivery, but by feel a met goal and a finished tank are the same. If that should change, the option derivable from the haptic pair (README §3.7.1) is completion playing `.directionUp` and then `.success`, the milestone plus the payoff; it changes a shipped haptic, so it was left alone.
- **The 40 mm fit is arithmetic, and wants a look on a device.** Apple's HIG gives the circular family 42 pt at 40 mm (50 pt at 45 and 49 mm), and with the watch's own headline and caption type the glance comes to about 156 pt with the bar, on a display 197 pt tall with the time across its top. The snapshot suite's `smallestWatch` draws it at 162 × 197 on the iOS host, whose type and 58 pt ring are larger than a watch's, so it shows the layout rather than measuring the fit.
- **Also fixed:** the stale *floored* comments on the glance, the widget, `WatchTankSnapshot.stageIndex` and `WatchTankSnapshotCreatureTests`, and `CreatureDetailFeature.State.stageIndex`'s, which now gives the reason it still takes the stage from the scene (the bar travels to a line the steps have already crossed); the snapshot handler's line about the phone's milestone notification; two water-era comments in `WatchAppFeatureTests`; the watch deck's `WatchShowcaseView.Page.glance` doc; README Stack §2.5's line on `WatchAppFeature`. The retired manual watch capture, `WatchLaunch`'s `-uitest-screenshot-watch` seed, now starts its tank nine days back, since the glance works *Day 10* out again from `startedAt` once active.
- **`watch_tank_viewed`'s `day_number`** is now the day the glance draws, on the wrist's clock, where it was the day the phone worked out when it pushed. The two differ only when the phone has not pushed since midnight, and README Stack §11's sentence on the property says so.
- **Strings.** None new: the glance speaks SharedUI's `DailyWalk.Today.Accessibility %@ %@`, `DailyWalk.TimeLeft %@`, `DailyWalk.GoalMet` and `TankAccessory.Tank.Accessibility`, whose comments now name the watch app. No translation changed, so there was nothing to review.
- **Tests.** `WatchAppFeatureTests`: the buzz on a ring closed the same day and on one carried onto today; none on one already met, on a new day on yesterday's clock or with no clock, or on a new tank; a stage or a completion outranking the ring; `closesRing`; the glance without and with a clock; re-projection on becoming active; two midnights with the wrist lowered between; the background stopping the tick, and a late tick changing nothing; the glance report carrying the wrist's day. `WatchPagesSnapshotTests`: `active` carries 2,900 of 4,800; new are `goalMet` and `noWalk` (English, light) and `smallestWatch` (Italian, the fixture's longest caption, at 162 × 197).
- **Baselines to record:** the watch suite's `active` in every language, and its new `goalMet`, `noWalk` and `smallestWatch`; onboarding's `placement-answered-long-name` baselines, whose watch now draws the ring and the bar wherever the page has room for it. The `empty` baselines do not change. The App Store frames that draw the watch are part 5's.

## 5. The App Store frames

- **Status:** Built.
- **Job:** the frames that draw the widget and the watch show today's ring.

- `07_WidgetAndWatch` and the watch deck (`08_WatchGlance`) draw `GlanceShowcaseFixture`, which part 2 gave a walk. Check the fixture reads as an open ring at listing-thumbnail size, and that the German and Italian rows fit the medium and extra-large tiles.
- **Capturing is the user's run:** `fastlane screenshots test:07,08`, then `fastlane store_screenshots frame:07` (the watch frame is copied through), and `fastlane web_screenshots` for the landing pages. No frame is renamed, so the web repo's `tools/pixfin/content.json` does not change.
- **The caption:** `07_WidgetAndWatch` reads *"widget + watch ⌚️"* over *"Always\na glance away"* in `marketing/screenshots/src/captions.json`. Propose a line about closing today's ring; if the user takes it, write it in all nine locales.
- **README to fix:** Part IV §1: what `07_WidgetAndWatch` and the watch deck show.

**As built**

- **Nothing in the frames' code changed.** 07 and the watch deck draw `GlanceShowcaseFixture`, which carries part 2's walk (`TankWidgetShowcase.illustrativeWalk`, 4,800 of 6,400 steps on the day it is drawn), and the watch in both is part 4's glance.
- **The open ring, checked** against the last composed 07 frame, whose watch ring is the same gauge at the same size (it drew the tank's steps at 80% then). Scaled to a product-page thumbnail about 250 pt wide, the watch's ring is about 30 pt across and its open quarter reads plainly. The widget's 14 pt ring is about 5 pt there, a detail: the watch carries the ring at that size.
- **German and Italian fit both tiles at full size**, measured with CoreText (the Mac's system font) in the tiles' columns less WidgetKit's 16 pt margin: 164 pt on the phone's medium tile, 346 pt on the iPad's extra-large one. On the medium tile the time left goes under today's count: German needs 142 pt for the ring and *"Heute 4.800 / 6.400"*, and 119 for *"noch etwa 20 Min."* under it; Italian 127 and 126 (*"Oggi 4800 / 6400"*: Italian and Spanish group no four-digit number). On the extra-large tile both keep one row: German 338 of 346 (a device whose text runs a little wider puts the time left under the count, which has room), Italian 326. French is the only language that shrinks: its count needs 0.96 on the medium tile. Also seen, and unchanged by this work: German's bar label is *"48.000/60.000"*, since German has no compact form for thousands, which leaves the medium tile's bar 56 pt, the shortest of the nine.
- **The caption** is *"A ring you can\nclose today"*, chosen from three proposals, under the unchanged label, and it echoes 01_Hero's *"A fish that grows\nwhen you do"*: *"Ein Ring, den du\nheute schließt"*, *"Un anillo que\npuedes cerrar hoy"*, *"Un anneau à votre\nportée aujourd’hui"*, *"Un anello che\npuoi chiudere oggi"*, *"Um círculo que dá\npara completar hoje"*, *"今日のうちに\n完成できるリング"*, *"今天就能\n合上的圆环"* and *"今天就能\n完成的圓圈"*. **Each follows the words Apple's own Activity pages use in that country**, which the review pass checked there: Brazil says *completar os círculos* where Portugal says *fechar os anéis*, France *compléter* its *anneaux*, and Taiwan *完成* its *圓圈* where China *合上* its *圆环*, so zh-Hant differs from zh-Hans on purpose and an s2twp re-derivation would bring *合上* back. The first drafts of French, Italian and Portuguese (*"à fermer aujourd’hui"*, *"da chiudere oggi"*, *"para fechar hoje"*) read as a to-do due today, the pressure the app never puts on anyone; French keeps *today* and says the ring is within reach rather than use *compléter*, which does not fit the line. Every line was measured against compose.mjs's caption box: Portuguese is the widest, at about 97% of the iPhone width, two percentage points past any headline shipped before it and still inside the box.
- **The hand-captured widget frame (08_Widget) drew the DEBUG mock's whole count as today.** Part 2 put today's walk on the widget, the tank reads it from `MockHealthKitService`, whose one cumulative count sits on today, and that capture was the one drawing a running tank without the curated week, so it read *"Today 48,000 / 5,000"*. `AppLaunch`'s widget seed now calls the new `MockHealthKitService.useCuratedHistory()`, since the mock cannot read that flag (typed by hand as a lone token): today reads just under 7,000 against 6,400, met, as 01_Hero's does. The switch's rule is split out as `usesCuratedHistory(requested:defaults:)` and tested in `CuratedHistorySwitchTests`; the seed itself is checked by running the capture.
- **Also fixed:** the README's *mature guppy* (a sub-adult since water went, as the fixture's comment already said) and its *"ships both free"*, which under the hard paywall is *included in the subscription* (Features §4), and the same claim in the two screenshot tests' comments; the widget seed's stale *Goldie*.
- **Capturing, corrected.** `fastlane store_screenshots frame:07` does not copy the watch frame, because compose.mjs matches the watch deck by its own name, `01_Glance`: `frame:07,01_Glance` does both (README Part IV §1 now says so). And this machine's raw deck dates from 2026-09-14, before water went: water-era frames, a `06_Stats` where the deck now wants `06_Progress`, and a `02_LogWater`. So the whole deck is recaptured before anything is uploaded or goes to the landing pages (`fastlane screenshots`, then `store_screenshots` and `web_screenshots`); `web_screenshots` stops before committing anyway while the pages point at a `06_progress.webp` no capture has made.
- **Left, in the web repo:** the landing pages' 07 card (`tools/pixfin/content.json`) is titled *"Always a glance away"*, the old caption, and says *"Both free, forever."*, which the hard paywall made untrue. Not touched: another repo, and a push there deploys the site.
- **Baselines:** none. This part changes no view; the frames are the capture.

## 6. New personal bests

- **Status:** Built.
- **Job:** mark a record the reader has just set.

- **The rule** (pure, in `Progress`): a record is new when its window ended within the last seven days, today included, and the history holds at least 28 days with steps before that window starts. A day's window is the day, a week's the seven days from its first, a month's the month, up to today for the current one. The 28 days keep a new phone, or somebody's first weeks on a phone with no history, from calling every record new. A tie keeps the older record, because equalling a record is not setting one: `bestDay` and `bestWeek` already keep the earliest, and `bestMonth`, which maxes over a dictionary, is made to.
- **Where:** `MetricBests` says which of its three are new, worked out beside `metricBests(from:)` from the one read.
- **The look:** a small *"New"* capsule beside the record's value, in the accent tint, never red. Nothing else on the tab changes, and nothing announces it anywhere else.
- **VoiceOver:** the row's combined label gains the word: *"Best day, 12,400, May 3, 2026, new"*.
- **Nothing is lost when it ages out.** A tag seven days old simply goes, and a record beaten again just moves.
- **Strings:** `Progress.PersonalBests.New` in nine languages, short, since it sits beside a number.

**Tests**

- The rule: a best day today, six days ago and seven; a best week ending today and one that ended eight days ago; the current month, and last month on the third of this one; 27 and 28 days of history before; a tie with an older record.
- Snapshot code: a new best day and a new best month.

**README to fix**

- Features §3.19's Personal bests card.

**As built**

- **Where it lives.** `Sources/Progress/ProgressFeature.swift`: `metricBests(from:today:calendar:)` works out the three records and which are new from the one series; the rule is `isNewRecord(window:in:today:calendar:)`, with `newRecordDays` (7) and `newRecordHistoryDays` (28); a record's days are `recordWindow(_:startingOn:calendar:)`. `State.stepsBests` passes the tab's own `today`. `Sources/Progress/PersonalBestsView.swift`: `MetricBests.newRecords`, a set of `MetricBests.Period` (`.day`, `.week`, `.month`), and `isNew(_:)`; the tag is the private `NewRecordTag`.
- **Every window ends at today at the latest**, where the section said so only for the month. For a week that can only matter on a history shorter than seven days, which has no 28 days before it anyway. A window that starts after today (a clock set back since the read) is not new.
- **Ties are decided by the comparison, for the day as well as the month.** `bestMonth` picks the earlier of two equal months, as the section asked, and `bestDay` now does the same rather than leaning on `max(by:)` keeping the first of equal elements, which it does but does not promise. `bestWeek`'s strict `>` over an oldest-first series already kept the earliest.
- **The look is What's New's, and the view is not.** The tag copies `NewBadge`'s caption2 bold on a 15% wash of the accent, so the app has one look for "new", but it is its own view and its own key: Progress does not depend on `WhatsNew`, and the word differs where a record is not a release (ja 新記録 and zh 新纪录 / 新紀錄, against NEW and 新).
- **It goes ahead of the value**, so the three values keep one trailing edge. VoiceOver skips the tag and the row says the word as its value, after the date: *"Best day, 16,800, May 16, 2026, New"*.
- **Strings.** `Progress.PersonalBests.New`: New, Neu, Nuevo, Nouveau, Nuovo, Novo, 新記録, 新纪录, 新紀錄. A separate review pass found every value right, and its two notes are in the comment: es, fr, it and pt take the masculine, agreeing with *record*, since a feminine form on the week's row would read as a new week; ja and zh say *new record*, since a bare NEW or 新 beside a number reads as new content.
- **Tests.** New file `Tests/ProgressTests/ProgressPersonalBestsTests.swift`, on a pinned UTC calendar: a best day today, six and seven days ago; a best week that ended today, six, seven and eight days ago; the month in progress; last month on June 3 and June 7; 27 and 28 days with steps before (behind ten empty days); a week-long history setting nothing new; ties for the day, the week and the month; the windows across a year's end, a leap February and December; a window after today. `ProgressFeatureTests`: the existing bests tests on the new signature, and `bestsAreNewAgainstTheTabsToday`. `CuratedHistoryTests`: `newRecords`, below.
- **The snapshot is one test, English and light, `newPersonalBests`**, not a variant: a week of history is a new phone, and `allCardsFilled`, `planAtTarget` and `aheadOfThePlan` hold records set weeks back or too little history before them, so none could take a new record without its other cards changing too. It draws April 1 to May 19, 2026: the best day, May 16, and the best month, May, tagged; the best week, May 1 to 7, not. No existing variant draws a tag, so their baselines should not change.
- **The 06_Progress App Store frame now shows a tag.** The curated history walks a little more every week, so its best week is always its last seven days, and new; `CuratedHistoryTests.newRecords` pins that from every weekday. Its best day, the outing eight weeks back, never is. Whether its best month is new depends on the day the lane runs: the month in progress once it outwalks the last, or the last month in its first days out, and on 2026-09-27 September is both the best and new.
- **README.** Features §3.19's card, and its *Health numbers never ride an event* rule, which now says whether a record is new is not sent either, the spec's *Analytics* decision.
- **Baselines to record:** `newPersonalBests`.

## 7. How far down the Progress tab

- **Status:** Built.
- **Job:** record which cards each visit reaches, so the S-curve question is answered with numbers before anything is cut.

- **The ids:** `ProgressCard`, whose raw values are the wire ids: `goals_met`, `your_plan`, `plan_progress`, `your_companion`, `your_steps`, `changes`, `activity_level`, `activity_calendar`, `personal_bests`, `tank_records`.
- **The trigger:** each card in `ProgressScreenContent` carries `.onScrollVisibilityChange(threshold: 0.5)` and sends both transitions, `cardVisibilityChanged(ProgressCard, isVisible: Bool)`. Half on screen counts as seen, the paywall's threshold.
- **The bookkeeping:** `visibleCards`, what the scroll view last said, and `reportedCards`, this visit's. A card reports when it turns visible, has not reported this visit, and the tab is in front. `tabReappeared` clears `reportedCards` and reports every card in `visibleCards`, so the cards on screen when somebody comes back count for the new visit whether or not the scroll view says so again.
- **In front:** the paywall found that `onScrollVisibilityChange` measures against the scroll view's own bounds, not the screen (`deferredBenefits`), and a load that lands while another tab is up resizes cards with nobody looking. So the tab reports leaving (`.onDisappear`; check on a device that a tab switch fires it), and a card that turns visible while it is away waits in `visibleCards` for the next visit.
- **`position`:** 1-based among the cards drawn this visit. Your companion, Changes and Activity level are conditional.
- **The event:** `progress_card_viewed { progress_card, position, is_premium }` from the analytics closure, reading the sets before the reducer runs, as the paywall's does.

**Tests**

- Once per visit; a return reports what is on screen again; a card that turned visible while the tab was away reports on the next visit and not before; positions with and without the conditional cards; the event carries nothing from Health.

**README to fix**

- Stack §11: the new event and why its property is not `card`.
- Features §3.19: the tab's analytics.

**As built**

- **Where it lives.** `Sources/Progress/ProgressCard.swift`: the ten ids, declared in the order the tab draws them. `ProgressFeature.State`: `visibleCards`, `reportedCards`, `isInFront`; `drawnCards` and `drawnCards(from:)`, built on `drawnChanges(from:)` and `drawnActivityLevel(from:)`, which are now what `ProgressScreenContent` draws Changes and Activity level by, so the view and the positions share one rule; `cardsOnScreen`; and `positionToReport(_:)`, which the reducer and the analytics closure both read, so they cannot disagree about what was reported. Actions `cardVisibilityChanged(_:isVisible:)` and `tabDisappeared`; `beginVisit`, run by `.onLoad` and `.tabReappeared`; `cardViewedCommand`. The view side is `reportsVisibility(of:to:)`, a fileprivate `View` helper on every card, and `.onDisappear` on `ProgressTabView`. Analytics: `progressCardViewed` and `progressCard`.
- **The first load starts a visit too**, where the section named only `tabReappeared`. `.onLoad` is `.task`-backed, so the cards at the top can say they are on screen before it arrives: they wait in `visibleCards`, and the load reports them after `progress_viewed`, as a return does. `.reload` shared `.onLoad`'s case; it has its own now, since a reload is not a visit.
- **A visit starting forgets a card no longer drawn**, whatever the scroll view last said: a card taken out of the stack says nothing on its way out, so Your companion, gone with its tank while the reader was on the Tank tab, would otherwise have counted on the return. Not covered: a card taken out while on screen and drawn again off screen before the tab is left reads as on screen at the next return.
- **Position is where the card stood when it reported.** The first load's cards wait on the history, so Changes and Activity level are drawn only once it lands, and a calendar reached while it loads is fifth, where after it is eighth.
- **In front means the tab, not the app**, as a visit does: coming back to the foreground is not a new one. A card that moves on screen with the app in the background and this tab selected reports at once, and the delivery gate drops it (README Stack §11), so it goes unreported for the rest of that visit. A background step delivery changing Your companion's height is the one way that could happen.
- **Half of a card taller than twice the visible area never fits on screen.** No card is that tall at the default text sizes; at the largest accessibility sizes the longest may never report.
- **Left to check on a device**, as the section asked: that a tab switch fires `.onDisappear` (`TabView` keeps the tab alive). If it does not, `isInFront` stays set while the tab is away, and a card moved by a read that lands on another tab reports with nobody looking, which is what the flag is for.
- **Tests.** `ProgressFeatureTests`, under *How far down the tab*: the ids and their order; the cards drawn with a tank, without one, while the history loads, under the Connect prompt, and with Activity level but no Changes; a card reporting once a visit; the cards on screen before the first load counting for it; a return reporting the cards on screen, and the scroll view saying so again reporting nothing more; a card turning visible while away reporting on the next visit, after its `progress_viewed`; a return leaving out a card no longer drawn; a reload starting no visit; the payload in both tiers, and nothing else in it. The existing exhaustive `.onLoad` and `.tabReappeared` sends now assert `isInFront`. `AnalyticsBackgroundDeliveryTests` lists the event among the gated ones.
- **Strings:** none. **Baselines:** none change. The visibility reports draw nothing, and Changes and Activity level are drawn under the conditions they were.

## When the work is done

1. Check that every part's *README to fix* was done.
2. Read every part's *As built* note for anything left to the end, and grep the catalogs and the store copy for claims the parts made false: anything calling the watch or lock-screen ring the tank's progress (README §3.4, `Complication.Description`, the paywall's `Paywall.Benefit.WidgetAndWatch.Body`, onboarding's placement and how-it-helps pages).
3. When 3.0.0's What's New is written (README §3.22; `Changelog.swift` has no 3.0.0 release yet), today's ring on the widget and the watch is one of its lines.
4. Remove the pointer from README §3.7.3, and delete this file.
