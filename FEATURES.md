# Pixfin — Feature Specification

> Multi-metric pixel-aquarium iOS app. Daily habits grow the tank.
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
| **v1.0** (launch) | **Steps + Water** | *"Walk + drink water → grow your pixel aquarium."* The two metrics with the strongest aquarium-native semantics: steps grow coral/plants; water adds new fish. Independent loops, no metric-combination algorithm to calibrate. |
| **v1.1** (~2 months post-launch) | + Sleep | *"Pixfin just learned to dream — your sleep now lights the tank."* Sleep duration drives day/night lighting cycles + nocturnal creatures. Re-engagement push for v1 cohort. |
| **v1.2** (~4 months post-launch) | + Mindful | *"Calm minutes hatch rare jellyfish in your reef."* Mindful minutes spawn rare jellyfish + slow-bloom anemones. Second re-engagement push. |

**Why this phasing instead of all-four-at-launch:**

- **Reference-app proof points are single-metric.** PixelPot ($173k MRR) and DWA ($16.9k MRR) both ship single-metric. Multi-metric tank gamification has zero validated proof points in the wellness-app space.
- **Marketing pitch stays tight.** Two metrics still fit in a 5-second TikTok demo (*"Walk + drink water → grow aquarium"*). Four metrics requires explanation, weakening organic-virality math.
- **Engineering effort drops ~30%.** Two independent metric → element loops, no weighted-combination algorithm, no tail-behavior policy ("what if user does 200k steps but zero water?"), no 6-stage stage-name decision blocking `TankFeature`.
- **Each new metric becomes a re-engagement event.** Adding sleep at v1.1 is a push notification + App Store update screenshot — better marketing than launching with everything at once and never having "what's new" copy.
- **Onboarding shrinks.** v1 HealthKit screen requests 2 permissions (steps read + water write) instead of 4. Notifications screen unchanged. Sleep + mindful permissions deferred to in-app prompts when those features ship.

**The differentiation argument still holds.** "Multi-metric vs single-metric" is the v1.2 framing. v1.0 differentiation lives in the rest of the stack — aquarium vs garden, fluid fish animation, real-species educational layer, decor catalog with progression unlocks, fish naming + personality system, Liquid Glass + light/dark + iPad-first chrome, ad-free + privacy-strong stance. That stack alone is substantially differentiated from PixelPot. Multi-metric is the icing, not the cake.

**Validated demand (App Store keyword research, AppKittie):**
- "virtual aquarium" — popularity 28 in both US + GB (cross-market signal)
- "pixel aquarium" — popularity 17 GB / 18 US, low difficulty (~9)
- "step tracker garden" — popularity 13 (PixelPot's category descriptor)

---

## 2. Core mechanic

### The loop
1. User connects HealthKit on first launch (v1: steps read + water write)
2. Pixfin reads steps passively from HealthKit; water intake is logged manually with reminders
3. Each metric grows a different element of the aquarium
4. Home-screen widget shows the live tank state — updates throughout the day
5. Milestones (full coral, rare fish appearing, plant blooming) trigger push notifications
6. Completed tank states get archived in a "tank gallery"
7. User starts a new tank with a different theme/seed

### Multi-metric input mapping

| Metric | What it grows | Source | Ships in |
|---|---|---|---|
| **Steps** | The tank environment — plants, coral, sea grass — grows through 6 stages | HealthKit auto | **v1.0** |
| **Water intake** | The tank's one fish grows from juvenile to mature adult through 6 stages; water clarity restoration runs in parallel | Manual log (with reminders) | **v1.0** |
| **Sleep duration** | Tank lighting cycles (day/night), rare nocturnal creatures | HealthKit auto | v1.1 (~2 months post-launch) |
| **Mindful minutes** | Rare jellyfish, slow-bloom anemones | HealthKit auto (or manual) | v1.2 (~4 months post-launch) |

The full multi-metric pitch — "unified habit dashboard disguised as a charming pixel aquarium" — is the v1.2 reality. v1.0 ships the **steps + water dual-metric** version: the aquarium responds to walking AND drinking water (the two most semantically-native inputs for an aquarium app), and sleep + mindful arrive as marketed re-engagement pushes per §1's phasing rationale.

**One-fish-per-tank mechanic** — directly modeled on PixelPot's "one plant per pot" pattern: each tank stars exactly one fish, which begins as a juvenile and grows through the 6 progress stages until it reaches mature adulthood at tank completion. Steps drive the surrounding environment (plants, coral, sea grass) through the same 6 stages; water drives the fish itself. This mirrors PixelPot's proven viral mechanic with maximum fidelity (single focal entity per "pot/tank") while owning the aquarium category. The fish is nameable, gets a species roster from the tank's theme, and ultimately archives to the gallery as a distinct character — a roster of named fish accumulates across tanks like PixelPot's flower collection.

---

## 3. v1 feature set

Each feature is mapped to the research finding (PP = PixelPot review, DWA = Drink Water Aquarium review, X = cross-app pattern).

### 3.0 — Navigation structure

Pixfin uses a **3-tab bottom bar** on iPhone and a **`NavigationSplitView` sidebar on iPad** (both shipping in v1) — the iOS HIG canonical pattern, kept deliberately minimal.

| Tab | Icon | Backing feature | What it shows |
|---|---|---|---|
| **Home** | custom leaf / sprout | `TankFeature` | Active in-progress tank (tank scene + day counter + segmented progress + share) |
| **Gallery** | `square.grid.2x2` | `GalleryFeature` | Completed tanks archive + lifetime stats header + Encyclopedia entry |
| **Settings** | `gearshape` | `SettingsFeature` | Subscription, permissions, help, about, legal, data |

**Tab bar styling:** Liquid Glass material (per STACK.md §3.0); SF Symbol icons; HIG-stock layout. No custom rendering, no per-tab badges, no animated icons in v1.

**Non-tab features surface contextually:**

| Feature | How it appears |
|---|---|
| `WaterLogFeature` | Quick-add affordance + modal sheet on the Home tab |
| `HealthSyncFeature` | Invisible — background coordinator, no UI surface |
| `ThemePickerFeature` | Modal sheet from Home (when starting a new tank) and from Settings → Appearance |
| `DecorStoreFeature` | Modal sheet from in-tank drag-to-place mode |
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

### 3.2 — Fluid fish animation
- **Source:** DWA "fish are cardboard cutouts," "robot fish," "no fin or tail movement" (cited 3+ times)
- Real swim cycles using SpriteKit (sine-wave body curvature, fin oscillation, gill animation)
- Idle behavior: drifting, schooling, occasional darting
- Distinct movement patterns per species
- **Tap reactions:** single tap on a fish triggers an in-place reaction (leap, dart, bubble blow) — small delight, no UI takeover. DWA: EvBunny (4★) "tap fish to leap into the air"; mink'smissing (5★) "fish do little flips."

### 3.3 — Apple HealthKit integration
- **Source:** DWA "subtracted a star because no Apple Health integration" (most-cited DWA pain)
- Read step count, sleep analysis, mindful minutes, water intake (if user logs there)
- Write water intake when logged in Pixfin
- Background delivery for live widget updates

### 3.4 — Apple Watch companion
- **Source:** DWA "wonderful additions would be Apple Watch support" (multiple requests)
- One-tap water logging from the wrist
- Complications showing tank state
- Haptic milestone notifications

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
- **Six micro-stages per progress bar:** *bud → opening → half-bloom → full-bloom → flourishing → complete.* The 6th stage (`complete`) is the terminal state that triggers tank completion semantics in §3.7.1. The fish has its own parallel 6-stage growth ladder driven by the water bar — *hatchling → fry → juvenile → adolescent → young adult → mature*; each segment milestone advances both the surrounding-environment stage (steps-driven) and the fish-growth stage (water-driven). Naming convention differs (plant vs. fish biology) but the abstraction is the same: 6 stages, segment-aligned, with `complete` / `mature` as terminal.
- Always-visible progress indicator (subtle bar or shimmer)
- No "stuck plateaus" — every metric tick produces some visible response
- **Day counter + mood descriptor** at the top of the home screen — e.g., "Day 1 · Sprouting nicely," "Day 3 · Reef forming," "Day 7 · Coral thriving," "Day 12 · Tank near completion." Mood text updates with each stage transition; gives a temporal anchor + emotional read in one glance. Pattern borrowed from PixelPot's "Day 1 · Sprouting nicely."
- **Two parallel progress bars** in v1.0 — one for **steps** (growing the surrounding environment: plants, coral, sea grass through 6 stages) and one for **water** (growing the tank's one fish from hatchling to mature adult through 6 stages). Each bar has its own 6 segments per the "no plateaus" promise. Independent loops — completing one bar doesn't require the other. Tank "completion" = both bars fully filled (see §3.7.1). v1.1 adds a third bar (sleep → lighting), v1.2 a fourth (mindful → rare creature visits).
- **Two-level metric display** on the home screen tank card:
  - **Today's contribution** — today's steps + water logs (v1.0). v1.1 adds sleep hours, v1.2 adds mindful minutes.
  - **Tank-cumulative** — total contribution from this tank's lifetime (e.g., "16,052 / 50,000 steps for this plant," "12 / 30 water logs · juvenile → adolescent")
  - Both shown simultaneously; user sees daily effort AND long-term tank progress without one hiding the other

### 3.7.1 — Tank completion semantics

A tank is **completed** when *every* progress bar reaches its 6th segment (`complete` stage) simultaneously. Completion is **terminal and one-shot per tank** — the user can't push past 6/6 on any bar, and surplus contributions to a completed tank are discarded (carryover-to-next-tank is a [Weak]-evidence v2 backlog item per §6).

**Per version:**

| Version | Bars that must hit 6/6 | Total bars |
|---|---|---|
| **v1.0** | Steps + Water | 2 |
| **v1.1** | + Sleep | 3 |
| **v1.2** | + Mindful | 4 |

**What happens at the moment of completion** (in this order):

1. The active progress bar's last segment finishes filling, triggering a **bloom celebration animation** (haptic + visual flourish).
2. **Push notification** fires: *"Tank complete!"* — per §3.6 milestone notifications. Suppressed if the user is in their quiet-hours window per §3.6.
3. The completed tank state is **archived to the gallery** with the per-tank stats (days to complete, cumulative metrics) per §3.9.
4. The Home tab's **lifetime "Tanks completed" pill** (§3.15) increments by 1.
5. After the celebration animation finishes, the share affordance from §3.9 surfaces above the now-completed tank scene — share at the moment of pride.
6. **First-tank-completion review prompt:** if this is the user's first completed tank AND ≥3 active days have passed since install, fire `SKStoreReviewController.requestReview()` *after* the gallery save animation completes — don't interrupt the celebration moment. Per STACK.md §15.
7. The user is presented with **"Start a new tank"** entry — opens `ThemePickerFeature` to pick a theme/seed for the next tank.

**Numerical tuning:**

| Question | v1.0 value | Notes |
|---|---|---|
| **Total cumulative steps to fill the steps bar 6/6** | **100,000** *(locked in)* | At 10k/day target × ~10 days. Day 10 = both bars complete for a daily-target user; day 12 mood line *"Tank near completion"* accommodates a couple of off-target days. |
| **Total cumulative water logs to fill the water bar 6/6** | **30 logs** *(locked in)* | At 3 logs/day × ~10 days, paired pacing with the steps budget. Anchored to realistic logging behavior — most users drink at meal times (2–3 times a day), not continuously. 30 splits cleanly across the 6 progress segments at 5 logs each. |
| **Default volume per water log** | **500 mL** *(locked in)* | One standard reusable water bottle. DWA's most common user-set default per review research. Daily intake at 3 logs × 500 mL = 1.5 L — slightly under the medical 2 L recommendation, accepting that the app tracks *logged* hydration, not total intake (users drink coffee, tea, sips between meals without logging). Cumulative tank volume at 30 logs = 15 L. Custom container sizes are a v1.1+ consideration. |
| **Fish per tank** | **1 fish** *(locked in)* | Direct transposition of PixelPot's "one plant per pot" mechanic. The fish is the tank's star — large enough to read as pixel art (~64–80px sprite on iPhone), nameable, distinct, becomes a pet-like character over the tank's ~10-day lifecycle. Surrounding environment (plants, coral, decor) has full breathing room. Each completed tank archives to the gallery as a named, recognizable fish — the gallery becomes a roster of characters across tanks (vs. an anonymous "Tank #4" list). |
| **Log → fish-stage progression** | **5 logs = 1 fish-growth stage** | 30 logs / 5 = 6 stages × 1 segment milestone each. Fish stages: *hatchling → fry → juvenile → adolescent → young adult → mature*. At each segment milestone the fish visibly grows: size doubles, color saturation increases, fin detail develops. Logs 1–4 within a segment fire ripple + clarity ticks only; the segment-boundary log triggers the visible growth event (a celebratory moment). |
| **Per-log feedback (every tap)** | **Drop-ripple animation + water-clarity tick** | Every log fires a ripple on the water surface and advances a clarity gradient (murky-tinted at log 0 → crystal-clear at log 30). Per-tap visible reward independent of growth events. |
| **Fish species selection** | Theme-driven, randomized at tank start | Each tank theme has a 3-fish roster; the user gets ONE species per tank (randomized at the moment they pick a theme, or optionally user-chosen on subscriber tier). Plausible v1.0 freshwater roster: goldfish, betta, guppy. Tropical Reef (paid): clownfish, blue tang, angelfish. Deep Sea (paid): anglerfish, lanternfish, gulper eel. Locked into `Tank.fishSpecies` on tank creation; cannot change mid-tank. |
| **Surrounding environment growth (steps-driven)** | 6 stages, parallel to fish growth | Plants, coral, and sea grass in the tank fill out as the steps bar progresses. Stage 1: bare substrate + sprouts. Stage 6: fully bloomed environment. Both bars combine to produce the "thriving tank" image at completion. |
| **Per-segment thresholds within each bar** | Linear (segment N = N/6 of total budget) (`// TODO: confirm`) | Could shift to ease-in or ease-out if early TestFlight users report a "stuck plateau" feeling around the half-bloom transition. |
| **Sleep & mindful budgets (v1.1 / v1.2)** | TBD | Defer until those features are spec-frozen. |

`// TODO`-marked items get tuned with TestFlight pacing data. `ProgressionFeature` should expose all budgets as named constants (`StepsBudget = 100_000`, `WaterLogsBudget = 30`, `DefaultWaterLogVolume_mL = 500`, `LogsPerFishStage = 5`, etc.) so balancing changes are a single-file edit, not a migration through the reducer body.

**Edge cases:**

- **One bar completes long before the other** — visible in the Home tank card, but no completion event fires until the slower bar catches up. The faster bar's terminal segment animates with a steady "thriving" loop (no further fill required).
- **User imports historical HealthKit data** that exceeds the steps budget on Day 1 — the steps bar instantly fills to 6/6 (and the steps bar terminal animation plays), but tank completion still waits for the water bar. This is fine — water is a manual habit, the user has to log it forward from install.
- **User changes theme mid-tank** — not allowed in v1.0; theme is locked at tank start. Reconsider in v1.1+ if reviews ask for it.
- **User uninstalls + reinstalls** — `currentTank` lives in `@Shared(.fileStorage)` inside the App Group container per STACK.md §2.3. Reinstall on the same Apple ID + iCloud restores it via CloudKit sync (§3.5). Reinstall on a fresh device with no iCloud restore = a new tank.

### 3.8 — Tank themes
- **Source:** PP "Premium Gold seeds = different designs each time" (proven monetization mechanic)
- Three themes at launch: Freshwater (free), Tropical Reef (subscription), Deep Sea (subscription)
- Each theme has unique fish species, plants, lighting palette
- More themes added post-launch as a subscriber benefit

### 3.9 — Tank gallery
- **Source:** PP "collect fully bloomed plants in your digital gallery" (proven engagement loop)
- Completed tanks save to a gallery — **each entry headlined by its named fish**, like PixelPot's gallery of completed flowers but with one named fish character per tank
- Per-tank stats: fish name, species, days to complete, total steps + water logs contributed
- Gallery row layout: hero is the mature fish sprite + name in larger type; supporting line is *"[Species] · [Theme] · [N] days"*; secondary line is the cumulative metric totals
- **Shareable as image (TikTok funnel)** — the share affordance lives in **two places**:
  - **Home screen** for the current in-progress tank (borrowed from PixelPot's home-screen Share button placement; share at the moment of pride, not after navigating away)
  - **Per-completed-tank** in the gallery for retrospective sharing
- **Lifetime stats header** at the top of the Gallery tab — three quick numbers:
  - **Days active** (lead metric — softer than starting with "Tanks completed: 0" on Day 1)
  - **Tanks completed**
  - **Composite tank score** — sum of all metrics contributed across every tank ever (single vanity number that grows from Day 1, even before the first tank completes; gives early-stage users a number they can watch climb)
- **Friendly empty state** when no tanks are complete: *"Your reef awaits"* + clear instruction *"Keep walking and hydrating — your first tank is forming."* (v1.1 widens the copy to *"…walking, sleeping, and hydrating…"*; v1.2 to *"…walking, sleeping, hydrating, and breathing…"* — phrasing tracks the active metric set per §1's phasing.) Avoid PixelPot's harsh "Plants Grown: 0" framing.
- **Free tier cap: 3 completed tanks.** When a free user completes their 4th tank, the gallery shows the new tank but reveals a "Subscribe to keep your full history" affordance over the oldest one — the older tanks remain readable but can't be added to without subscribing or replacing one in-place. The cap bites in months 2–3, when named fish have emotional attachment and the user wants to keep their history (per §4 conversion-lever rationale). Subscribers (any tier — Yearly, Monthly, or Lifetime) see unlimited gallery.

### 3.10 — Onboarding (value-first, permissions after)

**Source / inspiration:** PixelPot's onboarding — three explainer screens before the HealthKit prompt. By the time the system permission sheet appears, the user has invested attention and mentally committed.

**Design language (every screen):** centered icon → bold headline → plain-language subhead (≤2 lines) → single primary CTA. Page indicator dots at the bottom show progress. Liquid Glass chrome (STACK.md §3.0 / §3.3). Pixel art stays inside the SpriteKit scene only — onboarding is pure HIG-stock SwiftUI.

**Sequence (v1.0 starting copy — refine during TestFlight):**

| # | Screen | Headline | Subhead | CTA |
|---|---|---|---|---|
| 1 | Concept | **Your habits, your aquarium** | Walking grows your coral and plants. Drinking water grows the fish you'll name and watch mature. | Next |
| 2 | Surface | **Right on your home screen** | Watch your aquarium come to life on your home screen widget. | Next |
| 3 | Depth | **Real species, real stories** | Tap any fish to learn its species and the world it lives in. | Next |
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
- VoiceOver labels for tank state ("Coral 60% complete, 3 rare fish present")
- High-contrast mode

### 3.12 — Fish naming + personality
- **Source:** DWA "wish I could name my fish" (star patty + multiple others); PP: 1 reviewer wanted customization. **[Strong]** evidence — promoted from v2 backlog.
- **One fish per tank** (per §3.7.1) means naming is the central, default behavior — every tank prompts the user to name their fish on creation, and the name follows the fish into the gallery on completion. Naming is no longer a discoverable advanced feature; it's a baseline expectation.
- **Single tap** on the fish → in-place reaction animation (see §3.2) — small delight, no UI takeover
- **Long-press** on the fish → opens detail sheet with editable name, species, personality traits, and "did you know?" facts (links to §3.14 educational layer). The detail sheet is the principal way users browse encyclopedia content for the species in their current tank.
- **Naming is free** — pet-style attachment is a baseline expectation, not a premium gate. Default name is the species in lowercase (*"betta," "guppy"*) with an inline rename affordance visible on tank creation.
- **Personality system is subscriber-only** — 4–6 personality archetypes per species (*"Curious," "Calm," "Bold," "Shy"*) with subtle behavioral effects on swim patterns and reaction animations. With one fish per tank, the personality choice has unmistakable visible impact (vs. being a small one-of-many flavor across 30 fish).
- Names + species + personality persist into the gallery — a completed tank's fish is permanently part of the user's named-fish roster.

### 3.13 — Tank decor store
- **Source:** DWA "wish I could buy decorations" (allthecoolnicknameweretaken172), "little store from points earned" (Redvelvcake), detailed customization request (me-,-). **[Strong]** evidence — promoted from v2 backlog.
- In-tank cosmetic items: rocks, anchors, treasure chests, ornaments, sand colors, background variants
- Catalog browsable by category; tap to preview, drag to place inside the tank
- **Free decor (~50% of catalog):** unlocked via gameplay milestones (e.g., 5th tank completion → "Coral Cluster," 30-day streak → "Driftwood")
- **Premium decor (~50% of catalog):** subscriber-only, refreshed monthly with seasonal / themed drops (consistent with §4's "early access to themed content drops" promise)
- Decor placement state persists per tank in the gallery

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
- Three pills in the top-right of the home screen:
  - **Tanks completed** (lifetime — primary vanity number)
  - **Decor items unlocked** (encourages catalog completion, ties to §3.13)
  - **Days active** (streak-adjacent without the streak-loss punishment that violates §5 principle 1)
- **Liquid Glass material** for the pill backgrounds (per STACK.md §3.0); concentric corner radii match the surrounding tank card
- Each pill is **tappable** to navigate to the corresponding detail surface: Tanks → Gallery, Decor → Decor Store, Days → expanded stats
- For active subscribers, a fourth pill optionally shows **"Days remaining in this seasonal pack"** while a themed decor drop is in its limited-time window — gentle scarcity nudge, never a countdown nag

### 3.16 — Paywall presentation

- **Source / inspiration:** PixelPot paywall structure (educational explainer, visual gallery, recommended-tier highlighting) — adapted to Pixfin's subscription-only model from §4.
- **Screen architecture (top to bottom):**
  1. **Hero** — bold headline + emotional subhead. Starting copy: *"Your aquarium, customized."* / *"Subscribe to unlock premium themes, fish personalities, and exclusive decor."*
  2. **"What's Included?" comparison** — three side-by-side cards (Free / Monthly / Yearly). Each card lists feature inclusions with check / dash icons. Yearly is visually emphasized (gold accent, "Recommended" badge, "7-day free trial" callout).
  3. **Visual gallery strip** — horizontally scrollable previews showing: premium theme samples (Tropical Reef, Deep Sea), decor variety (rare items beside common), and fish personality archetype examples. **Strongest selling element** — show, don't tell. Inspired by PixelPot's "Pots You Can Create with Gold" photo strip.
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
  - Tapping a subscription-gated decor item in `DecorStoreFeature`
  - Tapping a "Pro" badge anywhere on a personality / advanced-stats surface
  - Settings → "Pixfin Premium" row
- **Dismissal:** always a clear ✕ button, top-right corner. Never trap the user. Never gate the core mechanic behind the paywall.

### 3.17 — Settings screen

- **Source:** PixelPot Settings layout (subscription card at top, "How to Add Widget" help modal, HealthKit status row, destructive-action red text) + cross-app patterns (CCPA/GDPR data deletion, restore purchases). Adapts to Pixfin's specific permission and monetization surfaces.
- **Layout (top to bottom, grouped sections with HIG-stock List inset style):**

```
SUBSCRIPTION
└── Current Plan card                       → routes to PaywallFeature (§3.16)
                                              "Free Plan · Get themes, decor, personalities"
                                              or "Yearly Premium · Renews [date]"

PERMISSIONS & PRIVACY
├── HealthKit                · Connected    → deep-link to Health app permissions
├── Notifications            · 4 enabled    → per-category toggles screen
└── Quiet Hours              · 22:00–07:00  → time-window picker (matches §3.6)

APPEARANCE
└── Theme                                   → routes to ThemePickerFeature (§3.8)

HELP
├── How to Add Widget                       → modal with 4-step iOS widget instructions
├── Replay onboarding tour                  → re-runs §3.10 sequence from screen 1
└── Restore Purchases                       → triggers StoreKit transaction restore

ABOUT
├── Version
├── Contact Support                         → mailto: with diagnostic info
├── Store Page                              → opens App Store listing
└── Write a Review                          → SKStoreReviewController.requestReview()

LEGAL
├── Terms of Service                        → in-app SafariView
└── Privacy Policy                          → in-app SafariView

DATA  (red text — destructive actions)
├── Reset current tank                      → confirmation dialog, then resets in-progress tank
└── Delete all my data                      → CCPA/GDPR compliance, full local + iCloud wipe with confirmation
```

- **"How to Add Widget" modal** — directly borrowed from PixelPot. Critical because the home-screen widget is the killer feature (§3.1) and most iOS users don't know the long-press → Edit → search → add flow. Four-step instruction list, "Got it" CTA, ✕ to dismiss. Surface in Settings (always accessible) AND show once as a soft prompt after first tank starts (skippable).
- **HealthKit status row** — green "Connected" when permissions are granted; red "Not Connected" if user revoked. Tap deep-links to Apple Health → Sources → Pixfin so the user can fix it without leaving the app context.
- **No "Tracking & Ads" row** — Pixfin is ad-free with no third-party tracking, so there's nothing for users to re-prompt or reconfigure here. One less Settings entry and one less compliance surface.
- **Replay onboarding tour** — re-runs the 5-step §3.10 sequence from the start. Useful for users who skipped permissions and want to revisit, OR for users who want to re-see the value-establishing screens.
- **Restore Purchases** — must be visible here in addition to the paywall (Apple guideline). Triggers `Transaction.currentEntitlements` and updates `iapEntitlements` shared state.
- **Destructive actions in red** — "Reset current tank" and "Delete all my data" both show confirmation dialogs before executing. "Delete all my data" is the CCPA/GDPR right-to-deletion implementation: wipes local SwiftData, removes CloudKit private DB records, signs out (if applicable), returns to onboarding.
- **Localized via String Catalog** (per STACK.md §3.3) — every section header, row label, and confirmation dialog string lives in `Localizable.xcstrings`.
- **Liquid Glass treatment** on grouped list backgrounds (per STACK.md §3.0); destructive red follows HIG semantic color tokens, not custom hex values.

### 3.18 — Light + dark mode support

- **Source:** standard iOS HIG expectation; system-wide Appearance preference users expect every well-built app to honor.
- **Default behavior:** Pixfin follows the user's **system Appearance setting** (Light / Dark / Auto). No in-app override toggle in v1 — respecting the system setting is the HIG-compliant baseline.
- **Every surface verified in both modes:**
  - Chrome (tab bar, toolbars, sheets, buttons, lists, alerts) — automatic via SwiftUI semantic colors
  - Liquid Glass material adapts automatically (Apple system behavior on iOS 26)
  - The SpriteKit aquarium scene adapts: water tone, light caustics, and ambient color shift to feel right against both backgrounds. Pixel art sprite atlases stay shared (pixel art reads the same in both modes), but the scene's tonal / lighting layer changes.
  - Widget and watch complications render correctly in both modes
  - Onboarding, paywall, decor store, encyclopedia, settings — all tested in both modes
- **No hex literals anywhere in code** (per STACK.md §3.4). All colors come from SwiftUI semantic tokens or named asset-catalog entries with both Light and Dark variants defined.
- **Snapshot tests capture every screen in both modes** (per STACK.md §10) — regressions caught at PR time, never in TestFlight.
- **Marketing assets:** App Store screenshots ship in both light and dark variants per locale; TikTok demo recordings cover both modes.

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
- Unlimited gallery (free capped at 3 completed tanks)
- All three encyclopedias (Freshwater + Tropical Reef + Deep Sea)
- Advanced stats: weekly habit pattern + tank growth correlations
- Fish personality system (free users can name fish; sub unlocks 4-6 personality archetypes per species + subtle behavioral effects)
- Premium decor catalog (~50% of decor items, refreshed monthly with seasonal/themed drops; the other ~50% unlocks via gameplay progression for free users)
- Early access to seasonal / themed content drops

### Free tier (always usable)

- Full multi-metric mechanic (steps, water, sleep, mindfulness)
- Default Freshwater theme
- Real-time home-screen widget
- HealthKit + Apple Watch integration
- iCloud sync — **never paywalled** (universal principle from §5)
- Up to 3 completed tanks in gallery — the cap bites in months 2–3, when emotional attachment to named fish has built and the user wants to keep their history. Conversion lever, not a punishment.
- Fish naming (full naming UI — only personality archetypes are paywalled)
- Basic decor catalog (~50% of decor items, unlocked via gameplay progression milestones)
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
| **v1.0** (launch) | Steps + water dual-metric tank | *"Walk + drink water → grow your pixel aquarium"* |
| **v1.1** (~2 months post-launch) | Sleep duration → tank lighting cycles + nocturnal creatures | *"Pixfin just learned to dream — your sleep now lights the tank"* |
| **v1.2** (~4 months post-launch) | Mindful minutes → rare jellyfish + slow-bloom anemones | *"Calm minutes hatch rare jellyfish in your reef"* |

Each post-launch release pairs the new metric with:
- An in-app permission prompt for the new HealthKit data type (sleep / mindful) on the first launch after update.
- A push notification to existing users announcing the new metric ("Pixfin learned a new trick").
- An App Store update screenshot + version notes showing the new growth element.
- A TikTok/Instagram demo clip showing the new mechanic in action.

**Why the phasing is the marketing plan**, not just the engineering plan: each metric ship becomes a re-engagement event for the v1.0 cohort and a fresh App Store discovery moment. Launching with all four at once burns the "what's new" lever in a single shot. See §1 *Metric phasing* for the full rationale.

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
- **Subtitle:** "Pixel Aquarium Habit Tracker" (keyword: aquarium, habit tracker)
- **Keywords:** virtual aquarium, step tracker, water tracker, sleep tracker, pixel art, fish tank, habit tracker, health, fitness, hydration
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
- Custom fish design (users drawing their own pixel art)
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
