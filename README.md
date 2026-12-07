# Pixfin

> 2D-cartoon aquarium iOS app: walking grows a named creature in a tank.
> TCA, Swift 6 strict concurrency, iOS / watchOS 26, SPM, Xcode 26.

This file is the **condensed** spec, loaded into every conversation. The full spec,
with every rationale, measurement and history note, lives in four files that are
**not** auto-loaded. Read the relevant one before working in its area:

| Part | File | Covers |
| ---- | ---- | ------ |
| I    | [docs/Features.md](docs/Features.md)       | Product: mechanic, every screen, monetization, roadmap, competitive research |
| II   | [docs/Stack.md](docs/Stack.md)             | Architecture, modules, persistence, widget/watch, StoreKit, analytics, fastlane |
| III  | [docs/Conventions.md](docs/Conventions.md) | How a feature is built: TCA patterns, navigation, deps, testing, localization |
| IV   | [docs/Marketing.md](docs/Marketing.md)     | Screenshots, store metadata, creative assets, landing pages |

Cross-references read "Features §3.7.1", "Stack §11", "Conventions §13.2", "Part IV §2";
section numbers restart per part and match the headings in those files. "Marketing repo
§N" points into the separate `RJLabs.Marketing.Pixfin` repo.

**Keeping this file light.** Add a line here only for a rule every session needs; put
detail, rationale and history in the `docs/` part it belongs to. Keep this file under
1000 lines.

---

# Part I: Features (condensed - full: docs/Features.md)

## Product in one paragraph

Walking (HealthKit steps) grows the tank's single creature through its species'
growth stages; the full steps bar matures it, archives it to a gallery as a named
character, and the user starts a new tank. Positioning: the unclaimed lane is
**aquarium framing + steps + a named, biologically-maturing, collectible creature**.
Lead every asset with Pixfin the diving buddy, the app's face, alongside creature
attachment and the collection loop; never the metric pairing. Ad-free forever, no tracking, 4+ rating. Grown organically (TikTok /
Instagram, creator seeding, ASO); the one paid channel is Apple Ads search, US only, EUR 10 a day, CPA
goal ~$4.50, tuned weekly by `marketing/ads/apple/optimize.py` (Marketing §4). No other paid ads,
except a one-off X video test in Japan, 8-10 Dec 2026 (Marketing §4).

- **Available** worldwide except China mainland; **marketed** US + GB.
- **Localized** to en-US (+ en-GB, en-AU, en-CA, en-NZ spelling), de, es, fr (+ fr-CA),
  it, pt (Brazilian), ja, zh-Hans, zh-Hant. Others fall back to English.
- **Metrics:** steps only. Water logging was removed (2026-09); the planned sleep and
  mindful-minutes releases were dropped (2026-11-23).
- **Competitor labels** (named apps are never written down): the steps-garden
  precedent, the water-aquarium incumbent, the benchmark rival (steps + water tracker,
  paywalls widget/watch), the cozy-companion leader, the steps-creature gacha app, the
  idle-aquarium incumbent, the closest convergence. Definitions: Features §1.

## Core mechanic (Features §2, §3.7)

- **One creature per tank**, chosen by the user (never RNG) from the tank theme's roster,
  named by the user. Starts at stage 1.
- **One bar.** The steps bar has `stageCount − 1` growth segments
  (`Tank.growthSegmentsPerBar`); each segment walked advances one stage; the full bar
  matures the creature and completes the tank. No dead final segment.
- **Constant size.** A stage is a sprite change (form, colour, detail) at the same
  on-screen size; never a size increase.
- **Budget by tank ordinal** (`ProgressionBudgets.stepsBudget(forTankOrdinal:)`):
  40,000 (1st), 50,000 (2nd), 60,000 (3rd+). Theme/species never change effort, only
  granularity. `lifetimeTanksStarted` increments at tank creation.
- **Steps anchor at the tank's `startedAt`** (`currentLifetimeSteps` = steps since this
  tank began); `tankStartStepsSnapshot` is kept at 0.
- **The journey** (Features §3.8.1) is the scripted scenery the creature swims through;
  its own resolution (`stepsSegmentsPerBar`, 5 for every journey). Both segment counts
  are snapshotted on the `Tank` at creation and immutable.
- **Stage follows the bar both ways** (the old `highestStageIndexReached` floor was
  removed). `ProgressionFeature.lastStageIndex` only rises, so a round trip replays no
  events. `restoredFromCloud` stops a CloudKit restore replaying stages.
- **The bar travels, never cuts:** animated linearly at 2 s per growth segment (≥0.5 s a
  travel, no ceiling), stopping at every stage line until the stage-up
  (`stageTransitionFinished`) plays; `StepsBarTravel` drives it. The drawn tank
  (`displayedGrowthSegment` / `displayedStepsSegment`) follows the bar, while analytics,
  widget, watch and share read the live stage.
- **Off screen the drawn tank holds**; the return (foreground or tab switch) plays the
  catch-up and its owed stage-ups (`pendingStageAdvances`). A tank started off screen
  snaps (`displayedTankID`). Nothing waits on a background effect.
- **Completion** (Features §3.7.1): archival waits for the travel to reach full, off screen
  too (held for the return's fill), then for a Pixfin stage-up line still up to be read (it then
  congratulates in place). The last line's stage-up is not played on the active screen
  (`completionStageUpHeld`): the creature stays a stage short until it has glided down into its
  completed place (`creatureSettledInPlace`), then transforms there as the in-scene bloom (no
  push), never on the way; `tank_archived_to_gallery` is the canonical
  completion event (build funnels on it, not `progression_tank_completed`); completed
  screen keeps the live scene, a Share circle beside "Start a new tank" (no stats card: Pixfin
  says the days and steps after congratulating). Tanks 1-2 have no circle: Pixfin offers Share /
  Not now (tank 2 only), then points at "Start a new tank", which fades in once that line is in
  whole; no
  auto-advance. Share (circle or Pixfin's offer) on a tank that kept memories opens a picker sheet
  of their cards, the portrait card last (`CompletionShareFeature`). A full bar found at launch is reconciled (`tankCompletedOnLaunch`).
  Rating: Pixfin asks once per install with one button (Rate Pixfin, no Not now; it stays until tapped, and one cut off by leaving the tank is asked again, on the completed screen straight away, drawn whole, with no second congratulation), on the 4th tap
  in a row on a first tank past 15,000 steps, else on that tank's celebration (Features §3.7.1).
- **Mid-tank abandonment is forbidden**; theme and species are locked; name and colour
  morph are editable until completion and freeze at archival.
- **Haptics:** stage advance = one `.heavy`; completion = `.heavy` + `.success`.
- **Never punish the user** (§5 principle 1): no streaks, no failure states, no red,
  nothing lost on a missed day.

## Navigation (Features §3.0)

4-tab bar on iPhone / `NavigationSplitView` on iPad: **Home** (Tank, or the theme step
when there is no tank), **Progress**, **Gallery**, **Settings**.

- With no tank, the Home tab's root *is* `ThemePickerFeature` (no empty state). The
  hard paywall's `.fullScreenCover` lives on the Tank navigation stack (not `TankView`),
  and the gate brings the Tank tab forward. The colour-morph sheet is also on the stack
  (naming step, Encyclopedia "Use"); the creature detail sheet nests its own.
- `TankView` is built mid-session when a tank is seated; `tankReportAlreadyMade`
  suppresses the duplicate load report.
- Other surfaces: walk reminders (sheet from Settings' Walk reminders row), HealthSync (no UI),
  Encyclopedia (tap the creature for its detail sheet; "Browse all species" in Gallery nav bar),
  onboarding (full-screen, replayable from Settings), paywall, What's New.

## Feature summaries (full rules in Features §3.x)

- **§3.1 Widget:** eight families (small/medium/large, iPad extra-large, iOS 27
  extra-large portrait, three lock-screen accessories). Static snapshot over the tank's
  own water (dark palette, white type), today's walk ring + tank bar. Tap → Tank tab
  (`widget_opened`); adoption `widget_active` once per process at first activation.
  Free within the subscription forever.
- **§3.2 Animation:** SpriteKit swim cycles, idle behaviour, double-tap reactions (no takeover).
- **§3.3 HealthKit:** reads steps only, writes nothing. Permission is requested in
  onboarding; `HealthSyncFeature.start` only probes (`stepsReadAccess()`, three-valued:
  `.readable` / `.notReadable` / `.unknown` for a locked store) and arms the observer. Reads count only samples
  that began inside the window (`.strictStartDate`, ending now), and the tank's count is held to
  300 steps a minute since it started (`plausibleSteps`), so a bogus sample can't finish a tank.
  Re-probe (`.refreshAccess`) and re-read steps (`.refreshSteps`) on every return to the
  foreground and when the onboarding replay closes. On `.unknown` change nothing; ask
  again on unlock (`ProtectedDataService`). Observer is armed at process launch from the
  app delegate. "Open Health" surfaces show `HealthAccessGuideSheet` (pictured iOS 27
  Settings path, ending on Full Access), with iPad and iPhone Duo variants.
- **§3.4 Watch:** a single glance page (creature, today's ring, tank bar, Day N · stage)
  plus complications (SharedUI `TankAccessory`), synced over WatchConnectivity,
  re-projected onto each timeline entry's date. Haptics from snapshot transitions.
- **§3.5 iCloud sync:** CloudKit, automatic, included.
- **§3.6 Push:** only the user's own walk reminders, and none to a non-subscriber past the free
  tanks (`PremiumGate.allowsWalkReminders`; the tank re-queues at archival to clear them). The trial reminder the paywall's
  reminder page queued (until 2026-11-20) is only withdrawn at launch now, for trials still
  running (TODO: remove). The tank-completion push was
  removed (could not be delivered reliably); don't re-add it without a different
  mechanism (a pre-scheduled local notification).
- **§3.7.3 Today's walk:** under the steps bar. Goal = 7-day average (recorded days) +
  500, floor 1,000 (`DailyWalkGoal`); starter goal from the onboarding activity answer
  until 3 recorded days. Time left at ~100 steps/min. No projection line on the tank
  (dropped for the buddy's room); Pixfin says it after its hello, and its stage-up tease reads it. Met → once-a-day loop-the-loop + `.success`, only when visible
  (`dailyWalkCheeredDay`). Steps and goal never leave the device in analytics.
- **§3.7.4 Diving buddy:** named Pixfin like the app, first person, never translated, nothing
  gendered agreeing with it. Always on and always on screen, resting between visits (a tap on it
  is a `tapped` visit); one visit at a time on the cheer's conditions (readable steps
  not needed: its hello then points at the connect note), peeking over the steps panel, a bit bigger than on
  the onboarding diver page and close to the right edge, while it talks the creature rises to the top of the water (on a wide landscape tank it stays, its line and buttons beside it, `TankDiverSideLine`) and its line centres between the
  creature and the panel, 16 pt clear of each (the buttons when completed, creature unmoved): hello on every launch and
  return from 10+ minutes in the background (a quicker return gets the reveal line; opens on "Day N with {name}! Stage: {stage}." only when the day, stage or tank changed since it last said it, then its hello line in place, then "Keep it up and {name} reaches the next stage {today / tomorrow / by Thursday}." while that projection is honest (≤6 days) and no tour step or offer follows; a tap
  skips ahead), a reveal line whenever the tank comes back into view with the app open (tab switch, sheet closed;
  `revealed`), goal met (high five on the loop),
  stage-up (one visit per run), completed (stays), a once-ever tap tip ending the first hello
  ("Psst! Tap me any time…", `diverTapTipSaid`; a ghost finger taps the helmet once as it is read), the tour's voice offer in place of its next
  line after the tip (tap, reveal or after a hello; Turn on voice / Not now, then where Settings
  keeps the switch, said aloud once on; asked once, `diverVoiceOfferAnswered`), then in place the camera demo
  (a line, then the diver taps the memory button, jumps into a pretend memory card's park picture, a flash and shutter click take it, jumps home, the card fades, then from its perch says the memories are in the Gallery; nothing opens, unreported; `TankDiverTapDemo`, shown once, `diverCreatureTapDemoShown`; a tap on its line starts it), and
  the tour's widget offer after a hello (on the next look after the demo; Show me how / Not now buttons; the how-to never opens on its own);
  then, a day or more after the last demo (`diverTapDemoDay`), one touch demo a talk, in order and each once: the single tap (it taps the creature, rides a pretend sheet up by its armpits and pushes it down), the double tap (a reaction), the long press (bubbles), each skipped once the reader has made that touch themselves (`diverCreatureTouchesKnown`; a reader who saw the old all-in-one demo gets none); no demo is ever repeated, even one cut off (marked shown as it begins),
  every offer is made once, marked as it begins, so one cut off before it is answered is never repeated; then once each, one a talk: the weather offer (switch off; Turn on weather / Not now, prompting for location
  if never asked, opening iOS Settings if refused before), the sound offer (sound off; Turn on sound / Not now,
  `diverSoundOfferAnswered`; the tour's step until 2026-11-23) and the walk reminders tip (none on). Any visit with buttons
  fades the steps panel for them; the diver stays put. On an iPad every diver (tank and tour) grows by
  one rule, `DiverSizing` (40% of a page ≥600 pt wide, ≤420 pt; the tank 55%, ≤540 pt), its line keeping its phone width. Never delays anything;
  `diver_*` events carry `moment`, never the line. **Pixfin's voice** (2026-11-23): with
  `@Shared(.diverVoiceEnabled)` on (off by default, device-local; the voice offer or Settings' Sound
  section), every revealed line is read aloud by `DiverVoiceService` (AVSpeechSynthesizer, best installed
  male voice for the language, `.ambient` session), cut off when the line changes or leaves; on the tank a line whose time is up stays until the voice has finished it (≤10 s more); silent under VoiceOver.
- **§3.8 Themes:** order Freshwater · Amazon River · Tropical Reef · Satoyama · Deep Sea
  (`SpeciesTheme.allCases`, drives picker, Encyclopedia and Gallery). Nothing is
  preselected on theme, scene or species steps; Continue stays live and raises a
  non-red line. Primary CTA pinned below the scroll view (VStack, not
  `safeAreaInset`), accent-tinted glass. Inline nav titles over water (never large).
- **§3.8.1 Journeys:** 19 journeys, all `segmentsPerBar: 5`, stored by id forever
  (retire = remove from picker, keep data). River Storm excludes the weather sky.
- **§3.8.2 Ambient audio:** one gapless loop per journey (`<journeyID>.m4a`), opt-in and
  off by default (the switch governs the soundscape only; creature reactions, bubbles and
  stage-up always sound), `.ambient` + mixWithOthers, −29.3 LUFS over 28 s. The soundscape and the
  creature's sounds are silent under a full-screen paywall (`isUnderFullScreenCover`). Thunder is a
  flash-synced one-shot, not part of a loop.
- **§3.9 Gallery:** grid is the bundled catalog (32 species, 5 biome sections), one cell
  per species (collected / dimmed undiscovered). Collected cell → species roster;
  roster row → archived-creature entry. Name frozen at archive. Share cards: creature
  portrait (completed tank, gallery), whole roster, a memory (Share in its viewer: that day's
  steps over the photo, no creature or day number); the day-N progress card has no door
  since the tank's pills went. Header: species and habitats
  collected, nudge line, creatures raised, days active. A segmented control in the bar
  switches Collection | Memories (every tank's memories, running tank first, then newest
  archived; remembered per device, `gallerySegment`); an archived entry shows its own
  tank's memories.
- **§3.10 Onboarding:** a 21-page question tour (concept → companion → naming → meet →
  diver ("Meet Pixfin") → questions → Health → walk time → weather → reminders → building → plan → commit),
  then straight to the chosen companion's tank (no paywall; the first two tanks are free). Rules: every answer comes back somewhere; permission pages end
  in Continue that presents the system prompt (no skip before it, App Store 5.1.1(iv));
  every way off a page leads forward; HealthKit numbers and body answers never leave
  the device; no adjective agreeing with the companion's name; no rating ask
  (Pixfin asks on the tank, Features §3.7.1); only honest numbers.
- **§3.11 Accessibility:** Dynamic Type, VoiceOver, high contrast (see Conventions §6.8-6.9).
- **§3.12 Naming:** empty field with a per-species suggested name as placeholder
  (`Species.<id>.SuggestedName`) in the new-tank flow; the tour's naming page opens holding
  it, keyboard up the whole page, Return = Continue; 32-character cap (characters, clamped one turn later,
  never at persistence); "12/32" counter; vertical fields, newlines stripped, Done
  dismisses. A single tap on the creature opens the detail sheet (stats: stage, day,
  steps, then the tank's memories; so does the completed header's name; VoiceOver activates the scene); double tap plays a random reaction (plume
  included); long press holds a bubble stream.
- **§3.13 Decor:** deferred; `decorPlacements` stays `[]` in the schema.
- **§3.14 Encyclopedia:** real species, real facts; every section open to all; species
  entry has a collection strip and a "Raise" nav-bar CTA (hidden mid-tank); each colour
  morph has its own entry with a "Use" CTA.
- **§3.15 Tank chrome:** no quick-stat pills, name or day line (all removed 2026-11-21):
  the active tank is the water and the steps panel, plus one exception: a round glass
  camera button top right, *Add a memory* (§3.15.2, one memory per day, synced to iCloud),
  faded whenever the panel fades. Colour morphs change from the colour
  row in the creature detail sheet (the tank's morph button went 2026-11-22). Reminders live in
  Settings, sound and Pixfin's voice in Settings' Sound section, sharing on the completed screen.
- **§3.15.1 Weather sky:** on by default with When-In-Use location; WeatherKit forecast,
  30-minute cache, 8 s bound, neutral "Weather unavailable" sky on failure (tap to
  retry). Apple Weather attribution mandatory. Never send location or weather to
  analytics.
- **§3.16 Paywall:** see Monetization below.
- **§3.17 Settings:** Widgets (live previews → how-to sheet), Permissions (Health,
  Notifications, Location: never-asked rows present the system prompt), Reminders (Walk
  reminders row → the schedule sheet, its only door; count on, or "Off"), Appearance
  (System/Light/Dark, weather switch, theme, language deep link), Sound (ambient sounds,
  Pixfin's voice), Help (replay
  tour, feedback), About (What's New, Website, Privacy, Terms at
  `rjlabs.app/pixfin/v2/`, Write a Review, Version), DEBUG section in dev builds.
  **No destructive data actions anywhere.** Legal paths are version-pinned: never
  reshape a segment builds already point at.
- **§3.18 Light/dark:** follow system with in-app override; no hex literals.
- **§3.19 Progress tab:** Goals met, Your plan, Plan progress, Your companion, Your
  steps, Changes, Activity level, calendar, personal bests, tank records. No streaks,
  nothing red, `planStartedOn` is a date never a number, health numbers never in events.
- **§3.20 Feedback:** one free-text field → mail composer to support@rjlabs.app with an
  attached diagnostics file (no PII).
- **§3.21 Language:** iOS per-app Preferred Language (Settings deep link), no in-app
  switcher. Notification copy is resolved in-process and re-queued at every launch.
- **§3.22 What's New:** changelog screen keyed by frozen slugs; "New" badge from
  `lastSeenChangelogVersion`; auto-presents on major/minor updates only, once scene is
  active, never while the hard gate is held or up.

## Monetization (Features §4, §3.16)

- **Hard paywall after the second tank** (two free tanks since 2026-11-30; one before). The
  tour hands over to the companion's tank (`tourHandOff`, paid or not); a user who has started
  fewer than two tanks (`PremiumGate.isFreeTankDue`: no running tank, and fewer than
  `freeTankCount` by the larger of `lifetimeTanksStarted` and the Keychain records
  `@Shared(.firstTankStarted)` / `.secondTankStarted`, which survive a reinstall) is never
  gated. The free tanks are the trial: **no free trial** on the plans (since 2026-11-24). Yearly $44.99,
  Monthly $9.99; special offer yearly $22.99 (no trial either), sold only after a genuine
  cancel at Apple's sheet (behind the "gift" page) or the Home Screen gift quick action
  (offered only once the second tank is done); the resubscribe banner was removed
  2026-11-24. Lifetime ($79.99) is off sale but still restored.
- **Grace:** an unfinished tank keeps everything until it is done (the free tanks
  included); the gate closes at the third tank's naming confirm.
- **The door is the naming confirm** (2026-11-24): "Start a new tank" opens the new-tank
  flow for everybody; past the free tanks, confirming the name without a subscription
  keeps the tank (`@Shared(.newTankDraft)`) and raises `new_tank_gate` on it. Every paywall
  that can start a tank opens on the kept one, and a purchase starts it. **A launch or the
  tour's end shuts the gate only while a tank is kept**; with nothing named, the app opens as
  it was left. DEBUG builds keep the Keychain flags in an App Group file (`MockKeychain`).
- **Gate entry points:** `launch_gate`, `new_tank_gate` (`onboarding_completed` kept as
  the gate's reason at the tour's end; it no longer presents); offer
  `home_screen_gift` (`resubscribe_banner` retired). No ✕; only purchase, restore, redeemed code
  or grace dismiss it. Decided on StoreKit's answer, never the entitlement default.
- **Pages:** P2 prices (Pixfin above two plan cards, Yearly preselected: it recaps the last
  finished tank (grown creature, days and steps, its memories when it kept any, then steps a day before Pixfin vs. during
  that tank when it rose, else species found) then introduces the chosen creature,
  `PaywallDiverRecap`; numbers never reported), the only page → P2b gift → P3 special offer → P4 hand-off (purchase starts
  the kept or chosen tank). P0 carousel removed 2026-11-24, P1 showcase and P1b reminder
  2026-11-20 (`value`, `showcase`, `reminder` step ids retired). The paywall's look is to be
  redesigned. One paywall, no per-entry variants.
- **Nothing past the gate locks anything.** Colour morphs are free.
- **Never:** ads of any kind, tracking SDKs, ATT, a weekly tier, rarity tiers / gacha,
  progression boosts, standing between a subscriber and cancelling.

## Design principles (Features §5)

1. Never punish the user. 2. (Legacy) free tier must work - now: widget, watch and sync
are never paywalled separately. 3. Widget is the product. 4. Animation quality is
differentiation. 5. Notifications must earn attention. 6. Family-safe: no ads, no
tracking, 4+. 7. Multi-device is table stakes. 8. Every milestone looks good in a
5-second screen recording.

---

# Part II: Stack (condensed - full: docs/Stack.md)

## Baseline (Stack §1)

iOS + watchOS 26 minimum (Liquid Glass required, no `#available` fallbacks), Swift 6,
SPM only, universal iPhone + iPad. Two xcconfigs: Debug (`.dev` bundle/App Group,
side-by-side) and Release (TestFlight + App Store). No staging.

## Architecture (Stack §2)

- Every feature is a TCA `@Reducer`; no MVVM. Phone, widget and watch share reducers /
  models through package products.
- **`@Shared` slices** (Stack §2.3): `currentTank`, `galleryRecords`, `daysActive`,
  `lifetimeTanksStarted`, `planStartedOn` (CloudKit-mirrored in RELEASE);
  `iapEntitlements` (written only by `SubscriptionService` impls); `onboardingProfile`,
  `dailyWalk`, `newTankDraft` (device-local); `tankMemories` (CloudKit-mirrored per memory in
  RELEASE; photos in iCloud, the device keeping thumbnails and caching full sizes, Stack §5.5);
  `firstTankStarted`, `secondTankStarted` (Keychain, outlive the app). App Group `group.app.rjlabs.pixfin`.
- **`PremiumGate`** (`Models`) holds gate policy; `evaluateHardGate` applies it in one
  place. Invariant: anyone who can see the app has everything.
- **Dependencies** (Stack §2.4) are `@DependencyClient`s in `AppDependencies` (Live /
  Preview / Test). Audio services live in the leaf `AudioServices` target.
  `HealthKitService.swift` is `#if os(iOS)` (never `canImport`), or watch upload fails
  ITMS-90683. Health usage strings are app-target only.
- DEBUG on the simulator uses mocks as `liveValue` for HealthKit, notifications and
  location; a device build uses the real services.
- **Watch** (Stack §2.5): phone is the source of truth. `WatchSyncFeature` fans one
  `WatchTankSnapshot` to the watch (`updateApplicationContext`) and the widget
  (`WidgetSnapshotStore` + `reloadAllTimelines`). Creature art crosses as one
  downscaled sprite file (`CreatureSpriteCache`, keyed `CreatureSpriteKey`, variant
  included); the watch can request a missing sprite.

## UI layer (Stack §3)

- SwiftUI chrome with Liquid Glass; SpriteKit tank scene via `SpriteView`; widgets in
  WidgetKit; watch in SwiftUI.
- **Glass only through SharedUI helpers:** `glassProminentButtonStyle()`,
  `glassButtonStyle(tint:)` (over-water CTAs; every forward control is tinted),
  `glassSurface(in:interactive:)`. They fall back to opaque when
  `pixfinGlassEnabled` is off (snapshots) or Reduce Transparency is on.
  **Every interactive glass surface needs a `.contentShape`.** Bar items take system
  glass, no style helper.
- **Water scene** (Stack §3.1.1): `TankBackgroundView` (leaf target `TankBackground`),
  gradient + light rays + SpriteKit particles, shared by tank, onboarding, pickers,
  gallery (Open Water), encyclopedia (Kelp Garden), paywall. Active and completed tank
  share one scene instance keyed `.id(tank.id)`. Over-water text uses
  `sceneOverlayForegroundStyle` / `sceneOverlayNavigationBarStyle` (pass `nil`, never
  conditionally apply the modifier). Particle density/pace is one standard for every
  journey (coverage-based); textures are procedural; the field is pre-rolled.
- **Share cards** (Stack §3.1.2) draw the journey water via `ShareWaterBackdrop` +
  `StaticParticleField` (Metal doesn't render offscreen); ink measured per palette.
- **No control pulses.** Tint makes forward controls findable.
- **Localization** (Stack §3.3): String Catalogs only, per-feature
  `Sources/<Feature>/Resources/Localizable.xcstrings`. Regional languages are complete
  copies of the parent (iOS doesn't fall back per key). zh-Hant is derived via OpenCC
  `s2twp` plus a correction list (check 游/遊, 主畫面, 只/隻, 里, units, 牠/它).
  Gendered-language rules: never put an agreeing adjective or determiner next to an
  interpolated name or species unless the species string carries its own article
  (pt, de, it). German uses `du`, spaced en dash, full `-e` imperatives.
- **Colours** (Stack §3.4): semantic or asset-catalog colours only, Light + Dark
  variants; `ThemeBackdrop` pins dark stops under white text.
- **Audio** (Stack §3.5): `AmbientAudioService` actor, `AVAudioEngine` gapless loop;
  every command carries a sequence and stale ones are dropped.

## Modules (Stack §4)

One `Package.swift`, one target per feature (folder drops the `Feature` suffix;
reducer keeps it). Thin Xcode targets: `App/` → `Root`, `Widget/` → `Widgets`,
`Watch/` → `WatchUI`, `WatchWidget/` → `WatchComplications`. Each holds only its `@main`.

DAG rules (compiler-enforced): `Models` at the bottom; `SharedUI`, `AppDependencies`
on `Models`; leaf features on those three; mid-tier (ThemePicker, CreatureDetail,
Gallery, Settings, Progress) may depend on leaves they present, never on each other;
`Tank` aggregates; `AppRoot` → tabs + HealthSync; `Root` → AppRoot + Onboarding.
Children talk to parents only via `delegate`.

**`CreatureArt`** is a separate local package (`Packages/CreatureArt/`, ~115 MB of
sprites). Only `Root` and `AppTesting` (and `AppDependenciesTests`) link it. Never add
it to `SharedUI`, `Widgets`, `WatchUI`, `WatchComplications`: a resource bundle is
copied into every product that links it (the watch has a 75 MB limit). `SharedUI`
resolves it at runtime by name.

## Persistence (Stack §5)

- `swift-sharing` only (no SwiftData/Core Data): `.appStorage`, `.fileStorage` (App
  Group), `.inMemory`; RELEASE wraps irreplaceable slices in
  `.cloudKitMirroredFileStorage` (record type `MirroredValue`, one JSON blob per slice,
  last write wins, restore only into empty local slices). DEBUG never touches CloudKit;
  `galleryRecords` is in-memory and seeded in DEBUG.
- **Gallery = metadata only** (~1 KB per record), re-rendered from the sprite atlas; no
  thumbnail cache, `LazyVGrid`, references not copies.
- Removing a persisted key is safe (decoder ignores it); renaming is not
  (`growthSegmentsPerBar` persists as `waterSegmentsPerBar`).
- **Creature asset names** (Stack §5.3.1): `<Species.id>-hero`,
  `<Species.id>-<GrowthStage.id>`, `<Species.id>-photo` (photo in `Encyclopedia`'s
  bundle); morphs infix the variant id. Ids are kebab-case, verbatim, frozen once
  shipped. Missing art falls back to a per-silhouette SF Symbol. Never hand-keep a list
  of which assets exist; iterate the catalog. A new species also needs
  `Species.<id>.Name` in SharedUI (no fallback). Generation prompts: Stack §5.3.2
  (species) and §5.3.3 (colour morphs).

## Platform integrations

- **HealthKit** (Stack §6): observer + hourly background delivery; re-probe on
  foreground; completion handler called after the read.
- **Widget** (Stack §7): reads the cached snapshot file; `TankWidget.supportedFamilies`
  is the declared list (tests hold layouts to it); midnight entries re-project the day.
- **StoreKit 2** (Stack §8): on-device only. Purchase via
  `Product.purchaseConfirmingInActiveScene()` (never the scene-less `purchase()`).
  `.cancelled` (user said no) vs `.storeKitCancelled` (StoreKit refused) are distinct.
  If `currentEntitlements` is empty, also read subscription status. One
  `Transaction.updates` iterator in the app; it finishes only its own products and
  reports offer codes (`offer_code_redeemed`). No `Status.updates` listener (it went
  with the resubscribe banner).
- **Notifications** (Stack §9): local only; walk reminders as dated one-shots under
  `pixfin.walk-reminder.`; clear the old `pixfin.water-reminder.` prefix too.
  `NotificationPresenter` shows foreground banners and reports taps (`push_opened`).

## Testing (Stack §10)

`TestStore` for reducers, `swift-snapshot-testing` for views (iPhone + iPad, light +
dark, language axis), XCUITest (`PixfinUITests`, own `UITests.xctestplan`) for e2e,
StoreKit config files for IAP. No network in tests.

## Observability (Stack §11)

- **PostHog EU** (`eu.i.posthog.com`, hardcoded), anonymous, `personProfiles = .never`,
  all autocapture off except lifecycle events. Release-only (token in Release xcconfig).
  **Sentry** for crashes (Release DSN only; MetricKit on iOS). `OSLog` subsystem
  `app.rjlabs.pixfin`.
- **Never send:** HealthKit numbers (not even bucketed), location/weather, the
  companion's name, goal/activity answers, any PII.
- **Background delivery gate:** `AnalyticsServiceImpl.flush()` drops events in the
  background unless `AnalyticsEventId.isDeliverableInBackground` (default false;
  pinned by `AnalyticsBackgroundDeliveryTests`).
- Screens report only when someone is looking: covered loads report on reveal; a
  background-relaunch load owes its report to the first activation. Every reveal (pop,
  sheet dismiss, tab return) re-announces `$screen`; re-tapping the selected tab is not
  a reveal.
- Shared creature context on view events: `tank_id`, `species_id`, `journey_id`,
  `creature_stage`, `creature_stage_index` (absent tank → absent properties, never
  blank). Retired event ids are never reused (lists in Stack §11).
- Temporary device diagnostics: `os.Logger` category `diag`, `.notice`,
  `privacy: .public`, removed after use. (For local debugging the user prefers `print`.)

## Security & dependencies (Stack §13-14)

Packages: TCA, swift-sharing, swift-dependencies, swift-snapshot-testing, PostHog,
Sentry. No Firebase, no ad SDKs, no remote config, no IDFA/ATT. HealthKit data never
leaves the device or the user's own iCloud.

## Release (Stack §16)

`fastlane beta`: read HEAD → bump `CURRENT_PROJECT_VERSION` in
`App/Configs/Shared.xcconfig` → Release archive → TestFlight upload → set "What to Test"
(HEAD commit message, trailers stripped, ≤4000 chars) → commit the bump last (reverted on
failure). Every Apple target inherits the build number from the xcconfig (extension
`CFBundleVersion` must match). Auth: App Store Connect API key via gitignored
`fastlane/.env`. fastlane installed via Homebrew.

---

# Part III: Conventions (condensed - full: docs/Conventions.md)

## The five rules (Conventions §1)

1. `State` stored properties are `internal` (unmarked), never `fileprivate` or `public`.
2. A parent never writes child state directly; the child exposes
   `public mutating func reduce(...)` or effect-returning helpers.
3. A child talks to its parent only through `case delegate(Delegate)`; delegate cases
   are past-tense events in the child's vocabulary; `Delegate: Equatable`.
4. Navigation stacks are their own `*NavigationStackFeature` (`@Reducer enum Path`);
   only they intercept cross-screen delegates.
5. Side effects only in `@Dependency` clients (`*Repository`, `*Mapper`,
   `*Service`/`*Client`), called from `.run`, capturing state values, wrapping throws in
   `Result`.

## Feature shape

- One `<Name>Feature.swift`: `@Reducer`, `@ObservableState State`,
  `Action: BindableAction, Sendable`, `Delegate`, deps, `body`, and the `View`.
- Bindings via `BindableAction` + `BindingReducer()` (first in `body`) + `@Bindable var
  store`; never hand-built `Binding(get:set:)`. Sheets via `.sheet(item: $store.x)`.
- Errors via the embedded SharedUI `ErrorAlert` reducer
  (`Scope(\.errorAlert…)`, `.alert($store.scope(\.errorAlert.alert, …))`).
- `Button(role: .close)` in `.topBarTrailing` for sheet roots only; pushed screens rely
  on the system back chevron (no `closeTapped`, no `.dismissed` delegate).
- **Reduce Motion:** observe `accessibilityReduceMotion` in the view, thread it through
  `State`; suppress vection only, keep a non-motion equivalent of the information.
- **VoiceOver:** hide decorative images, label every control in every state (including
  loading), titles get `.isHeader`, selection is a trait, move
  `@AccessibilityFocusState` on in-place navigation. Verified manually.
- One-shot load: `.onLoad { store.send(.onLoad) }` (SharedUI), never raw `.task` /
  `.onAppear`.

## Navigation (Conventions §7-9)

- Push for linear multi-step flows; sheets for leaves. One feature per step of a linear
  flow; downstream `State.init` takes upstream choices as `let`; delegates carry context
  forward; terminal step clears the path (`state.path = StackState()`).
- Never show two back buttons.
- `RootFeature` = struct with `@Shared hasSeenOnboarding` + `screen` enum; `.launch` is
  sent by the app delegate at process start (store created in the delegate, not the
  `WindowGroup`); `AppFeature.onLoad` is idempotent.
- `EntryPoint.swift` (or the watch equivalents) holds only `@main` and mounts a package
  product.
- DEBUG vs RELEASE `@Shared` keys: `#if DEBUG` local, `#else` CloudKit-mirrored, only
  where RELEASE actually differs; identical ids and shapes.

## Visibility (Conventions §11)

Public: the reducer, `State`, `Action`, `Delegate`, `State.init`, hand-picked reduce
helpers, `body`, the top-level `View`. Everything else internal.

## Analytics wiring (Conventions §10.6)

`Analytics` target; append `.analytics { state, action in [...] }` to `body`. The
closure sees **pre-base** state: a mutating event reports the state it lands on
(compute it), a non-mutating one the state it found. All ids/params/screens live in
`Sources/Analytics/AnalyticsModels.swift` with explicit `snake_case` raw values.
Decide background deliverability for every new event.

## Testing (Conventions §13)

- **Every code change carries its test change in the same commit**: bug fix → regression
  test failing before / passing after; behaviour change → update every affected test;
  new action → a test per branch.
- `TestStore` is exhaustive by default; `@MainActor` suite,
  `uncheckedUseMainSerialExecutor = true`, `Result<_, Error>` (not `any Error`).
- Wire `RecordingAnalyticsProvider` through a real `AnalyticsServiceImpl` in every
  reducer test; assert `recorded == []` for untracked actions; `await store.finish()`
  before reading.
- Never compare a floating value with a bare integer literal in `#expect`.
- Snapshots: `@Suite(.serialized, .snapshots(record: .missing))`, `#if os(iOS)`,
  parameterized; scrollable screens snapshot an extracted `*ScreenContent` with
  `.sizeThatFits`; alerts via `SnapshotAlertOverlay`; glass via
  `.snapshotGlassDisabled()`; SpriteKit via `.snapshotTankParticlesDisabled()` /
  `.snapshotCreatureScenesDisabled()`; `@Shared(.appStorage)` needs a `static let`
  `UserDefaults`. Language axis via `SnapshotLanguage` (English light + dark, others
  light only).
- Every `.testTarget` must be listed in `Tests/AllTests.xctestplan`.
- XCUITest: selectors are `AccessibilityID` constants (SharedUI); determinism through
  `UITestLaunchArgument` flags; every persisted `@Shared` slice is reset in
  `resetPersistedSharedState()` (add new keys there). Gotchas list: Conventions §13.5.1.
- Shared helpers live in `AppTesting` (`Theme`, `DeviceConfig`, `SnapshotLanguage`,
  `StubError`, `LCRNG`, `Inert*` / `Unimplemented*` for every dependency); add both for
  any new dependency.

## Localization (Conventions §14)

- `Text("Key", bundle: .module)`; per-feature `Localizable.xcstrings`.
- **Never resolve displayed strings eagerly:** alerts as `static let TextState`,
  state-held messages as enums rendered by the view, runtime keys through
  `LocalizedStringKey(_ value: String)`. `String(localized:)` only for notifications,
  share-composer text and accessibility labels.
- User-facing Info.plist values live in `<Target>/Localization/InfoPlist.xcstrings`.
- Never join `Text` with `+`; interpolate into a localized format.

## Code comments (Conventions §17)

Never cite these Markdown files from Swift, xcconfig, entitlements or other checked-in
artifacts; inline the reason instead.

---

# Part IV: Marketing pipelines (condensed - full: docs/Marketing.md)

- **`fastlane screenshots`** makes seven frames (`01_Walk`, `02_Grow`, `03_Plan`,
  `04_Collect`, `05_Memories`, `06_Glance`, `07_Health`) plus the watch frame:
  `ScreenshotUITests` captures 02-06 on iPhone 6.9", iPad 13" and folded iPhone Duo in
  every Snapfile locale (ASC locale codes), and the Remotion studio in `marketing/studio/`
  renders them into `marketing/screenshots/<locale>/` (01 and 07 are the studio's alone;
  `node cli/main.ts frames` is the shipped list). Narrow with `test:`, `device:`, `lang:`;
  `skip_capture:true` renders only.
- **The look** (Marketing §1): pale water blue `#DCEFF6` (frame 1 warm paper `#FBF8F2`),
  SF Pro Rounded bold ink `#10243A` headlines (two lines, one highlight wrapped by a
  hand-drawn teal `#1FA3A8` circle or double underline, ≤7 words in English), plain white
  phones cropped by the foot, an ink walker whose arm crosses into frame 2, and Pixfin in
  its yellow suit (the app's sprites and ramp, waist always hidden). Frames 1-3 are one
  canvas, sliced. Every pixel in a device is a real capture. Copy in
  `marketing/studio/copy/<locale>.json`; Pixfin's bubble line from the Diver catalog.
- Regional listings (en-GB, en-AU, en-CA, fr-CA, es-MX) borrow their parent's assets when
  headlines match (`borrow:false` turns it off).
- **`fastlane metadata`** uploads `fastlane/metadata/<locale>/` (name, subtitle,
  keywords, description, release notes, support and marketing URLs) plus decks, using
  deliver's sync path scoped to targeted locales; stages before purging; never submits.
  Never combine sync with `skip_screenshots`. Limits are characters, not bytes.
- **Product page header** (21:9, the only creative asset; the search results asset was
  removed 2026-11-25): rendered by the studio from real captures and the `header` copy;
  uploaded to the Asset Library via the ASC API and placed on the editable version.
- **`fastlane web_screenshots`** renders the landing-page WebPs into the
  `RJLabs.Web.RJLabs` repo and commits there; pushes only with `push:true`.
- **`fastlane listing`** chains screenshots → web screenshots → metadata.
