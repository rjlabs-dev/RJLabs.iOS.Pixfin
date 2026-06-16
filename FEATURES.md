# Pixfin — Feature Specification

> Multi-metric 2D cartoon aquarium iOS app. Daily habits grow the tank.
> **v1 launch metrics:** steps + water (the two strongest aquarium-native inputs). Sleep ships in v1.1, mindful minutes in v1.2 — see §1 *Metric phasing* and §6 *Planned releases*.
> **Available in:** worldwide via the App Store (excludes China mainland)
> **Actively marketed in:** US + GB (English-speaking iOS users)
> **Localized to:** English (en-US) — non-English users fall back to English at launch
> **Monetization:** subscription-first ($29.99/yr or $4.99/mo with 7-day free trial) plus a one-time Lifetime tier ($79.99); **ad-free forever** — no banner ads, no interstitials, no tracking
> **Launch channel:** organic TikTok/Instagram (per PixelPot's proven playbook).

---

## 1. Strategic context

This product is a **copy-with-twist** synthesis of two independently-validated apps:

| Reference | Mechanic | Proof point |
|---|---|---|
| **PixelPot: Step Tracker Garden** (2026, JP solo dev) | Steps → grow pixel garden, widget-driven | $173k MRR, 393k downloads in 60 days, organic SNS-driven growth |
| **Drink Water Aquarium** (2017, DE solo dev, Andreas Budde) | Water intake → grow aquarium | $16.9k MRR, 867k downloads, 9-year retention |

**The gap:** no app combines step tracking with the aquarium-as-gamification mechanic. Pixfin owns this lane.

**The expansion:** Pixfin goes further than either reference by being **multi-metric** — steps, water intake, sleep, and mindful minutes all feed different parts of the tank ecosystem.

### Metric phasing (the v1 cut)

Multi-metric is the long-term vision but it's **unproven in this product category** — both reference apps succeeded with a single metric. To de-risk launch and preserve "Pixfin learned a new trick" re-engagement pushes for post-launch updates, the metric set ships in three phases:

| Version | Metrics live | Marketing hook |
|---|---|---|
| **v1.0** (launch) | **Steps + Water** | *"Walk + drink water → grow your aquarium."* The two metrics with the strongest aquarium-native semantics: steps grow coral/plants; water adds new fish. Independent loops, no metric-combination algorithm to calibrate. |
| **v1.1** (~2 months post-launch) | + Sleep | *"Pixfin just learned to dream — your sleep now lights the tank."* Sleep duration drives day/night lighting cycles + nocturnal creatures. Re-engagement push for v1 cohort. |
| **v1.2** (~4 months post-launch) | + Mindful | *"Calm minutes hatch rare jellyfish in your reef."* Mindful minutes spawn rare jellyfish + slow-bloom anemones. Second re-engagement push. |

**Why this phasing instead of all-four-at-launch:**

- **Reference-app proof points are single-metric.** PixelPot ($173k MRR) and DWA ($16.9k MRR) both ship single-metric. Multi-metric tank gamification has zero validated proof points in the wellness-app space.
- **Marketing pitch stays tight.** Two metrics still fit in a 5-second TikTok demo (*"Walk + drink water → grow aquarium"*). Four metrics requires explanation, weakening organic-virality math.
- **Engineering effort drops ~30%.** Two independent metric → element loops, no weighted-combination algorithm, no tail-behavior policy ("what if user does 200k steps but zero water?"), no 6-stage stage-name decision blocking `TankFeature`.
- **Each new metric becomes a re-engagement event.** Adding sleep at v1.1 is a push notification + App Store update screenshot — better marketing than launching with everything at once and never having "what's new" copy.
- **Onboarding shrinks.** v1 HealthKit screen requests 2 permissions (steps read + water write) instead of 4. Notifications screen unchanged. Sleep + mindful permissions deferred to in-app prompts when those features ship.

**The differentiation argument still holds.** "Multi-metric vs single-metric" is the v1.2 framing. v1.0 differentiation lives in the rest of the stack — aquarium vs garden, fluid creature animation (fish + octopus + jellyfish + seahorse + giant squid), real-species educational layer, creature naming, Liquid Glass + light/dark + iPad-first chrome, ad-free + privacy-strong stance. That stack alone is substantially differentiated from PixelPot. Multi-metric is the icing, not the cake.

**Validated demand (App Store keyword research, AppKittie):**
- "virtual aquarium" — popularity 28 in both US + GB (cross-market signal)
- "pixel aquarium" — popularity 17 GB / 18 US, low difficulty (~9) *[⚠ no longer applicable post-art-pivot — style is 2D cartoon, not pixel art; redo for cartoon-aquarium terms]*
- "step tracker garden" — popularity 13 (PixelPot's category descriptor)

---

## 2. Core mechanic

### The loop
1. User connects HealthKit on first launch (v1: steps read + water write)
2. Pixfin reads steps passively from HealthKit; water intake is logged manually with reminders
3. Each metric grows a different element of the aquarium
4. Home-screen widget shows the live tank state — updates throughout the day
5. Milestones (full coral, rare fish appearing, plant blooming) trigger push notifications
6. The mature creature gets archived to the **creature gallery** as a named character (per §3.9); the tank itself is replaced when the user starts a new one
7. User starts a new tank with a different theme/seed

### Multi-metric input mapping

| Metric | What it grows | Source | Ships in |
|---|---|---|---|
| **Steps** | Fills a per-tank steps bar that drives **creature motion + environment shift** — as the user walks, the central creature visibly swims across the tank toward a new "place," and the surrounding environment (backdrop tone, depth, subtle scenery cues) shifts to suggest the journey. Walking-is-motion: the most semantically tight mapping of the metric. Steps is also one of the two AND-gated requirements for tank completion (must reach 5/5). Lifetime steps feed the §3.15 quick-stat pills + §3.9 lifetime stats header. | HealthKit auto | **v1.0** |
| **Water intake** | The tank's one creature advances from hatchling to mature through its species's growth stages; each water-bar segment crossing advances the creature one stage, and the bar has one segment per stage transition so it fills exactly when the creature matures. The creature does **not** change size between stages — progression is shown via the per-stage sprite (form / coloration / biological detail) at a constant on-screen size. Water is the other AND-gated requirement for tank completion (must fill alongside the steps bar). | Manual log (with reminders) | **v1.0** |
| **Sleep duration** | Tank lighting cycles (day/night), rare nocturnal creatures | HealthKit auto | v1.1 (~2 months post-launch) |
| **Mindful minutes** | Rare jellyfish, slow-bloom anemones | HealthKit auto (or manual) | v1.2 (~4 months post-launch) |

The full multi-metric pitch — "unified habit dashboard disguised as a charming 2D cartoon aquarium" — is the v1.2 reality. v1.0 ships the **steps + water dual-metric** version: the aquarium responds to walking AND drinking water (the two most semantically-native inputs for an aquarium app), and sleep + mindful arrive as marketed re-engagement pushes per §1's phasing rationale.

**One-creature-per-tank mechanic** — directly modeled on PixelPot's "one plant per pot" pattern: each tank stars exactly one marine creature (a fish OR a non-fish species — see §3.7.1's species roster), which begins at stage 1 and advances through its species's growth stages until reaching `mature`. **Water drives the creature's stage progression; steps drive the creature's motion + environmental shift (the fish visibly swims to a new place as the user walks); both bars must fill to archive the tank** (AND-gated completion — see §3.7.1 for the full semantics). Each metric maps to a distinct visible thing on the tank: drink water and the creature advances a stage (a sprite change at a constant size, never a size increase); walk and the creature swims further while the environment around it transitions toward a new state. Beyond the creature, the v1.0 tank is the theme backdrop + journey scenery only — user-placed decor is deferred (per §3.13). This mirrors PixelPot's proven viral mechanic with maximum fidelity (single focal entity per "pot/tank") while owning the aquarium category. The creature is nameable, gets a species roster from the tank's theme, and ultimately archives to the gallery as a distinct character — a roster of named creatures accumulates across tanks like PixelPot's flower collection.

---

## 3. v1 feature set

Each feature is mapped to the research finding (PP = PixelPot review, DWA = Drink Water Aquarium review, X = cross-app pattern).

### 3.0 — Navigation structure

Pixfin uses a **3-tab bottom bar** on iPhone and a **`NavigationSplitView` sidebar on iPad** (both shipping in v1) — the iOS HIG canonical pattern, kept deliberately minimal.

| Tab | Icon | Backing feature | What it shows |
|---|---|---|---|
| **Home** | custom leaf / sprout | `TankFeature` | Active in-progress tank (tank scene + day counter + segmented progress + share) |
| **Gallery** | `square.grid.2x2` | `GalleryFeature` | Creature-roster grid (each cell = one matured creature — fish or non-fish) + lifetime stats header + Encyclopedia entry |
| **Settings** | `gearshape` | `SettingsFeature` | Subscription, permissions, help, about, legal, data |

**Tab bar styling:** Liquid Glass material (per STACK.md §3.0); SF Symbol icons; HIG-stock layout. No custom rendering, no per-tab badges, no animated icons in v1.

**Non-tab features surface contextually:**

| Feature | How it appears |
|---|---|
| `WaterLogFeature` | Quick-add affordance + modal sheet on the Home tab |
| `HealthSyncFeature` | Invisible — background coordinator, no UI surface |
| `ThemePickerFeature` | Modal sheet from Home (when starting a new tank) — theme is chosen per tank, no persisted default |
| `EncyclopediaFeature` | Long-press on a fish opens species detail (per §3.12); a **"Browse all species"** entry on the Gallery tab opens the full encyclopedia |
| `OnboardingFeature` | Full-screen takeover before the tab bar exists; rerunnable from Settings → Help → Replay onboarding tour |
| `PaywallFeature` | Modal sheet from multiple entry points (per §3.16) |

**Why 3 tabs and not 4 (Encyclopedia as its own tab):** the educational layer (§3.14) is high-value content but a 4th tab would dilute the calm 3-tab feel. Discoverability is preserved via two entry paths (long-press on fish + the explicit Gallery → Browse all species entry). Revisit if post-launch analytics show low encyclopedia engagement.

**iPad behavior (v1, first-class):**

- SwiftUI's `TabView` adapts automatically to `NavigationSplitView` on iPad in iOS 26 — same destinations, sidebar layout, no separate code path.
- The SpriteKit aquarium scene scales to use the available canvas (larger tank, more visible at once).
- Gallery uses a multi-column grid on iPad (more completed tanks per row).
- Settings uses the standard iPad two-column master-detail layout (sidebar list + detail pane).
- Widgets use larger families where appropriate (lock-screen + iPad home-screen variants).
- All snapshot tests run in both iPhone and iPad size classes (per STACK.md §10).

### 3.1 — Real-time home-screen widget
- **Source:** PP "I just glance at home screen and feel motivated" (most-cited 5★ theme)
- Shows current tank state, animated where iOS allows (timeline reloads)
- Multiple widget sizes: small (single fish), medium (tank slice), large (full tank)
- Lock screen widget variant
- **v1.0 status — shipped.** Built as the `Widgets` package target (`TankWidget`), mounted by the thin `Widget/` extension. Ships **six families**: system small / medium / large + the three lock-screen accessory families (circular / rectangular / inline). Renders a *static* snapshot — creature sprite + water/steps bars + "Day N · stage" caption — derived from the same `ProgressionBudgets` rules as the home tab (no live SpriteKit; see STACK.md §7). The app keeps it fresh by writing a `WatchTankSnapshot` to a shared App Group file on every change, which the widget reads (works in Debug + Release alike). **Tap-through:** tapping the widget deep-links into the app and surfaces the Tank tab. **Analytics:** `widget_active` (adoption — which families are installed, recorded on launch) + `widget_opened` (tap-through).

### 3.2 — Fluid fish animation
- **Source:** DWA "fish are cardboard cutouts," "robot fish," "no fin or tail movement" (cited 3+ times)
- Real swim cycles using SpriteKit (sine-wave body curvature, fin oscillation, gill animation)
- Idle behavior: drifting, schooling, occasional darting
- Distinct movement patterns per species
- **Tap reactions:** single tap on a fish triggers an in-place reaction (leap, dart, bubble blow) — small delight, no UI takeover. DWA: EvBunny (4★) "tap fish to leap into the air"; mink'smissing (5★) "fish do little flips."

### 3.3 — Apple HealthKit integration
- **Source:** DWA "subtracted a star because no Apple Health integration" (most-cited DWA pain)
- **v1.0 surface:** read step count, write water intake. Sleep (v1.1) and mindful minutes (v1.2) extend the same `HealthKitService` protocol in-place per §1's metric phasing.
- **Implemented as `HealthSyncFeature`** — a TCA reducer with no UI surface (per §3.0's non-tab table), mounted by the eventual `AppRoot` parent. Its three jobs:
  1. **Silent-retry authorization on every launch.** `requestAuthorization` is idempotent — iOS won't re-show the system sheet for already-decided types — so the feature dispatches `.start` on each app launch. If the user previously declined, this is a no-op; if iOS has fresh state to hand back (e.g. user toggled the permission in Settings), the feature picks it up without a new prompt.
  2. **Subscribe to `HKObserverQuery` step updates.** A long-running effect consumes `healthKitService.stepUpdates(since:)` — anchored at the **active tank's `startedAt`** (re-anchored via `.reanchor` when a new tank starts), so `currentLifetimeSteps` counts steps *since this tank began* and the bar stays valid across midnight (the old `startOfDay` anchor reset it daily; a fixed lifetime anchor instead leaked the whole device-lifetime total through the snapshot delta) — and writes the latest count into `@Shared(.appStorage) currentLifetimeSteps`. After every write the feature calls `WidgetCenter.shared.reloadAllTimelines()` so the home-screen widget reflects the walk on its next render. Background delivery is enabled at hourly frequency — high enough for "live-feeling" widget updates without burning battery.
  3. **Mirror water logs to HealthKit.** The parent forwards `WaterLogFeature.delegate(.logged(entry))` into HealthSync's public `.waterLogged(entry)` action; HealthSync calls `healthKitService.writeWater(on:)`. Pixfin doesn't track per-log volume — logging is count-based (the user logs *that* they drank, not how much). Apple HealthKit's `dietaryWater` API requires a quantity for write samples, so `HealthKitServiceImpl` writes a fixed canonical 250 mL sample (~1 cup, ≈ a standard glass) on every log; the constant is a HealthKit-boundary detail, not a domain concept. Failures are swallowed silently — the user's hydration log lives in `HydrationRepository`, so a failed Apple Health write is a soft mirror miss, not data loss. HealthSync never imports `WaterLog`; the parent owns the wiring.
- **Per-tank delta:** `Tank.tankStartStepsSnapshot` is captured at tank-creation; the steps bar renders `currentLifetimeSteps - tankStartStepsSnapshot` (per §3.7.1 ramp). HealthSync only owns the lifetime counter; the subtraction lives in `TankFeature`.
- **Authorization signal:** Apple doesn't expose readable auth status for read-only types (privacy). HealthSync uses `authorizationStatus(for: dietaryWater)` (the *write* type) as a proxy — if the user granted water write access via the system sheet, they also decided steps read in the same prompt. Reads from a denied source return 0 silently.
- **Delegate surface:** `Delegate.stepsUpdated(Int)` and `Delegate.healthAccessChanged(Bool)` — the parent reacts (e.g., schedule milestone notifications, surface a "reconnect Health" banner in Settings).
- **Required Info.plist + entitlements:** `NSHealthShareUsageDescription` + `NSHealthUpdateUsageDescription` (localized in `App/Localization/InfoPlist.xcstrings` per STACK.md §3.3) and the `com.apple.developer.healthkit` entitlement on the iOS app target.

### 3.4 — Apple Watch companion
- **Source:** DWA "wonderful additions would be Apple Watch support" (multiple requests)
- **One-tap water logging from the wrist** — optimistic count, reconciled when the phone's snapshot lands; falls back to a queued transfer when the phone is unreachable. Gated on an active, incomplete tank (mirrors the phone's quick-add guard), with a "start a tank on your iPhone" empty state otherwise.
- **Tank glance** — the current creature, water + steps progress rings, and a "Day N · stage" caption, all derived from the synced snapshot via `ProgressionBudgets`.
- **Complications showing tank state** — circular (water ring), rectangular (name · day + water/steps bars), and inline (today's count) accessory families. They read the last synced snapshot, so they render without the watch app running.
- **Haptic milestone notifications** — a tap on growth-stage advances and a celebration buzz on tank completion, detected from snapshot transitions on the wrist.
- **Sync:** the phone is the source of truth; state flows over `WatchConnectivity` because App Groups don't cross the device boundary (see STACK.md §2.5).

### 3.5 — iCloud sync (free tier)
- **Source:** PP "lost data on device migration," DWA "asks for info again on iPad" (X)
- Free for all users — not behind paywall
- CloudKit-based, automatic

### 3.6 — Milestone push notifications
- **Source:** PP "please notify me when my plant blooms!" (multiple feature requests)
- Bloom events (rare creature appears, tank completion, streak milestones)
- User-toggleable per category (don't be annoying)
- **Quiet hours:** user-defined "do not disturb" window in Settings (e.g., 10pm–7am). Notifications scheduled inside the window are suppressed entirely, not queued for later. DWA: kdjsksjxjsiajshxoOa (5★) "custom time range for notifications."

### 3.7 — Smooth visible progression
- **Source:** PP "stages 3-6 look identical," "10k steps and plant barely changes" (most-cited PP pain)
- **Per-species micro-stages — central creature only (water-driven):** the `Tank.companion` (which can be a fish OR a non-fish marine creature — see §3.7.1's species roster) progresses through its species's growth stages (3–7 depending on species per §3.8.1; most fish are 5: `hatchling → fry → juvenile → sub-adult → mature`). **The water bar carries `stageCount − 1` segments — one per stage transition — so each segment milestone advances the creature one stage and the bar fills exactly when it reaches the terminal stage** (no dead final segment). The creature's **on-screen size is constant across every stage** — progression is read entirely from the per-stage sprite (form, coloration, biological detail), never a size change. The steps bar fills as the user walks but **does not drive any in-tank growth** — the tank holds no other progressing elements, and user-placed decor is deferred (per §3.13). Tank progression is creature-only.
- **Stage 5 is `mature` and triggers tank completion.** Per-species display names lookup-tabled in §3.7.1 (a fish goes *hatchling → fry → juvenile → sub-adult → mature*; a jellyfish goes *polyp → ephyra → young medusa → sub-adult → medusa*; an octopus goes *paralarva → juvenile → adult* (3 stages, semelparous — no distinct post-adult phase); etc.). The code stores generic stage indices; the UI looks up biology-correct names for the species detail sheet (§3.14).
- **Why `stageCount − 1` water segments:** stage counts are biologically grounded per species (3–7 per §3.8.1; 5 is the common-fish default). The creature starts at stage 1, so reaching the terminal stage takes exactly `stageCount − 1` transitions — making the water bar `stageCount − 1` segments means **every segment crossing is a real stage advance and the bar fills precisely when the creature matures**. (An earlier model used `stageCount` segments, which left the creature mature one segment before the bar filled — a dead final segment / off-by-one this removes.) The tradeoff: the old "exactly one stage per day at target pace" rhythm no longer holds for 5-stage species (4 segments over a ~5-day first tank ≠ 1/day) — we trade clean daily cadence for exact mature⇔bar-full alignment. The steps bar keeps its own independent segment count (the journey's `segmentsPerBar`, 5 for every v1 journey).
- Always-visible progress indicator (subtle bar or shimmer)
- No "stuck plateaus" — every metric tick produces some visible response
- **Day counter + mood descriptor** at the top of the home screen — e.g., "Day 1 · Sprouting nicely," "Day 3 · Reef forming," "Day 5 · Coral thriving," "Day 10 · Tank near completion." Mood text updates with each stage transition; gives a temporal anchor + emotional read in one glance. Pattern borrowed from PixelPot's "Day 1 · Sprouting nicely." The mood ladder copy stays universal but the *expected* day-to-completion is per-tank (5 days for tank #1, ~7.5 for #2, 10 for #3+ at target pace per §3.7.1's ramp table) — so the mood progression actually compresses for the first two tanks. Specific copy variants per ordinal are an optional polish in v1.1+; v1.0 ships one set of mood lines that read sensibly across all three pacings.
- **Two progress bars in v1.0, BOTH gate tank completion:**
  - **Water bar** — advances the central creature through its species's growth stages (one segment per stage transition, `stageCount − 1` segments). When the water bar fills, the creature is mature — by construction the bar's last segment *is* the final stage transition.
  - **Steps bar** — fills as the user walks during this tank (per the §3.7.1 ramp). Filling it triggers a small motivational celebration; visually doesn't drive creature growth in v1.0 but **must reach 5/5 for the tank to archive**.
  - **AND-gate completion:** the tank archives only when **both** bars are full — the steps bar at 5/5 (journey's 5 segments) AND the water bar at its terminal `stageCount − 1` segment. A user who drinks 15 logs but never walks ends up with a mature creature in a tank that's still "in progress" (creature is fully grown, but the walking part of the cycle isn't complete). A user who walks 50,000 steps but never drinks ends up with a fully-walked tank holding a stage-1 hatchling. Either path leaves the tank un-archived. Whichever bar fills second triggers the bloom + archival.
  - This makes both metrics directly impactful inside the tank feature (no exporting walking's value to other surfaces). Pixfin's target user walks daily — at target pace (10k steps/day + 3 logs/day), both bars fill in lockstep at ~5 days for tank #1, so the AND gate is rarely a "wait for the slower bar" situation in practice. Off-target users have a more individualized completion timing — heavy walkers who skimp on water see "creature mature, walk done, drink up to finish" and vice versa.
  - v1.1 + v1.2 (sleep + mindful) extend the same pattern: each new metric becomes another bar that must hit 5/5 for archival.
- **Two-level metric display** on the home screen tank card:
  - **Today's contribution** — today's steps + water logs (v1.0). v1.1 adds sleep hours, v1.2 adds mindful minutes.
  - **Tank-cumulative** — total contribution from this tank's lifetime, with the denominator coming from the ordinal-based ramp in §3.7.1 (e.g. for a user's 1st-ever tank with a betta: *"16,052 / 50,000 steps · 7 / 15 water logs · juvenile betta"*; for a 3rd+ tank with an octopus: *"24,800 / 100,000 steps · 12 / 30 water logs · juvenile octopus"*). The stage label adapts to the species' biology per the §3.7.1 stage-name table.
  - Both shown simultaneously; user sees daily effort AND long-term tank progress without one hiding the other

### 3.7.1 — Tank completion semantics

A tank is **completed** when **both bars are full** — the steps bar at its terminal segment (the journey's 5 segments) and the water bar at its terminal segment (the species's `stageCount − 1`). Water drives the creature's stage progression and the bar fills exactly when the creature reaches `mature` (the last segment *is* the final stage transition); the steps bar is the parallel walking gate that must also fill before the tank archives. Completion is **terminal and one-shot per tank** — the user can't push either bar past full, and surplus logs / steps to a completed tank are discarded (carryover-to-next-tank is a [Weak]-evidence v2 backlog item per §6).

The order in which the two bars fill doesn't matter — whichever lands second triggers the bloom and archival. A user who drinks 15 logs in 3 days but only walks 30k steps sits with `creature mature, water bar full, steps 3/5, tank still active` until they walk the remaining ~20k steps; the day they cross 50k, the tank blooms. Mirror case for someone who walks 50k in 4 days but only drinks 9 logs — with a 5-stage goldfish (4-segment water bar) they sit with `juvenile creature, water 2/4, steps 5/5` until they finish the 6 remaining logs (to 15) to mature the creature and bloom.

**Per version (every metric below must reach 5/5 for archival):**

| Version | Required bars (all must hit 5/5) |
|---|---|
| **v1.0** | Water + Steps |
| **v1.1** | Water + Steps + Sleep |
| **v1.2** | Water + Steps + Sleep + Mindful |

This keeps the gameplay loop simple: every visible bar matters, no decorative bars. Pixfin's target user walks daily as a baseline — at target pace (10k steps/day + 3 logs/day) both bars fill together at ~5 days for tank #1, so the AND gate is rarely felt as "waiting for the slower bar."

**What happens at the moment of completion** (in this order):

1. Whichever bar lands its **terminal segment second** triggers the **in-scene bloom celebration animation** (haptic + visual flourish) on the live tank scene, provided the other bar is already full. The creature is necessarily at `mature` by this point. If the water bar landed second, the bloom *is* the final stage transition (one segment per transition, `stageCount − 1` segments); if the steps bar landed second (creature already matured earlier), a one-shot completion bloom reusing the same glow + bubble vocabulary plays so completion always has its in-scene flourish.
2. **Push notification** fires: *"Tank complete!"* — per §3.6 milestone notifications. Suppressed if the user is in their quiet-hours window per §3.6.
3. The completed tank state is **archived to the gallery** with the per-tank stats (days to complete, cumulative metrics) per §3.9.
4. The Home tab's **lifetime "Creatures raised" pill** (§3.15) increments by 1.
5. The **live tank scene stays mounted** — the mature creature keeps swimming in the now-thriving tank (no flat summary swap). It's framed by a single completed-scene screen: a header ("Tank complete!" + creature name + a species-named subtitle, e.g. *"Your goldfish has fully matured."*), the sustained aquatic celebration aura over the scene, the **per-tank stats grid** (days to complete · total steps · water logs, read from the just-archived `GalleryRecord`), the share affordance from §3.9, and a primary **"Start a new tank"** CTA. Everything lives on this one screen — there is no separate pushed celebration screen. **No auto-advance.**
6. **First-tank-completion review prompt:** if this is the user's first completed tank AND ≥3 active days have passed since install, fire `SKStoreReviewController.requestReview()` *after* the gallery save animation completes — don't interrupt the celebration moment. Per STACK.md §15.
7. The user taps **"Start a new tank"** to begin the next-tank flow: the theme → journey → species → naming flow pushes onto the Home navigation stack (per §3.8.1 / CONVENTIONS.md §7.3). The `currentTank` stays in its completed form until the user advances; on app relaunch they land back on this completed-scene screen. Until then they can re-share, browse the gallery, or close the app and resume later.

**Next-tank flow inside `ThemePickerFeature`:**

| Step | Behavior |
|---|---|
| 1. Theme selection | Three theme cards: Freshwater (free) / Tropical Reef / Deep Sea. Subscriber-locked themes show a "Premium" badge — tapping opens `PaywallFeature` instead of advancing. **Same-theme repetition is allowed** — paid users can pick Tropical Reef twice in a row; no enforced rotation. |
| 2. Species selection | Once a theme is chosen, the user **picks one species from that theme's roster** (not RNG). Rosters vary by theme: 3 species for Freshwater, 7 for Tropical Reef, 5 for Deep Sea. Each species card shows the sprite + name + a one-line "did you know?" hook from §3.14. **Same-species repetition is allowed.** |
| 3. Creature naming | Inline rename affordance with the species name (lowercase) as the default, e.g. *"betta"*, *"octopus"*, *"seahorse"*. The user edits to their chosen name (e.g. *"Squirt"*, *"Hank"*, *"Patrick"*). The "Start tank" CTA is disabled until the name field is non-empty. |
| 4. Tank initialization | On confirm: `currentTank` is replaced with a fresh record (theme, species, companionName, creature at stage 1, day counter = 1, **both bars reset to 0** for this tank, `decorPlacements` = `[]` — decor deferred per §3.13). The previous tank's record is appended to the gallery. ThemePicker dismisses; Home tab refreshes to the new tank scene. |

**Bar-reset semantics (both bars):**

- **Per-tank steps bar resets to 0 on each new tank.** Implemented by snapshotting the lifetime HealthKit steps counter into `Tank.tankStartStepsSnapshot` at tank-creation time; the visible bar shows `(currentLifetimeSteps − tankStartStepsSnapshot) / stepsBudget(forTankOrdinal:)`. The denominator comes from the §3.7.1 ramp (50,000 for tank #1, 75,000 for #2, 100,000 for #3+). The user sees the bar at 0 / *<their tank's budget>* on day 1 of every tank, regardless of how many lifetime steps they've taken. The bar fills across 5 segments. (We can't "reset" HealthKit — it owns the lifetime counter — but we can subtract the snapshot to render the per-tank delta. From the user's perspective the bar is just plainly 0 on tank start.)
- **Per-tank water bar resets to 0 on each new tank.** Manual water logs against this tank are stored in `Tank.waterLogs: [HydrationEntry]`; the bar shows `Tank.waterLogs.count / 30`. The lifetime hydration log (`@Shared(.fileStorage) hydrationLog`) is the union of all per-tank water logs across all tanks — it accumulates forever and feeds into HealthKit (write back) + advanced-stats correlations.
- **Lifetime counters never reset:** lifetime steps (HealthKit-owned), lifetime hydration log (forever-accumulating union), the "Days active" + "Creatures raised" home pills (§3.15), and the gallery header's lifetime "Steps" + "Water logs" contribution totals (§3.9). Those drive long-tail stats; the per-tank bars drive the current-tank's completion mechanic.

**Numerical tuning:**

| Question | v1.0 value | Notes |
|---|---|---|
| **Steps + water targets — ramped by tank ordinal** | **see ramp table below** *(locked in — same per ordinal across every theme + species; ordinal-based, not theme-based)* | First tank is intentionally easier so the user reaches their first "tank complete" celebration around day 5 (at target pace) — strong onboarding hook, faster fish-attachment loop, faster validation of the walk-and-log mechanic. Second tank steps up. Third+ settles into the steady-state 10-day pacing. The ramp is **never punitive** — it's pro-onboarding, makes the average-step user (~5k/day, not the 10k/day target hitter) reach their first tank completion in a reasonable timeframe. Themes/species do **not** affect the targets — Tropical Reef isn't harder than Freshwater; Deep Sea isn't easier. Variety is via visuals and species — never via grind. |
| **Per-log volume** | **Not tracked — logs are count-based** *(locked in)* | Pixfin records the *act* of logging water as a habit, not the volume. Each log advances the water bar by 1/budget — the progression math is fundamentally count-based. Apple HealthKit's `dietaryWater` API requires a quantity for write samples, so `HealthKitServiceImpl` writes a fixed canonical 250 mL sample (~1 cup, ≈ a standard glass) on every log — but that constant is invisible to the rest of the app and is purely a HealthKit-boundary detail. Custom container sizes / per-log volumes were considered and intentionally rejected: log-the-act is simpler UX (one tap, no decision) and matches the user's mental model of *"I just drank water."* |

**Ramp table (steps bar = journey's 5 segments; water bar = species `stageCount − 1` segments):**

| Tank ordinal | Steps target | Water-log target | Days at target pace (10k steps/day + 3 logs/day) | Steps per-segment thresholds (5-segment journey bar) |
|---|---|---|---|---|
| **1st tank** | **50,000** | **15 logs** | **5 days** | 10k / 20k / 30k / 40k / 50k *(clean tens)* |
| **2nd tank** | **75,000** | **23 logs** | **~7.5 days** | 15k / 30k / 45k / 60k / 75k *(clean fifteens)* |
| **3rd+ tank** | **100,000** | **30 logs** | **10 days** | 20k / 40k / 60k / 80k / 100k *(clean twenties)* |

**Steps thresholds** are `stepsTarget × (segment / 5)` (every v1 journey is a 5-segment bar). **Water thresholds** depend on the species: the water bar has `stageCount − 1` segments, so thresholds are `waterBudget × (segment / (stageCount − 1))` and the bar fills exactly when the creature reaches its terminal stage. Worked examples on **tank #1 (15-log budget)**:

- **5-stage species** (goldfish/betta/most fish → 4 water segments): thresholds at logs **4 / 8 / 12 / 15** (`(logs × 4) / 15`, integer-log crossings).
- **6-stage jellyfish** (5 segments): every **3 logs** (3 / 6 / 9 / 12 / 15).
- **3-stage gulper eel / octopus** (2 segments): every **~7.5 logs** (8 / 15).
- **7-stage moray** (6 segments): every **~2.5 logs** — the densest cadence in v1.

Total water effort is the per-ordinal budget regardless of species — only the segment **granularity** differs. The 2nd-tank fractional thresholds are handled by interpolation; no special UI needed. The steps and water bars have independent segment counts: the old "1 stage/day at target pace" cadence no longer holds (a 5-stage species advances 4 times over a ~5-day first tank), traded for exact mature⇔bar-full alignment.

**v1.0 species roster** (the user picks one species per tank per §3.7.1's next-tank flow):

| Theme | Species (count) | Notes |
|---|---|---|
| **Freshwater** (free) | goldfish, betta, guppy *(3 species, all fish)* | Classic freshwater aquarium inhabitants. All five-stage progression is *hatchling → fry → juvenile → sub-adult → mature*. |
| **Tropical Reef** (paid) | clownfish, blue tang, angelfish, seahorse, snowflake moray, octopus *(6 species — 5 fish + 1 invertebrate)* | The marine roster widens here. Octopus stages use creature-appropriate biology (see stage-name table below); seahorse, despite its unusual upright posture, follows the standard 5-stage fish ladder; snowflake moray is the longest-lived in the v1 catalog at 7 distinct visible stages. |
| **Deep Sea** (paid) | anglerfish, viperfish, gulper eel, jellyfish, giant squid *(5 species — 3 fish + 2 invertebrates)* | Deep-sea wonder species; jellyfish and giant squid extend beyond fish biology. |

**Total v1.0 species count:** 14 (3 free + 11 paid). Provides strong subscription value — paid users get **3.7× the species variety** of free users, plus access to two non-fish phyla (cnidarians = jellyfish; cephalopods = octopus + giant squid).

**Per-species stage-name display (representative 5 stages shown; jellyfish has 6 and snowflake moray has 7 actual lifecycle stages per the per-species growth tables — see §3.8.1):**

| Species | Stage 1 | Stage 2 | Stage 3 | Stage 4 | Stage 5 (mature) |
|---|---|---|---|---|---|
| **Fish** (goldfish, betta, guppy, clownfish, blue tang, angelfish, anglerfish, viperfish, gulper eel, seahorse) | hatchling | fry | juvenile | sub-adult | mature |
| **Octopus** *(3-stage)* | paralarva | juvenile | adult | — | — |
| **Jellyfish** | polyp | ephyra | young medusa | sub-adult medusa | medusa |
| **Giant squid** | paralarva | juvenile | sub-adult | adult | mature |
| **Snowflake moray** *(7-stage)* | leptocephalus | glass eel | elver | juvenile | mature |

The code stores a per-species `growthStages: [GrowthStage]` array (stage ids are biological terms); the UI looks up the localized display name per stage when rendering the species detail sheet (§3.14) and the tank-cumulative caption.

| **Companions per tank** | **1 marine creature** *(locked in)* | Direct transposition of PixelPot's "one plant per pot" mechanic — the central creature (fish OR non-fish marine inhabitant per the species roster above) is the tank's star. Large enough to read as a recognizable 2D cartoon character (~64–80px rendered on iPhone), nameable, distinct, becomes a pet-like character over the tank's lifecycle (5 days for tank #1, ~7.5 days for #2, 10 days for #3+ at target pace per the ramp). Each completed tank archives to the gallery as a named, recognizable creature — the gallery becomes a roster of characters across tanks (vs. an anonymous "Tank #4" list). |
| **Log → creature-stage progression** | **N logs = 1 stage transition** *(N = waterBudget ÷ (stageCount − 1) — varies by ordinal AND species)* | For a **5-stage species** (4 water segments): Tank #1 ≈ **3.75 logs/stage** (15 / 4). Tank #2 ≈ **5.75** (23 / 4). Tank #3+ = **7.5** (30 / 4). A 6-stage jellyfish or 3-stage gulper eel spreads the same per-ordinal budget across more / fewer transitions. At each segment milestone the creature visibly advances a stage: **coloration deepens, biological detail develops** (fin/tentacle/limb development depending on species) — rendered as a per-stage **sprite swap at a constant on-screen size; the creature never changes size**. Logs *between* segment boundaries fire the drop-ripple animation only; the segment-boundary log triggers the visible stage-transition event. |
| **Per-log feedback (every tap)** | **Drop-ripple animation** | Every water log fires a ripple on the water surface — per-tap visible reward independent of stage-advance events. |
| **Per-step feedback (steady drift)** | **Creature motion + environment shift** | The tank's central creature is steps-driven for *position and surroundings*: as the steps bar fills, the creature visibly moves across the tank (e.g., from one side to the opposite by 5/5) and the surrounding environment (backdrop tone, depth, subtle scenery accents) shifts to suggest the fish has "swum to a new place." Walking is the metric users do passively in the background, so the visual reward also surfaces passively — open the app after a long walk and the creature is somewhere new with the scene visibly transformed, no explicit "tap to apply" moment. Pairs with the per-log ripple + creature-stage growth to give each metric its own distinct visible signature on the tank: water grows the creature, walking moves it. |
| **Companion species selection** | **Theme-driven, user-picks-from-list** *(locked in)* | Each tank theme has a multi-species roster: 3 for Freshwater (free), 7 for Tropical Reef (paid), 5 for Deep Sea (paid). The user **explicitly picks one species** at tank creation (not RNG) per the next-tank flow above. Locked into `Tank.companionSpecies` on tank creation; cannot change mid-tank. Free repetition is allowed — picking the same species twice in a row is fine. |
| **Steps bar role** | Drives creature motion + environment shift AND gates tank completion (AND-gated alongside water) | The steps bar has two effects: (1) it drives the **creature's motion and the surrounding environment** — as the bar fills, the creature visibly swims across the tank (its position shifts segment by segment) and the backdrop / scenery transitions toward a new state, conveying "the fish is on a journey to a new place." Walking-is-motion is the most semantically tight mapping of the metric. (2) It is one of the two required gates for archival — the tank only blooms when both bars are full (steps at its 5 segments, water at its `stageCount − 1` segments; whichever lands second triggers archival). Walking does not drive *creature stages* in v1 (water alone does that); the walking-grows-something concept is the motion-and-environment mechanic instead. This separation maps each metric to its own visible thing: **water grows the creature, walking moves it**. The tank visual at any point = theme backdrop (variant tied to steps progress) + (creature at its current water-driven stage, positioned by the steps progress). |
| **Per-segment thresholds within each bar** | Linear (segment `k` = `k / segmentsPerBar` of that bar's budget — water `segmentsPerBar` = `stageCount − 1`, steps = journey's 5) | Could shift to ease-in or ease-out if early TestFlight users report a "stuck plateau" feeling around the mid-bar transition. |
| **Sleep & mindful budgets (v1.1 / v1.2)** | TBD | Defer until those features are spec-frozen. |

`ProgressionFeature` should expose budgets as ordinal-aware functions and the constants table:

```swift
enum ProgressionBudgets {
    // Fallback only. Production tanks snapshot per-tank segment counts at
    // creation (immutable for the tank's life):
    //   waterSegmentsPerBar = max(1, species.stageCount - 1)  // 1 per stage transition
    //   stepsSegmentsPerBar = journey.segmentsPerBar          // 5 for every v1 journey
    static let defaultSegmentsPerBar = 5

    static func stepsBudget(forTankOrdinal n: Int) -> Int {
        switch n {
        case 1:  return  50_000
        case 2:  return  75_000
        default: return 100_000
        }
    }

    static func waterLogsBudget(forTankOrdinal n: Int) -> Int {
        switch n {
        case 1:  return 15
        case 2:  return 23
        default: return 30
        }
    }
}
```

The "tank ordinal" is the user's lifetime tank number (their 1st-ever / 2nd-ever / 3rd-ever-and-onward tank), persisted in `@Shared(.appStorage("lifetimeTanksStarted"))` and incremented at tank-creation time — not at tank-completion, so abandoning the app mid-tank-1 doesn't reset the ramp. Once incremented past 2, every future tank uses the steady-state 100k / 30 budgets.

**Edge cases:**

- **Steps bar completes long before the water bar** — the steps-bar 5/5 celebration plays (small "steps challenge complete" animation) but doesn't archive the tank yet. The user sees `creature partial, water partial, steps 5/5` — they need to keep drinking to mature the creature and finish the tank. Active walkers get a mid-tank celebration plus the eventual bloom.
- **Water bar completes long before the steps bar** — the water bar filling matures the creature (its terminal stage) and plays its own per-segment celebration, but tank archival is held back. The user sees `creature mature, water bar full, steps partial, tank still active` — they need to walk the rest to trigger the bloom. The mood line on the home screen reflects the missing piece ("Walk to complete this tank") so the held-back state isn't confusing.
- **Steps bar never fills during the tank's lifecycle** — the tank does not complete. Pixfin targets walkers as a baseline assumption (FEATURES.md §1) — steps is the activity backbone of the loop, so opting out of walking opts out of completing tanks. The creature can still mature visually (water-driven), but archival waits on walking. If reviews surface a meaningful low-mobility user cohort post-launch, an accessibility toggle in Settings ("Complete tanks via water alone") is a fast follow-up.
- **User imports historical HealthKit data** that exceeds the steps budget on Day 1 — the steps bar instantly fills to 5/5 (terminal animation plays once), and the tank completes the moment the water bar also fills. This is fine — water is the manual side that paces the tank, and the historical-steps shortcut is just a nicer onboarding for active users.
- **User changes theme mid-tank** — not allowed in v1.0; theme is locked at tank start. Reconsider in v1.1+ if reviews ask for it.
- **Mid-tank abandonment** — **not allowed.** Once a tank is started, the user must run it to completion. There is no "delete this tank and start over" option in v1.0 — that path would invite users to gaming the species-picker (reroll until they get the species they want) and would conflict with §5 principle 1 (*never punish the user* — abandonment is a self-inflicted progress wipe). If a user genuinely picked a fish they regret, they can rename it any time per §3.12 to reframe the relationship. Reconsider in v1.1+ only if review evidence demands it.
- **User uninstalls + reinstalls** — `currentTank` lives in `@Shared(.fileStorage)` inside the App Group container per STACK.md §2.3. Reinstall on the same Apple ID + iCloud restores it via CloudKit sync (§3.5). Reinstall on a fresh device with no iCloud restore = a new tank.

### 3.7.2 — Stage-transition animation

The visible per-stage transition event from §3.7 — fired when a water log crosses a segment boundary and advances `Tank.companion` to the next stage. ~1.5s in-place transformation moment, designed to satisfy §5's TikTok-shareability constraint at every stage advance (`stageCount − 1` events per tank — 2 for a 3-stage species up to 6 for the 7-stage moray, per §3.8.1's per-species growth tables), not only at tank completion. It is a sprite change, **not** a size change — the creature renders at a constant size throughout.

**Animation sequence:**

1. **Soft glow ring + bubble burst** around the creature. Theme-tinted glow (Freshwater = soft cyan; Tropical Reef = warm gold; Deep Sea = cool indigo). Bubbles drift upward and fade as they reach the surface.
2. **Old sprite fades behind the glow**, holding for ~0.3s while the burst peaks. (A brief ~110% scale-pop is a pure animation flourish, not a stage size change — both stages share the same resting size.)
3. **The next stage's sprite cross-fades in at the same on-screen size** (more saturated, more biologically-detailed — never larger) as the glow contracts and dissipates. The home-screen mood line (§3.7) updates at the start of this step.

The "coloration deepens, biological detail develops" framing from §3.7.1 is satisfied by the per-stage sprite differences themselves (sprite-per-stage rather than runtime morphing), rendered at a constant on-screen size — the creature never changes size. The animation just sequences the swap.

**Tank-completion bloom (§3.7.1 trigger sequence step 1) reuses this vocabulary at higher intensity** — longer bubble cascade (~3s), larger glow ring, broader theme-tint sweep across the full tank (not just around the creature), stronger haptic. One visual language, two intensities: the user learns "bubble + glow = something grew" and reads tank completion as the climactic version of the same event.

**Open polish items (defer to implementation):**
- Haptic intensity per stage event (likely a single soft tap, calibrated against the bloom haptic in-device).
- Whether the creature's `steps`-driven swim motion (§3.7.1) freezes for the 1.5s or continues through the transformation. Recommend freezing — clearer share-clip framing.

### 3.8 — Tank themes
- **Source:** PP "Premium Gold seeds = different designs each time" (proven monetization mechanic)
- Three themes at launch: Freshwater (free), Tropical Reef (subscription), Deep Sea (subscription)
- Each theme has unique fish species, a lighting palette, and journeys (per §3.8.1).
- Theme is picked at the start of each tank via `ThemePickerFeature` per §3.7.1's next-tank flow.
- **Same-theme repetition is allowed** — paid users can pick Tropical Reef twice in a row, no enforced rotation. The species-picker reroll is the within-theme variety mechanism (paid user can also pick the same species twice in a row if they want).
- More themes added post-launch as a subscriber benefit.

### 3.8.1 — Journeys (Journey ≠ Theme)

A **journey** is the scripted environmental story the user "swims through" while filling a tank. It is the **third axis** alongside `SpeciesTheme` (which biome family) and `Species` (which creature). Themes are the *family of biome* (Freshwater / Tropical Reef / Deep Sea); journeys are the *scripted experience inside* that biome — the per-segment scene shift the user sees as the steps bar fills.

**Per-tank bar density.** The water bar's segment count is the **species's growth-stage count minus one** (one segment per stage transition — the creature starts at stage 1, so the bar fills exactly when it reaches its terminal stage, with no dead final segment), and the steps bar's segment count comes from the **journey's `segmentsPerBar`**. Both are snapshotted into the `Tank` at creation and immutable for the tank's life. There is no global "segments per bar" constant — a 5-stage goldfish on a 5-segment Quiet Pond renders a **4-segment water bar / 5-segment steps bar**; a future 6-stage jellyfish on an 8-segment Titanic Descent renders **5 / 8**. The total tank effort (50k/75k/100k steps and 15/23/30 logs by ordinal) does NOT change with segment count — only the *granularity* of feedback varies. More segments = more frequent visual ticks toward the same total. Tank completion still requires both bars at their respective terminal segments (AND-gate).

**Why journey ≠ theme.** Earlier drafts pegged the per-segment environment shift to `SpeciesTheme` directly, but that conflates two things that should be independent:
- A *theme* constrains the species roster and the high-level biome palette. There are three themes in v1.0 and they don't change post-launch.
- A *journey* scripts what the user sees segment-by-segment as they walk. Multiple journeys can exist within a single theme (a quiet pond and a koi pond are both Freshwater), and each journey can have radically different scenery — a future "Titanic descent" journey under Deep Sea sweeps the user past a wreck's bow, hull, stern, debris field, and seafloor in distinct keyframes; a "Quiet pond" journey under Freshwater is just a calm static scene.

**v1 scope.** Eight journeys ship with v1.0 — two for Freshwater, three each for Tropical Reef and Deep Sea — all at `segmentsPerBar: 5`. Within each theme one journey is the canonical default (used to seed the picker's initial selection and as the render-fallback for any tank whose journey id fails to resolve); the others are alternate scenes reachable only via the picker:

| Theme | Journey | Tier | Authoring (gradient · hue ramp · particles) |
|---|---|---|---|
| Freshwater | `freshwater-drift` *(default)* | Free | Theme gradient · 0/8/16/24/32/40° · `.bubbles` 0.10 → 0.60 |
| Freshwater | `quiet-pond` | Free | Theme gradient · -12/-8/-4/0/4/8° · `.pollen` 0.20 → 0.60, slower drift |
| Tropical Reef | `tropical-reef-swim` *(default)* | Premium | **Dedicated turquoise palette** (`Journey.TropicalReefSwim.Stop1…4`) · 0/4/8/12/16/20° · calm `.bubbles` 0.50 → 0.75 (speed 0.5) — bright clear daytime |
| Tropical Reef | `sunset-reef` | Premium | Theme gradient · 18/22/26/30/34/38° (warm gold) · `.pollen` 0.45 → 0.35, slow drift (speed 0.6) — golden dusk |
| Tropical Reef | `moonlit-reef` | Premium | **Deep Sea** gradient (dark night water) · 0/−5/−10/−15/−20/−25° (cool) · `.bioluminescence` 0.15 → 0.60 (ambient night glow), slow pulse (speed 0.4) — night |
| Deep Sea | `deep-sea-descent` *(default)* | Premium | Theme gradient · 0/8/16/24/32/40° · `.bubbles` 0.10 → 0.60 |
| Deep Sea | `bioluminescent-drift` | Premium | Theme gradient · 0/-10/-20/-30/-40/-50° (cool/violet shift) · `.bioluminescence` 0.25 → 0.70 (visible from day 1, matches Marine Snow's ceiling), slow pulse |
| Deep Sea | `marine-snow` | Premium | Theme gradient · 0/−3/−6/−9/−12/−15° (near-neutral) · `.marineSnow` 0.40 → 0.70 (visible from day 1), slow fall |

Most journeys reuse the existing four-stop theme gradients (`Theme.<Biome>.Stop1…4`); the three Tropical Reef journeys are the exception that proves the journey-palette schema. `tropical-reef-swim` ships its **own** dedicated four-stop palette (`Journey.TropicalReefSwim.Stop1…4`, a vivid turquoise) so the flagship daytime scene is distinct from the theme's gallery/picker identity color and reads as clear bright water; `moonlit-reef` borrows the Deep Sea stops for a dark night-water backdrop; `sunset-reef` keeps the warm theme gradient. Visual differentiation comes from the gradient choice + hue ramp + `ParticleKind` + intensity/speed curve; the three Tropical Reef journeys deliberately use three different particle kinds (calm `.bubbles` / drifting `.pollen` / glowing `.bioluminescence`) so they read as distinct scenes rather than hue variants, and the three Deep Sea journeys do the same on the shared dark palette (`.bubbles` / `.bioluminescence` / `.marineSnow`). The only new color assets in v1 are Reef Swim's four turquoise stops (each with Light + Dark variants per the §3.4 audit); complex future journeys (Titanic, kelp forest, etc.) add further dedicated palettes plus the `Keyframe`'s already-optional `sceneryAssetIDs` / `parallaxLayerIDs` / `lightingHint` fields without breaking these eight.

**v1 species ship with biologically-grounded stage counts (3–7).** Most reef and freshwater fish have 5 visible stages (hatchling → fry → juvenile → sub-adult → mature). Some species have simpler observable lifecycles — guppies are livebearers with no fry stage (4 stages), and gulper eels have a famously simple visible lifecycle (3 stages: leptocephalus → juvenile → adult). Other species are genuinely complex — moon jellyfish progress through polyp → strobila → ephyra → young medusa → sub-adult medusa → medusa (6 stages); and moray eels have the longest of any v1 species at 7 stages (yolk-sac larva → leptocephalus → glass eel → elver → juvenile → sub-adult → mature). Species with a distinct planktonic larval stage (blue tang, anglerfish, viperfish) get an extra "larva" segment between hatching and juvenile (5 stages but with `larva` in the middle). **Coral is intentionally not a creature in the v1 roster** — the tank's central creature must be a moving inhabitant (fish, octopus, jellyfish, seahorse, gulper eel, giant squid, etc.). Coral would return as static decor if §3.13 ships (deferred from v1.0).

This means a tank #1 (15 logs) feels meaningfully different per species:
- **Gulper eel / octopus** (3 stages → 2 water segments) → milestones every ~7.5 logs, two big punches
- **Guppy / squid** (4 stages → 3 segments) → milestones every 5 logs
- **Goldfish / clownfish / etc.** (5 stages → 4 segments) → milestones every ~3.75 logs (the v1 default rhythm)
- **Jellyfish** (6 stages → 5 segments) → milestones every 3 logs, "lots of transformations"
- **Moray eel** (7 stages → 6 segments) → milestones every ~2.5 logs, the densest feedback rhythm in v1

Total tank effort is unchanged — only the *granularity* of feedback varies. The schema (per-species `growthStages: [GrowthStage]`, per-journey `segmentsPerBar: Int`) means future species or journeys with any segment count drop into the same code paths without changes.

The new-tank flow **includes a "Pick a scene" step** in v1.0, slotted between theme and species. The step is its own pushed feature on `TankNavigationStackFeature.Path` (mirroring `ThemePickerFeature`'s structure: state · action · `.delegate(.journeySelected(theme:journey:))` · paywall fan-out on locked taps). The picker is seeded with `JourneyRepository.defaultJourney(for: theme)` so Continue is reachable in one tap; the user can swap to the alternate journey before continuing. Same-journey repetition is allowed across tanks (mirroring same-theme / same-species).

**Future complex journeys.** The `Journey` / `Keyframe` schema is forward-compatible for visually rich content:
- Each `Keyframe` carries its own gradient palette, hue shift, particle layer, scenery sprites, parallax background layers, and lighting hint. v1 default journeys author only the gradient + hue + particle fields; future journeys (Titanic, kelp forest, coral reef nursery, ancient ruins) author the full set.
- **Scene rendering is phased to match the content.** The SpriteKit `TankScene` renders the creature, the gradient/hue backdrop, the procedural far-plane depth layer, and the active particle layer in v1. The remaining `Keyframe` fields are read into scene state but produce no nodes yet, deferred to v1.1+ alongside the journeys that populate them: `parallaxLayerIDs` and `sceneryAssetIDs` as depth/scenery sprite layers, and `lightingHint` via an `SKLightNode` + per-node lit textures. `Tank.decorPlacements` rendering returns only if decor ships (§3.13) — it stays `[]` and unrendered until then. So a richer journey is a content drop, not a rendering change.
- `ParticleKind` enum already includes `.bubbles` (v1), `.rust` (Titanic-style), `.marineSnow`, `.bioluminescence`, `.pollen`, `.dust` — declared up front so adding a new journey doesn't require a `Codable` migration on the bundled catalog or on archived `GalleryRecord` data.
- Journeys are **stored by id**, not by value. `Tank.journeyID` and `GalleryRecord.journeyID` are stable string references resolved at render time from the bundled catalog.
- **Permanent registry rule:** once a journey ships and a tank references its id, that journey's catalog entry must remain in the bundle forever, even if we discontinue selling it. To retire a journey, flip its `isPremium` to `true` (or remove it from the picker) but keep the data — existing tanks and archived records keep rendering.
- **Soft-revoke for entitlement changes.** Flipping a journey from free → premium does **not** strip it from existing tanks. Entitlement is checked at journey-pick time, not at render time.

**Monetization opportunity.** Journeys are a natural fit for the subscriber catalog: each new journey is fresh content for paying users without expanding the species or theme catalog. v1.0 ships the eight baseline journeys (two for Freshwater, three each for Tropical Reef and Deep Sea); v1.1+ can add complex premium journeys (Titanic, kelp forest, etc.) as a subscriber benefit drop without disturbing existing tanks. The free tier retains both Freshwater journeys (`freshwater-drift` + `quiet-pond`) as a complete experience.

### 3.8.2 — Journey ambient audio

Each journey carries its own **ambient soundscape** — a quiet, looping audio bed that plays on the Home tank scene while the user fills that journey's tank. Like the visual keyframes, audio is a **per-journey** axis: the soundscape matches the journey's mood (gentle pond, bright reef, abyssal hush), not the theme or species.

**One merged loop per journey.** Each soundscape is two layers — an **environmental SFX bed** (water, bubbles, current) plus a **subtle musical pad** sitting ~6 dB underneath — mixed and balanced at authoring time into a **single seamless, gapless loop** (`<journeyID>.m4a`). The app plays one file; there is no runtime layer mixing. (Shipping the two layers separately for runtime rebalancing or a "music off, water on" split was considered and rejected for v1 simplicity.)

**Opt-in, off by default.** Audio **never auto-plays.** This extends §5 principle 5 (*notifications must earn attention*) to sound: a habit tracker opened briefly and often, in quiet or public settings, must not surprise the user with audio. The soundscape is silent until the user turns it on.

**Two controls, one switch.** A small **speaker toggle in the bottom-right corner of the tank scene** is the primary, discoverable control — sound flips on/off right where you hear it. A **Sound row in Settings** (§3.17) mirrors it. Both read/write a single `soundEnabled` preference, so flipping either updates the other.

**Respectful playback.** Audio uses the iOS `.ambient` category with `mixWithOthers`: it **obeys the hardware ring/silent switch** (a muted phone hears nothing even with the toggle on) and **mixes with other apps' audio** (never interrupts the user's music or podcast). It plays only while the tank scene is visible and the app is foregrounded; it stops on backgrounding or switching tabs.

**Consistent loudness.** All journey loops are loudness-matched (≈−29 LUFS) so moving from one tank to the next never jumps in volume.

**v1.0 status.** `freshwater-drift` and `quiet-pond` ship with audio; the remaining six journeys are silent until their loops land (a missing file degrades to silence, never a crash) — a natural content-drop cadence. Sound is **not paywalled** — it's available on every journey the user's tier can reach.

### 3.9 — Creature gallery
- **Source:** PP "collect fully bloomed plants in your digital gallery" (proven engagement loop), reframed for Pixfin as a **creature-roster collection** (each completed tank produces exactly one named creature — fish, octopus, jellyfish, seahorse, etc.; the gallery is the lifetime collection of those creatures, not a thumbnails-of-tanks archive).
- **Why creature-only and not tank-scene thumbnails:** the named creature is the unique, recognizable artifact of each tank. Creature portraits are uniform, compact, and pack cleanly into a Pokedex-style grid that reinforces the "collect them all" loop — far better than composing variable full tank scenes into each row.
- **Gallery cell layout (compact, uniform):**
  - **Hero:** mature-stage creature sprite at ~80×80 px, rendered against a subtle theme-tinted backdrop (a 4-color gradient cued to the tank's theme: Freshwater = soft green/blue, Tropical Reef = coral/teal, Deep Sea = indigo/black). The backdrop hint communicates theme without rendering the full scene.
  - **Caption (below the sprite):** creature's chosen name in semibold, secondary line is *"[Species] · [N] days"*.
  - *(No personality / archetype badge — personality system is not in v1.)*
- **Layout density:** iPhone shows a 2-column grid (2 creatures per row); iPad shows a 4-column grid per §3.0. Creatures are uniformly sized — tap any cell to open the full detail view.
- **Tap → CreatureDetailView** — opens a full-screen detail view with the species's "did you know?" facts (§3.14), full per-tank stats (days, total steps, total water logs, completion date), the user-editable name, and the share affordance below. **Optionally**: a "Re-render this tank" toggle that re-composes the full tank scene (theme backdrop + the creature, plus any decor once §3.13 ships) using bundled sprite atlases per STACK.md §5.3 — for users who want to see the full aquarium they once built. Defaulted off in v1.0 (saves render cycles); revisit in v1.1+ if user feedback wants it.
- **Completed-tank screen (the at-the-moment payoff)** — distinct from the gallery's `CreatureDetailView`. Archiving is **automatic** at the completion instant (per §3.7.1 step 3); the completed-tank screen is the immediate post-archive payoff, shown in place on the Home tab (no separate pushed screen). It keeps the live tank scene under the sustained aquatic aura and surfaces the per-tank stats grid (days to complete · total steps · water logs, read from the just-archived `GalleryRecord`) plus the **"Start a new tank"** CTA. `CreatureDetailView` is the *later, browsed* surface (reached from a gallery cell); the completed-tank screen is the *one-time, at-the-moment* surface. Both render from the same metadata-only record per STACK.md §5.3.
- **Shareable as image (TikTok funnel)** — the share affordance lives in **three places**, each rendering at share-time (never persisted):
  - **Home screen** for the current in-progress tank (borrowed from PixelPot's home-screen Share button placement; share at the moment of pride). Renders the **full live tank scene** since the user is looking at it.
  - **Per-creature in the gallery cell** (long-press → context menu → Share). Renders a polished **creature portrait card** (large creature sprite + name + species + stats — TikTok-friendly aspect ratio).
  - **Inside CreatureDetailView** — same creature portrait card render, plus an option to render the full tank scene composite for users who want the whole-aquarium share.
- **Lifetime stats header** at the top of the Gallery tab — four quick numbers in a 2×2 grid:
  - **Days active** (lead metric — softer than starting with "Creatures raised: 0" on Day 1)
  - **Creatures raised** (== number of completed tanks; named "Creatures raised" rather than "Tanks completed" to match the creature-roster framing — works whether the matured creature is a fish, octopus, jellyfish, seahorse, etc.)
  - **Steps** and **Water logs** — accumulative across every tank (past + current). **Steps** = each archived tank's recorded total plus the active tank's steps (`currentLifetimeSteps`, read directly — the observer counts it since the active tank's `startedAt`, so it holds across days; the legacy `tankStartStepsSnapshot` is ignored). **Water logs** = the lifetime hydration-log count (every log across every tank). Shown as two explicit numbers that climb from Day 1, rather than one combined "score": steps and water logs are different units, so summing them is meaningless (steps swamp the log count and the water vanishes). (Supersedes the earlier single "Composite score" — that sum surfaced the raw lifetime-steps counter and never counted water at all.)
- **Friendly empty state** when no creatures have been raised: *"Your reef awaits"* + clear instruction *"Keep walking and hydrating — your first creature is growing."* (v1.1 widens the copy to *"…walking, sleeping, and hydrating…"*; v1.2 to *"…walking, sleeping, hydrating, and breathing…"* — phrasing tracks the active metric set per §1's phasing.) Avoid PixelPot's harsh "Plants Grown: 0" framing.
- **Free tier cap: 3 raised creatures.** When a free user matures their 4th creature, the gallery shows the new creature but reveals a "Subscribe to keep your full roster" affordance over the oldest one — the older creatures remain visible but can't be added to without subscribing or replacing one in-place. The cap bites in **weeks 3–6** depending on the user's step pace, due to the §3.7.1 ramp:
  - Daily-target hitter (10k steps/day + 3 logs/day): tank #4 starts at day ~22 (5 + 7.5 + 10) → cap pressure first appears around week 3
  - Average user (~5k steps/day + 2 logs/day): tank #4 starts around day ~45 (10 + 15 + 20) → cap pressure around week 6–7
  By the time the cap bites, the user has named 3 distinct creatures across 3 (theme-locked) Freshwater tanks and developed real emotional attachment — the conversion lever lands at the right moment without feeling rushed. Subscribers (any tier — Yearly, Monthly, or Lifetime) see unlimited gallery.

### 3.10 — Onboarding (value-first, permissions after)

**Source / inspiration:** PixelPot's onboarding — three explainer screens before the HealthKit prompt. By the time the system permission sheet appears, the user has invested attention and mentally committed.

**Design language (every screen):** centered icon → bold headline → plain-language subhead (≤2 lines) → single primary CTA. Page indicator dots at the bottom show progress. Liquid Glass chrome (STACK.md §3.0 / §3.3). 2D cartoon art stays inside the SpriteKit scene only — onboarding is pure HIG-stock SwiftUI.

**Sequence (v1.0 starting copy — refine during TestFlight):**

| # | Screen | Headline | Subhead | CTA |
|---|---|---|---|---|
| 1 | Concept | **Your habits, your aquarium** | Drink water to grow the fish, octopus, jellyfish, or seahorse at the heart of your tank. Walking fills your daily steps progress. | Next |
| 2 | Surface | **Right on your home screen** | Watch your aquarium come to life on your home screen widget. | Next |
| 3 | Depth | **Real species, real stories** | Tap any marine creature to learn its species and the world it lives in. | Next |
| 4 | HealthKit | **Connect Health** | We'll read your steps from Apple Health and write your water intake back. We never share this data. | Connect → opens Apple's system sheet (toggles: Steps read + Water Intake write) |
| 5 | Notifications + quiet hours | **Stay in the loop** | Get a tap when something blooms. Set quiet hours so we never wake you. | Allow → notifications permission + inline quiet-hours time picker on the same screen |

**Sleep and mindful permission asks ship with their respective releases** — v1.1 prompts in-app for sleep read access when the sleep-driven lighting feature first surfaces; v1.2 does the same for mindful minutes. Onboarding stays at five screens through the whole phasing roadmap (no "stuff a permission into onboarding when it ships" pattern — see §5 principle 1, *never punish the user*; we don't want to retrain users to expect new permission prompts on app updates).

**Rules:**

- **Value-first, permissions after.** Screens 1–3 are pure pitch — no permission asks, no commitments. The first system prompt happens on screen 4.
- **Skip-friendly.** Every permission can be declined and the app remains usable. Declined HealthKit shows a "manual logging only" path in Settings.
- **Water tracking is manually logged** — no system permission required. Explained briefly on screen 1.
- **Localized from day one.** Every string above lives in `Localizable.xcstrings`; every `NS*UsageDescription` lives in `InfoPlist.xcstrings`. **Explicit anti-pattern from PixelPot to avoid:** their English UI ships with a Japanese `NSHealthShareUsageDescription`, so the system sheet shows mismatched languages. Pixfin localizes all permission strings via String Catalogs to prevent this exact bug.
- **No ATT, no UMP, no ad-network SDK.** Pixfin is ad-free; there is no IDFA access, no third-party tracking, no AdMob initialization. Privacy nutrition label declares "Data Not Used to Track You." Saves 2 onboarding steps and removes a meaningful App Store review surface.
- **Onboarding completion gate:** the user reaches the first-tank-creation flow only after step 5. Re-running onboarding from Settings is allowed for users who skipped permissions and want to revisit.

### 3.11 — Accessibility baseline
- **Source:** DWA "with declining eyesight I'd love for the numbers to be darker" (5★ user)
- Dynamic Type support
- **VoiceOver** — every screen reads correctly: decorative art `.accessibilityHidden`, all controls labeled (including transient loading states), screen titles exposed as headings, and focus follows in-place navigation. Tank state is surfaced through the SwiftUI chrome layered over the VoiceOver-opaque SpriteKit scene ("Coral 60% complete, 3 rare fish present"). Authoring conventions in CONVENTIONS.md §6.9.
- High-contrast mode

### 3.12 — Creature naming
- **Source:** DWA "wish I could name my fish" (star patty + multiple others); PP: 1 reviewer wanted customization. **[Strong]** evidence — promoted from v2 backlog.
- **One creature per tank** (per §3.7.1) means naming is the central, default behavior — every tank prompts the user to name their creature on creation, and the name follows the creature into the gallery on completion. Naming is no longer a discoverable advanced feature; it's a baseline expectation.
- **Single tap** on the creature → in-place reaction animation (see §3.2) — small delight, no UI takeover
- **Long-press** on the creature → opens detail sheet with editable name, species, and "did you know?" facts (links to §3.14 educational layer). The detail sheet is the principal way users browse encyclopedia content for the species in their current tank.
- **Naming is free** — pet-style attachment is a baseline expectation, not a premium gate. Default name is the species in lowercase (*"betta," "guppy"*) with an inline rename affordance visible on tank creation.
- **Rename window: active tank only.** The user can rename the active creature any time during its tank's life — the long-press detail sheet's `TextField` writes through to `currentTank.companionName`. This is also the regret-fix path §3.7.1 leans on (mid-tank abandonment is forbidden; rename reframes the relationship instead).
- Names + species persist into the gallery — a completed tank's creature is permanently part of the user's named-creature roster.
- **Gallery records are name-frozen at archive.** Once a tank is archived to the gallery, the creature's name is part of the historical record and cannot be edited. The gallery is a photo-album-style artifact ("this is what you called Goldie at the time"), not a live mutation surface — consistent with the broader *progress is permanent* rule (no destructive controls anywhere; no soft revisionism either). Typo-at-creation mitigation lives in the creation form (auto-trim, species-lowercase prefill) plus the active-tank-life rename window above.
- **Personality archetypes are explicitly out of scope for v1.0** — the original spec proposed subscriber-only behavioral flavors (*Curious / Calm / Bold / Shy / Drifting*), but the system is dropped to keep the v1.0 surface tight. Naming alone carries the "pet-like attachment" loop. May return as a v2 backlog item if review evidence demands it.

### 3.13 — Tank decor *(deferred — not in v1.0)*

- **Source:** DWA "wish I could buy decorations" (allthecoolnicknameweretaken172), "little store from points earned" (Redvelvcake), detailed customization request (me-,-). **[Strong]** evidence.
- **Cut from v1.0.** Decor was specced as a v1 feature but pulled to keep the launch surface tight: the home tank scene is small and creature-dominated, so per-item drag-to-place decor has little room to read well at that size. The feature is parked for a post-v1 release (see §6 backlog). v1.0 tanks render the theme backdrop + journey scenery + the central creature only — **no decor catalog, no decor UI, no starter decor**.
- **Schema retained for a clean return.** So re-adding decor later needs no persistence/CloudKit migration, the storage slot ships now and stays empty: `Tank.decorPlacements` and `GalleryRecord.decorPlacements` remain `[DecorPlacement]` (always `[]` in v1.0), and the `DecorPlacement` model (`id` + `decorItemID` + normalized `x`/`y`, 0…1 top-left origin) ships with the data layer. There is no `DecorStoreFeature` target in v1.0.

**Design preserved for when it returns** (condensed from the original spec — re-derive specifics fresh against the then-current art + scene size):

- In-tank **static** cosmetics (rocks, plants, coral, sand colors, anemones, kelp, geodes, shipwrecks, background variants) — everything visual besides the central creature; no growth states.
- **Decor-vs-live disambiguation:** some species (anemones, jellyfish) could appear both as ambient static decor and as a tank's live, named central creature — visually distinct, non-conflicting layers.
- **Hybrid catalog:** universal items (any theme) + themed items; a "Shared" tab plus a tab per unlocked theme.
- **Two acquisition paths** (not separate IAPs): ~50% earned via gameplay milestones (free), ~50% gated behind an active subscription.
- **Per-account-forever unlocks; soft-revoke on lapse** — a lapsed subscriber can't place *new* premium items, but already-placed items in the active tank and in archived gallery tanks are never rug-pulled (§5 principle 1).
- **Placement Model C:** 2–3 theme-default starter items at tank creation + mid-tank drag-to-place / remove / rearrange against the live scene; per-tank state in `currentTank.decorPlacements`, archived with the gallery record (feeding the optional "re-render this tank" path in §3.9) but never shown in the gallery cell.

### 3.14 — Educational layer
- **Source:** PP 3★ critique (2bmm0): "tulips sprout from dicotyledons, 3 tulips bloom from one branch — doesn't match real plants, feels off." **[Strong]** evidence — promoted from v2 backlog.
- Real, biologically/botanically accurate species — not procedurally generated. Each fish and plant in Pixfin maps to a real-world species.
- **"Did you know?" facts** surface via long-press on a fish or via the species detail sheet
- Content covers: fish behavior, habitat, feeding, conservation status; plants cover native habitat, growth pattern, real-world ecology
- **Encyclopedia view** groups species by theme — three sections: Freshwater, Tropical Reef, Deep Sea
- **Encyclopedia coverage tracks theme entitlement.** Free users see the **Freshwater encyclopedia** in full (every species in their accessible tank, complete "did you know" facts — a real, complete educational experience for the free tier's species). Subscribers see all three encyclopedias (Freshwater + Tropical Reef + Deep Sea). Locked sections show a "Subscribe to explore Tropical Reef" / "…Deep Sea" empty-state cell that opens `PaywallFeature` on tap. This pairs the encyclopedia and theme upsells naturally — a free user can't browse fish they'll never see in their tank.
- **Marketing content stays sharable on free tier.** "Did you know clownfish change sex?" is a Tropical Reef fact, but a free user encountering that fact via a TikTok still gets the species detail sheet from the link — the gating only applies to *browsing* the full premium-tier encyclopedia, not to inbound deep links from marketing.
- Quality leap over PixelPot's procedural-AI plant generation; turns "feels off" into "feels carefully made"

### 3.15 — Top-bar quick-stat pills
- **Source:** PixelPot home-screen pattern — three small pill-shaped counters in the top-right of the home screen (gallery / plants / premium currency). Quick-glance vanity numbers without taking layout space.
- Two pills in the top-right of the home screen (the "Decor items unlocked" pill from the original three-pill design is dropped with decor — §3.13):
  - **Creatures raised** (lifetime — primary vanity number; equals the number of completed tanks since each tank produces exactly one matured creature per §3.7.1, whether fish or non-fish)
  - **Days active** (streak-adjacent without the streak-loss punishment that violates §5 principle 1)
- **Liquid Glass material** for the pill backgrounds (per STACK.md §3.0); concentric corner radii match the surrounding tank card
- Each pill is **tappable** to navigate to the corresponding detail surface: Creatures → Gallery, Days → `StatsFeature` (the v1 weekly stats screen, see §3.19)
- *(A further subscriber-only pill showing "Days remaining in this seasonal pack" was considered alongside seasonal drops — both deferred to v2 backlog per §6. A decor-unlock pill returns if §3.13 ships.)*

### 3.16 — Paywall presentation

- **Source / inspiration:** PixelPot paywall structure (educational explainer, visual gallery, recommended-tier highlighting) — adapted to Pixfin's subscription-only model from §4.
- **Screen architecture (top to bottom):**
  1. **Hero** — bold headline + emotional subhead. Starting copy: *"Your aquarium, customized."* / *"Subscribe to unlock premium themes, journeys, and the full marine roster."*
  2. **"What's Included?" comparison** — three side-by-side cards (Free / Monthly / Yearly). Each card lists feature inclusions with check / dash icons. Yearly is visually emphasized (gold accent, "Recommended" badge, "7-day free trial" callout).
  3. **Visual gallery strip** — horizontally scrollable previews showing: premium theme samples (Tropical Reef, Deep Sea), **journey samples** (per-theme scripted scene-shift previews — see §3.8.1), and the expanded paid-tier species roster (octopus, jellyfish, seahorse, giant squid, moray, etc.). **Strongest selling element** — show, don't tell. Inspired by PixelPot's "Pots You Can Create with Gold" photo strip. Journey tiles double as a teaser for future complex-journey content drops (Titanic, kelp forest, etc.) — v1 already ships multiple journeys per theme (three each for Tropical Reef and Deep Sea), so the picker surface is real and the v1.1+ drops slot in without flow changes.
  4. **Subscription tier cards** (the actual purchase surface):
     - **Yearly $29.99 / yr** — gold-accented border, "Recommended" badge, 7-day free trial callout, primary CTA
     - **Monthly $4.99 / mo** — plain card, secondary CTA
  5. **"Prefer to pay once?" section** with the **Lifetime $79.99** card beneath the subscription tiers — visually separated from the recurring options so Yearly stays the default visual choice. Selecting Lifetime swaps the primary CTA label to "Buy Lifetime" and hides the auto-renewal disclaimer (replaced by a one-time-purchase disclosure).
  6. **Restore Purchases** link, prominently visible
  7. **Apple-required auto-renewal disclaimer** — verbatim Apple boilerplate; shown only when a recurring tier is selected. A separate one-time-purchase disclosure shows when Lifetime is selected.
  8. **Terms of Use** | **Privacy Policy** links
- **Visual treatment:** Liquid Glass material on tier cards (per STACK.md §3.0). Gold accent reserved for the Yearly / "Recommended" tier; Monthly stays neutral.
- **No tank-pack IAPs in v1.** PixelPot offers Gold Seed (3,99 €) / Silver Seed (1,99 €) as a try-before-subscribe lever. We rejected separate themed-pack IAPs in §4 ("avoids the Plant Nanny got greedy trap"). The Lifetime tier ($79.99) is the only one-time purchase — it unlocks the full premium feature set, not a single tank or pack.
- **Anti-pattern explicitly avoided:** PixelPot's Gold Plan and Silver Plan are both **5,99 €/month** in their screenshots — identical pricing across two tiers is a degenerate choice (no rational user picks Silver). Pixfin's $29.99/yr vs $4.99/mo spread is intentionally differentiated (~50% effective discount on yearly).
- **Localization:** every string above lives in `Localizable.xcstrings`; the auto-renewal disclaimer lives there too — never hardcoded (per STACK.md §3.3).
- **Entry points to the paywall** (in v1):
  - Tapping a subscription-gated theme in `ThemePickerFeature`
  - Tapping a subscription-gated journey in the "Pick a scene" picker (in v1, this is only reachable hypothetically — every premium journey lives under an already-premium theme, so a free user pre-paywall can't reach the journey step for a premium-only journey; the handler is wired for v1.1+ premium journeys under free themes)
  - Tapping a "Pro" badge anywhere on a paid-only surface (premium species roster, advanced stats once it lands)
  - Settings → "Pixfin Premium" row
- **Dismissal:** always a clear ✕ button, top-right corner. Never trap the user. Never gate the core mechanic behind the paywall.

### 3.17 — Settings screen

- **Source:** PixelPot Settings layout (subscription card at top, "How to Add Widget" help modal, HealthKit status row) + cross-app patterns (restore purchases). Adapts to Pixfin's specific permission and monetization surfaces.
- **Layout (top to bottom, grouped sections with HIG-stock List inset style):**

```
SUBSCRIPTION
└── Current Plan card                       → routes to PaywallFeature (§3.16)
                                              "Free Plan · Get themes, full species roster"
                                              or "Yearly Premium · Renews [date]"

PERMISSIONS & PRIVACY
├── HealthKit                · Connected    → deep-link to Health app permissions
├── Notifications            · 4 enabled    → per-category toggles screen
└── Quiet Hours              · 22:00–07:00  → time-window picker (matches §3.6)

APPEARANCE
└── Theme                                   → routes to ThemePickerFeature (§3.8)

SOUND
└── Ambient sounds            · Off          → toggles the per-journey soundscape (§3.8.2); off by default, mirrors the in-scene speaker

HELP
├── How to Add Widget                       → modal with 4-step iOS widget instructions
├── Send Feedback                           → in-app feedback sheet → support email (§3.20)
├── Replay onboarding tour                  → re-runs §3.10 sequence from screen 1
└── Restore Purchases                       → triggers StoreKit transaction restore

ABOUT
├── Version
├── Contact Support                         → routes to Send Feedback (§3.20); the planned mailto is realized as a structured in-app flow
├── Store Page                              → opens App Store listing
└── Write a Review                          → SKStoreReviewController.requestReview()

LEGAL
├── Terms of Service                        → in-app SafariView
└── Privacy Policy                          → in-app SafariView
```

- **"How to Add Widget" modal** — directly borrowed from PixelPot. Critical because the home-screen widget is the killer feature (§3.1) and most iOS users don't know the long-press → Edit → search → add flow. Four-step instruction list, "Got it" CTA, ✕ to dismiss. Surface in Settings (always accessible) AND show once as a soft prompt after first tank starts (skippable).
- **HealthKit status row** — green "Connected" when permissions are granted; red "Not Connected" if user revoked. Tap deep-links to Apple Health → Sources → Pixfin so the user can fix it without leaving the app context.
- **No "Tracking & Ads" row** — Pixfin is ad-free with no third-party tracking, so there's nothing for users to re-prompt or reconfigure here. One less Settings entry and one less compliance surface.
- **Replay onboarding tour** — re-runs the 5-step §3.10 sequence from the start. Useful for users who skipped permissions and want to revisit, OR for users who want to re-see the value-establishing screens.
- **Restore Purchases** — must be visible here in addition to the paywall (Apple guideline). Triggers `Transaction.currentEntitlements` and updates `iapEntitlements` shared state.
- **No destructive data actions** — Pixfin does not expose Reset / Delete / Clear-progress controls. Progress is permanent: completed creatures stay in the gallery forever, and in-progress tanks must run to completion (per §3.7.1's "mid-tank abandonment — not allowed" rule). This aligns with §5 principle 1 (*never punish the user* — a self-inflicted progress wipe is still a progress wipe). Right-to-deletion requests are handled out-of-band via Contact Support.
- **Localized via String Catalog** (per STACK.md §3.3) — every section header and row label lives in `Localizable.xcstrings`.
- **Liquid Glass treatment** on grouped list backgrounds (per STACK.md §3.0).

### 3.19 — Weekly stats screen (v1)

- **Source / inspiration:** PixelPot's weekly stats card — single screen with a 7-day bar chart and the period average above. Pixfin adapts the shape by stacking **two** charts (steps + water log counts), each with its own 7-day average.
- **Surface:** `StatsFeature` lives in `Sources/Stats/` as its own SPM target. **Presented as a sheet** from `TankFeature` when the user taps the §3.15 "Days active" pill; dismissed via a `Button(role: .close)` in the toolbar (the sheet wraps content in a `NavigationStack` so the close button has a place to land). `.large` detent only — no draggable medium variant.
- **Data window:** **rolling last 7 days** (not Mon–Sun current week). Every day shows a fully-populated bar regardless of when in the week the user opens the screen. Date range header reads e.g. *"May 13 – May 19"*; bars are labelled by their day-of-week abbreviation underneath.
- **Metrics:** **steps + water log counts in v1.0** — two stacked bar charts. Steps half is gated on HealthKit authorization (see Empty state); water half is always read from the local `HydrationRepository`. Each chart shows that day's count as an annotation above its bar, plus a summary row below the title that prints the calculation literally: `Total 25,000 ÷ 7 days = Avg 3,571`. The whole template is one localized key (`Stats.SummaryLine %@ %@ %@` → `Total %@ ÷ %@ days = Avg %@`) so translators get the formula as a unit and can reorder words / adjust spacing for different syntactic conventions. The average uses round-to-nearest (not truncation), so a single 6-log water day in 7 reads `Total 6 ÷ 7 days = Avg 1`, not `Avg 0`. The summary row is suppressed when `data.isEmpty` so we never render a degenerate `0 ÷ 0 days = 0`.
- **Rendering:** SwiftUI's built-in `Charts` framework — no third-party dependency. One `BarMark` per day per chart. The default appearance animation is gated under `accessibilityReduceMotion` (observed in the view, threaded into `State.reduceMotion`, read by the chart's `.animation(value:)` modifier).
- **Data sources:**
  - **Steps:** extends `HealthKitService` with `dailySteps(from: Date, to: Date) async throws -> [DayCount]`, backed by `HKStatisticsCollectionQuery` at `.day` interval granularity with `from` as the anchor (caller MUST pass a `startOfDay`-aligned date so buckets don't straddle midnight). Existing `cumulativeSteps(since:)` is unchanged — that drives the home-tab steps-bar; the new method drives the chart.
  - **Water:** extends `HydrationRepository` with `dailyCounts(from: Date, to: Date) async throws -> [DayCount]`. Walks the calendar in 1-day strides and counts entries per day, zero-filling days inside the window so the result length is always `(to - from) / 1 day`. Existing `entries(on:)` / `add(on:)` / `delete(id:)` unchanged.
- **`DayCount` type:** new `public struct DayCount: Hashable, Codable, Sendable, Identifiable` in `Sources/Models/` — pairs a `DayKey` with a non-negative count. Identified by `day` so a `[DayCount]` plots directly via SwiftUI Charts.
- **Share button:** visible toolbar button (top-trailing) — **implemented.** Tapping it renders the weekly-stats summary as a share card and presents the system share sheet via `SharingService` (`shareTapped` → `sharingService.share(.statsSummary(...))`), and tracks a share analytics event.
- **Subscription gating:** **none.** Free-tier surface; the subscriber-only `InsightsView` (§6 v2 backlog item 8) extends this with day-of-week heatmaps, per-tank breakdowns, personal records, and a 30-day window option as a paid lever. v1 stays free-and-simple.
- **Empty state:** the water chart **always renders** from the local hydration log (no gating). The steps half shows an inline "Connect Apple Health" prompt when `HealthKitService.isAuthorized()` returns `false` or `dailySteps` throws — a failed read looks like denied access from the user's POV, so the Connect surface is friendlier than an error alert. Water-side failures get the normal error alert because there's no authorization layer to blame. The Connect prompt's CTA deep-links to Settings via `UIApplication.openSettingsURLString`.

### 3.18 — Light + dark mode support

- **Source:** standard iOS HIG expectation; system-wide Appearance preference users expect every well-built app to honor.
- **Default behavior:** Pixfin follows the user's **system Appearance setting** (Light / Dark / Auto). No in-app override toggle in v1 — respecting the system setting is the HIG-compliant baseline.
- **Every surface verified in both modes:**
  - Chrome (tab bar, toolbars, sheets, buttons, lists, alerts) — automatic via SwiftUI semantic colors
  - Liquid Glass material adapts automatically (Apple system behavior on iOS 26)
  - The SpriteKit aquarium scene adapts: water tone, light caustics, and ambient color shift to feel right against both backgrounds. Sprite atlases stay shared (line art and base shading read the same in both modes), but the scene's tonal / lighting layer changes.
  - Widget and watch complications render correctly in both modes
  - Onboarding, paywall, encyclopedia, settings — all tested in both modes
- **No hex literals anywhere in code** (per STACK.md §3.4). All colors come from SwiftUI semantic tokens or named asset-catalog entries with both Light and Dark variants defined.
- **Snapshot tests capture every screen in both modes** (per STACK.md §10) — regressions caught at PR time, never in TestFlight.
- **Marketing assets:** App Store screenshots ship in both light and dark variants per locale; TikTok demo recordings cover both modes.

### 3.20 — In-app feedback

- **Realizes the §3.17 "Contact Support" intent** as a structured in-app flow rather than a raw `mailto:`.
- **Reachable from Settings → Help → "Send feedback."** `FeedbackFeature` is its own SPM target (STACK.md §4.1), presented as a sheet — the same `@Presents` + `.ifLet` wiring Settings uses for the paywall and onboarding.
- **One free-text message + Send.** No category picker — the user types a bug or idea in a single growable field; Send stays disabled until the message has non-whitespace text.
- **Delivery rides the user's own mail.** Pixfin has no backend (§1, STACK.md §5), so Send opens Apple's mail composer (`MFMailComposeViewController` behind `MailComposeService`, STACK.md §2.4) pre-filled to **support@rjlabs.app**, subject "Pixfin Feedback." With no Mail account configured it falls back to a `mailto:` link, then to an error alert surfacing the support address.
- **Always-appended diagnostics footer** — app version + build, iOS version, device model, and locale. The device model maps the `hw.machine` identifier (e.g. `iPhone18,2`) to a friendly name ("iPhone 17 Pro Max"), falling back to the raw code for unrecognized hardware. No user-facing toggle.
- **Privacy:** the footer is environment-only and non-PII (no `UIDevice.current.name` — that's PII, and generic since iOS 16). Consistent with §5 principle 6 and the "Data Not Used to Track You" nutrition label (STACK.md §14).
- **Analytics:** a `feedback` screen plus `feedback_send_tapped` / `feedback_sent` / `feedback_cancelled` / `feedback_failed` / `feedback_dismissed`, and `settings_feedback_tapped` on the Settings row.
- **v1.0 status — shipped.**

---

## 4. Monetization

### Subscription-first hybrid model with Lifetime escape hatch

| Tier | Price | Trial | Type |
|---|---|---|---|
| **Yearly** (default offer) | $29.99 / yr | 7-day free trial | Auto-renewing subscription |
| **Monthly** | $4.99 / mo | None | Auto-renewing subscription |
| **Lifetime** | $79.99 | None | Non-consumable one-time purchase |

**Pricing rationale:**
- **Yearly $29.99** undercuts DWA's $35/yr while staying competitive (positions Pixfin as premium-but-fair)
- **Monthly $4.99** matches DWA's $4/mo within psychological rounding
- ~50% effective discount on yearly vs 12 monthly = standard anchor
- 7-day free trial on yearly reduces commitment friction
- Below Calm / Headspace ($69.99/yr) — Pixfin is a habit tracker, not therapeutic
- **Lifetime $79.99** ≈ 2.67× yearly — cheap enough that anti-subscription users still convert, expensive enough that committed users still find yearly the better short-term offer. Sub-$80 stays inside impulse-purchase territory for a habit app.

**Apple fee math:** with the Small Business Program (under $1M/yr revenue → 15% fee):
- Yearly subscribers net **~$25.49** per year
- Monthly subscribers net **~$4.24**/month
- Lifetime buyers net **~$67.99** as a one-time payment

Switches to standard 30% only if/when annual revenue exceeds $1M.

### What premium unlocks (v1) — same set across Yearly / Monthly / Lifetime

- Premium themes: Tropical Reef + Deep Sea (free has Freshwater)
- Premium journeys: each premium theme includes its base journey (`tropical-reef-swim`, `deep-sea-descent`); future content drops add more journeys per theme as a paid-tier benefit without expanding the species catalog (per §3.8.1)
- Expanded species roster: paid-tier species across Tropical Reef and Deep Sea themes including moray eel with the longest lifecycle (7 stages), versus 3 freshwater species in the free tier
- Unlimited gallery (free capped at 3 completed tanks)
- All three encyclopedias (Freshwater + Tropical Reef + Deep Sea)

*(Premium decor was part of this set but is deferred with the decor feature — see §3.13 / §6 backlog.)*

*(The full advanced `InsightsView` — day-of-week heatmaps, per-fish tank breakdowns, personal records, tank-growth correlation — was considered as a subscriber-only paid lever for v1.0 but deferred to the §6 v2 backlog. A basic weekly stats screen ships in v1 as a free-tier surface (§3.19); the v2 InsightsView extends it with the heatmap / per-tank / records layers as a paid upsell. The other paid levers above are strong enough on their own for v1; advanced insights is post-launch polish.)*

### Free tier (always usable)

- Full multi-metric mechanic (steps, water, sleep, mindfulness)
- Default Freshwater theme
- Real-time home-screen widget
- HealthKit + Apple Watch integration
- iCloud sync — **never paywalled** (universal principle from §5)
- Up to 3 completed tanks in gallery — the cap bites in **weeks 3–6** depending on user pace (§3.9 has the ramp-aware breakdown). With the §3.7.1 onboarding ramp (50k / 75k / 100k steps for tanks #1 / #2 / #3+), a daily-target user reaches the cap around week 3, an average user around week 6 — both well within the post-attachment window. Conversion lever, not a punishment.
- Creature naming (full naming UI — no premium gates on naming)
- **Freshwater encyclopedia** — full "did you know" facts for every species accessible to the free tier. Tropical Reef and Deep Sea encyclopedia sections are subscriber-only (paired with the themes that contain those species; per §3.14)
- **No ads** — ever (the app is ad-free for free and paid users alike)

### Why subscription-first AND a Lifetime tier

The two recurring tiers (Yearly + Monthly) carry the bulk of monetization — that's the canon for wellness apps and the model with the best LTV per user. The Lifetime tier exists alongside them as an explicit escape hatch for the meaningful slice of users who reflexively reject subscriptions. Including it in v1 (rather than waiting for post-launch churn data, as we originally planned) trades a bit of MRR purity for a wider conversion funnel: anti-subscription users would otherwise simply not pay at all, so Lifetime captures revenue that the recurring tiers don't reach.

**Risks accepted by adding Lifetime in v1:**

- **Some yearly cannibalization.** Users who would have picked Yearly may instead pick Lifetime. Mitigated by pricing Lifetime at ~2.67× yearly so the short-term math still favors yearly.
- **Lifetime users expect free updates forever.** Mitigated by Pixfin shipping a finite, well-scoped feature set in v1; major v2 expansions (multiplayer, AR, etc. — see §8) can carry their own purchase if needed.
- **Smaller compounding LTV.** Mitigated by routing the Lifetime card to a separate "Prefer to pay once?" section beneath the recurring tiers, so the default visual hierarchy still leads with Yearly.

The single DWA review advocating for lifetime ("strictlyninja") was one data point but echoes a pattern visible across App Store reviews of subscription-only wellness apps: a non-trivial cohort who explicitly say they'd buy once but won't subscribe. Lifetime in v1 lets us earn from that cohort instead of losing them.

### What we DON'T do
- ❌ Paywall the core mechanic — free tier must be genuinely usable
- ❌ Show ads of any kind, ever — no banners, no interstitials, no rewarded video, no "watch ad to unlock" mechanics. Pixfin is permanently ad-free for free and paid users.
- ❌ Embed third-party tracking SDKs (no AdMob, no IDFA access, no UMP, no ATT prompt)
- ❌ Auto-renewing without a one-tap cancellation path in Settings
- ❌ Themed tank packs as separate IAPs — themes are included in every paid tier (Yearly, Monthly, or Lifetime), simpler messaging, avoids the "Plant Nanny got greedy" trap

### Lifetime tier — included in v1

The Lifetime tier ships in v1 (decision overrides the original "post-launch only" plan). Implementation notes:

- **Visible on the paywall**, but in a separate "Prefer to pay once?" section below the Yearly + Monthly cards — keeps Yearly as the default visual choice.
- **Same premium feature set** as the subscription tiers; no Lifetime-only perks.
- **Non-consumable App Store product** (`pixfin.lifetime`). Restored automatically via Restore Purchases on a new device.
- **Disclosure** when the Lifetime card is selected explains it is a one-time purchase; the Apple auto-renewal disclosure is hidden for that selection.
- **Re-evaluate** after 90 days of post-launch data: if Lifetime cannibalizes Yearly more than it captures new conversions, consider hiding it behind a secondary entry point. Tracked via the analytics events listed in §6 of STACK.md.

---

## 5. Universal design principles (cross-app pattern)

These are the **non-negotiable** principles distilled from 80 reviews across PixelPot + DWA:

1. **Never punish the user.** Missed days lose nothing. No "your plant died" guilt loops. (DWA: "no repercussions when you don't meet your goal" was a top 5★ theme.)
2. **Free tier must work.** All metrics, all sync, all core features. Premium unlocks aesthetic choice, not function.
3. **Widget is the product.** Most engagement happens passively. Optimize for "glanceable joy."
4. **Animation quality is differentiation.** PixelPot and DWA both fail here — modern animation easily beats them.
5. **Notifications must earn attention.** Bloom events only. No streak nags, no shame messaging.
6. **Family-safe by default.** No ads ever, no third-party tracking, content rating 4+, no dark patterns.
7. **Multi-device is table stakes.** iCloud sync free tier.
8. **TikTok-shareability is a design constraint.** Every milestone moment must look good in a 5-second screen recording.

---

## 6. Roadmap (v1.0 → v1.1 → v1.2 → v2 backlog)

### Planned releases (already specced — phased per §1)

| Release | Headline feature | Marketing hook |
|---|---|---|
| **v1.0** (launch) | Steps + water dual-metric tank | *"Walk + drink water → grow your aquarium"* |
| **v1.1** (~2 months post-launch) | Sleep duration → tank lighting cycles + nocturnal creatures | *"Pixfin just learned to dream — your sleep now lights the tank"* |
| **v1.2** (~4 months post-launch) | Mindful minutes → rare jellyfish + slow-bloom anemones | *"Calm minutes hatch rare jellyfish in your reef"* |

Each post-launch release pairs the new metric with:
- An in-app permission prompt for the new HealthKit data type (sleep / mindful) on the first launch after update.
- A push notification to existing users announcing the new metric ("Pixfin learned a new trick").
- An App Store update screenshot + version notes showing the new growth element.
- A TikTok/Instagram demo clip showing the new mechanic in action.

**Why the phasing is the marketing plan**, not just the engineering plan: each metric ship becomes a re-engagement event for the v1.0 cohort and a fresh App Store discovery moment. Launching with all four at once burns the "what's new" lever in a single shot. See §1 *Metric phasing* for the full rationale.

### Deferred from v1.0 (specced, pulled, schema retained)

- **[Strong] Tank decor** — the full decor feature (catalog, drag-to-place, premium/earnable items, soft-revoke) was specced for v1.0 but **cut to keep the launch surface tight**: the home tank scene is small and creature-dominated, leaving little room for per-item decor to read well. The persisted slot is retained empty so re-adding it needs no migration — `Tank.decorPlacements` / `GalleryRecord.decorPlacements` stay as `[DecorPlacement]` (always `[]`), and the `DecorPlacement` model ships now. There is no `DecorStoreFeature` in v1.0. Full preserved design + rationale live in §3.13; the related surfaces this removed (the decor quick-stat pill in §3.15, the paywall decor tile + copy in §3.16, premium/free decor unlock bullets in §4) all note the deferral. Reconsider once the tank scene gets a larger surface (e.g. a tap-to-expand full-screen tank) where drag-to-place has room.

### v2 backlog (unplanned, evidence-tagged)

Features deferred from v1.x, labeled by **evidence strength** from the research:

- **[Strong]** — multiple direct review requests, or one explicit detailed request
- **[Medium]** — single explicit review request
- **[Weak]** — vague single mention
- **[Inference]** — no review evidence; synthesis from adjacent themes or iOS best practice

Ordered by evidence strength, then estimated value:

1. **[Medium] Auto-calculated hydration goals from weight + activity** — DWA: 1 explicit detailed request (CecretHdz): "When you update your weight it should tell you an update on the oz of water you drink." HealthKit makes this trivial to implement.

2. **[Weak] Friend gardens / shared tanks** — PP: 1 vague review (Miiiiiiiiiiiiiiiiiiiis): "If I had to ask, I'd want to share with friends." DWA had zero social requests in 50 reviews. Would also require a remote DB (see STACK.md §5 — CloudKit Public DB or Supabase). **Defer until demand signal strengthens via TestFlight or post-launch review mining.**

3. **[Weak] Carryover / overflow progression** — surplus metrics from a completed tank roll into the first plant/coral of the next tank instead of being lost. PP 5★ (音子ちゃんフレンズ): "Plant grow over goal carries to next plant — appreciation." Single explicit "this is appreciated" mention; small retention lift, low engineering effort, candidate for a fast post-launch update.

4. **[Weak] Toggle ambient effects** — Settings switch to hide background sparkles and light effects so the plant/fish stands alone for purist users. PP 5★ (E D A): "Wish to hide environmental effects so I can see the plant alone." Aesthetic preference, low impact.

5. **[Weak] Water-bottle measurement hint** — onboarding tip explaining how to figure out a custom container's volume (e.g., fill, pour into measuring cup, save preset). DWA 4★ (_Student_111): "Hard to know water bottle volume — instructions for measuring would help." Edge case for users with non-standard bottles.

6. **[Inference] Streak insurance** (no shame, freeze streaks during sick days) — no reviewer requested this directly. Inferred from DWA "no punishment when you miss a day" being a recurring 5★ positive theme; extends the principle to streaks.

7. **[Inference] Apple Health "trends" widget** (weekly habit pattern overlaid on tank growth) — no review evidence. My synthesis; could be a strong engagement loop, but unvalidated.

8. **[Inference] Advanced `InsightsView`** (subscriber-only, v2 extension of v1 stats) — extends the v1 weekly stats screen (§3.19) with day-of-week habit heatmap, per-tank breakdowns (days to complete, peak day, daily-effort distribution per archived tank), personal records (fastest tank, longest active streak, max steps/water in a day), tank-growth correlation chart (fish growth-stage line overlaid on step + water bars across a tank's lifecycle), and a 30-day window option alongside the v1 rolling 7-day chart. Adds water bars to the same chart surface alongside the v1 steps-only view. Surface via a 4th subscriber-only "Insights" pill on the Home top-bar (§3.15) + a Settings entry, both pushing the same expanded-insights screen. **Deferred from v1.0** — the v1 weekly stats screen is the free-tier baseline; the v2 `InsightsView` is the paid-tier upsell layered on top. UI surface and data sources are already covered by HealthKit + the per-tank gallery records, so the implementation is mostly chart engineering, not data engineering.

9. **[Inference] Personality archetype system** — originally proposed as a subscriber-only behavioral flavor system (Curious / Calm / Bold / Shy / Drifting) with subtle effects on creature movement and reaction animations, plus a personality picker in the next-tank flow and a corner badge in the gallery. **Deferred from v1.0** — adds engineering surface (per-archetype animation tuning, picker UI, gallery badge layout) and content surface (per-species archetype availability table) for marginal value over the naming + species-roster levers already shipping in §3.12 + §3.7.1. Reconsider only if post-launch reviews ask for it. The original §3.7.1 archetype availability table is intentionally not preserved here — should the system return, re-derive availability from biology fresh.

10. **[Inference] Monthly seasonal decor drops + early-access tiering** — premium decor catalog refreshes each month with new themed packs (e.g., October haunted shipwreck, December winter ice geode, summer kelp forest). Yearly subscribers see new drops first (e.g., 14 days before Monthly subscribers); the §3.15 "Days remaining in this seasonal pack" pill becomes a gentle scarcity nudge while a drop is in its limited-time window. **Deferred from v1.0** because (a) it requires either monthly App Store releases or a date-gated bundled catalog (~12 months of art shipped at launch), (b) it requires sustained content production cadence we haven't committed to, and (c) the "Monthly subscriber feels demoted" risk if Yearly users get new content first conflicts with §5 principle 1. Reconsider in v1.1+ once content production cadence is proven and we can decide whether early-access tiering is worth the Monthly-tier UX cost. **Depends on the base decor feature shipping first** — decor itself is deferred from v1.0 (see "Deferred from v1.0" above).

**Stewardship rule:** before promoting any [Weak] or [Inference] item to an actual sprint, validate with TestFlight beta users or run fresh review mining (`mcp__appkittie__get_app_reviews` on Pixfin's own reviews once launched). Don't build features on assumed demand.

---

## 7. Launch strategy

### Markets

| Dimension | Decision |
|---|---|
| **App Store availability** | Worldwide — all countries except **China mainland** (deliberately excluded to avoid stricter content review, ICP filing, and PIPL compliance burden) |
| **Active marketing markets** | US (primary) + GB (secondary) — both validated for "virtual aquarium" demand at popularity ~28 |
| **UI / content localization** | English (en-US) only at launch. Non-English users fall back to English without a rating penalty (no advertising in their markets) |
| **App Store metadata language** | English (en-US) only — keyword research is already done for US + GB |
| **Privacy compliance** | Worldwide-ready via UMP consent (EEA / UK), CCPA (US), and a globally-applicable privacy policy. No additional legal work needed to accept installs from other regions. |
| **Future localization triggers** | Add Spanish if US Hispanic + LatAm organic installs cross 10% of the base; Portuguese if Brazil >5%; Japanese if Japan >5% (PixelPot's home market — likely strong organic). Decide post-launch with real data. |

US sanctions automatically exclude Russia, Belarus, Iran, North Korea, Cuba, Syria — App Store Connect handles this, no manual config required.

**Why worldwide instead of US/GB-only:** distribution scope is independent of marketing scope. The marginal cost of accepting installs from other regions is zero (CloudKit, HealthKit, StoreKit all work globally; the privacy policy covers the legal surface; with no ad-network SDKs in the stack there is no UMP / GDPR consent flow to maintain). PixelPot launched in JP with English-only UI and reached global organic virality — same playbook applies here.

### Distribution channel
- **Organic TikTok/Instagram** — PixelPot's proven channel ($0 ad spend → $173k MRR)
- 5-second loop content: tank growth time-lapses, milestone moments, widget reveal videos
- Position as "Tamagotchi for adults" / "your aquarium grows when you're healthy"

### ASO metadata
- **App name:** Pixfin
- **Subtitle:** *TBD pending fresh ASO research for 2D cartoon aquarium terms* (was "Pixel Aquarium Habit Tracker" — old framing no longer applies post-art-pivot)
- **Keywords:** virtual aquarium, step tracker, water tracker, sleep tracker, fish tank, habit tracker, health, fitness, hydration *[+ 1–2 cartoon-aquarium terms TBD pending fresh ASO research; "pixel art" dropped post-art-pivot]*
- **Categories:** Health & Fitness (primary), Lifestyle (secondary)

### Pre-launch checklist
- [ ] Trademark search (USPTO + UK IPO + EUIPO)
- [ ] Domain acquisition (pixfin.com / pixfin.app / getpixfin.com)
- [ ] Social handle reservation (@pixfin on TikTok, IG, X, YouTube)
- [ ] App Store Connect setup
- [ ] TestFlight beta with 20-50 users (iOS dev community)
- [ ] First TikTok content batch ready (5 videos pre-launch)

---

## 8. Out-of-scope for v1

To keep scope honest, these are explicit non-goals:

- Android version — iOS-first, not iOS-only forever, but not v1
- Multiplayer / real-time features
- AR tank viewing
- Custom fish design (users drawing their own creature art)
- Integration with non-Apple wearables (Garmin, Fitbit, etc.)
- Gym/workout tracking beyond what HealthKit gives us natively

---

## 9. Source attribution

Every feature in this spec traces back to one of:

- **PixelPot review mining** — 30 JP reviews via AppKittie `get_app_reviews` (2026-04-25 session)
- **Drink Water Aquarium review mining** — 50 US reviews via AppKittie `get_app_reviews` (2026-04-25 session)
- **AppKittie keyword difficulty research** — US + GB markets, 10 keywords each (2026-04-25 session)
- **AppKittie category exploration** — Health & Fitness, Lifestyle, Productivity, Sports, Utilities (2026-04-25 session)

This document should be updated as new research lands or assumptions get tested in TestFlight beta.
